<#
.SYNOPSIS
  Comprueba lo que dejo tool\build_release.ps1 en dist\ (PLA-28). No cambia nada.

.DESCRIPTION
  - Nombres: estan los artefactos del -Target y no sobra ninguno (un resto de otra version).
  - SHA256SUMS.txt contra los archivos, en los dos sentidos.
  - APK (en Podman, con la imagen de tool\build.ps1): id y version contra pubspec.yaml, y firma:
    v2 con la llave debug (Android 8 o menos) y v3 con la de release (Android 9+). El .aab, la de release.
  - Windows: el .exe del portable lleva la version de pubspec.yaml y la DLL del nucleo.
  - AppConstants.appVersion igual que pubspec.yaml.
  Salida: 0 = todo bien, 2 = algo no coincide, 1 = no se pudo comprobar.
  Archivo en ASCII (PowerShell 5.1).

.EXAMPLE
  .\tool\verificar-entrega.ps1
  .\tool\verificar-entrega.ps1 -Target inno -Develop
#>
[CmdletBinding()]
param(
  [ValidateSet('android', 'windows', 'inno', 'all')]
  [string]$Target = 'all',
  [switch]$Develop,
  [string]$Dist = ''
)

. (Join-Path $PSScriptRoot 'modulos-ps51.ps1')
$ErrorActionPreference = 'Stop'
trap { Write-Host "[entrega] ERROR: $_" -ForegroundColor Red; exit 1 }

# Huellas SHA-256 de los certificados con los que se firma la entrega (PLA-1). Son publicas: van en cada APK.
# Si no coinciden, el APK no se instala encima de la app ya publicada.
$HuellaV2 = 'cc9e1130927323bc3a4e643b99c3a2b95a20313d55ff5279096f3146ccc92d80'
$HuellaV3 = 'fe207fbb1c3505147937b4c1413c7e15d83569dd22218af0aeda8df9169383c3'

$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (-not $Dist) { $Dist = Join-Path $repo 'dist' }
if (-not (Test-Path -LiteralPath $Dist)) { throw "No existe $Dist. Corre antes tool\build_release.ps1." }
$Dist = (Resolve-Path -LiteralPath $Dist).Path

$pubspec = Get-Content -LiteralPath (Join-Path $repo 'pubspec.yaml') -Raw
if ($pubspec -notmatch '(?m)^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)') { throw 'No se pudo leer version de pubspec.yaml' }
$ver = $Matches[1]
$numero = [int]$Matches[2]

$app = 'SoloKey'
$id = 'com.angelezequiel.solokey'
if ($Develop) { $app = 'SoloKey-develop'; $id = 'com.angelezequiel.solokey.develop' }

$fallos = New-Object System.Collections.Generic.List[string]
function Fallo([string]$msg) { $script:fallos.Add($msg); Write-Host "  MAL  $msg" -ForegroundColor Red }
function Bien([string]$msg) { Write-Host "  ok   $msg" -ForegroundColor DarkGray }

# -- Version ---------------------------------------------------------------------
Write-Host "[entrega] $app $ver+$numero en $Dist" -ForegroundColor Cyan
$constantes = Get-Content -LiteralPath (Join-Path $repo 'lib\core\constants\app_constants.dart') -Raw
if ($constantes -match "appVersion\s*=\s*'([^']+)'") {
  if ($Matches[1] -ne $ver) { Fallo "AppConstants.appVersion dice $($Matches[1]) y pubspec.yaml $ver" } else { Bien 'AppConstants.appVersion' }
} else { Fallo 'no se encontro AppConstants.appVersion' }

# -- Nombres ---------------------------------------------------------------------
$apks = @()
$esperados = @()
if ($Target -eq 'android' -or $Target -eq 'all') {
  $apks += "$app-$ver-universal.apk"
  foreach ($abi in @('arm64-v8a', 'armeabi-v7a', 'x86_64')) { $apks += "$abi\$app-$ver-$abi.apk" }
  $esperados += $apks
}
if ($Target -ne 'android') { $esperados += "$app-$ver-windows-portable.zip" }
if ($Target -eq 'inno' -or $Target -eq 'all') { $esperados += "$app-$ver-setup.exe" }
$aab = "$app-$ver.aab"
$hayAab = Test-Path -LiteralPath (Join-Path $Dist $aab)
if ($hayAab) { $esperados += $aab }

