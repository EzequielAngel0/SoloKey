#!/usr/bin/env bash
# SEC-017: comprueba que ni la copia a la nube ni la de un equipo a otro (Android 12+) se llevan datos de SoloKey.
#   bash tool/probar-extraccion.sh                                   (solo el APK, sin emulador)
#   .\tool\e2e-android.ps1 -Script tool/probar-extraccion.sh        (ademas, la copia real con bmgr)
# Corre en el equipo (Git Bash) o en el contenedor; deja lo suyo en build/sec017.
#
# 1) En el APK (aapt2): el manifiesto apunta a android:dataExtractionRules y esas reglas excluyen los nueve dominios
#    en <cloud-backup> y en <device-transfer>. ROJO: el mismo APK sin la linea del manifiesto debe fallar aqui.
# 2) Con emulador: archivos de prueba en files, databases y shared_prefs, y la copia del transporte local de bmgr en
#    modo nube y en modo equipo a equipo (is_device_transfer=true); no debe quedar ninguno.
#    Limite: el emulador (API 34) responde "Backup is not allowed" por allowBackup="false" tambien en modo equipo a
#    equipo, con o sin las reglas, asi que bmgr no reproduce la copia que Android 12+ hace saltandose allowBackup;
#    esta parte solo confirma que nada sale, y la prueba de las reglas es la 1.
set -eo pipefail
export MSYS_NO_PATHCONV=1 # Git Bash: no convertir /data/... (rutas del emulador) en rutas de Windows
PKG=com.angelezequiel.solokey
APK=build/app/outputs/flutter-apk/app-debug.apk
MANIFEST=android/app/src/main/AndroidManifest.xml
# En Windows ANDROID_HOME trae barras invertidas y la herramienta es aapt2.exe.
AAPT2=$(ls -d "$(echo "${ANDROID_HOME:-/opt/android-sdk}" | tr '\\' /)"/build-tools/*/aapt2* | sort -V | tail -1)
T=build/sec017 # relativa: la entienden bash y el adb.exe de Windows
mkdir -p "$T"
DOMINIOS="root file database sharedpref external device_root device_file device_database device_sharedpref"

grep -q 'android:dataExtractionRules' "$MANIFEST" || { echo "el manifiesto no tiene dataExtractionRules"; exit 1; }

# reglas <apk>: 0 si el APK excluye todos los dominios en las dos secciones.
reglas() {
  local apk=$1 res
  res=$("$AAPT2" dump xmltree --file AndroidManifest.xml "$apk" | grep -A1 'dataExtractionRules' | grep -oE '@0x[0-9a-f]+' | head -1 || true)
  [ -n "$res" ] || { echo "  el manifiesto del APK no apunta a dataExtractionRules"; return 1; }
  local xml
  xml=$("$AAPT2" dump xmltree --file res/xml/data_extraction_rules.xml "$apk" 2>/dev/null || true)
  [ -n "$xml" ] || { echo "  el APK no trae res/xml/data_extraction_rules.xml"; return 1; }
  local seccion d n
  for seccion in cloud-backup device-transfer; do
    # Los exclude de cada seccion: desde su etiqueta hasta la siguiente seccion.
    bloque=$(echo "$xml" | awk -v s="E: $seccion" 'index($0,s){p=1;next} /E: (cloud-backup|device-transfer)/{p=0} p')
    for d in $DOMINIOS; do
      n=$(echo "$bloque" | grep -c "A: domain=\"$d\"" || true)
      [ "$n" -ge 1 ] || { echo "  $seccion no excluye el dominio $d"; return 1; }
    done
  done
  return 0
}

echo "[sec-017] APK sin la linea del manifiesto (rojo esperado)"
cp "$MANIFEST" $T/manifest.xml
# En el equipo se toca el manifiesto del arbol de trabajo: vuelve a su sitio pase lo que pase.
trap 'cp "$T/manifest.xml" "$MANIFEST"' EXIT
# Con LF o con CRLF (core.autocrlf del equipo): se cierra la etiqueta donde estaba la regla.
sed -i -E '/android:dataExtractionRules/d; s|android:fullBackupContent="false"(\r?)$|android:fullBackupContent="false">\1|' "$MANIFEST"
flutter build apk --debug --target-platform android-x64 > $T/build-sin.log 2>&1 || { tail -40 $T/build-sin.log; exit 1; }
cp "$APK" $T/sin-reglas.apk
cp $T/manifest.xml "$MANIFEST"

echo "[sec-017] APK con las reglas"
flutter build apk --debug --target-platform android-x64 > $T/build-con.log 2>&1 || { tail -40 $T/build-con.log; exit 1; }
cp "$APK" $T/con-reglas.apk

fallo=0
if reglas $T/sin-reglas.apk; then echo "  FALLO: sin la linea del manifiesto la prueba no ve el rojo"; fallo=1
else echo "[sec-017] sin la linea: rojo, como se espera"; fi
if reglas $T/con-reglas.apk; then echo "[sec-017] con las reglas: los nueve dominios fuera de la nube y de otro equipo"
else echo "  FALLO: el APK con las reglas no las trae completas"; fallo=1; fi

if ! adb get-state > /dev/null 2>&1; then
  echo "[sec-017] sin emulador: no se prueba la copia con bmgr"
  exit $fallo
fi

adb root > /dev/null; sleep 3; adb wait-for-device
adb shell bmgr enable true
adb shell bmgr transport com.android.localtransport/.LocalTransport

# copia <modo>: cuantos archivos de la app quedaron en la copia.
copia() {
  adb uninstall "$PKG" > /dev/null 2>&1 || true
  adb install -g $T/con-reglas.apk > /dev/null
  # adb shell junta los argumentos en una linea: el comando de run-as va entero entre comillas.
  adb shell "run-as $PKG sh -c 'mkdir -p files databases shared_prefs && echo prueba > files/prueba.txt && echo prueba > databases/prueba.db && echo \<map/\> > shared_prefs/prueba.xml'"
  # Android 12+ ignora allowBackup="false" en la copia de equipo a equipo (IGNORE_ALLOW_BACKUP_IN_D2D).
  adb shell am compat enable 183147249 "$PKG" > /dev/null || true
  adb shell settings put secure backup_local_transport_parameters "$1"
  adb shell rm -rf /data/cache/backup
  adb shell bmgr backupnow "$PKG" 2>&1 | grep "$PKG" >&2 || true
  rm -rf "$T/copia"; mkdir -p "$T/copia"
  adb pull /data/cache/backup $T/copia > /dev/null 2>&1 || true
  local n=0 f
  while IFS= read -r f; do
    # La copia completa es un tar con apps/<paquete>/{f,db,sp,...}; _manifest no son datos.
    n=$((n + $(tar -tf "$f" 2>/dev/null | grep -E "^apps/$PKG/(f|db|sp|r|d_f|d_db|d_sp|d_r)/" | grep -vc '/$' || true)))
  done < <(find $T/copia -type f)
  echo "$n"
}

for modo in "is_device_transfer=true" "is_encrypted=true"; do
  con=$(copia "$modo")
  echo "[sec-017] bmgr $modo: $con archivos en la copia"
  [ "$con" -eq 0 ] || { echo "  FALLO: la copia se lleva datos"; fallo=1; }
done
adb shell settings delete secure backup_local_transport_parameters > /dev/null
exit $fallo
