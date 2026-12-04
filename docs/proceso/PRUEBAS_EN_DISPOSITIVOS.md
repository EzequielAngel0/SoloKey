# Checklist de la v2.0.0 en dispositivos (DUE-11)

Para el dueño, a mano, **antes de publicar la v2.0.0**. Cada fila tiene su resultado en blanco: pon ✅ o ❌ y una nota. Lo que
falle va como fila al carril que toque ([`../sesiones/`](../sesiones/README.md)). La checklist de la v1 (QR de la v1, tarjeta de
última sincronización, "sin FCM") está archivada en
[`../archive/v1/PRUEBAS_EN_DISPOSITIVOS_V1.md`](../archive/v1/PRUEBAS_EN_DISPOSITIVOS_V1.md) (DUE-2).

## Antes de empezar

| # | Condición | Cómo | Resultado |
|---|---|---|---|
| 0.1 | **DUE-7 hecha**: un `.skvault` de la PC y otro del celular, guardados fuera del equipo | App 1.x, Ajustes, Exportar | |
| 0.2 | **DUE-9**: nada de esto toca tu bóveda real salvo la fila 1.1 (marcada "real") | [`../PENDIENTES_DUENO.md`](../PENDIENTES_DUENO.md) | |
| 0.3 | Los instaladores de la v2 salen de `develop` (la sesión general los genera al publicar; PLA-27 ensayó el build y verificó firmas y sumas) | `.\build_release.ps1 -Target all -Aab` y, para el gemelo, `-Target inno -Develop` por separado (vacía `dist\`) | |
| 0.4 | Los hashes de `SHA256SUMS.txt` coinciden con los archivos | `Get-FileHash dist\<archivo>` | |
| 0.5 | PC y celular en el mismo Wi-Fi, sin VPN ni aislamiento de AP; el firewall de Windows deja pasar el puerto 8283 | Acepta la regla cuando Windows la pida | |

**Dónde se prueba cada cosa**: la PC usa el gemelo **"SoloKey develop"** (otro `.exe`, otra carpeta de datos: no ve tu bóveda real;
`.\build_release.ps1 -Target inno -Develop`, [`PRUEBAS.md`](PRUEBAS.md) §"Build y E2E de Android en Podman"). El celular real del
dueño **no se toca** en SoloKey: se usa el emulador `SoloKey_E2E` (`.\tool\e2e-android.ps1`; método en `PRUEBAS.md`
§"Dispositivos y emulador"). La única prueba con la bóveda real es la 1.1, y solo con el respaldo de 0.1 en la mano.

## 1. PC (Windows)

| # | Prueba | Qué debe pasar | Resultado | Notas |
|---|---|---|---|---|
| 1.1 | **Instalar encima** de la 1.x (**real**: solo al publicar, con 0.1 hecho) | Se instala sin desinstalar; la app abre y pide la maestra | | |
| 1.2 | **Migrar** al primer desbloqueo | Escribes la maestra y entra; junto a tus datos hay una carpeta `respaldo-v1-...` y Ajustes la lista | | |
| 1.3 | **Código de recuperación nuevo** | La pantalla de actualización de recuperación aparece hasta confirmar un grupo | | |
| 1.4 | **Desbloquear** de nuevo (bloquear y abrir) | Entra con la maestra; con Windows Hello si lo activas otra vez | | |
| 1.5 | **Crear una credencial y revelarla** | La contraseña generada no se ve hasta tocar el ojo; copiar la borra del portapapeles a los N segundos | | |
| 1.6 | **Lo copiado no queda** en Win+V y la ventana sale protegida con un secreto a la vista | Win+V no lo lista; una captura no muestra el secreto | | |
| 1.7 | **Sync: emparejar** con un QR nuevo | PC: Sincronizar muestra el QR (IP del adaptador real). Celular: escanea y queda emparejado | | |
| 1.8 | **Sync con canal cifrado** | Lo creado en un lado llega al otro en ~1 minuto sin tocar nada; editar en el otro también | | |
| 1.9 | **Reconectar sin QR** | Cerrar y abrir las dos apps, o reiniciar el router: reconecta solo | | |
| 1.10 | **Una 1.x no se mezcla** | Un equipo con la 1.x recibe el aviso de actualizar los dos y no mezcla datos | | |
| 1.11 | **Desbloquear la PC desde el celular** | Celular: aprobar con huella; la PC abre sola | | |
| 1.12 | **Bandeja**: cerrar con la X | La ventana queda en la bandeja; abrir desde el acceso directo enfoca la existente (un solo `solokey.exe`) | | |
| 1.13 | **Avisos**: rotación vencida y "N cambios sincronizados" | Salen con el icono y el nombre "SoloKey"; tocarlos abre la pantalla correcta | | |
| 1.14 | **Autoarranque** (Ajustes) | Al iniciar sesión arranca en la bandeja, sin ventana | | |
| 1.15 | **Letra al 200 %** | Texto de Windows al 200 %: sin desbordes ni palabras partidas en Bóveda, Detalle, Ajustes y Sincronizar | | |
| 1.16 | **Modo oscuro** | Claro, oscuro y sistema: nada de color fijo sobre el fondo | | |
| 1.17 | **Exportar `.skvault`** e importarlo en otra carpeta de datos | Se abre con su contraseña; la vista previa no muestra secretos; no duplica lo que ya existe | | |

## 2. Emulador Android (`SoloKey_E2E`)

| # | Prueba | Qué debe pasar | Resultado | Notas |
|---|---|---|---|---|
| 2.1 | **Instalar encima**: APK 1.1.0 (`dist\SoloKey-1.1.0-universal.apk`), crear una bóveda de prueba y luego `adb install -r` del 2.0.0 | Instala encima con la firma rotada (PLA-1), sin desinstalar | | |
| 2.2 | **Aviso de la 1.x** (PLA-9 y PLA-20) | Si la configuración de la 1.x no se leyó, la app lo dice y manda a importar un respaldo ([`PUBLICAR.md`](../publicacion/PUBLICAR.md) §"Android desde la 1.x") | | |
| 2.3 | **Migrar** al desbloquear | Con la maestra de la bóveda de prueba entra; hay copia `respaldo-v1-...` y pide código de recuperación nuevo | | |
| 2.4 | **Crear y revelar** una credencial | Igual que 1.5 | | |
| 2.5 | **Biometría** | En Ajustes se activa o dice por qué no (sin huella ni bloqueo de pantalla); al desbloquear el aviso sale una sola vez | | |
| 2.6 | **Autofill del sistema** | Activar SoloKey como servicio; en un campo de otra app ofrece la credencial y la rellena | | |
| 2.7 | **Sync con la PC** (gemelo develop) | Como 1.7 y 1.8; el emulador alcanza la PC por su IP de la LAN | | |
| 2.8 | **Avisos**: rotación y sync | Permiso de notificaciones al primer uso; el aviso de rotación sale con una fecha vencida (`tool/probar-rotacion.sh`) | | |
| 2.9 | **Letra al 200 %** | `adb shell settings put system font_scale 2.0`: sin desbordes; al terminar, `1.0` | | |
| 2.10 | **Modo oscuro** | `adb shell cmd uimode night yes`: nada de color fijo sobre el fondo; al terminar, `night no` | | |
| 2.11 | **Exportar `.skvault`** | Ajustes, Exportar: pide contraseña para el respaldo y el archivo se comparte | | |
| 2.12 | **Segundo plano** | Bloquear el emulador y volver: la app pide la maestra o la biometría | | |

## Al terminar

- Pasa los resultados a la sesión general: todo ✅ cierra DUE-11 en [`../PENDIENTES_DUENO.md`](../PENDIENTES_DUENO.md); cada ❌ va
  como fila al carril que toque (A núcleo y sync, B diseño, C pantallas, D plataforma, E calidad).
- Con todo ✅ solo falta que pidas la publicación (`main`, etiqueta y release; DEC-10).
- Limpieza: el emulador se borra solo en cada arranque; en la PC, desinstala el gemelo develop si ya no lo usas.
