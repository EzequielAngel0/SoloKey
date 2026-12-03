#!/usr/bin/env bash
# PLA-20: el aviso de Primer uso cuando un celular salta de la 1.x a la v2 y el almacen seguro (flutter_secure_storage
# 11) ya no puede leer la config de la v1 (la 9 la guardaba con EncryptedSharedPreferences). En el emulador desechable:
#   .\tool\build.ps1 -E2e -Comando 'bash tool/probar-config-v1.sh build/pla21/SoloKey-1.1.0.apk'
# (dist\SoloKey-1.1.0-universal.apk copiado bajo la carpeta del repo; misma firma debug.)
#   1. Rojo: el APK de ahora instalado limpio no muestra el aviso.
#   2. Verde: la 1.1.0 crea una boveda (la config va al almacen de la 9) y el APK de ahora, encima, muestra el aviso.
# La pantalla se lee con uiautomator (Flutter la expone por accesibilidad). La maestra es de prueba, no un secreto.
set -eo pipefail
PKG=com.angelezequiel.solokey
VIEJO=${1:?falta el APK de la 1.1.0}
MAESTRA='Prueba-pla20-2026!x'
AVISO='settings from the previous version could not be read'
fallos=0
mal() { echo "MAL: $*"; fallos=$((fallos + 1)); }
bien() { echo "BIEN: $*"; }

pantalla() { adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1 || true; adb shell cat /sdcard/ui.xml; }
centro() { # centro del nodo $2 (n-esimo, desde 1) que casa con la expresion $1
  pantalla | grep -oE "<node [^>]*>" | grep -E "$1" | sed -n "${2:-1}p" \
    | grep -oE 'bounds="\[[0-9]+,[0-9]+\]\[[0-9]+,[0-9]+\]"' | grep -oE '[0-9]+' | tr '\n' ' ' \
    | awk '{ if (NF == 4) print int(($1 + $3) / 2), int(($2 + $4) / 2) }'
}
tocar() { local c; c=$(centro "$1" "${2:-1}"); [ -n "$c" ] || { echo "no encontre $1"; pantalla | head -c 3000; return 1; }; adb shell input tap $c; sleep 2; }
arrancar() {
  adb shell am force-stop "$PKG"
  adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1
  sleep 25
}
con_aviso() { pantalla | grep -c "$AVISO" || true; }

flutter build apk --debug --target-platform android-x64 > /tmp/build-config-v1.log 2>&1 || { tail -40 /tmp/build-config-v1.log; exit 1; }
NUEVO=build/app/outputs/flutter-apk/app-debug.apk

# 1. Limpio: sin aviso.
adb uninstall "$PKG" > /dev/null 2>&1 || true
adb install -g "$NUEVO" > /dev/null
arrancar
[ "$(con_aviso)" = 0 ] && bien "instalado limpio, sin aviso" || mal "aviso en una instalacion limpia"

# 2. La 1.1.0 con boveda y encima el de ahora.
adb uninstall "$PKG" > /dev/null
adb install -g "$VIEJO" > /dev/null
arrancar
tocar 'class="android.widget.EditText"' 1
adb shell input text "$MAESTRA"
tocar 'class="android.widget.EditText"' 2
adb shell input text "$MAESTRA"
adb shell input keyevent 4 # cierra el teclado
sleep 1
tocar '(text|content-desc)="Create vault"'
sleep 15 # Argon2id de la 1.1.0
pantalla | grep -q 'Create vault' && { mal "la 1.1.0 no creo la boveda"; pantalla | head -c 3000; } || bien "la 1.1.0 creo su boveda"

adb install -r -g "$NUEVO" > /dev/null
arrancar
if [ "$(con_aviso)" -ge 1 ]; then bien "aviso de la config de la 1.x a la vista"; else mal "sin aviso tras la 1.1.0"; pantalla | head -c 3000; fi
adb logcat -d | grep -iE 'upgrade|legacy' | grep -iv 'secret' | tail -5 || true

echo "fallos: $fallos"
[ "$fallos" = 0 ]
