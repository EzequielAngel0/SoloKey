#!/usr/bin/env bash
# SEC-010: la llave del sistema (Keystore con autenticacion) en el emulador de pruebas del equipo (SoloKey_E2E):
#   .\tool\e2e-android.ps1 -Script tool/probar-llave-sistema.sh
# El emulador no tiene huella registrada; la llave acepta tambien el PIN del equipo (Android 11+), asi que se pone
# un PIN y se teclea cada vez que el aviso lo pide. Corre integration_test/llave_sistema_test.dart con
# SOLOKEY_SYSTEM_KEY=1: sella, abre tras el PIN y, borrada la llave, el sobre no abre. Sale con lo que salga la prueba.
set -eo pipefail
export MSYS_NO_PATHCONV=1 # Git Bash: no convertir rutas del celular en rutas de Windows
PIN=1111

adb shell locksettings set-pin "$PIN"
adb shell input keyevent 82 # desbloquea la pantalla si quedo bloqueada

# Teclea el PIN cuando el aviso del sistema esta al frente (ventana de credencial o de biometria de systemui).
(
  while true; do
    foco=$(adb shell dumpsys window 2>/dev/null | grep -E 'mCurrentFocus|mFocusedWindow' | head -2 || true)
    if echo "$foco" | grep -qiE 'BiometricPrompt|Credential|AuthContainer|systemui'; then
      adb shell input text "$PIN" && adb shell input keyevent 66
      sleep 4
    fi
    sleep 1
  done
) &
tecleo=$!
trap 'kill $tecleo 2>/dev/null || true; adb shell locksettings clear --old "$PIN" > /dev/null 2>&1 || true' EXIT

flutter build apk --debug --target-platform android-x64 > /tmp/build-llave.log 2>&1 || { tail -40 /tmp/build-llave.log; exit 1; }
adb install -g build/app/outputs/flutter-apk/app-debug.apk > /dev/null
timeout 600 flutter test integration_test/llave_sistema_test.dart -d "${ANDROID_SERIAL:-emulator-5554}" \
  --dart-define=SOLOKEY_SYSTEM_KEY=1 --dart-define=E2E_ALLOW_WIPE=1 --dart-define=SOLOKEY_DATA_DIR=e2e
