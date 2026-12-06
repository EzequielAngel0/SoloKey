#requires -Version 5.1
<#
.SYNOPSIS
  Compila SoloKey (Android + Windows) y arma los artefactos de release en dist/.

.DESCRIPTION
  Genera y agrupa en dist/ (raiz del proyecto):
    - APK universal (todas las ABIs)   -> dist/SoloKey-<ver>-universal.apk
    - APKs split-per-abi               -> dist/<abi>/SoloKey-<ver>-<abi>.apk
    - App Bundle (.aab, opcional)      -> dist/SoloKey-<ver>.aab            (-Aab; Play Store)
    - Portable de Windows (.zip)       -> dist/SoloKey-<ver>-windows-portable.zip
    - Instalador de Windows            -> dist/SoloKey-<ver>-setup.exe       (Inno Setup, requiere ISCC.exe)
    - SHA256SUMS.txt                   -> checksums de todos los artefactos
    - build-<ver>.log                  -> transcript completo (para depurar si algo falla)

.PARAMETER Target
  Que compilar: android | windows | inno | all. Por defecto: all (android + inno).
    android -> solo APKs (+ aab si -Aab), compilados en Podman con tool\build.ps1 (PLA-3)
    windows -> solo el .exe + portable .zip
    inno    -> windows + instalador .exe
    all     -> android + inno

.PARAMETER Clean       Ejecuta 'flutter clean' antes de compilar.
.PARAMETER Aab         Tambien genera el App Bundle (.aab) de Android.
.PARAMETER Obfuscate   Compila con --obfuscate --split-debug-info (recomendado para release).
.PARAMETER SkipPubGet  Salta 'flutter pub get'.
.PARAMETER Version     Sobrescribe la version (por defecto, la de pubspec.yaml).
.PARAMETER Develop     "SoloKey develop" (PLA-15 y 19): otra app que se instala junto a la publicada sin tocar su
                       boveda (otro id en Android; otro .exe, nombre, carpeta de datos, AppId y AUMID en Windows).
                       Los artefactos salen como SoloKey-develop-<ver>-...

.EXAMPLE
  ./build_release.ps1
  ./build_release.ps1 -Target android -Aab -Obfuscate
  ./build_release.ps1 -Target inno -Clean
  ./build_release.ps1 -Target inno -Develop

.NOTES
  Si Windows bloquea el script:  powershell -ExecutionPolicy Bypass -File .\tool\build_release.ps1
#>
[CmdletBinding()]
param(
    [ValidateSet('android', 'windows', 'inno', 'all')]
    [string]$Target = 'all',
    [switch]$Clean,
    [switch]$Aab,
    [switch]$Obfuscate,
    [switch]$SkipPubGet,
    [string]$Version,
    [switch]$Develop
)

. (Join-Path $PSScriptRoot 'modulos-ps51.ps1')

# NOTA: no usamos '$ErrorActionPreference = Stop' global porque en PowerShell 5.1
# cualquier linea que flutter escriba a stderr (p.ej. "Nuget.exe not found...") se
# convertiria en error terminante y abortaria el build. En su lugar validamos cada
# paso con $LASTEXITCODE y usamos -ErrorAction Stop en las operaciones de archivo.

$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

# ── Metadatos (nombre fijo + version desde pubspec.yaml, salvo -Version) ──────────
$AppName = 'SoloKey'
# PLA-19: SOLOKEY_DEVELOP=1 lo leen windows\CMakeLists.txt (otro .exe y Runner.rc) y Gradle; el dart-define, la app.
# Sin -Develop se quita, para que un build normal nunca herede el de uno anterior en la misma consola.
if ($Develop) {
    $AppName = 'SoloKey-develop'
    $env:SOLOKEY_DEVELOP = '1'
} else {
    Remove-Item Env:SOLOKEY_DEVELOP -ErrorAction SilentlyContinue
}
if (-not $Version) {
    $pubspec = Get-Content (Join-Path $Root 'pubspec.yaml') -Raw
    if ($pubspec -match '(?m)^version:\s*([0-9]+\.[0-9]+\.[0-9]+)') {
        $Version = $Matches[1]
    } else {
        $Version = '0.0.0'
    }
}

