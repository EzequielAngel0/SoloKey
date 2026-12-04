#!/usr/bin/env bash
# PLA-21: el aviso diario de rotacion con WorkManager propio, en el emulador de pruebas del equipo (SoloKey_E2E):
#   .\tool\e2e-android.ps1 -Script tool/probar-rotacion.sh -Argumentos build/pla21/SoloKey-1.1.0.apk
# Con el APK de la 1.1.0 (dist\SoloKey-1.1.0-universal.apk copiado bajo la carpeta del repo; misma firma debug):
#   1. La 1.1.0 deja programado el trabajo del plugin (dev.fluttercommunity.workmanager.BackgroundWorker).
#   2. El APK de ahora, instalado encima, lo quita y deja RotacionWorker (sin el plugin).
#   3. Con el reloj adelantado JobScheduler corre el trabajo solo: con una rotacion vencida saca el aviso; sin ella, no.
# Sin argumento se salta 1 y 2. El estado de WorkManager sale de su informe de diagnostico (logcat WM-DiagnosticsWrkr).
set -eo pipefail
export MSYS_NO_PATHCONV=1 # Git Bash: no convertir /sdcard/... en rutas de Windows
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
  adb uninstall "$PKG" > /dev/null 2>&1 || true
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
echo "$inf" | grep 'RotacionWorker' | grep -q 'ENQUEUED' || exit 1

# WorkManager no corre un periodico antes de su hora ("being executed before schedule"): el primero va a 1 h y, tras
# cada corrida, el siguiente a 24 h. Se adelanta el reloj del emulador (desechable, con root). Al cambiar la hora
# WorkManager suelta sus trabajos de JobScheduler y los vuelve a registrar cuando su proceso arranca de cero: la app se
# para y se abre, va al fondo sin pararla (con force-stop JobScheduler no corre sus trabajos) y el trabajo se corre ya
# con su numero de JobScheduler. Si corre solo antes, tambien vale: el log no se borra entre el salto y la espera.
adb root > /dev/null 2>&1 || true; sleep 4
adb shell settings put global auto_time 0
SERVICIO="$PKG/androidx.work.impl.background.systemjob.SystemJobService"
esperar_corrida() { # $1 segundos de adelanto; espera el "rotacion:" del worker
  local ahora job=""
  adb logcat -c
  ahora=$(adb shell date +%s | tr -d '\r')
  adb shell cmd alarm set-time $(( (ahora + $1) * 1000 )) > /dev/null 2>&1 || adb shell date @$((ahora + $1)) > /dev/null
  echo "reloj: $(adb shell date | tr -d '\r')"
  adb shell am force-stop "$PKG"
  adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1
  for _ in $(seq 1 10); do
    sleep 3
    adb shell dumpsys jobscheduler > "${SALIDA:-/tmp}/jobscheduler.txt" || true
    job=$(grep "JOB #" "${SALIDA:-/tmp}/jobscheduler.txt" | grep -F "$SERVICIO" | grep -oE 'JOB #[^:]*' \
      | grep -oE '[0-9]+$' | sort -n | tail -1 || true)
    [ -n "$job" ] && break
  done
  adb shell input keyevent 3
  sleep 2
  echo "trabajo en JobScheduler: ${job:-ninguno}"
  if [ -n "$job" ] && ! adb logcat -d -s SoloKey:* | grep -q 'rotacion:'; then
    # WorkManager 2.10+ pone sus trabajos en el espacio de nombres androidx.work.systemjobscheduler (API 34+).
    adb shell cmd jobscheduler run -f -n androidx.work.systemjobscheduler "$PKG" "$job" \
      || adb shell cmd jobscheduler run -f "$PKG" "$job" || true
  fi
  for _ in $(seq 1 60); do
    adb logcat -d -s SoloKey:* | grep -q 'rotacion:' && break
    sleep 3
  done
  adb logcat -d -s SoloKey:* | grep 'rotacion:' || echo "(sin linea del worker)"
  adb logcat -d >> "${SALIDA:-/tmp}/logcat-rotacion.txt" || true
}
hecha() { adb logcat -d -s SoloKey:* | grep -q 'rotacion: hecha'; }

# Sin nada vencido: el worker corre y no hay aviso (el rojo de la prueba del aviso). Va primero: asi no hay que
# quitar avisos de la app (force-stop los quitaria, pero tambien para sus trabajos).
adb shell run-as "$PKG" rm -f files/rotacion.json
esperar_corrida 7200
hecha && bien "el worker corrio solo, sin nada vencido" || mal "el worker no corrio (primera vez)"
[ "$(aviso)" = 0 ] && bien "sin rotacion vencida, sin aviso" || mal "aviso sin rotacion vencida"

# Una rotacion vencida (dueAt 1 ms), puesta antes de adelantar el reloj +25 h: el worker levanta Dart y saca el aviso.
# adb shell junta sus argumentos en una sola linea: el sh -c va entre comillas dentro de ella.
echo '{"pla21":{"dueAt":1,"promptedAt":null}}' | adb shell "run-as $PKG sh -c 'mkdir -p files && cat > files/rotacion.json'"
esperar_corrida 90000
hecha && bien "el worker termino con Dart" || mal "el worker no termino con Dart"
[ "$(aviso)" -ge 1 ] && bien "aviso de rotacion a la vista" || mal "sin aviso con una rotacion vencida"
adb shell run-as "$PKG" cat files/rotacion.json | grep -q '"promptedAt":[0-9]' && bien "rotacion marcada como avisada" \
  || mal "la rotacion no quedo marcada"

echo "fallos: $fallos"
[ "$fallos" = 0 ]
