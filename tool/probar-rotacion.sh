#!/usr/bin/env bash
# PLA-21: el aviso diario de rotacion con WorkManager propio, en el emulador desechable de tool/build.ps1:
#   .\tool\build.ps1 -E2e -Comando 'bash tool/probar-rotacion.sh build/pla21/SoloKey-1.1.0.apk'
# Con el APK de la 1.1.0 (dist\SoloKey-1.1.0-universal.apk copiado bajo la carpeta del repo; misma firma debug):
#   1. La 1.1.0 deja programado el trabajo del plugin (dev.fluttercommunity.workmanager.BackgroundWorker).
#   2. El APK de ahora, instalado encima, lo quita y deja RotacionWorker (sin el plugin).
#   3. Con una rotacion vencida en rotacion.json, forzar el trabajo saca el aviso; sin ella, no.
# Sin argumento se salta 1 y 2. El estado de WorkManager sale de su informe de diagnostico (logcat WM-DiagnosticsWrkr).
set -eo pipefail
PKG=com.angelezequiel.solokey
VIEJO=${1:-}
fallos=0
mal() { echo "MAL: $*"; fallos=$((fallos + 1)); }
bien() { echo "BIEN: $*"; }

informe() { # el informe de WorkManager de la app, solo sus lineas
  adb logcat -c
  adb shell am broadcast -a androidx.work.diagnostics.REQUEST_DIAGNOSTICS -p "$PKG" > /dev/null
  sleep 6
  adb logcat -d -s WM-DiagnosticsWrkr:I
}
arrancar() {
  adb shell am force-stop "$PKG"
  adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1
  sleep 25
}
aviso() { adb shell dumpsys notification | grep "NotificationRecord" | grep -c "$PKG" || true; }

flutter build apk --debug --target-platform android-x64 > /tmp/build-rotacion.log 2>&1 || { tail -40 /tmp/build-rotacion.log; exit 1; }

if [ -n "$VIEJO" ]; then
  adb install -g "$VIEJO" > /dev/null
  arrancar
  inf=$(informe)
  echo "$inf" | grep -q 'dev.fluttercommunity.workmanager.BackgroundWorker' \
    && bien "la 1.1.0 programo el trabajo del plugin" || { echo "$inf"; mal "la 1.1.0 no dejo el trabajo del plugin"; }
fi

adb install -r -g build/app/outputs/flutter-apk/app-debug.apk > /dev/null
arrancar
inf=$(informe)
echo "$inf"
echo "$inf" | grep 'RotacionWorker' | grep -q 'ENQUEUED' && bien "RotacionWorker programado" || mal "RotacionWorker no esta programado"
if [ -n "$VIEJO" ]; then
  echo "$inf" | grep 'BackgroundWorker' | grep -q 'ENQUEUED' && mal "el trabajo del plugin sigue programado" \
    || bien "el trabajo del plugin ya no esta programado"
fi
job=$(echo "$inf" | grep -oE 'RotacionWorker[[:space:]]+[0-9]+' | head -1 | grep -oE '[0-9]+$' || true)
[ -n "$job" ] || { mal "no hay trabajo en JobScheduler"; exit 1; }

adb shell input keyevent 3 # la app al fondo, sin pararla: con force-stop JobScheduler no corre sus trabajos

forzar() { # corre el trabajo ya; espera el "rotacion:" del worker
  adb logcat -c
  adb shell cmd jobscheduler run -f "$PKG" "$job" > /dev/null
  for _ in $(seq 1 60); do
    adb logcat -d -s SoloKey:* | grep -q 'rotacion:' && break
    sleep 3
  done
  adb logcat -d -s SoloKey:* | grep 'rotacion:' || echo "(sin linea del worker)"
}

# Sin nada vencido: el worker termina y no hay aviso (el rojo de la prueba del aviso). Va primero: asi no hay que
# quitar avisos de la app (force-stop los quitaria, pero tambien para sus trabajos).
adb shell run-as "$PKG" rm -f files/rotacion.json
forzar
[ "$(aviso)" = 0 ] && bien "sin rotacion vencida, sin aviso" || mal "aviso sin rotacion vencida"

# Una rotacion vencida (dueAt 1 ms): el worker levanta Dart y saca el aviso.
echo '{"pla21":{"dueAt":1,"promptedAt":null}}' | adb shell run-as "$PKG" sh -c 'cat > files/rotacion.json'
forzar
adb logcat -d -s SoloKey:* | grep -q 'rotacion: hecha' && bien "el worker termino con Dart" || mal "el worker no termino con Dart"
[ "$(aviso)" -ge 1 ] && bien "aviso de rotacion a la vista" || mal "sin aviso con una rotacion vencida"
adb shell run-as "$PKG" cat files/rotacion.json | grep -q '"promptedAt":[0-9]' && bien "rotacion marcada como avisada" \
  || mal "la rotacion no quedo marcada"

echo "fallos: $fallos"
[ "$fallos" = 0 ]