$Dist = Join-Path $Root 'dist'
$DebugSymbols = Join-Path $Dist 'debug-symbols'

function Write-Step([string]$msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }

function Confirm-Dir([string]$path) {
    if (-not (Test-Path $path)) {
        New-Item -ItemType Directory -Force -Path $path -ErrorAction Stop | Out-Null
    }
}

# Corre flutter con los args dados y aborta con mensaje claro si exit != 0.
function Invoke-Flutter([string[]]$FlutterArgs, [string]$What) {
    Write-Step $What
    & flutter @FlutterArgs
    if ($LASTEXITCODE -ne 0) {
        throw "Fallo: 'flutter $($FlutterArgs -join ' ')' (exit $LASTEXITCODE). Revisa el log dist\build-$Version.log; para mas detalle reejecuta con --verbose."
    }
}

# Flags comunes de release (ofuscacion opcional). Va a un array splatteable.
function Get-ReleaseFlags() {
    $flags = @()
    if ($Obfuscate) { $flags += @('--obfuscate', "--split-debug-info=$DebugSymbols") }
    if ($Develop) { $flags += @('--dart-define=SOLOKEY_DEVELOP=1') }
    return , $flags
}

# ── Localizadores (Windows Release + ISCC) ───────────────────────────────────────
function Find-WindowsRelease {
    $candidates = @(
        (Join-Path $Root 'build\windows\x64\runner\Release'),
        (Join-Path $Root 'build\windows\runner\Release')
    )
    $winSrc = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
    if ($null -eq $winSrc) { throw 'No se encontro la carpeta Release de Windows (build\windows\...\runner\Release).' }
    return $winSrc
}

function Find-Iscc {
    $candidates = @(
        "$env:ProgramFiles\Inno Setup 6\ISCC.exe",
        "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
        "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
        "$env:ProgramFiles\Inno Setup 5\ISCC.exe",
        "${env:ProgramFiles(x86)}\Inno Setup 5\ISCC.exe"
    )
    $found = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
    if ($null -eq $found) {
        $cmd = Get-Command iscc -ErrorAction SilentlyContinue
        if ($cmd) { $found = $cmd.Source }
    }
    if ($null -eq $found) {
        throw "No se encontro ISCC.exe (Inno Setup). Instalalo con:  winget install JRSoftware.InnoSetup   (o https://jrsoftware.org/isdl.php)"
    }
    return $found
}