# debug-symbols\ (-Obfuscate) tambien entra en SHA256SUMS, igual que en build_release.ps1.
# Las rutas relativas se arman al recorrer: restar la ruta de dist falla si llega en formato corto (ANGELE~1).
function Get-Relativos([string]$dir, [string]$prefijo) {
  foreach ($i in (Get-ChildItem -LiteralPath $dir -Force)) {
    if ($i.PSIsContainer) { Get-Relativos $i.FullName "$prefijo$($i.Name)\" } else { "$prefijo$($i.Name)" }
  }
}
$archivos = @(Get-Relativos $Dist '' | Where-Object { $_ -notlike '*SHA256SUMS.txt' -and $_ -notlike '*.log' })

foreach ($e in $esperados) { if ($archivos -notcontains $e) { Fallo "falta $e" } }
foreach ($a in $archivos) {
  if ($esperados -notcontains $a -and $a -notlike 'debug-symbols\*') { Fallo "sobra $a (no es de $app $ver con -Target $Target)" }
}

# -- SHA256SUMS ------------------------------------------------------------------
$sumas = Join-Path $Dist 'SHA256SUMS.txt'
if (-not (Test-Path -LiteralPath $sumas)) {
  Fallo 'falta SHA256SUMS.txt'
} else {
  $listados = @{}
  foreach ($linea in (Get-Content -LiteralPath $sumas)) {
    if ($linea -match '^([0-9a-f]{64})  (.+)$') { $listados[$Matches[2]] = $Matches[1] }
    elseif ($linea.Trim()) { Fallo "linea que no se entiende en SHA256SUMS.txt: $linea" }
  }
  foreach ($a in $archivos) {
    if (-not $listados.ContainsKey($a)) { Fallo "$a no esta en SHA256SUMS.txt"; continue }
    $hash = (Get-FileHash -LiteralPath (Join-Path $Dist $a) -Algorithm SHA256).Hash.ToLower()
    if ($hash -ne $listados[$a]) { Fallo "$a no coincide con su SHA256" } else { Bien "SHA256 de $a" }
  }
  foreach ($n in $listados.Keys) { if ($archivos -notcontains $n) { Fallo "SHA256SUMS.txt lista $n y no esta" } }
}

# -- Firma, id y version de Android ----------------------------------------------
$firmados = @($apks | Where-Object { $archivos -contains $_ })
if ($hayAab) { $firmados += $aab }
if ($firmados.Count -gt 0) {
  $image = & podman images --filter reference=localhost/solokey-build --format '{{.Repository}}:{{.Tag}}' | Select-Object -First 1
  if (-not $image) { throw 'No hay imagen localhost/solokey-build (o Podman esta apagado: podman machine start). Se construye con tool\build.ps1.' }

  # Va en un archivo montado: PowerShell 5.1 rompe las comillas al pasarlas a un ejecutable nativo.
  $bash = @'
B=$(ls -d /opt/android-sdk/build-tools/*/ | sort -V | tail -1)
huella() { "$B/apksigner" verify -v --print-certs "$@" 2>/dev/null; echo "SALIDA $?"; }
while IFS= read -r f; do
  echo "ARCHIVO $f"
  case "$f" in
    *.aab) keytool -printcert -jarfile "/dist/$f" 2>/dev/null | sed -n 's/^[[:space:]]*SHA256: /AAB /p' | tr -d ':' ;;
    *)
      "$B/aapt2" dump badging "/dist/$f" | sed -n "s/^package: name='\([^']*\)' versionCode='\([^']*\)' versionName='\([^']*\)'.*/PKG \1 \2 \3/p"
      echo "RANGO v2"; huella --max-sdk-version 27 "/dist/$f"
      echo "RANGO v3"; huella --min-sdk-version 28 "/dist/$f" ;;
  esac
done < /lista.txt
'@
  $tmp = [IO.Path]::GetTempPath()
  $script = Join-Path $tmp ("solokey-entrega-" + [guid]::NewGuid().ToString('N') + '.sh')
  $lista = $script + '.lista'
  $utf8 = New-Object Text.UTF8Encoding $false
  [IO.File]::WriteAllText($script, ($bash -replace "`r", ''), $utf8)
  [IO.File]::WriteAllText($lista, ((($firmados -replace '\\', '/') -join "`n") + "`n"), $utf8)
  try {
    $salida = & podman run --rm --network none `
      -v "$(($Dist -replace '\\', '/')):/dist:ro" `
      -v "$(($script -replace '\\', '/')):/verificar.sh:ro" `
      -v "$(($lista -replace '\\', '/')):/lista.txt:ro" `
      $image bash /verificar.sh
    if ($LASTEXITCODE -ne 0) { throw "Fallo la comprobacion en el contenedor (salida $LASTEXITCODE)." }
  } finally {
    Remove-Item -LiteralPath $script, $lista -Force -ErrorAction SilentlyContinue
  }

  $datos = @{}
  $f = ''
  $rango = ''
  foreach ($linea in $salida) {
    if ($linea -match '^ARCHIVO (.+)$') { $f = $Matches[1]; $datos[$f] = @{}; $rango = '' }
    elseif ($linea -match '^PKG (\S+) (\S+) (\S+)$') { $datos[$f]['id'] = $Matches[1]; $datos[$f]['code'] = [int]$Matches[2]; $datos[$f]['name'] = $Matches[3] }
    elseif ($linea -match '^RANGO (v[23])$') { $rango = $Matches[1] }
    elseif ($rango -and $linea -match "^Verified using $rango scheme .*: (true|false)") { $datos[$f]["$rango-esquema"] = $Matches[1] }
    elseif ($rango -and $linea -match 'certificate SHA-256 digest: ([0-9a-f]{64})') { $datos[$f]["$rango-huella"] = $Matches[1] }
    elseif ($rango -and $linea -match '^SALIDA (\d+)$') { $datos[$f]["$rango-salida"] = [int]$Matches[1] }
    elseif ($linea -match '^AAB ([0-9A-F]{64})$') { $datos[$f]['aab'] = $Matches[1].ToLower() }
  }

  foreach ($rel in $firmados) {
    $d = $datos[($rel -replace '\\', '/')]
    if (-not $d) { Fallo "$rel sin respuesta del contenedor"; continue }
    $antes = $fallos.Count
    if ($rel -like '*.aab') {
      if ($d['aab'] -ne $HuellaV3) { Fallo "$rel no esta firmado con la llave de release (huella '$($d['aab'])')" }
    } else {
      if ($d['id'] -ne $id) { Fallo "$rel tiene id '$($d['id'])' y se esperaba $id" }
      if ($d['name'] -ne $ver) { Fallo "$rel dice version '$($d['name'])' y pubspec.yaml $ver" }
      # Los APK por ABI llevan 1000, 2000 o 4000 sumados al numero de build.
      if (($d['code'] % 1000) -ne $numero) { Fallo "$rel tiene versionCode $($d['code']) y el build de pubspec.yaml es $numero" }
      foreach ($par in @(@('v2', $HuellaV2), @('v3', $HuellaV3))) {
        $r = $par[0]
        if ($d["$r-salida"] -ne 0 -or $d["$r-esquema"] -ne 'true') { Fallo "$rel no verifica la firma $r" }
        elseif ($d["$r-huella"] -ne $par[1]) { Fallo "$rel firma $r con otra llave (huella $($d["$r-huella"]))" }
      }
    }
    if ($fallos.Count -eq $antes) { Bien "firma, id y version de $rel" }
  }
}

# -- Windows ---------------------------------------------------------------------
$zip = Join-Path $Dist "$app-$ver-windows-portable.zip"
if ($Target -ne 'android' -and (Test-Path -LiteralPath $zip)) {
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $exe = Join-Path ([IO.Path]::GetTempPath()) ("solokey-entrega-" + [guid]::NewGuid().ToString('N') + '.exe')
  $z = [IO.Compression.ZipFile]::OpenRead($zip)
  try {
    $nombres = @($z.Entries | ForEach-Object { $_.FullName })
    if ($nombres -notcontains 'solokey_core.dll') { Fallo 'el portable no lleva solokey_core.dll' }
    $entrada = $z.Entries | Where-Object { $_.FullName -eq "$app.exe" } | Select-Object -First 1
    if (-not $entrada) {
      Fallo "el portable no lleva $app.exe"
    } else {
      [IO.Compression.ZipFileExtensions]::ExtractToFile($entrada, $exe)
      $v = [Diagnostics.FileVersionInfo]::GetVersionInfo($exe).ProductVersion
      if ($v -ne "$ver+$numero") { Fallo "$app.exe dice version '$v' y pubspec.yaml $ver+$numero" } else { Bien "version de $app.exe" }
    }
  } finally {
    $z.Dispose()
    Remove-Item -LiteralPath $exe -Force -ErrorAction SilentlyContinue
  }
}
$setup = Join-Path $Dist "$app-$ver-setup.exe"
if (($Target -eq 'inno' -or $Target -eq 'all') -and (Test-Path -LiteralPath $setup)) {
  $v = "$([Diagnostics.FileVersionInfo]::GetVersionInfo($setup).ProductVersion)".Trim()
  if ($v -ne $ver) { Fallo "el instalador dice version '$v' y pubspec.yaml $ver" } else { Bien 'version del instalador' }
}

if ($fallos.Count -gt 0) {
  Write-Host "[entrega] $($fallos.Count) cosas no coinciden: no publicar." -ForegroundColor Red
  exit 2
}
Write-Host '[entrega] todo coincide' -ForegroundColor Green
exit 0
