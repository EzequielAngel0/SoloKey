<#
.SYNOPSIS
  Compila SoloKey en Podman (PLA-3): APK de Android, librerias nativas del nucleo Rust y el
  E2E de Android en un emulador desechable.

.DESCRIPTION
  Nada de esto va al host: ni el SDK ni el NDK de Android, ni Rust.
    1) Lee flutter-version de .github/workflows/tests.yml y, si falta, construye la imagen
       localhost/solokey-build:<version>-<receta> (tool/build/Containerfile; <receta> es el
       hash del Containerfile, asi un cambio en la receta construye una imagen nueva). Con
       -E2e usa la etapa e2e: localhost/solokey-e2e:<version>-<receta> (lleva el emulador).
    2) Monta el repo en solo lectura y lo COPIA dentro del contenedor (sin build/, .dart_tool/,
       .git, local.properties ni rust/target): pub get y Gradle escriben rutas de Linux.
    3) Corre el -Comando (por defecto, el APK release) y deja lo que copie a /out en -Salida.
  Caches en volumenes con nombre: solokey-pub-cache (Pub, compartido con ci-linux.ps1),
  solokey-gradle, solokey-cargo-registry (compartido con rust/cargo.ps1), solokey-xwin (CRT y
  SDK de Windows que baja cargo-xwin) y solokey-build-target (target de Cargo). Limpieza:
    podman images --filter reference=localhost/solokey-e2e -q | % { podman rmi $_ }
    podman images --filter reference=localhost/solokey-build -q | % { podman rmi $_ }
    podman volume rm solokey-gradle solokey-xwin solokey-build-target
  Archivo en ASCII (PowerShell 5.1).

.PARAMETER Comando
  Comandos de bash a correr en /work tras pub get. $SALIDA apunta a /out.

.PARAMETER Nucleo
  En vez del APK, compila solokey-core: .so por ABI (cargo-ndk) en <Salida>\jniLibs y
  solokey_core.dll (cargo-xwin) en <Salida>.

.PARAMETER E2e
  Corre integration_test/ en un emulador de Android NUEVO dentro del contenedor (KVM de la VM
  de Podman). El emulador nace vacio y muere con el contenedor: aqui si se permite borrar la
  boveda (E2E_ALLOW_WIPE). No toca el emulador ni el celular del host.

  Con -Comando, arranca el emulador (emulator-5554) y corre ese comando en vez de las pruebas.

.PARAMETER Pruebas
  Con -E2e, que archivos correr (por defecto todos): -Pruebas integration_test/sync_v2_test.dart.

.PARAMETER GenerarLlave
  Crea la llave de release de Android UNA vez (PLA-1) en %USERPROFILE%\SoloKey-firma: el .jks, su
  key.properties con una contrasena al azar (no se imprime), una copia de la llave debug y la prueba
  de rotacion debug -> release (solokey.lineage). Si ya existe, no hace nada: regenerarla dejaria los
  celulares sin poder actualizar. Respalda la carpeta entera, fuera del equipo y del repo.

.PARAMETER Develop
  APK "SoloKey develop" (PLA-15): id com.angelezequiel.solokey.develop y ese nombre, con su propia
  boveda; se instala junto a la app publicada sin tocarla. Sale firmado como el release, en
  <Salida>\SoloKey-develop.apk. Con -Comando, solo exporta SOLOKEY_DEVELOP=1 para Gradle.

.PARAMETER Salida
  Carpeta del host montada con escritura en /out. Por defecto build\podman del repo.

.NOTES
  Firma (PLA-1): si existe %USERPROFILE%\SoloKey-firma se monta en /firma (solo lectura) y Gradle
  firma release con esa llave; la funcion de bash `firmar <apk>` re-firma un APK con la debug (v1 y
  v2, Android 8 o menos) y la de release con la rotacion (v3, Android 9+), asi se instala encima de
  la app firmada con la debug sin desinstalar. Sin la carpeta, release sale con la debug y avisa.

.PARAMETER Reconstruir
  Reconstruye la imagen aunque exista.

.EXAMPLE
  .\tool\build.ps1
  .\tool\build.ps1 -Nucleo
  .\tool\build.ps1 -E2e
  .\tool\build.ps1 -E2e -Comando 'bash tool/probar-extraccion.sh'
  .\tool\build.ps1 -Develop
  .\tool\build.ps1 -Comando 'flutter build apk --debug && cp build/app/outputs/flutter-apk/*.apk $SALIDA/'