# ── Android ──────────────────────────────────────────────────────────────────────
function Build-Android {
    # Android se compila en Podman (PLA-3): el SDK y el NDK no van al host. tool\build.ps1
    # copia el arbol al contenedor y deja los APK (y el .aab y los simbolos) en build\podman.
    # Firma (PLA-1): el entregable exige la llave de release; tool\build.ps1 la monta y `firmar`
    # agrega la rotacion desde la debug para instalar encima de la app ya instalada.
    $firma = Join-Path $env:USERPROFILE 'SoloKey-firma\key.properties'
    if (-not (Test-Path $firma)) { throw "Falta la llave de release ($firma). Se crea una sola vez con .\tool\build.ps1 -GenerarLlave; si la tienes respaldada, restaura la carpeta SoloKey-firma." }
    $apkSrc = Join-Path $Root 'build\podman'
    if (Test-Path $apkSrc) { Remove-Item $apkSrc -Recurse -Force -ErrorAction Stop }
    $flags = ''
    if ($Obfuscate) { $flags = ' --obfuscate --split-debug-info=$SALIDA/debug-symbols' }
    if ($Develop) { $flags += ' --dart-define=SOLOKEY_DEVELOP=1' }
    $cmd = "flutter build apk --release$flags && cp build/app/outputs/flutter-apk/app-release.apk `$SALIDA/ && " +
           "flutter build apk --release --split-per-abi$flags && cp build/app/outputs/flutter-apk/app-*-release.apk `$SALIDA/ && " +
           "for a in `$SALIDA/*.apk; do firmar `"`$a`"; done"
    if ($Aab) { $cmd += " && flutter build appbundle --release$flags && cp build/app/outputs/bundle/release/app-release.aab `$SALIDA/" }
    Write-Step 'Compilando Android en Podman (APK universal, split-per-abi y .aab con -Aab)'
    & (Join-Path $Root 'tool\build.ps1') -Comando $cmd -Salida $apkSrc -Develop:$Develop
    if ($LASTEXITCODE -ne 0) { throw "Fallo el build de Android en Podman (exit $LASTEXITCODE). Detalle arriba y en dist\build-$Version.log." }

    # 1. APK universal (release).
    Confirm-Dir $Dist
    $universalSrc = Join-Path $apkSrc 'app-release.apk'
    if (Test-Path $universalSrc) {
        Copy-Item $universalSrc (Join-Path $Dist "$AppName-$Version-universal.apk") -Force -ErrorAction Stop
    } else {
        Write-Warning "No se encontro app-release.apk en $apkSrc"
    }
    if ($Obfuscate -and (Test-Path (Join-Path $apkSrc 'debug-symbols'))) {
        Confirm-Dir $DebugSymbols
        Copy-Item (Join-Path $apkSrc 'debug-symbols\*') $DebugSymbols -Recurse -Force -ErrorAction Stop
    }

    # 2. APKs split-per-abi (release).
    foreach ($abi in @('arm64-v8a', 'armeabi-v7a', 'x86_64')) {
        $src = Join-Path $apkSrc "app-$abi-release.apk"
        if (Test-Path $src) {
            $abiDir = Join-Path $Dist $abi
            Confirm-Dir $abiDir
            Copy-Item $src (Join-Path $abiDir "$AppName-$Version-$abi.apk") -Force -ErrorAction Stop
        } else {
            Write-Warning "No se encontro el APK para $abi"
        }
    }

    # 3. App Bundle (opcional, para Play Store).
    if ($Aab) {
        $aabSrc = Join-Path $apkSrc 'app-release.aab'
        if (Test-Path $aabSrc) {
            Copy-Item $aabSrc (Join-Path $Dist "$AppName-$Version.aab") -Force -ErrorAction Stop
        } else {
            Write-Warning "No se encontro app-release.aab"
        }
    }

    Write-Host "APKs listos en $Dist" -ForegroundColor Green
}

# ── Windows (.exe portable) ──────────────────────────────────────────────────────
function Build-Windows {
    $flags = Get-ReleaseFlags
    # PLA-19: SoloKey.exe y SoloKey-develop.exe salen a la misma carpeta Release; sin borrarla, el instalador de uno
    # se llevaria el .exe del otro. CMake la vuelve a llenar entera.
    foreach ($old in @('build\windows\x64\runner\Release', 'build\windows\runner\Release')) {
        $oldDir = Join-Path $Root $old
        if (Test-Path $oldDir) { Remove-Item $oldDir -Recurse -Force -ErrorAction Stop }
    }
    Invoke-Flutter (@('build', 'windows', '--release') + $flags) 'Compilando Windows (.exe, release)'
    $relDir = Find-WindowsRelease

    # Portable: zip de toda la carpeta Release (exe + DLLs + data).
    Confirm-Dir $Dist
    $zip = Join-Path $Dist "$AppName-$Version-windows-portable.zip"
    if (Test-Path $zip) { Remove-Item $zip -Force -ErrorAction Stop }
    Write-Step 'Empaquetando portable de Windows (.zip)'
    Compress-Archive -Path (Join-Path $relDir '*') -DestinationPath $zip -Force
    Write-Host "Portable -> $zip" -ForegroundColor Green
    return $relDir
}

# ── Instalador Inno Setup (Windows) ──────────────────────────────────────────────
function Build-Inno {
    # No capturar el retorno de Build-Windows: filtra el stdout de 'flutter build'
    # al valor de retorno y contaminaria /DSourceDir. Resolvemos la ruta aparte.
    Build-Windows
    $relDir = Find-WindowsRelease
    if (-not $script:Iscc) { $script:Iscc = Find-Iscc }
    Write-Step 'Generando instalador con Inno Setup (SoloKey-setup.exe)'
    $isccArgs = @("/DMyAppVersion=$Version", "/DSourceDir=$relDir")
    if ($Develop) { $isccArgs += '/DDevelop' }
    & $script:Iscc @isccArgs (Join-Path $Root 'windows\installer\SoloKey.iss')
    if ($LASTEXITCODE -ne 0) { throw "Fallo ISCC / Inno Setup (exit $LASTEXITCODE)." }
    Write-Host "Instalador -> $(Join-Path $Dist "$AppName-$Version-setup.exe")" -ForegroundColor Green
}

