#!/usr/bin/env bash
# SEC-010: el aviso de Ajustes cuando encender la biometria falla, con la llave real del sistema en el emulador de
# pruebas del equipo (SoloKey_E2E; sin huella ni PIN, el sistema no puede sellar):
#   .\tool\e2e-android.ps1 -Script tool/probar-aviso-biometria.sh
# Corre integration_test/biometria_aviso_test.dart con SOLOKEY_SYSTEM_KEY=1 y pasa el canario (CAL-9).
set -o pipefail
export MSYS_NO_PATHCONV=1 # Git Bash: no convertir rutas del celular en rutas de Windows
adb shell locksettings clear --old 1111 > /dev/null 2>&1 || true
flutter build apk --debug --target-platform android-x64 > /tmp/build-aviso.log 2>&1 || { tail -40 /tmp/build-aviso.log; exit 1; }
adb install -g build/app/outputs/flutter-apk/app-debug.apk > /dev/null
adb logcat -c
timeout 600 flutter test integration_test/biometria_aviso_test.dart -d "${ANDROID_SERIAL:-emulator-5554}" \
  --dart-define=SOLOKEY_SYSTEM_KEY=1 --dart-define=E2E_ALLOW_WIPE=1 --dart-define=SOLOKEY_DATA_DIR=e2e \
  2>&1 | tee "$SALIDA/flutter-test.txt"
rc=$?
adb logcat -d > "$SALIDA/logcat.txt"
dart tool/canario.dart "$SALIDA/logcat.txt" "$SALIDA/flutter-test.txt" || exit 1
exit $rc