#>
[CmdletBinding()]
param(
  [string]$Comando = '',
  [switch]$Nucleo,
  [switch]$E2e,
  [string]$Pruebas = 'integration_test/*_test.dart',
  [switch]$GenerarLlave,
  [switch]$Develop,
  [string]$Salida = '',
  [switch]$Reconstruir
)

. (Join-Path $PSScriptRoot 'modulos-ps51.ps1')

$ErrorActionPreference = 'Stop'
if ($Develop -and ($Nucleo -or $E2e -or $GenerarLlave)) { throw '-Develop solo va con el APK (o con -Comando).' }
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$yml = Get-Content -LiteralPath (Join-Path $repo '.github\workflows\tests.yml') -Raw
$ver = ([regex]::Match($yml, "flutter-version:\s*'([^']+)'")).Groups[1].Value
if (-not $ver) { throw 'No se pudo leer flutter-version de .github/workflows/tests.yml' }
$receta = Join-Path $repo 'tool\build\Containerfile'
$hash = (Get-FileHash -LiteralPath $receta -Algorithm SHA256).Hash.Substring(0, 8).ToLower()
$etapa = 'build'
if ($E2e) { $etapa = 'e2e' }
$image = "localhost/solokey-${etapa}:$ver-$hash"

# PLA-31: con poca memoria Gradle y Rust mueren a media compilacion sin decir por que. podman machine inspect da la
# memoria configurada, que en WSL no es la real (la pone %USERPROFILE%\.wslconfig); podman info si.
$memoria = [int64](& podman info --format '{{.Host.MemTotal}}')
if ($memoria -gt 0 -and $memoria -lt 8e9) {
  Write-Warning ("La VM de Podman tiene {0:N1} GB y el build pide 8 GB o mas (en WSL: memory=12GB en %USERPROFILE%\.wslconfig)." -f ($memoria / 1e9))
}

& podman image exists $image
if ($Reconstruir -or $LASTEXITCODE -ne 0) {
  Write-Host "[build] construyendo $image (la primera vez tarda: Flutter, SDK, NDK y Rust)" -ForegroundColor Cyan
    # --jobs: Rust, Flutter y el SDK son etapas independientes y se construyen a la vez.
  & podman build -t $image --target $etapa --jobs 4 --build-arg "FLUTTER_VERSION=$ver" -f $receta (Join-Path $repo 'tool\build')
  if ($LASTEXITCODE -ne 0) { Write-Host 'FALLO la construccion de la imagen' -ForegroundColor Red; exit 1 }
}

$firma = Join-Path $env:USERPROFILE 'SoloKey-firma'
$debugKs = Join-Path $env:USERPROFILE '.android\debug.keystore'