# ── Checksums ────────────────────────────────────────────────────────────────────
function Write-Checksums {
    $files = Get-ChildItem $Dist -Recurse -File |
        Where-Object { $_.Name -ne 'SHA256SUMS.txt' -and $_.Extension -ne '.log' }
    if (-not $files) { return }
    $lines = foreach ($f in $files) {
        $hash = (Get-FileHash $f.FullName -Algorithm SHA256).Hash.ToLower()
        $rel = $f.FullName.Substring($Dist.Length + 1)
        "$hash  $rel"
    }
    Set-Content -Path (Join-Path $Dist 'SHA256SUMS.txt') -Value $lines -Encoding ascii
}

# ── Pre-flight (falla rapido ANTES de builds largos) ─────────────────────────────
if ($null -eq (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw "No se encontro 'flutter' en el PATH. Instala el SDK de Flutter y agregalo al PATH."
}
$script:Iscc = $null
if ($Target -eq 'inno' -or $Target -eq 'all') {
    # Validar ISCC ahora para no descubrir que falta tras 10 min de build.
    $script:Iscc = Find-Iscc
    Write-Host "Inno Setup OK: $script:Iscc" -ForegroundColor DarkGray
}
if ($Target -eq 'inno' -or $Target -eq 'windows' -or $Target -eq 'all') {
    # El plugin screen_capturer_windows (captura de QR de pantalla para TOTP)
    # compila con ATL. Si el build de Windows falla en ese plugin, instala en el
    # Visual Studio Installer: 'C++ ATL for latest v142 build tools (x86 & x64)'.
    Write-Host "Nota: el build de Windows requiere 'C++ ATL for latest v142 build tools' en Visual Studio (lo usa screen_capturer_windows)." -ForegroundColor DarkGray
}

# ── Ejecucion ───────────────────────────────────────────────────────────────────
# dist/ fresco para no mezclar artefactos viejos, y transcript para depurar.
Confirm-Dir $Dist
Get-ChildItem $Dist -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
Confirm-Dir $Dist
Start-Transcript -Path (Join-Path $Dist "build-$Version.log") | Out-Null

try {
    Write-Host "$AppName $Version  |  Target: $Target  |  Obfuscate: $Obfuscate  |  Aab: $Aab  |  Develop: $Develop" -ForegroundColor Yellow

    if ($Clean) { Invoke-Flutter @('clean') 'flutter clean' }
    if (-not $SkipPubGet) { Invoke-Flutter @('pub', 'get') 'flutter pub get' }

    # Nucleo Rust (NUC-1): DLL y .so frescos en rust\dist, de donde los toman CMake y Gradle.
    Write-Step 'Nucleo Rust en Podman (tool\build.ps1 -Nucleo)'
    & (Join-Path $Root 'tool\build.ps1') -Nucleo -Salida (Join-Path $Root 'rust\dist')
    if ($LASTEXITCODE -ne 0) { throw 'Fallo el build del nucleo Rust' }

    switch ($Target) {
        'android' { Build-Android }
        'windows' { [void] (Build-Windows) }
        'inno'    { Build-Inno }
        'all'     { Build-Android; Build-Inno }
    }

    Write-Checksums

    Write-Step "Listo. Artefactos en: $Dist"
    Get-ChildItem $Dist -Recurse -File | Where-Object { $_.Extension -ne '.log' } | ForEach-Object {
        $rel = $_.FullName.Substring($Dist.Length + 1)
        $sizeMB = [Math]::Round($_.Length / 1MB, 2)
        Write-Host ("  {0,-52} {1,8} MB" -f $rel, $sizeMB)
    }
} finally {
    Stop-Transcript | Out-Null
}
