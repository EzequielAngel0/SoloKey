<#
.SYNOPSIS
  E2E de Android en el emulador del equipo (AVD SoloKey_E2E), arrancado limpio y apagado al final.

.DESCRIPTION
  Dueno 2026-12-03: las pruebas de Android usan el emulador del equipo y no el de Podman (la VM se quedaba sin
  memoria con el emulador y el build de otra sesion a la vez). Compilar el APK en el equipo es la excepcion a
  "todo en Podman": Flutter, el SDK, el NDK y el JDK ya estaban. El nucleo Rust (.so) sigue saliendo de Podman
  (.\tool\build.ps1 -Nucleo -Salida rust\dist).

    1) Arranca SoloKey_E2E en emulator-5560 sin ventana, sin instantaneas y con los datos borrados.
    2) Sin -Script: compila el APK de debug (x86_64), pasa la guardia de KGP (PLA-22) y corre cada
       integration_test/*_test.dart uno por uno, como el job e2e-android del CI; al final el canario (CAL-9).
       Con -Script: corre ese script de bash (tool/probar-*.sh) con el emulador listo.
    3) Apaga el emulador, pase lo que pase.

  ANDROID_SERIAL apunta al emulador: un celular conectado por USB no se toca.
  Antes: ListAgents y pedir turno (un solo emulador de pruebas a la vez).

.PARAMETER Pruebas
  Archivos de integration_test a correr (por defecto todos).

.PARAMETER Script
  Script de bash a correr en vez de las pruebas (ej. tool/probar-rotacion.sh). $SALIDA apunta a -Salida.

.PARAMETER Argumentos
  Argumentos para -Script.

.PARAMETER Salida
  Carpeta para logcat, salida de flutter test y lo que deje el script. Por defecto %TEMP%\solokey-e2e-android-<fecha>.

.PARAMETER Ventana
  Muestra la ventana del emulador.

.EXAMPLE
  .\tool\e2e-android.ps1
  .\tool\e2e-android.ps1 -Pruebas integration_test/vault_e2e_test.dart
  .\tool\e2e-android.ps1 -Script tool/probar-rotacion.sh -Argumentos build/pla21/SoloKey-1.1.0.apk

  Salidas: 0 verde, 1 rojo o no arranco.
#>
param(
  [string[]]$Pruebas = @(),
  [string]$Script = '',
  [string[]]$Argumentos = @(),
  [string]$Salida = '',
  [switch]$Ventana
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
Set-Location $repo

$sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { 'C:\Android\Sdk' }
$adb = Join-Path $sdk 'platform-tools\adb.exe'
$emu = Join-Path $sdk 'emulator\emulator.exe'
$bash = 'C:\Program Files\Git\bin\bash.exe'
# Puerto propio: el 5554 lo usa el emulador de otro proyecto (Unity_ligero).
$puerto = 5560
$serie = "emulator-$puerto"
foreach ($f in @($adb, $emu)) { if (-not (Test-Path -LiteralPath $f)) { throw "Falta $f" } }
if ($Script -and -not (Test-Path -LiteralPath $bash)) { throw "Falta $bash (Git Bash) para -Script" }
if (-not (Test-Path -LiteralPath 'rust\dist\jniLibs\x86_64\libsolokey_core.so')) {
  throw 'Falta rust\dist\jniLibs\x86_64\libsolokey_core.so: .\tool\build.ps1 -Nucleo -Salida rust\dist (en Podman)'
}
if (-not $Salida) { $Salida = Join-Path $env:TEMP ("solokey-e2e-android-" + (Get-Date -Format 'yyyyMMdd-HHmmss')) }
New-Item -ItemType Directory -Force -Path $Salida | Out-Null
$Salida = (Resolve-Path -LiteralPath $Salida).Path

$ErrorActionPreference = 'Continue'
& $adb start-server 2>&1 | Out-Null
if ((& $adb devices) -match "^$serie\s") {
  Write-Host "[e2e-android] $serie ya esta en uso (otra sesion?). Pide turno o apagalo antes." -ForegroundColor Red
  exit 1
}
$env:ANDROID_SERIAL = $serie

$argsEmu = @('-avd', 'SoloKey_E2E', '-port', "$puerto", '-no-snapshot', '-wipe-data', '-no-audio', '-no-boot-anim')
if (-not $Ventana) { $argsEmu += '-no-window' }
$logEmu = Join-Path $Salida 'emulador.txt'
$proc = Start-Process -FilePath $emu -ArgumentList $argsEmu -PassThru -WindowStyle Hidden `
  -RedirectStandardOutput $logEmu -RedirectStandardError (Join-Path $Salida 'emulador-err.txt')

# PowerShell 5.1 escribe con Tee-Object en UTF-16, y la guardia de KGP y el canario (CAL-9) leen UTF-8: con UTF-16 el
# canario no ve un secreto (cada letra va separada por un nulo). Cada linea se muestra y se agrega en UTF-8 sin BOM; de
# stderr se toma el texto original (TargetObject), no "System.Management.Automation.RemoteException".
$utf8 = New-Object System.Text.UTF8Encoding $false
function Copiar-A([string]$Archivo) {
  process {
    $l = if ($_ -is [System.Management.Automation.ErrorRecord]) { "$($_.TargetObject)" } else { "$_" }
    Write-Host $l
    [System.IO.File]::AppendAllText($Archivo, $l + "`n", $utf8)
  }
}

$fallo = 0
try {
  Write-Host '[e2e-android] arrancando SoloKey_E2E...'
  & $adb -s $serie wait-for-device
  $listo = $false
  for ($i = 0; $i -lt 100; $i++) {
    if (((& $adb -s $serie shell getprop sys.boot_completed) -join '').Trim() -eq '1') { $listo = $true; break }
    Start-Sleep -Seconds 3
  }
  if (-not $listo) { throw 'El emulador no termino de arrancar (ver emulador.txt en la salida)' }
  # Recien arrancado, la interfaz del sistema tarda en asentarse y puede sacar "isn't responding" encima de la app.
  Start-Sleep -Seconds 15
  foreach ($s in 'window_animation_scale', 'transition_animation_scale', 'animator_duration_scale') {
    & $adb -s $serie shell settings put global $s 0
  }
  Write-Host '[e2e-android] emulador listo'

  if ($Script) {
    $env:SALIDA = $Salida
    & $bash $Script @Argumentos
    if ($LASTEXITCODE -ne 0) { $fallo = 1 }
  } else {
    $build = Join-Path $Salida 'build-apk.txt'
    [System.IO.File]::WriteAllText($build, '', $utf8)
    & flutter build apk --debug --target-platform android-x64 2>&1 | Copiar-A $build
    if ($LASTEXITCODE -ne 0) { throw 'flutter build apk fallo' }
    & dart tool/guardia_kgp.dart $build
    if ($LASTEXITCODE -ne 0) { $fallo = 1 }

    if ($Pruebas.Count -eq 0) {
      $Pruebas = @(Get-ChildItem -Path 'integration_test' -Filter '*_test.dart' | ForEach-Object { "integration_test/$($_.Name)" })
    }
    $salidaTest = Join-Path $Salida 'flutter-test.txt'
    $logcat = Join-Path $Salida 'logcat.txt'
    [System.IO.File]::WriteAllText($salidaTest, '', $utf8)
    [System.IO.File]::WriteAllText($logcat, '', $utf8)
    $verdes = 0
    foreach ($f in $Pruebas) {
      # La app pide el permiso de avisos antes de runApp y flutter test la desinstala al acabar: se instala antes
      # de cada archivo con -g (permisos concedidos), como en el CI.
      & $adb -s $serie install -g build\app\outputs\flutter-apk\app-debug.apk | Out-Null
      & $adb -s $serie logcat -c
      & flutter test $f -d $serie --dart-define=E2E_ALLOW_WIPE=1 --dart-define=TEST_DISABLE_BIOMETRIC=1 `
        --dart-define=SOLOKEY_DATA_DIR=e2e 2>&1 | Copiar-A $salidaTest
      if ($LASTEXITCODE -eq 0) { $verdes++ } else { $fallo = 1 }
      $lineas = & $adb -s $serie logcat -d
      [System.IO.File]::AppendAllLines($logcat, [string[]]$lineas, $utf8)
    }
    Write-Host "[e2e-android] $verdes de $($Pruebas.Count) verdes"
    # CAL-9: los secretos de la prueba no salen en el logcat ni en la salida (dice el nombre, no el valor).
    & dart tool/canario.dart $logcat $salidaTest
    if ($LASTEXITCODE -ne 0) { $fallo = 1 }
  }
} catch {
  Write-Host "[e2e-android] $($_.Exception.Message)" -ForegroundColor Red
  $fallo = 1
} finally {
  & $adb -s $serie emu kill 2>&1 | Out-Null
  if (-not $proc.WaitForExit(30000)) { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue }
  Remove-Item Env:\ANDROID_SERIAL -ErrorAction SilentlyContinue
  Write-Host "[e2e-android] emulador apagado; logs en $Salida"
}
if ($fallo -ne 0) { Write-Host '[e2e-android] ROJO' -ForegroundColor Red; exit 1 }
Write-Host '[e2e-android] VERDE' -ForegroundColor Green
exit 0