if ($GenerarLlave) {
  if (Test-Path (Join-Path $firma 'solokey-release.jks')) {
    Write-Host "Ya existe $firma\solokey-release.jks: no se regenera nunca (los celulares dejarian de poder actualizar)." -ForegroundColor Red
    exit 1
  }
  if (-not (Test-Path $debugKs)) { throw "No existe $debugKs`: la rotacion parte de la llave debug con la que esta firmada la app instalada." }
  New-Item -ItemType Directory -Force -Path $firma | Out-Null
  Copy-Item -LiteralPath $debugKs -Destination (Join-Path $firma 'debug.keystore') -ErrorAction Stop
  $Comando = @'
cd /firma
pass=$(head -c 48 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 32)
export SOLOKEY_KS_PASS="$pass"
keytool -genkeypair -keystore solokey-release.jks -storetype PKCS12 -storepass:env SOLOKEY_KS_PASS \
  -alias solokey -keyalg RSA -keysize 4096 -validity 36500 -dname 'CN=SoloKey, O=SoloKey' 2>&1 | grep -v '^Generating' || true
test -s solokey-release.jks
printf 'storePassword=%s\nkeyPassword=%s\nkeyAlias=solokey\nstoreFile=solokey-release.jks\n' "$pass" "$pass" > key.properties
# La debug conserva installed-data (la app instalada acepta la actualizacion) y NO rollback: un APK
# firmado solo con la debug ya no se instala encima de uno rotado.
"$APKSIGNER" rotate --out solokey.lineage \
  --old-signer --ks debug.keystore --ks-pass pass:android --ks-key-alias androiddebugkey --set-rollback false \
  --new-signer --ks solokey-release.jks --ks-pass env:SOLOKEY_KS_PASS --ks-key-alias solokey
"$APKSIGNER" lineage --in solokey.lineage --print-certs -v
'@
} elseif ($Nucleo) {
  $Comando = @'
cd rust
cargo ndk -t arm64-v8a -t armeabi-v7a -t x86_64 -o "$SALIDA/jniLibs" build --release -p solokey-core
cargo xwin build --release --target x86_64-pc-windows-msvc -p solokey-core
cp "$CARGO_TARGET_DIR/x86_64-pc-windows-msvc/release/solokey_core.dll" "$SALIDA/"
'@
} elseif ($E2e) {
  $arranque = @'
emulator -avd e2e -no-window -no-audio -no-boot-anim -no-snapshot -wipe-data -gpu swiftshader_indirect > /tmp/emulator.log 2>&1 &
adb wait-for-device
for i in $(seq 1 120); do
  [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && break
  sleep 3
done
[ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ] || { tail -50 /tmp/emulator.log; exit 1; }
for s in window_animation_scale transition_animation_scale animator_duration_scale; do adb shell settings put global $s 0; done
'@
  $correrPruebas = @'
# La app pide el permiso de notificaciones antes de runApp y en Android 13+ espera a que se
# conteste. flutter test desinstala la app al acabar cada archivo, asi que va uno por uno: antes
# de cada uno se instala con -g (permisos concedidos) y flutter test reinstala encima sin perderlos.
flutter build apk --debug --target-platform android-x64
# CAL-9: el logcat de cada archivo y la salida de flutter test se guardan siempre, y tool/canario.dart busca
# en ellos los secretos de la prueba; si sale alguno, la corrida es roja (dice el nombre, no el valor).
fallo=0
: > "$SALIDA/logcat.txt"; : > "$SALIDA/flutter-test.txt"
for f in __PRUEBAS__; do
  adb install -g build/app/outputs/flutter-apk/app-debug.apk > /dev/null
  adb logcat -c
  { timeout 900 flutter test "$f" -d emulator-5554 --dart-define=E2E_ALLOW_WIPE=1 --dart-define=TEST_DISABLE_BIOMETRIC=1 --dart-define=SOLOKEY_DATA_DIR=e2e 2>&1; echo $? > /tmp/rc; } | tee -a "$SALIDA/flutter-test.txt"
  [ "$(cat /tmp/rc)" = 0 ] || fallo=1
  adb logcat -d >> "$SALIDA/logcat.txt" || { echo "no se pudo leer el logcat tras $f (el canario no lo revisa)"; fallo=1; }
done
dart tool/canario.dart "$SALIDA/logcat.txt" "$SALIDA/flutter-test.txt" || fallo=1
if [ "$fallo" -ne 0 ]; then echo "logcat del emulador y salida de flutter test en <Salida>"; exit 1; fi
'@
  # Va dentro de bash: solo rutas y comodines.
  if ($Pruebas -notmatch '^[A-Za-z0-9_./* -]+$') { throw "-Pruebas no valido: $Pruebas" }
  # Con -Comando, el emulador arrancado y ese comando en vez de las pruebas (SEC-017: bmgr).
  if (-not $Comando) { $Comando = $correrPruebas.Replace('__PRUEBAS__', $Pruebas) }
  $Comando = $arranque + "`n" + $Comando
} elseif ($Develop -and -not $Comando) {
  $Comando = 'flutter build apk --release && cp build/app/outputs/flutter-apk/app-release.apk "$SALIDA/SoloKey-develop.apk" && firmar "$SALIDA/SoloKey-develop.apk"'
} elseif (-not $Comando) {
  $Comando = 'flutter build apk --release && cp build/app/outputs/flutter-apk/app-release.apk "$SALIDA/" && firmar "$SALIDA/app-release.apk"'
}

$funciones = @'
APKSIGNER="$(ls -d /opt/android-sdk/build-tools/*/ | sort -V | tail -1)apksigner"
if [ -f /firma/key.properties ]; then export SOLOKEY_KEY_PROPERTIES=/firma/key.properties; fi
__DEVELOP__
# firmar <apk>: re-firma en su lugar con la debug (v1/v2) y la de release con su rotacion (v3).
firmar() {
  if [ ! -f /firma/key.properties ]; then echo "[firma] AVISO: sin llave de release, $(basename "$1") queda con la llave debug"; return 0; fi
  SOLOKEY_KS_PASS="$(sed -n 's/^storePassword=//p' /firma/key.properties | tr -d '\r')" \
  "$APKSIGNER" sign --ks /firma/debug.keystore --ks-pass pass:android --ks-key-alias androiddebugkey \
    --next-signer --ks /firma/solokey-release.jks --ks-pass env:SOLOKEY_KS_PASS --ks-key-alias solokey \
    --lineage /firma/solokey.lineage --rotation-min-sdk-version 28 "$1"
  "$APKSIGNER" verify "$1"
  echo "[firma] $(basename "$1"): debug para Android 8 o menos, release con rotacion para Android 9+"
}
'@

# PLA-15: build.gradle.kts lee SOLOKEY_DEVELOP para el id .develop y el nombre "SoloKey develop".
$exportDevelop = ''
if ($Develop) { $exportDevelop = 'export SOLOKEY_DEVELOP=1' }
$funciones = $funciones.Replace('__DEVELOP__', $exportDevelop)

if ($GenerarLlave) {
  $bash = "set -eo pipefail`n$funciones`n$Comando`n"
} else {
  $bash = @"
set -eo pipefail
$funciones
mkdir -p /work
tar -C /src --exclude=./.git --exclude=./build --exclude=./.dart_tool --exclude=./coverage --exclude=./dist \
  --exclude=./android/.gradle --exclude=./android/local.properties --exclude=./rust/target --exclude=./.claude \
  -cf - . | tar -C /work -xf -
cd /work
# tar conserva las fechas y solokey-build-target lo comparten todos los worktrees: si otro compilo despues
# un nucleo distinto, Cargo veria estas fuentes mas viejas que su binario y no recompilaria (salia el DLL de
# otra rama). Se marcan como nuevas: solo se recompila solokey-core, no sus dependencias.
find rust -path rust/target -prune -o -type f \( -name '*.rs' -o -name 'Cargo.toml' \) -exec touch {} +
flutter pub get > /tmp/pub.log 2>&1 || { cat /tmp/pub.log; exit 1; }
$Comando
"@
}

# El script va en un archivo montado, no como argumento: PowerShell 5.1 rompe las comillas
# dobles al pasarlas a un ejecutable nativo. LF y UTF-8 sin BOM para bash.
$script = Join-Path ([IO.Path]::GetTempPath()) ("solokey-build-" + [guid]::NewGuid().ToString('N') + '.sh')
[IO.File]::WriteAllText($script, ($bash -replace "`r", ''), (New-Object Text.UTF8Encoding $false))

if (-not $Salida) { $Salida = Join-Path $repo 'build\podman' }
New-Item -ItemType Directory -Force -Path $Salida | Out-Null
$salidaAbs = (Resolve-Path $Salida).Path

$runArgs = @('run', '--rm',
  '-v', "$(($repo -replace '\\', '/')):/src:ro",
  '-v', "$(($salidaAbs -replace '\\', '/')):/out", '-e', 'SALIDA=/out',
  '-v', "$(($script -replace '\\', '/')):/build.sh:ro",
  '-v', 'solokey-pub-cache:/pub-cache',
  '-v', 'solokey-gradle:/gradle',
  '-v', 'solokey-cargo-registry:/opt/cargo/registry',
  '-v', 'solokey-xwin:/xwin-cache',
  '-v', 'solokey-build-target:/cargo-target')
if ($E2e) { $runArgs += @('--device', '/dev/kvm') }
# La llave debug del host (solo lectura): sin ella cada contenedor crea una nueva y el APK no
# se puede instalar encima del que ya tiene el celular (habria que desinstalar: borra la boveda).
if (Test-Path $debugKs) {
  $runArgs += @('-v', "$(($debugKs -replace '\\', '/')):/root/.android/debug.keystore:ro")
} elseif (-not $E2e) {
  Write-Warning "No existe $debugKs`: el APK sale firmado con una llave debug nueva y no se instala encima de otro build."
}
# La llave de release (PLA-1): solo lectura salvo al generarla.
if ($GenerarLlave) {
  $runArgs += @('-v', "$(($firma -replace '\\', '/')):/firma")
} elseif ((Test-Path (Join-Path $firma 'key.properties')) -and -not $E2e) {
  $runArgs += @('-v', "$(($firma -replace '\\', '/')):/firma:ro")
}
$runArgs += @($image, 'bash', '/build.sh')

Write-Host "[build] $image -> $salidaAbs" -ForegroundColor Cyan
try { & podman @runArgs; $code = $LASTEXITCODE } finally { Remove-Item -LiteralPath $script -Force -ErrorAction SilentlyContinue }
if ($code -ne 0) { Write-Host "[build] FALLO (salida $code)" -ForegroundColor Red; exit $code }
Write-Host "[build] listo en $salidaAbs" -ForegroundColor Green
