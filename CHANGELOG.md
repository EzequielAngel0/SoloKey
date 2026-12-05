# Changelog

Registro técnico de cambios de SoloKey. Formato inspirado en
[Keep a Changelog](https://keepachangelog.com/es/) y versionado
[SemVer](https://semver.org/lang/es/). Las notas "para humanos" de cada
versión viven en la página de Releases de GitHub.

## [Unreleased]

### Añadido

- **Publicación de la v2.0.0 y sus herramientas (2026-12-04)**: `tool\respaldar-firma.ps1 -Destino F:\` copia la carpeta de la
  llave de firma a un `.7z` AES-256 (nombres cifrados), lo abre, comprueba que una contraseña mala no lo abre y lo restaura en
  prueba contra el original por SHA-256 (DUE-3). `tool\publicar-release.ps1 [-Publicar]` verifica CI verde, versión, `dist\`,
  sumas y firmas v2 y v3 de cada APK con `apksigner` en Podman; con `-Publicar` hace el PR `develop` → `main`, el merge, la
  etiqueta `v<versión>` y la release de GitHub con las notas de `docs/publicacion/`.
- **PLA-24, emulador de E2E desde una instantánea (2026-12-04)**: `tool\e2e-android.ps1` arranca `SoloKey_E2E` de la instantánea
  `limpio` del AVD (`-snapshot limpio -no-snapshot-save`: se carga ya asentado y con las animaciones apagadas, y no se guarda
  al apagar). Medido en este equipo: ~30 s de arranque contra ~150 s en frío, y un cambio hecho en una corrida (una
  configuración del sistema) no aparece en la siguiente. Si la instantánea no existe se crea sola (arranque en frío con
  `-wipe-data`, ~2 a 3 min, una vez); si no se puede crear, sigue en frío. `-RehacerInstantanea` la recrea y
  `-SinInstantanea` conserva el arranque de antes. La prueba falla sin `-no-snapshot-save` (el cambio de la corrida anterior
  sigue ahí).
- **PLA-26, borrar las copias de E2E solas (2026-12-04)**: `tool\borrar-copias-e2e.ps1` borra las carpetas
  `%USERPROFILE%\SoloKey-e2e-backup-<fecha>` que deja `run_integration_tests.ps1`, pero solo las que cumplen todo: nombre exacto
  y carpeta; `MANIFEST.json` válido cuyo hash coincide con lo que vive hoy en la bóveda real (`Test-VaultMatchesSnapshot`); y
  ninguna E2E de Windows corriendo. Nunca toca `SoloKey-respaldo-*`. `-Simular` solo lo dice; salida 0 = no queda copia, 2 = se
  dejó alguna y dice cuál y por qué. Probado en `tool\probar-respaldo-boveda.ps1` (bóveda falsa en `%TEMP%`, ocho comprobaciones
  nuevas): simular no borra, borra la que coincide, deja la que ya no coincide, deja la de una E2E en curso, deja la que no tiene
  manifiesto y respeta `SoloKey-respaldo-*`; en rojo sin la comparación de hash.
- **PLA-25, guardia de archivos rotos en el pre-commit (2026-12-04)**: `tool/guardia_archivos.sh` mira lo que está en el stage y
  rechaza, en `.dart`, `.ps1`, `.sh` y `.md`, los bytes nulos, el BOM de UTF-16 y los caracteres de control que no son tabulador,
  salto ni retorno (una barra invertida mal escapada deja un `\b` o un `\t` dentro del texto: el `CHANGELOG.md` tenía uno en
  `.\tool\build.ps1`, ya corregido). Corre antes de decidir si hay `.dart`, así también cubre commits de solo scripts o docs.
  Probado en un clon: limpio pasa; nulo, UTF-16, control y un `.dart` con nulo se bloquean y dicen archivo y motivo; sin el
  gancho el nulo entra. Los 379 archivos de esas extensiones que hay en el repo pasan.
- **PLA-23, el CHANGELOG se mezcla sin choques (2026-12-04)**: `CHANGELOG.md merge=union` en `.gitattributes`; si dos ramas agregan
  entradas en el mismo sitio (pasó con PLA-21 y SEC-007), git conserva las líneas de las dos en vez de parar con un conflicto.
  Probado sobre el `CHANGELOG.md` real, con dos ramas que agregan cada una un `### Añadido` con su entrada al inicio de
  `[Unreleased]`: sin la línea, conflicto; con ella, merge limpio con cada entrada una vez, sin encabezado repetido ni marcas.
  Límite: si las dos ramas cambian la MISMA línea ya escrita, quedan las dos versiones y hay que borrar una a mano.

## [2.0.0] - 2026-12-04

### Añadido

- **PLA-27, candidato de la v2.0.0 (2026-12-04)**: versión `2.0.0+3` en `pubspec.yaml` y `AppConstants.appVersion` (Ajustes
  seguía diciendo 1.0.0 desde la 1.1.0); notas de la release para humanos en `docs/publicacion/NOTAS_2.0.0.md` (respaldo antes de
  actualizar en Android, actualizar PC y celular y reemparejar con un QR nuevo, la migración al desbloquear y su copia previa);
  checklist de dispositivos de la v2 en `docs/proceso/PRUEBAS_EN_DISPOSITIVOS.md` (la de la v1 pasó a
  `docs/archive/v1/`). Ensayo con el árbol de `develop`: `.\build_release.ps1 -Target all -Aab` sin errores (APK universal y
  tres ABI, `.aab`, instalador y portable; `SHA256SUMS.txt` coincide) y `apksigner` en la imagen `solokey-build`: v2 con
  `cc9e1130…` (Android 7 y 8) y v3 con `fe207fbb…` (Android 9+) en los cuatro APK. Migración v1 a v2 con una COPIA del respaldo
  `SoloKey-respaldo-20261115-075919` en la carpeta del gemelo "SoloKey develop" (su `.dat` de DPAPI queda cifrado; el dueño
  escribió la maestra): entra, queda `solokey.vault`, la v1 sale de la carpeta y `respaldo-v1-<fecha>` conserva la BD con el
  mismo SHA-256 y los 11 archivos seguros; el respaldo de origen quedó idéntico (13 archivos por hash). Nada publicado.

- **SEC-007 cerrado: la app lee todo sin secretos (2026-12-03)**: el repositorio de credenciales pide al núcleo la
  lista, cada credencial y el historial ya redactados, y la agenda de rotación también; así `credentialsNotifierProvider`
  no guarda ninguna contraseña. La auditoría mira si hay contraseña sin leerla y consulta HIBP por prefijo (el núcleo da
  los 5 primeros hex del SHA-1 y cuenta en la respuesta). El autocompletar de Android pide la contraseña solo de lo que
  va a rellenar. Guardar sigue sin perder secretos: ocultar, mover, reordenar y vaciar una carpeta escriben lo redactado
  y el núcleo conserva lo guardado (`secretos_test`). Sale la dependencia `crypto`.
- **SEC-007, lo de C: las pantallas piden cada secreto al núcleo (2026-12-03)**: el detalle revela y copia con
  `revealSecret` (contraseña, clave de API, semilla, llave SSH y su frase, campos propios secretos) y ya no da por hecho
  que el valor vino en la credencial; el cuerpo de una nota segura se pide al abrirla (y saca la ventana de las capturas,
  SEC-018); el QR del autenticador pide la semilla al abrirse. Copiar rápido de la lista y el historial piden el valor
  tras la huella. El formulario, al editar una credencial redactada, pide todos sus secretos antes de llenar los campos,
  así guardar, reordenar o borrar campos propios funciona igual. La presencia se mira con `hasPassword` y `hasSecret`.
  Funciona con credenciales completas y redactadas, listo para que A voltee `getAll`. E2E: `secretos_pantallas_test`
  con la lista redactada de `VaultStore.listRedacted`.
- **SEC-010, lo de C: un solo aviso de biometría y Ajustes dice por qué no se encendió (2026-12-03)**: con la llave del
  sistema de D, abrir ya muestra el aviso de la biometría; el desbloqueo deja de pedirla antes (`_localAuth.authenticate`
  solo queda donde no hay llave del sistema), así que se pide una vez. Cancelar el aviso, o una llave que el sistema
  invalidó, deja la pantalla de desbloqueo sin error (`BiometricCancelledException`). Si encender la biometría en Ajustes
  falla, el interruptor vuelve a apagado y lo dice: sin huella ni bloqueo de pantalla (celular), sin Windows Hello
  (computadora) o "No se activó. Vuelve a intentarlo"; cancelar no dice nada. Textos en es y en. E2E:
  `biometria_aviso_test` con la llave real en el emulador sin huella ni PIN (`tool/probar-aviso-biometria.sh`).
- **PLA-21, el aviso de rotación con un WorkManager propio, sin el plugin `workmanager` (2026-12-03)**: `RotacionWorker`
  (Kotlin, `androidx.work` 2.11.2) levanta un `FlutterEngine` sin pantalla con el punto de entrada `rotationEntrypoint`
  (`main.dart`), que corre `runBackgroundRotationCheck()` y avisa "listo" por `com.solokey/rotacion`; tope de 3 min y el
  motor se destruye siempre. `MainActivity` lo programa (único `solokey-rotacion`, cada 24 h, primero a 1 h) y cancela el
  trabajo del plugin (`solokey-rotation-check`) que dejó la 1.x. Fuera `workmanager` de `pubspec.yaml` y de la lista de
  la guardia de KGP (queda `desktop_drop`, PLA-11). `tool/probar-rotacion.sh` en el emulador del equipo: de la 1.1.0 al
  APK de ahora, el trabajo del plugin se cancela y queda `RotacionWorker`; con el reloj adelantado corre sin aviso si no
  vence nada, y con una rotación vencida saca el aviso y la marca como avisada.

- **DIS-24, lo de D: el icono con tema de Android 13+ (2026-12-03)**: `adaptive_icon_monochrome` apunta a
  `assets/logo/solokey_adaptive_mono.png` (la capa que generó B); `flutter_launcher_icons` sumó `<monochrome>` a
  `mipmap-anydpi-v26/ic_launcher.xml` (con el mismo margen del 16% que el frente) y los `drawable-*/ic_launcher_monochrome.png`.
  Visto en el emulador con "Iconos con tema": la S sale en un color, teñida como Teléfono, Mensajes y Chrome; con la
  opción apagada, el icono de siempre. `aapt2` muestra la capa en el APK.

- **PLA-20, aviso si el salto de la 1.x a la v2 perdió la configuración (2026-12-03)**: en Android, al arrancar,
  `VaultStore.checkV1ConfigLost()` pregunta a `flutter_secure_storage` 11 (`checkUpgradeStatus()`) si no pudo leer lo que
  la 1.x guardó con `EncryptedSharedPreferences`; si es así, Primer uso dice "No se pudo leer la configuración de la versión
  anterior. Crea una bóveda nueva e importa el respaldo que exportaste desde la 1.x" (`setupV1ConfigLost`, es y en) en vez
  de arrancar como si nada. Con la carpeta de datos aislada de las pruebas no pregunta. E2E: `letra_200_test` lo pone y lo
  busca en Primer uso (Windows en verde tras verlo en rojo); `tool/probar-config-v1.sh` en el emulador del equipo instala
  el APK limpio (sin aviso), luego la 1.1.0 real, crea una bóveda y encima el APK de ahora: sale el aviso.

- **Las pruebas de Android, en el emulador del equipo (dueño, 2026-12-03)**: `.\tool\e2e-android.ps1` arranca el AVD
  `SoloKey_E2E` (Android 14 como el CI, 1.5 GB, sin audio ni cámara) limpio en `emulator-5560`, compila el APK de debug en
  el equipo, pasa la guardia de KGP, corre cada `integration_test/*_test.dart` y el canario (CAL-9), y apaga el emulador
  pase lo que pase; con `-Script tool/probar-<x>.sh` corre ese script. Sustituye al emulador dentro de Podman
  (`tool\build.ps1 -E2e`), que junto al build de otra sesión dejaba sin memoria la VM y la tumbaba (la VM pasó de 9 a 12
  GB). Enmienda de ADR-0012: el APK de debug para pruebas se compila en el equipo; el de entrega y el núcleo Rust siguen
  en Podman. `probar-llave-sistema.sh` y `probar-extraccion.sh` (SEC-017) corren en Git Bash: `MSYS_NO_PATHCONV`, rutas
  relativas en vez de `/tmp`, `aapt2.exe` y el manifiesto de vuelta a su sitio aunque el script se corte.

- **SEC-015, lo de C: la espera dice que reiniciar no la acorta (2026-12-03)**: revisado el cableado mínimo de A
  (`unlock_screen` lee `VaultStore.attempts()`); el aviso "Demasiados intentos" suma "Si cierras SoloKey, la espera vuelve a
  empezar" (`unlockLockoutRestarts`, es y en), porque el núcleo mide el plazo con reloj monótono. E2E: `intentos_test`
  abre la pantalla de desbloqueo real con el plazo puesto y busca el aviso.
- **SEC-013, lo de C: el celular dice cuándo hay que volver a vincular (2026-12-03)**: si la computadora contesta
  `not_registered` al desbloqueo por WiFi (emparejada antes de SEC-013, ya no guarda con qué abrir), Sincronización dice
  "La computadora ya no reconoce este celular para desbloquearla. Quita el vínculo y vuelve a vincular con la computadora
  desbloqueada"; otro fallo dice que escribas la maestra en ella. Antes no decía nada. Textos `syncUnlockRelink` y
  `syncUnlockFailed` en es y en. E2E: `vault_e2e_test` (Android) con una computadora cruda que contesta `not_registered`
  (`RawDesktop.unlockToken`).
- **SEC-018, lo de C: cada secreto a la vista saca la ventana de las capturas (2026-12-03)**: `CaptureShield`
  (`lib/shared/widgets/capture_shield.dart`) llama a `CaptureGuard.hold()` mientras su secreto está en claro y a `release()`
  al ocultarlo o al cerrarse, así ninguna pantalla olvida soltarlo. Lo usan la contraseña revelada del detalle, `SecretField`
  con el ojo abierto (formulario, maestra, recuperación, respaldo, importar), el código de recuperación (primer uso, tras
  migrar), la contraseña en grande (`SecretLarge` y `SecretGroups`) y el QR que exporta el autenticador (lleva la semilla).
  Con SEC-011 de D, SEC-018 queda cerrado. E2E:
  `vault_e2e_test` revela la contraseña en el detalle (en Windows, la ventana fuera de las capturas), la oculta (vuelve), la
  revela otra vez y al pasar a otra entrada se suelta sola; el QR del autenticador la saca y al cerrarlo vuelve.

- **PLA-22, guardia del plugin de Kotlin en el CI (2026-12-03)**: Flutter avisa en cada build de Android con los plugins
  que aún aplican KGP y anuncia que una versión futura no compilará con ellos. `tool/guardia_kgp.dart` lee la salida de
  `flutter build apk` y falla si aparece uno fuera de la lista permitida (hoy `desktop_drop` y `workmanager_android`, sin
  arreglo en nuestras manos: PLA-11 y PLA-21); si uno permitido deja de salir, lo dice para quitarlo de la lista. En
  `e2e-android` el APK se compila en un paso propio antes del emulador (`build-apk.txt`) y pasa por la guardia. Probada
  con la salida real de un build de Podman: en verde, y en rojo (sale con 1) con un plugin de más.

- **PLA-19, "SoloKey develop" en Windows junto a la app publicada (2026-12-03)**: `.\build_release.ps1 -Target inno
  -Develop` saca `SoloKey-develop-<ver>-setup.exe`, otra app que se instala al lado de la publicada sin tocar su bóveda.
  Con `SOLOKEY_DEVELOP=1` (entorno, para CMake) y `--dart-define=SOLOKEY_DEVELOP=1` (`lib/app/develop_build.dart`) cambian
  el `.exe` (`SoloKey-develop.exe`), el `ProductName` de `Runner.rc` (de él salen la carpeta de datos y el almacén seguro:
  `%APPDATA%\<CompanyName>\SoloKey develop`), el AUMID (`com.angelezequiel.solokey.develop`) y el activador de los avisos,
  el título, la credencial de Windows Hello, el candado de instancia única, la entrada de arranque con Windows, el `AppId`
  del instalador y la regla de firewall. Develop no busca la BD de la v1 en Documentos (la de la app publicada): nunca la
  migra. Sin la bandera nada cambia. `build_release.ps1` borra la carpeta `Release` antes de compilar (si no, un instalador
  se llevaría el `.exe` del otro) y `windows/CMakeLists.txt` recalcula el destino del `install` al cambiar el nombre.
  Verificado: con las dos instaladas, hashes de la bóveda real (`%APPDATA%\...\SoloKey` y la BD de la v1) y registro de la
  publicada iguales antes y después de abrir develop; el dueño abrió su app como siempre.

- **CAL-1 cerrado, letra al 200 % en cada pantalla (2026-12-03)**: E revisó `letra_200_test.dart` tras PAN-12 de C: pasa
  por 31 pantallas con `RevisionLetraYTemas` (letra x2, claro y oscuro, español e inglés, datos largos), del primer uso a
  Sincronización, respaldo, importar y archivos seguros. Sus estados de error quedan propuestos en `docs/sesiones/E.md`.

- **CAL-8, E2E de lo que protege sin verse (2026-12-03)**: `integration_test/seguridad_e2e_test.dart` crea una bóveda,
  copia el usuario de una fila (mismo `ClipboardService.copySecure` que la contraseña) y lee el portapapeles del
  sistema: se borra en el acto al bloquear a mano aunque falten 120 s, se borra a los 10 s y no antes de 8, y sin tocar
  nada el bloqueo por inactividad llega al minuto (no antes de 50 s) y borra lo copiado. En `run_integration_tests.ps1`,
  `e2e-windows` y `e2e-android`. Verde en Windows y en Android (emulador de Podman); rojo visto quitando el `clearNow`
  de `lock()`, el temporizador de `copySecure` y los dos temporizadores de inactividad (`AutoLockManager` y
  `AppLifecycleObserver`; con uno solo apagado, el otro bloquea igual). Sin hallazgos: la app cumple las tres.

- **CAL-9, canario de secretos en los logs de las E2E (2026-12-02)**: `tool/canario.dart` lee los secretos de
  `integration_test/support/secretos_e2e.dart` (un `const` por línea; las E2E los usan de ahí) y las maestras de
  `vectores/v1/vectores.json`, y los busca en los logs tal cual, escapados en JSON y, con acentos, por su tramo ASCII más
  largo (la ñ mal decodificada no lo esconde); lee UTF-8 y UTF-16 (el `Tee-Object` de PowerShell 5.1). Si sale alguno:
  salida 1 con nombre, archivo y línea, nunca el valor. Corre al final de `run_integration_tests.ps1` (que ahora guarda
  la salida en `%TEMP%\solokey-e2e-<fecha>.log`), de `tool\build.ps1 -E2e` (logcat de cada archivo y salida de
  `flutter test`, siempre en `<Salida>`; el código de `flutter test` ya no se pierde tras el `tee`) y de los jobs
  `e2e-windows` (los pasos van en bash con `tee`) y `e2e-android` (el código pasa por `rc.txt`: el runner usa `sh` sin
  pipefail). Rojo visto con un `debugPrint` de la maestra en `main`: en Windows marca `maestraVaultE2e` en su línea; en
  Android (emulador de Podman) en la salida de `flutter test` (el logcat no trae los `debugPrint` de Dart; queda para lo nativo y el núcleo).

- **SEC-011 y SEC-018, lo copiado como sensible y la ventana de Windows fuera de las capturas (2026-12-02)**: todo lo que
  copia `ClipboardService` pasa por `SensitiveClipboard` (`lib/app/sensitive_clipboard.dart`, canal `com.solokey/clipboard`):
  en Android 13+ con `ClipDescription.EXTRA_IS_SENSITIVE` (`SensitiveClipboardHandler.kt`, sin vista previa del texto) y en
  Windows con los formatos `ExcludeClipboardContentFromMonitorProcessing`, `CanIncludeInClipboardHistory` = 0 y
  `CanUploadToCloudClipboard` = 0 (fuera de Win+V y de su nube; `windows/runner/secure_window.cpp`). Si el canal falla, copia
  normal. `CaptureGuard` (`lib/app/capture_guard.dart`) cuenta los secretos a la vista: con uno o más,
  `SetWindowDisplayAffinity(WDA_EXCLUDEFROMCAPTURE)` (cae a `WDA_MONITOR` en Windows viejos) y al soltar el último,
  `WDA_NONE`; en Android no hace nada (`FLAG_SECURE`). C llama a `hold()` al revelar y a `release()` al ocultar. E2E:
  `vault_e2e_test` comprueba la marca en cada copia de un secreto y `captura_test` (nuevo, solo Windows, en
  `run_integration_tests.ps1` y en `e2e-windows`) la afinidad con `GetWindowDisplayAffinity`.
- **SEC-016, lo de C: la copia de la v1 a la vista y un botón para borrarla (2026-12-02)**: tras migrar, la bóveda
  avisa que quedó una copia de la versión anterior ("Ver en Ajustes", una vez: `v1_copy_notice_seen`) y Ajustes, arriba
  de todo, dice la ruta, que se abre con la maestra y el código de recuperación de ese día, y la borra con confirmación
  (`VaultStore.v1Copies` y `deleteV1Copies`, prefijo `kV1BackupPrefix`; `v1CopyProvider`). Con lo de A (la copia ya sin el
  código viejo), SEC-016 queda cerrado. E2E: `migracion_v1_test` ve el aviso, va a Ajustes, borra la copia y comprueba que la
  bóveda sigue igual, con la letra al 200 % en los dos temas e idiomas.
- **PAN-18, sin tarjetas en el resto de las pantallas (2026-12-02)**: ninguna pantalla usa ya `PaperCard` (B puede
  borrarla). Detalle: notas y autenticador con `PaperSection`, los campos en filas con línea fina; historial de
  contraseñas y archivos seguros: cada elemento en su fila, separadas por una línea fina (`_FileCard` pasa a `_FileRow`,
  conserva su anuncio "tipo, nombre"); Sincronización: el estado y el QR sobre el papel (el QR conserva su fondo claro
  para escanearse); autofill: los pasos sobre el papel, cada uno se anuncia de una vez (`MergeSemantics`); el atajo que se
  graba en Ajustes, sin caja. El aviso del escáner de QR va sobre la cámara, así que lleva superficie lisa (`sheet`): sin
  ella no se leía (ADR-0014, lo que se superpone). E2E: `letra_200_test` suma el historial de contraseñas al recorrido.
- **PAN-17, formulario de credencial sin tarjetas (2026-12-02)**: los campos directo sobre el papel, Organización con
  `PaperSection` y "Más opciones" plegado abajo como una fila entre dos líneas finas (sin caja). "Generar" va dentro del
  campo de la contraseña (`SecretField.onGenerate`, "Generar una contraseña") y el largo es `LengthField` de DIS-16:
  deslizador de 8 a 64 y el número escribible hasta 256. `PasswordGeneratorPanel` llama a `generate()` por `GlobalKey`
  y, con `showButton` (el generador de Seguridad), sigue con su botón; los dos usan el largo nuevo. Textos `genLengthLabel`,
  `genLengthHint` y `formGenerateTooltip` en es y en; fuera `genLength`. E2E: `vault_e2e_test` genera desde el campo,
  escribe 200 en el largo (se regenera con 200) y comprueba "Más opciones" plegado.
- **PAN-16, primer uso sin tarjetas (2026-12-02)**: `AccessLayout` pone los tres pasos directo sobre el papel también en
  escritorio y tableta (sin el margen interior que dejaba la tarjeta, ADR-0014), y el código de recuperación de
  `RecoveryCodeConfirm` (primer uso y tras migrar) va en `SecretBlock` de DIS-15, entre dos líneas finas con copiar a la
  vista, con su nombre encima. E2E: `letra_200_test` comprueba el `SecretBlock` y su botón de copiar en el paso 2.

- **DIS-24, capa monocroma del icono de Android (2026-12-02)**: `tool/logo/generar_iconos.dart` escribe también
  `assets/logo/solokey_adaptive_mono.png`, la S plana en un solo color (tinta) sobre transparente, con la misma silueta
  (canal alfa idéntico) y tamaño que el frente del adaptativo, para los iconos con tema de Android 13+. Los demás iconos
  salen iguales byte a byte. Falta que D la conecte (`adaptive_icon_monochrome` en `pubspec.yaml` y
  `dart run flutter_launcher_icons`, que suma `<monochrome>` a `mipmap-anydpi-v26/ic_launcher.xml`).

- **DIS-23, guardia de daltonismo (2026-12-02)**: `tool/guardia_contraste.dart` simula protanopia, deuteranopia y
  tritanopia (matrices de Machado 2009, severidad total, sobre RGB lineal) y exige que `breach`, `weak` y `sound` se
  separen entre sí al menos 10 (CIEDE2000), en las cuatro paletas: 36 pares más (224 en total). Roja con los tonos de
  antes: en claro, rojo y ámbar daban 3,3 con deuteranopia (iguales) y rojo y verde 9,9 con protanopia; en oscuro, rojo
  y verde 10,0. Tonos nuevos, elegidos por el dueño (el ajuste más chico que pasa AA y daltonismo): `breach` claro
  `#B4322A` a `#942822` (ladrillo más hondo) y `sound` oscuro `#5CBF85` a `#5FC288`, también en las de más contraste;
  peor par ahora 10,2. Corre en el pre-commit y el CI como antes; `--tabla` imprime también estos pares.

- **DIS-22, contraseña en grande de a un grupo (2026-12-02)**: `showSecretGroups` y `SecretGroups` en
  `kit/secret_large.dart`, a pantalla completa (ruta `fullscreenDialog`, fundido de `AppMotion`, nada si se pide reducir
  movimiento): un grupo de 4 caracteres tan grandes como quepan (a lo ancho y a lo alto, tope de 240, sin escalar otra vez
  con la letra del sistema), cada uno con su número y la flecha de Mayús de DIS-21, "Grupo 3 de 6" que el lector anuncia
  al cambiar, y "Anterior" y "Siguiente" grandes (en el último, "Listo" cierra); lado a lado, o uno sobre otro si con la
  letra grande no caben sin partir palabras. En escritorio, flechas izquierda y derecha y Esc. `showSecretLarge(groups:)`
  pone arriba de la hoja el botón que la abre; textos por `SecretGroupLabels`. Galería: los dos "Ver en grande".

- **DIS-21, marca de mayúscula en la contraseña en grande (2026-12-02)**: en `SecretLarge` (y la hoja de `showSecretLarge`)
  las mayúsculas que en grande se confunden con su minúscula (C, O, S, U, V, W, X, Z, K y P; `marksUpper`) llevan la
  flecha hueca de la tecla Mayús junto a su número de posición, en tinta suave y sin color; elegida por el dueño entre
  tres (raya sobre la letra o "MAY" arriba). Dibujada con `CustomPaint` (la mono no trae el carácter), crece con la letra
  y no cambia el alto de la celda. El lector ya decía "mayúscula". Galería: la de 24 lleva P, O, S y W junto a k y x.

- **PAN-13, lector de pantalla en cada pantalla del recorrido (2026-12-02)**: `RevisionLetraYTemas.revisar` pasa en claro y
  en oscuro las guías de Flutter (`integration_test/support/accesibilidad.dart`): cada toque con etiqueta
  (`labeledTapTargetGuideline`, un botón de solo icono sin `tooltip` cae), 48 × 48 en Android (la guía de Android sin lo
  que la lista deja cortado a medias) y contraste AA (`textContrastGuideline`, solo Android: en Windows su captura sale sin
  el texto). Las fallas se juntan y `terminar()` las dice todas al final (`letra_200_test`, `tableta_test`,
  `migracion_v1_test`). `revisarOrdenDeLectura` comprueba con `simulatedAccessibilityTraversal` que el desbloqueo se lee
  nombre, Windows Hello o biometría, "o escribe tu contraseña", campo, botón y "¿Olvidaste...?". Encontró en Windows que
  `AccessLayout` envolvía las pantallas de acceso en `PaperCard`, cuyo `Semantics(container: true)` juntaba todos los
  textos en un bloque (se leía "o escribe tu contraseña" antes que Windows Hello): ahora un `Padding`, igual a la vista.
  Sin E2E aparte: el mismo recorrido de letra_200, así cada pantalla nueva entra en las dos revisiones.

- **PAN-12, letra al 200 % en todas las pantallas (2026-12-02)**: `letra_200_test` suma el árbol de carpetas, la bóveda
  dentro de una carpeta y su hoja, el formulario nuevo y con su error, Seguridad, Sincronización, crear respaldo, importar
  y archivos seguros (`_restoDePantallas`), en claro y oscuro, es y en. Encontró y se arregló: la cabecera de la bóveda
  (búsqueda, filtros, ruta de la carpeta, aviso) pasaba del alto en un celular chico y ahora se desliza sola sin dejar la
  lista con menos de la mitad; el formulario era una `ListView` perezosa y "Crear" no validaba el título si quedaba fuera
  de lo construido (ahora `SingleChildScrollView` + `Column`). Las E2E que buscan la lista de la bóveda toman el último
  `Scrollable` vertical.

- **DIS-19, más contraste cuando el sistema lo pide (2026-12-02)**: `AppPalette.lightHighContrast` y `darkHighContrast`, la
  misma paleta con `inkSoft` e `inkFaint` a 7:1 (AAA) sobre todos los fondos (claro `#4A4E55` y `#4C5056`; oscuro `#AFB2B8`
  y `#ADB0B6`) y los bordes un paso más fuertes: `ruleStrong` (contorno de controles) de 1,4 a 3:1 (WCAG 1.4.11), `rule` y
  `ruleSoft` también. No es otro tema: `AppTheme.light/dark(highContrast: true)` va en `MaterialApp.highContrastTheme` y
  `highContrastDarkTheme` (`app.dart`, en los tres modos), que Flutter usa solo con `MediaQuery.highContrast` ("Texto de alto
  contraste" en Android, temas de contraste en Windows). `guardia_contraste.dart` revisa las cuatro paletas y suma los
  mínimos de más contraste: 188 pares (antes 82); roja con los tonos de antes. Galería: "Más contraste" en la barra de arriba
  y la sección "Más contraste", normal y con más contraste lado a lado.
- **DIS-20, `ErrorNote` en el kit (2026-12-02)**: `kit/error_note.dart`, para lo que falló y se puede volver a intentar
  (sincronización, importación, consulta de filtraciones). Título con qué pasó en palabras simples, mensaje con qué hacer y,
  con `onRetry`, "Volver a intentar" (`retryLabel`) que se queda ocupado mientras corre el intento (`FutureOr`). Es un
  `Notice` con su raya al margen, sin caja; ámbar por defecto (un intento fallido no es grave ni irreversible, ADR-0013),
  `SafetyTone.breach` solo si lo es. `Notice.announce` (nuevo, opcional) decide si el lector lo anuncia al aparecer; si es
  `null`, como antes (solo una brecha); `ErrorNote` lo pide siempre. Galería: "Algo falló", con los tres casos y uno sin
  botón.
- **DIS-17, contraseña en grande (2026-12-02)**: `showSecretLarge` (en la hoja de DIS-10) y `SecretLarge` (en línea, para el
  panel del escritorio), en `kit/secret_large.dart`. Cada carácter en `headlineLarge` mono con su número debajo y una línea
  fina de renglón; todos comparten renglón base, así una minúscula se ve más baja que la mayúscula de al lado. Grupos de 4
  como al revelar (DIS-18), cada grupo un `Wrap` que no se parte si cabe. Peso por tipo (`SecretCharKind`), el espacio
  dibujado con `Icons.space_bar`. El lector dice posición, tipo y carácter ("4, mayúscula Q") con los nombres de
  `SecretCharNames`, que el llamador trae traducidos. Galería: "Contraseña en grande", con la hoja de 24 y de 64 y la pieza en
  línea. Falta que C ponga "Ver en grande" en el detalle (B.md §Necesita).
- **DIS-18, secreto revelado en grupos de 4 (2026-12-02)**: `secretSpans` (y con él `SecretText` y `SecretTextController`,
  que usan el formulario, el detalle, el desbloqueo y la recuperación) deja un hueco de 0,35 eme tras cada cuarto carácter.
  El hueco es `letterSpacing` del último carácter del grupo, no un carácter: copiar, seleccionar y el lector de pantalla dan
  el secreto tal cual, y en el campo editable el cursor no se descuadra. Crece con la letra del sistema (`textScaler`, porque
  `letterSpacing` no escala solo). Una frase con espacios no se agrupa. `SecretCharKind` reúne el peso por tipo de carácter
  y `secretGroupSize` el tamaño del grupo. Galería: "Secreto en grupos de 4", con 24, 64, una frase y un campo para pegar lo
  copiado y comprobar que sale igual. Arreglo el mismo día: `SecretText` revelado pone un grupo por pieza de un `Wrap`
  dentro de un `SelectionArea` (al 200 % en 360 de ancho el párrafo partía grupos): el renglón corta solo entre grupos, la
  selección une las piezas sin separador y el lector lee el secreto de una vez (`Semantics(label:)`). El campo editable
  conserva el hueco dibujado.
- **PLA-15, APK "SoloKey develop" aparte (2026-11-30)**: `.\tool\build.ps1 -Develop` exporta `SOLOKEY_DEVELOP=1` y
  `build.gradle.kts` pone `applicationIdSuffix = ".develop"` y el nombre "SoloKey develop" (`manifestPlaceholders`, el
  manifiesto usa `${appLabel}` en la app y en el servicio de autofill). Sale `build\podman\SoloKey-develop.apk`, firmado con
  `firmar` como el release: se instala junto a la app publicada, con su propia bóveda, sin tocarla. Sin la variable, todo
  igual que antes.
- **SEG-3, repaso del modelo de amenazas contra la v2 (2026-11-30)**: cada fila de `docs/seguridad/AMENAZAS_V2.md` tiene
  ahora el estado en la v2 (`develop` en `db71707`) y su prueba (`cargo test`, E2E o fuzz), o ✗/◐ con su hallazgo. Seis
  hallazgos nuevos en `SEGURIDAD.md`: SEC-013 (la clave sale a Dart en la biometría, el autofill y el desbloqueo remoto, este
  en base64 por un `Stream`), SEC-014 (tipos de Rust con secretos derivan `Debug`; sin `mlock`), SEC-015 (contador de
  intentos en Dart y con la hora del sistema), SEC-016 (la copia de la v1 tras migrar se queda sin aviso y la abre el código
  de recuperación viejo), SEC-017 (Android 12+ transfiere los datos de equipo a equipo: falta `dataExtractionRules`) y
  SEC-018 (Windows sin `WDA_EXCLUDEFROMCAPTURE`). Siguen abiertos SEC-007, 010 y 011. Sin cambios de código.

- **PAN-19, sincronizar entre celulares sin la PC (2026-11-30)**: en el celular, Sincronización ofrece "Escanear QR" y
  "Mostrar mi QR"; con el segundo hace de anfitrión (el servidor de PLA-13) solo mientras la pantalla está abierta y lo
  cierra al salir (`stopServer`). La pantalla escucha `serverEvents` y `clientEvents` a la vez (un celular puede ser cliente de
  la PC y anfitrión de otro celular) y "Sincronizar ahora" pide la ronda a quien toque. El saludo del canal suma `kind`
  (`computer` o `phone`; sin él, computadora) y se guarda con el anfitrión: la fila muestra su nombre (no "Tu computadora") y
  "Desbloquear la computadora" sale solo si es una. Un celular anfitrión **no** deja su clave envuelta (DUK): el desbloqueo
  por WiFi sigue siendo solo de la computadora. `ISyncService.joinedHost()` y `hasHostedPeers()`. 6 textos nuevos en es y en
  (fuera `syncMyComputer` y los tres `syncLinkComputer*`; el de ayuda decía al revés quién escanea). E2E: `vault_e2e_test`
  (`_phoneHostFlow`: muestra su QR, otro celular del núcleo se une y sincroniza, sin desbloqueo, y al salir se cierra). `sync_v2_test` en
  Android (anfitrión celular): sin `remote_unlock_token` y `wifi_unlock` contesta `not_registered` sin soltar la clave.

- **PAN-15, tableta y plegable (2026-11-30)**: `integration_test/tableta_test.dart` (solo Android) pone en el mismo emulador el
  tamaño de una tableta (1280 × 800 y girada) y de un plegable (cerrado, 701 de ancho; abierto, 841) con `tester.view`, con la
  letra al 200 % en claro y oscuro, es y en (`RevisionLetraYTemas`): primer uso, bóveda, detalle junto a la lista, formulario,
  Seguridad, Sincronización y Ajustes, y el paso de un diseño al otro sin perder la sesión. Así lo corre el CI sin otro AVD.
  Arreglo: con el formulario en el panel derecho (escritorio o tableta), el atrás del sistema quitaba la única página del
  router (`currentConfiguration.isNotEmpty`); ahora cierra el panel (`CredentialFormScreen`, `_closePane`).

- **PAN-14, practicar el código de recuperación (2026-11-30)**: `RecoveryPractice` (`vault_access/application/`) guarda
  solo la fecha de la próxima práctica (`recovery_practice_due_at` en el almacén seguro) y la calcula al abrir la bóveda
  (`UnlockVaultUseCase._afterOpen`, con maestra, biometría o desbloqueo remoto); el primer uso y el código nuevo tras migrar
  la ponen a tres meses. El guardia de rutas manda a `/recovery-practice` solo al ir a la bóveda (atajos, autocompletar y
  avisos siguen directo). `RecoveryPracticeScreen`: el código se escribe completo, sin mostrarlo (el núcleo solo comprueba el
  código entero con `vaultCheckRecovery`, no un grupo); si no coincide lo dice (tono de atención) y ofrece "Generar uno
  nuevo", que se guarda con `RecoveryCodeConfirm` como en el primer uso; "Ahora no" (o atrás) lo pide en una semana. 10
  textos en es y en. E2E: `vault_e2e_test` (`_practiceFlow`: código mal, bien, "Ahora no" y uno nuevo que invalida el viejo).

- **Fuera los alias de la v1 de `AppPalette` (2026-11-30, B)**: `primary`, `accent`, `textMuted`, `danger`, `typePassword` y
  los demás (26 nombres) ya no existen; C los había dejado en 0 usos (guardia de colores en 0). `tool/guardia_colores.dart`
  deja de leer esa sección (usar uno ya no compila) y sigue contando colores fijos y radios viejos: roja con un `Colors.red`
  de prueba, verde sin él.

- **DIS-15, sin tarjetas en el kit (2026-11-30, ADR-0014)**: el dueño eligió en la galería, entre cuatro formas, "Título y
  línea". `PaperSection` (nuevo; `SectionHead` para listas armadas por partes): título, línea fina a todo el ancho y el
  contenido sobre el papel; la acción del título baja de renglón si no cabe. `SecretBlock` (nuevo): el código de recuperación
  en Mono, entre dos líneas finas, seleccionable y con copiar a la vista. `Notice` sin caja: raya de 3 px del color del
  estado al margen, icono y texto en tinta. `SettingGroup`, `HealthSummary` y `DetailGroup` sin fondo ni borde (filas con
  separadores suaves; el título de ajustes y `SectionHeader` alineados con el texto de las filas). `PaperCard` deja de pintar
  caja y pasa a ser una `PaperSection` (o el contenido solo) hasta que C la cambie en PAN-16 a 18; luego se borra. Galería:
  sección "Sin tarjetas" con las piezas reales; fuera la sección "Tarjeta". Comprobado en local (prueba desechable,
  ADR-0011): la galería entera recorrida a 400 y 1280 de ancho, claro y oscuro, letra al 200 %, sin errores ni desbordes.

- **DIS-16, Generar dentro del campo de contraseña (2026-11-30, para PAN-17)**: `SecretField` suma `onGenerate` y
  `generateTooltip`: el botón Generar va dentro del campo, junto al ojo y antes de copiar; generar no revela (el ojo sigue
  mandando). `LengthField` (kit, nuevo): deslizador de 8 a 64 para lo común y al lado el número exacto escribible hasta 256;
  si el número pasa del deslizador, este se queda al final; lo que esté fuera de rango no cambia nada y vuelve al valor
  vigente al salir del campo. El dominio ya aceptaba cualquier largo de 4 o más. Galería: sección "Generar dentro del campo".
  Comprobado en local (prueba desechable, ADR-0011): generar llena el campo, 200 escrito deja el deslizador al final, 300 y 3
  se ignoran y Enter vuelve a 200, sin desbordes a 360 y 1280 de ancho con letra al 200 % en claro y oscuro.

- **PLA-14, CI más corto (2026-11-30)**: `tests.yml` no corre si el push o la PR solo tocan `docs/` o `.md` (`paths-ignore`) y
  el `pre-push` tampoco (mira lo que traen los commits; una base que no conoce corre las pruebas). `e2e-android`: caché de
  Gradle (`gradle/actions/setup-gradle`), del NDK de Flutter y del CMake del hook de `cnativeapi`, SDK de Flutter en caché y
  `flutter build apk --target-platform android-x64` (el hook compilaba su C++ para tres ABI). Medido: primer Gradle de 570 a
  176 s y el job de 18,5 a 12,7 y 13,4 min; `e2e-windows` sin caché del SDK (restaurarlo tardaba 105 s y bajarlo, 71), 14 a
  14,8 min (marca el total del CI). Hook probado con entradas simuladas y un `flutter` falso: solo docs no prueba, código sí,
  base desconocida sí, rama nueva con un merge que trae código sí; el hook viejo probaba también lo de solo docs.

- **PLA-13, Android como anfitrión de la sync (2026-11-30, para PAN-19)**: `SyncHostHandler.kt` (canal `com.solokey/sync_host`)
  toma el bloqueo de multicast, el de Wi-Fi (`LOW_LATENCY` en Android 10+) y `FLAG_KEEP_SCREEN_ON` mientras el servidor
  corre; `SyncService.startServer` lo pide en Android y `stopServer` (o el cierre de la actividad) lo suelta. Permisos
  `CHANGE_WIFI_MULTICAST_STATE` y `WAKE_LOCK`: sin el primero, `nsd` rechazaba `startDiscovery` en el celular y el
  descubrimiento por mDNS nunca funcionó en Android. `selectPairingIp` descarta las interfaces de datos móviles (`rmnet`,
  `ccmni`, `clat`, `pdp`), Wi-Fi Direct (`p2p`) y túneles (`tun`): con datos y Wi-Fi, el QR llevaba la IP `10.x` de la
  operadora (visto en un caso temporal: `10.120.33.7` sin el cambio, `192.168.1.4` con él). E2E: `sync_v2_test` comprueba
  en Android los tres bloqueos con el servidor abierto y ninguno al cerrarlo (emulador de Podman: verde; sin `_holdHost(true)`,
  rojo con los tres en false). `tool/build.ps1 -E2e -Pruebas <archivos>` corre solo esos archivos y compila solo x86_64.

- **PAN-11, aviso "que SoloKey no sea tu única copia" (2026-11-30)**: `SingleCopyNotice` (`lib/shared/widgets/`, un `Notice`
  del kit) pide guardar aparte el código de recuperación, las semillas de 2FA y las llaves de recuperación mientras no haya
  auditoría externa; `kExternalAuditPassed` lo apaga en todas partes. Va bajo el código en `RecoveryCodeConfirm` (primer uso
  y la pantalla tras migrar) y al principio de Ajustes, Tus datos. 2 textos nuevos. E2E: `letra_200_test` lo busca en el
  paso del código y revisa Ajustes al 200 % en claro y oscuro, es y en (antes no se revisaba); `migracion_v1_test` lo busca
  tras migrar. `vault_e2e_test`: `_type` reintenta una vez con el foco limpio si el campo no tomó lo escrito
  (pasó en local con el grupo del código; lo escribe en el log) y espera a que se vaya el primer uso en vez de exigirlo al instante.
  Corrección a la entrada de abajo: en Windows la ventana de prueba no reporta su ciclo de vida (queda nulo), así que
  `_resumeIfAway` solo actúa con un estado real y la causa del Ctrl+/ intermitente sigue sin confirmar.
- **Sin alias de la v1 en las pantallas (pedido de B, 2026-11-30)**: ordenar la bóveda y el QR del TOTP abren la hoja del kit
  (`showPaperSheet`) en vez de una `showModalBottomSheet` a mano; se borran `credential_card.dart` y
  `password_generator_widget.dart` (código muerto, los últimos que usaban los alias) con su prueba de widget. La guardia de
  colores queda en 0. E2E: `vault_e2e_test` ordena por la hoja y abre el QR (pide Windows Hello antes); `_press` devuelve el
  foco a la ventana si el sistema se lo quitó (otra ventana encima dejaba las teclas sin destino y Ctrl+/ fallaba a veces).
- **La migración de la v1 se ve y pide el código nuevo (pedido de A, 2026-11-30)**: al desbloquear una v1, el botón dice
  "Actualizando tu bóveda" (`UnlockVaultUseCase.willMigrate`, que lee `VaultStore.needsMigration`; la biometría se esconde
  porque no puede migrar). Si la migración falla con la maestra correcta, `VaultMigrationFailedException` y
  `VaultErrorKind.migrationFailed`: "No se pudo actualizar; tu bóveda anterior sigue intacta". Al entrar, si la v1 tenía
  código (`recovery_reset_needed`), `RecoveryUpdateScreen` (`/recovery-update`): "Tu bóveda se actualizó", el código nuevo una
  vez y la confirmación de un grupo, como el primer uso (`RecoveryCodeConfirm`, ahora compartido con `setup_screen.dart`).
  No se salta: `VaultStore.recoveryUpdatePending` se lee al abrir y el guardia de rutas manda ahí cualquier ruta (atajos y
  notificaciones incluidos) hasta confirmarlo; luego borra la marca. 4 textos nuevos. E2E: `migracion_v1_test` ahora
  desbloquea por la pantalla (v1 ilegible con el aviso y la v1 intacta, maestra incorrecta, el botón, el código nuevo que
  no se salta, el grupo equivocado y el correcto, el código que sirve, reabrir sin volver a pedirlo) y revisa las dos
  pantallas al 200 %, en claro y oscuro, es y en.
- **Escritorio con la barra del celular, el teclado entero y Quick-Fill en la paleta (PAN-9, 2026-11-30)**:
  `desktop_main_layout.dart` reescrito con el kit: barra lateral con `NavItem` (Bóveda con el árbol de carpetas, Seguridad con
  su cuenta, Sincronización con su estado en un segundo renglón; Ajustes y Bloquear abajo, Bloquear sin rojo), `SoloKeyMark`,
  se pliega a solo iconos y lo recuerda; se ensancha con la letra grande. Archivos seguros sale de la barra (pestaña 6; vive en
  Ajustes, como en el celular; una última pestaña 2 o 6 guardada vuelve a la bóveda). El teclado pasa de `CallbackShortcuts` a
  un `Focus.onKeyEvent` con todos los `AppShortcut` y nuevos `copyUsername` (Ctrl+B), `copyPassword` (Ctrl+C), `search`
  (Ctrl+F) y `shortcutsHelp` (Ctrl+/, también con Mayús por el teclado español y la "/" numérica), todos cambiables en
  Ajustes. Copiar no le roba Ctrl+C a un campo: solo actúa sin campo con foco o en la búsqueda sin texto marcado. ↑ ↓ recorren
  `vaultShownProvider` (lo que la lista muestra, en su orden; la fila se lleva a la vista) y Esc cierra el detalle. Si un
  campo suelta el foco, vuelve al nodo del teclado (`_refocus`), para que los atajos sigan oyéndose. Ctrl+K
  (`command_palette.dart`): `credentialCommands` con "Copiar usuario" y "Copiar contraseña" (o código, o clave) a la vista
  en la fila resaltada, Enter abre; acciones a cada pestaña, Archivos seguros, la hoja de atajos (`showShortcutsSheet`) y
  Bloquear. Quick-Fill (`quick_fill_screen.dart`) es la misma paleta ya escribiendo: Enter copia la contraseña (pide Windows
  Hello, como en la lista; antes copiaba directo) y Ctrl+B el usuario; Esc vuelve. Kit (de B, sin sesión abierta):
  `NavItem.status` y `NavItem.compact`, `CommandItem.actions` con `CommandAction`, y la leyenda de teclas de `CommandPanel` baja de renglón al 200 % en vez de salirse. Quick-Fill cierra con Esc por `CallbackShortcuts` (el `DismissIntent` de la app lo toma antes el campo). Se borran `desktop_main_layout_test`,
  `quick_fill_screen_test` y las dos `command_palette_test`; fuera de los ARB 18 textos `desktop*` y `quickFill*` sin uso. Cobertura de Dart: a 11,9 (lo medido; la prueba del
  escritorio pintaba la bóveda entera).
  E2E: `vault_e2e_test` (barra, Ctrl+F, flechas, Esc, Ctrl+B, Ctrl+C con texto marcado, Ctrl+/, Ctrl+K copiar y abrir,
  Quick-Fill, plegar y Bloquear) y `letra_200_test` (paleta, hoja de atajos, barra plegada y Quick-Fill al 200 %, claro y
  oscuro, es y en).
- **Fuzz de los parsers de A y el CI compila los objetivos (SEG-2, cierre, 2026-11-30)**: los doce objetivos de
  `rust/solokey-core/fuzz`, 180 s cada uno, verdes, con los nuevos de A (`importar_csv`, `importar_otpauth`, `totp_campo`,
  `respaldo_cabecera` y `respaldo_contenido`). `respaldo_cabecera` no compilaba desde NUC-10 (`BackupFormat` sumó `Csv` y
  `Otpauth`): ahora afirma que `parse_header` nunca los devuelve, y suma de semilla los dos respaldos reales de la v1
  (`vectores/v1/respaldos`). El job `rust` de `tests.yml` corre `cargo check` de los objetivos para que no se vuelvan a
  romper sin que nadie lo vea.
- **Ajustes, respaldo, importar, archivos seguros y autocompletar con el kit (PAN-8, 2026-11-30)**: `SettingsView`
  (`settings/presentation/settings_screen.dart`) es una lista por intención: Acceso y bloqueo, Tus datos, Entre equipos,
  Apariencia, Windows o Android, Acerca de y Zona peligrosa al final; cada fila muestra su valor y abre una hoja con las
  opciones y una marca en la actual (sin deslizadores; los valores de la v1 fuera de la lista se conservan). Borrar tras N
  intentos pide confirmación roja. Los atajos se cambian en una hoja que captura la tecla (con modificador, avisa si choca).
  "Crear respaldo" (`/backup`, `vault_transfer/presentation/backup_flow_screen.dart`) e "Importar" (`/import`,
  `import_flow_screen.dart`) son flujos cortos de tres pasos sobre `TransferFlowScaffold` (`transfer_flow.dart`): qué entra
  (todo o carpetas), la contraseña dos veces y listo; para importar, de dónde (respaldo con su contraseña, CSV de otra app o
  enlaces de autenticador), qué entra (tipos, carpetas, lo repetido, sumar o reemplazar con confirmación) y listo, diciendo
  cuántas entradas no se entendieron (`DecryptedBackup.skipped`, también en CSV y `otpauth://`). `VaultExportService` lanza
  `TransferFailure` con `TransferError` y los textos salen del ARB (`transferErr*`; se va `_message` en español fijo);
  `ImportResult` pierde `success` y `message`. Archivos seguros es una lista con Abrir (imágenes), Guardar copia, Editar
  (renombrar, nota, mover, favorito) y Borrar a la vista; abrir, guardar y borrar piden huella o Windows Hello. Autocompletar
  de Android sin degradado: estado, tres pasos y el botón a los ajustes. Se quita la pantalla de passkeys (viven en la
  bóveda; Ajustes lo dice en una línea) y la ruta `/transfer`. Se borran `passkeys_screen.dart`, `transfer_screen.dart`,
  `widgets/export_tree.dart` y las pruebas `settings_screen_test`, `transfer_screen_test`, `secure_files_screen_test`,
  `autofill_onboarding_screen_test` y `passkeys_screen_test`; `fake_file_picker.dart` pasa a `integration_test/support/`.
  Sin uso, fuera de los ARB: `formTotpNonStandard`, `passkeys*`, `settingsExportImport*` y casi todos los `transfer*`.
  E2E: `vault_e2e_test` (Ajustes: bloqueo automático por la hoja, borrar tras intentos con confirmación; respaldo creado y
  vuelto a importar sin duplicar, contraseña equivocada, CSV con una fila ilegible; archivos seguros: agregar, abrir,
  guardar copia, renombrar y borrar contando cada huella). `migracion_v1_test` usa `TransferFailure`. Cobertura de Dart: a
  24,3 (lo medido; excepción del dueño de `PRUEBAS.md`, por las cinco pruebas de widgets borradas).
- **Escaneo de ramas (PLA-8, 2026-11-30)**: `tool\escaneo-ramas.ps1`, solo lectura salvo `-Limpiar`. Cuenta los worktrees y
  las ramas locales y de `origin` cuya punta entró a `develop` con un merge `--no-ff` (ancestro de `origin/develop` y fuera de
  su línea de primeros padres: una rama recién creada no cuenta), las carpetas `..\SoloKey-*` que ya no son worktree y las
  ramas de `origin` sin merge ni PR de más de `-Dias` (7). Nunca toca `main`, `develop`, `HEAD` ni ramas con PR abierta; si
  `gh pr list` falla, sale con 1. `-Limpiar` borra solo lo mergeado (worktrees con `tool\quitar-worktree.ps1`, ramas de
  `origin` en un solo push). El `pre-push` ya no corre las pruebas en un push que solo borra ramas. Salida 0/2/1.
- **Dependabot (PLA-7, 2026-11-30)**: alertas de vulnerabilidades encendidas en el repo (`vulnerability-alerts`); las *security
  updates* automáticas siguen apagadas (abren PR contra `main`). `.github/dependabot.yml`: `pub` y `github-actions` en `/`,
  contra `develop`, los lunes, minor y patch agrupados, `cooldown` de 7 días (14 los mayores), prefijo `chore`. Dependabot
  lee el archivo de la rama por defecto (`main`): las PR de versiones empiezan cuando el dueño publique; las alertas ya van.
- **Sincronización con el kit (PAN-7, 2026-11-29)**: `SyncScreen` (`sync/presentation/sync_screen.dart`) en celular (ruta
  `/sync`) y escritorio (sección de la barra lateral), con lo que decidió el dueño: arriba con quién está vinculado, la última
  vez y "Sincronizar ahora"; debajo una fila por dispositivo con su estado (Conectado, Sincronizando, Al día) y lo último que
  se sincronizó en una fila ("Hace 5 min: 2 nuevas, 1 cambiada") que abre una hoja con los nombres y las rondas anteriores;
  al final vincular (QR en la computadora, escanear en el celular) y "Quitar vínculo" con confirmación. Sin vínculo, la
  pantalla es vincular. El QR muestra "Caduca en m:ss"; al caducar o usarse se apaga y queda "QR nuevo" a la vista, nada se
  renueva solo (`kPairingTokenLife`, ahora público en `pairing_payload.dart`). El papel lo decide el sistema, no el ancho:
  un celular nunca hace de servidor. Un equipo que estaba vinculado con la v1 ve "Vuelve a vincular tus equipos"
  (`ISyncService.hasV1Pairing`). Los avisos de versión salen del ARB: el servicio manda códigos (`kPeerV1Error`,
  `kPeerOtherError`) y la respuesta a un celular v1 sale en su idioma (`peerV2Reply`). `PairingNotifier` guarda el motivo
  del fallo como enum (`PairingError`) y la caducidad del QR. Textos `sync*` rehechos en es y en (sin jerga ni E2EE). Se
  borran `pairing_screen.dart`, `widgets/sync_summary_card.dart`, `pairing_notifier_test`, `pairing_screen_test`,
  `sync_summary_card_test` y `test/support/fake_sync_service.dart`. Los pares crudos de las E2E pasan a
  `integration_test/support/sync_peers.dart` (`SyncPeer`, `RawDesktop`, `peerVault`), que usan `sync_v2_test` y
  `vault_e2e_test`. E2E: `vault_e2e_test` (Windows: QR con cuenta atrás, un celular lo usa y se apaga, ronda, hoja del
  historial, pedir sync, QR nuevo; Android: QR que no es de SoloKey, vincular con una computadora, ronda, hoja; los dos,
  quitar el vínculo). Cobertura de Dart: a 36,8 (lo medido, 36,82; excepción del dueño de `PRUEBAS.md`, por las tres
  pruebas de widgets borradas).
- **Seguridad con el kit (PAN-6, 2026-11-29)**: la pestaña Seguridad (celular) y la sección de la barra lateral (escritorio)
  abren en `SecurityView` (`security/security_view.dart`), con lo que decidió el dueño: arriba el `HealthSummary` de DIS-12
  (puntaje, frase y conteos Comprometidas, Débiles, Repetidas, Por cambiar y Sanas); un conteo filtra la lista
  (`securityFilterProvider`, "Ver todas" lo quita) y la lista va por estado, lo más grave primero, con una `CredentialRow`
  por credencial y una pastilla con el motivo; un toque abre el detalle (en escritorio, en el panel de la bóveda). Abajo la
  búsqueda de filtraciones en línea (HIBP, opcional, apagada de fábrica) y "Herramientas" (generador en una hoja, archivos
  seguros y recuperación, hasta que PAN-8 los lleve a Ajustes). El aviso agrupado de rotación
  (`NotificationNavigation.openRotation`) abre Seguridad filtrada en "Por cambiar", en frío y en caliente, en celular y
  escritorio. Se borran `security_audit_screen.dart` (con su `.g.dart` y la ruta `/security-audit`), `security_hub_view.dart`
  y `security_audit_screen_test`. E2E: `vault_e2e_test` (conteos, filtro, motivo, detalle, HIBP apagado y el aviso de
  rotación filtrado). Con datos de prueba aislados (`SOLOKEY_DATA_DIR`, nunca en release) Android ya no pide el permiso de
  notificaciones: el diálogo del sistema tapaba la app y la E2E se quedaba esperando si `flutter test` reinstalaba sin `-g`.
  Cobertura de Dart: a 41,3 (lo medido al juntarse con NUC-8 a 10 en `develop`, 41,38; excepción del dueño de
  `PRUEBAS.md`, por la prueba de widgets borrada).
- **Carpetas dentro de la bóveda con el kit (PAN-5, 2026-11-29)**: las carpetas son un filtro de la bóveda en celular y
  escritorio (DEC-7), con lo que decidió el dueño. "Administrar carpeta", junto a la ruta, abre una hoja
  (`showFolderManageSheet` con `showPaperActions` de DIS-10) con renombrar, nueva subcarpeta, favorita y borrar a la vista;
  borrar pregunta a dónde pasa lo de adentro (la carpeta de arriba o la bóveda) y nunca borra credenciales. El selector de
  carpeta (`folder_picker.dart`, `showFolderPicker`) es una hoja del kit con el árbol entero abierto y "Nueva carpeta", y lo
  usan el filtro, el formulario y "Mover". En la bóveda, la pastilla "Elegir" marca varias filas y las mueve juntas
  (`moveManyToFolder`, un solo refresco). En Windows se quita la pestaña Carpetas: el árbol vive en la barra lateral bajo
  "Bóveda" (`SidebarFolders`), un clic filtra y soltar una fila arrastrada la mueve (sobre "Bóveda", la saca de su carpeta);
  Ctrl+K "Nueva carpeta" deja la bóveda filtrada por ella. Una credencial nueva entra en la carpeta que filtra la bóveda.
  Las carpetas van en tinta, sin elegir color (Tinta y papel, ADR-0013). Se borran `folder_screen.dart` y su ruta
  `/folders/:id`, `folder_tree.dart`, `folder_breadcrumbs.dart`, `folder_options_sheet.dart`, `folder_picker_sheet.dart`,
  `desktopSelectedFolderIdProvider` y sus pruebas de widgets (`folder_actions_test`, `folder_editor_test`,
  `folder_screen_test`, `folder_tree_widget_test` y el caso de la pestaña en `desktop_main_layout_test`). E2E:
  `vault_e2e_test` (crear desde el selector, administrar, elegir varias y moverlas, en Windows filtrar y arrastrar desde
  la barra lateral, y borrar sin perder nada). Se arregla el rojo de `e2e-android` desde PAN-4 (línea 383, "ana"): en la
  pantalla de 320x640 del emulador del CI la fila nueva queda abajo y la lista perezosa no la construye; `_waitInList` baja la
  lista hasta verla. La edición y los nombres de carpeta se escriben con `_typeAndSubmit` (toca el campo y envía desde él: el
  teclado de Android devuelve el texto viejo si el campo pierde el foco). Verde en un AVD nuevo de Android 14 como el del CI.
  Cobertura de Dart: de 46,5 a 45,1 (lo medido, 45,17; excepción del dueño de `PRUEBAS.md`, por las pruebas de widgets borradas).
- **Importar de otro gestor en el núcleo (NUC-10, 2026-11-29)**: `rust/solokey-core/src/importer.rs` y `api/backup.rs`
  (`import_open(bytes, ImportSource::{Csv, Otpauth})`) leen el archivo en bytes y lo dejan en el mismo `OpenedBackup` que un
  `.skvault`: misma vista previa con duplicados (`DecryptedBackup.items`, ya sin la lista de la bóveda) y mismo `backup_import`;
  las credenciales no vuelven a Dart. CSV de RFC 4180 (comillas, `""`, saltos dentro de comillas, BOM) con los alias de la v1
  más Bitwarden (`favorite`, `type=note` a nota segura, `fields` a campos secretos) y Firefox (título del host del sitio).
  `otpauth://`: los enlaces del texto, con `issuer` y etiqueta. Límites: archivo de 16 MiB (`TooLarge`), fila de 256 KiB,
  64 columnas y campo de 64 KiB (la fila que se pasa cuenta en `skipped`); el enlace, el del campo TOTP. Arregla tres pérdidas
  de la v1: el TOTP de un login con contraseña (Bitwarden) se tiraba y ahora queda como campo secreto `TOTP`; un enlace con
  SHA-256, 7 u 8 dígitos o periodo distinto guardaba solo la semilla y ahora guarda el enlace entero (lo lee
  `totp::parse_field`, NUC-8); los HOTP entraban como TOTP con códigos falsos y ahora no entran. `otpauth-migration://` solo:
  `FailureCode.unsupported`. El formulario lee el QR o el enlace pegado con `otpauth_parse` (síncrona) y deja de avisar de
  "configuración poco común" (el código ya coincide). Las carpetas de Bitwarden no se traen (como en la v1). Fuzz:
  `importar_csv` y `importar_otpauth`. Fuera `csv_import_service.dart`, `otpauth_import_service.dart`, `domain/otpauth.dart`, sus
  tres pruebas Dart y la prueba de widget que armaba un respaldo en Dart (ADR-0011); el piso de cobertura baja de 45,8 a 44,2
  (lo medido, 44,24; excepción de `PRUEBAS.md`) y, junto con PAN-5 en develop, a 42,7 (lo medido, 42,74).
- **Llaves SSH en el núcleo (NUC-9, 2026-11-29)**: `rust/solokey-core/src/ssh.rs` y `api/ssh.rs` (`ssh_generate_ed25519(comment)`)
  con `ed25519-dalek` 2.2: semilla de 32 bytes del azar del sistema en `Zeroizing`, pública `ssh-ed25519 <base64>` y privada
  OpenSSH sin cifrar (`openssh-key-v1`, `none`, `checkint` repetido, semilla‖pública, comentario de hasta 255 bytes y relleno
  1, 2, 3... a múltiplo de 8, base64 en líneas de 70), el mismo formato que escribía la v1. `SshKeyGeneratorService` solo llama
  al núcleo. Pruebas: TEST 1 y 2 de RFC 8032 §7.1 (pública y firma), la privada OpenSSH de la llave del TEST 1, que lee
  `ssh-keygen -y` de OpenSSH 9.2 (y firma con ella; en el repo solo su SHA-256 y la pública `vectores/v2/ssh/`, sin llaves
  privadas por decisión del dueño), el relleno con comentarios de 0 a 19 bytes y que cada par es nuevo; la E2E de la
  migración genera un par por la DLL. Fuera el paquete `cryptography`, **la última cripto de Dart**, y su prueba Dart
  (ADR-0011): el piso de cobertura baja de 46,1 a 45,8 (lo medido, 45,82; excepción de `PRUEBAS.md`). La privada sigue
  pasando por el formulario, que la muestra y la guarda como el resto de la credencial.
- **TOTP en el núcleo (NUC-8, 2026-11-29)**: `rust/solokey-core/src/totp.rs` y `api/totp.rs` (`totp_now(vault, id,
  now_ms)`): el núcleo lee el campo del registro y devuelve solo el código, su periodo y los segundos que le quedan; la semilla
  no cruza el puente. HOTP y TOTP (RFC 4226 y 6238) con `hmac` 0.12, `sha1` 0.10 y `sha2` de RustCrypto: SHA-1, SHA-256 y
  SHA-512, 6 a 8 dígitos, periodo de 1 a 300 s; base32 de RFC 4648 como lo aceptaba la v1 (sin `=`, minúsculas, espacios y
  guiones). Lee también el enlace `otpauth://totp/...` guardado entero en el campo (así lo dejaba la importación CSV de la v1
  cuando el archivo lo traía) con su algoritmo, dígitos y periodo: en la v1 salía "inválido"; el QR de exportar lo da tal
  cual. Sin código: lo que no es TOTP, el de doble cifrado, las lápidas y una semilla que no es base32. `VaultStore.totpNow(id)`;
  la lista, la tarjeta y el detalle lo piden cada segundo. Pruebas: apéndice D de RFC 4226, apéndice B de RFC 6238, lo que daba
  el paquete `otp` 3.2.0 de la v1 y los casos del registro; fuzz `totp_campo`; la E2E de la migración pide el código del TOTP
  de los vectores. Fuera el paquete `otp` (y `base32`) y las pruebas de widget del TOTP de `credential_card_test.dart`
  (ADR-0011): el piso de cobertura baja de 46,5 a 46,1 (lo medido, 46,16; excepción de `PRUEBAS.md`). `Credential.password`
  sigue llegando a Dart con el resto de la credencial (SEC-007 ◐).
- **Guardia de contraste (DIS-14, 2026-11-29)**: `tool/guardia_contraste.dart` lee los tonos de `lib/theme/app_palette.dart`
  (claro y oscuro) y calcula el contraste WCAG de 82 pares: los tres niveles de tinta sobre las cuatro superficies, cada estado
  sobre las superficies y su fondo, tinta sobre los fondos de aviso, la letra de cada color lleno y el foco (3:1). Sale en rojo
  si uno baja de AA (4,5:1); `--tabla` los imprime todos. Corre en el pre-commit y en el CI, junto a la guardia de colores.
  Encontró uno: `inkFaint` claro sobre `inset` daba 4,34:1; pasa de `#6B7078` a `#676C74` (4,60 sobre `inset`, 4,89 sobre
  `paper`).
- **Paleta de comandos del kit (DIS-13, 2026-11-29)**: `lib/shared/widgets/kit/command_panel.dart`, **solo la presentación**:
  `showCommandPanel` la abre arriba y al centro (ancho máximo 640, sobre el velo, sin animación con "reducir movimiento") y
  `CommandPanel` dibuja el campo, los `CommandGroup` (con `limit`) de `CommandItem` (icono, nombre, detalle, atajo en `KeyHint`
  y palabras clave ocultas) y una leyenda de teclas al pie (↑ ↓, Enter, Esc, con sus textos por parámetro). Filtra sola por
  nombre, detalle y palabras clave **sin importar mayúsculas ni acentos** (`foldForSearch`: "contrasena" encuentra
  "Contraseña") y marca la coincidencia **con peso, no con color** (`matchSpan`); con `filter: false` filtra quien la usa, con
  `onQueryChanged`. Teclado: flechas con `CallbackShortcuts` (la fila activa queda a la vista) y Enter por `onSubmitted`; el
  ratón también resalta. La paleta no se cierra sola: `onRun` decide. Hoja `raised`, borde fino y sombra de lo que flota (fuera
  del recorte). En la galería, abierta y tal cual. Sin pruebas Dart (ADR-0011): el piso de cobertura baja de 47,2 a 46,5 (lo
  medido, 46,56; excepción de `PRUEBAS.md`).
- **Respaldo `.skvault` en el núcleo (NUC-7, 2026-11-29)**: `rust/solokey-core/src/backup.rs` y `api/backup.rs`
  (`backup_export`, `backup_open`, `backup_import`; lo descifrado queda en `OpenedBackup`, opaco, hasta `close`). Escribe
  **SKVE3**: magia, KDF `1`, memoria/pasadas/hilos `u32` LE y sal de 32 como AAD del AES-GCM; parámetros acotados al leer (piso
  64 MiB y 3, techo de SEC-012) y 64 MiB como máximo; contenido `{"formato":3,…}` con el `data` de los registros. Lee SKVE2 de
  la v1 y SKVE1 y VGVAULT1 con la clave de la v1, que la migración ahora guarda en el registro interno `_core_v1_key` (tipo
  `_core`: fuera de `list`/`get`, `put` y `remove` lo rechazan, la sync no lo manda y `clear` lo conserva); sin ella,
  `FailureCode.legacyBackup`. Convierte el `Credential.toJson` de la v1 (fechas ISO-8601 sin zona con el desfase local) al
  registro de la v2, descarta ids internos y entradas rotas (`skipped`). Importar va en una transacción con foto en el historial
  (10 últimas) y lápidas al reemplazar; repetidos por id o SHA-256 de título y usuario. `VaultExportService` pasa solo bytes y
  la vista previa (`DecryptedBackup.items`, `folderNames`, `close`); CSV y `otpauth://` siguen en Dart hasta NUC-10 (hecho).
  Vectores `vectores/v1/respaldos/` (SKVE1, VGVAULT1, generados en Podman por `tool/vectores_v1/respaldos_viejos.ps1`) y
  `vectores/v2/respaldo.skvault` (SKVE3); `verificar.ps1` los relee en Python. Fuzz `respaldo_cabecera` y `respaldo_contenido`.
  La E2E `migracion_v1_test.dart` abre los tres formatos de la v1 por la app y hace ida y vuelta de un SKVE3. Fuera
  `test/core/vault_export_service_test.dart` (ADR-0011); piso de cobertura Dart de 48,1 a 47,2 por eso (excepción de `PRUEBAS.md`). `rust/puente.ps1` fija `cargo-expand` 1.0.127 (la última pide rustc
  1.96).
- **Resumen de salud del kit (DIS-12, 2026-11-29)**: `lib/shared/widgets/kit/health_summary.dart`. `HealthSummary`: el puntaje
  en el `ScoreRing` de siempre (72, con su texto para el lector), el título, una frase de qué hacer y una nota de cuándo se
  revisó; debajo, un `HealthCount` por estado (comprometidas, débiles, repetidas, sanas) que se toca para filtrar (el vigente con
  borde de tinta de 2). **El color solo si hay algo que decir**: un conteo en cero va en la hoja con su icono en tinta suave; los
  números van en tinta y monoespaciados, el icono dice el estado. Liso, sin degradados; con la letra al 150 % o más la frase baja
  bajo el anillo y los conteos se acomodan en renglones. En la galería, con problemas y todo en orden. Sin pruebas Dart (ADR-0011): el piso de cobertura baja de 48,4 a 48,1
  (lo medido, 48,15; excepción de `PRUEBAS.md`).
- **Filas de ajustes del kit (DIS-11, 2026-11-29)**: `lib/shared/widgets/kit/setting_rows.dart`, con **el valor de hoy siempre a
  la vista**. `SettingGroup` (encabezado, hoja con separadores finos y nota al pie), `SettingToggle` (toda la fila cambia el
  interruptor; `MergeSemantics` para el lector), `SettingOptions<T>` (2 a 4 opciones como `FilterPill`), `SettingChoice<T>`
  (muestra la vigente y abre `showPaperActions` con una palomita en la de hoy) y `SettingLink` (a otra pantalla, con resumen y
  la variante destructiva en rojo). Toque de 56; deshabilitada en `inkGhost`; con la letra al 150 % o más el valor baja bajo el
  nombre en vez de apretarlo. En la galería, una pantalla de ajustes de ejemplo. Sin pruebas Dart (ADR-0011): el piso de cobertura
  baja de 48,9 a 48,4 (lo medido, 48,41), con la excepción de `PRUEBAS.md` que el dueño amplió a B el 2026-11-29.
- **Formulario de crear y editar con el kit (PAN-4, 2026-11-29)**: `credential_form_screen.dart` reescrito (de 1880 a unas
  1000 líneas) en celular y en el panel derecho del escritorio, con lo que decidió el dueño: el tipo en pastillas
  (`FilterPill`) arriba, empieza en Contraseña y al editar queda fijo (ya no se ofrece Passkey al crear: guardarla tronaba);
  el generador bajo la contraseña (`PasswordGeneratorPanel`: "Generar" la llena al instante, el largo y los tipos de letra a la
  vista, y cambiar una opción vuelve a generar si el campo sigue con lo generado; la fuerza con `PasswordStrengthIndicator`);
  el autenticador con sus botones a la vista (cámara en el celular, leer de la pantalla en Windows por el canal
  `solokey/screen_clip` de PLA-10, pegar enlace) y la clave debajo; campos propios, cifrado doble y recordatorio de cambio
  plegados en "Más opciones" (se abre solo si algo de ahí está en uso o falla al validar). Los campos propios se editan en
  línea, sin diálogo; carpeta (con su ruta) y favorita como pastillas; guardar fijo abajo; duplicado y descartar con
  `showPaperConfirm`. Arreglado: editar una clave de API perdía el servicio y la dirección (se leían de campos propios que
  ya no se escriben), y editar una passkey ignoraba el título, las notas, la carpeta y la favorita. El escáner de QR
  (`qr_scanner_screen.dart`, también del emparejamiento) usa `PaperTopBar` y sus textos salen de l10n. Se borran
  `form_section`, `save_button`, `type_selector_premium`, `password_row_widget`, `password_strength_meter`,
  `favorite_toggle`, `ssh_key_fields_section` y `totp_fields_section`, con sus pruebas Dart (`credential_form_save_test`,
  `credential_form_screen_test`, `totp_fields_section_test`, `type_selector_premium_test`). E2E: `vault_e2e_test`
  (crear con "Generar", editar con el tipo fijo, autenticador por enlace pegado y el aviso de descartar). 9 textos nuevos
  en es y en. Cobertura de Dart: de 55,6 a 48,9 (excepción del dueño de `PRUEBAS.md`, por las pruebas de widgets
  borradas; ya con la hoja de DIS-10, que no trae pruebas Dart).
- **Hoja inferior del kit (DIS-10, 2026-11-29)**: `lib/shared/widgets/kit/paper_sheet.dart`. `showPaperSheet<T>` (contenido
  libre: mover a una carpeta, elegir algo) y `showPaperActions` (lista de `SheetAction`: icono, nombre, una línea de ayuda, la
  destructiva en rojo y una palomita en la vigente; la acción corre **después** de cerrar, con el contexto de quien la abrió).
  `PaperSheet` es el cuerpo (título como encabezado, mensaje, desplazable con la letra grande) y `SheetActionTile` la fila
  (toque de 56). Sobre el tema de hojas de DIS-1: esquinas de 12, asa a la vista, ancho máximo 560 en ventanas anchas y sin
  animación con "reducir movimiento" (`sheetAnimationStyle: AppMotion.style`). En la galería, abierta y tal cual.
- **E2E con la letra al 200 % en los dos temas y los dos idiomas (CAL-1, 2026-11-29)**: `integration_test/letra_200_test.dart`
  recorre el acceso (primer uso en sus tres pasos, desbloqueo y recuperación, cada uno también con su error a la vista), la
  bóveda vacía y con datos largos y el detalle de contraseña, TOTP, llave SSH y nota, y en cada pantalla revisa claro y oscuro
  en español e inglés con la letra x2: un desborde falla diciendo pantalla, tema, idioma y los textos visibles. El ayudante
  `RevisionLetraYTemas` (`integration_test/support/e2e_helpers.dart`) queda para la E2E de cada PAN. Corre en
  `run_integration_tests.ps1`, en `e2e-windows` y en Android (`tool\build.ps1 -E2e`). Destapó que, desde PLA-10, la app se
  caía en español en cada campo de texto (los delegados de `flutter_localizations` no sirven a los widgets de `material_ui`;
  arreglado por D en `lib/l10n/app_delegates.dart`). Vista en rojo también con un desborde metido a propósito en el desbloqueo
  ("Desbloqueo (dark, es, letra x2.0) se desborda: A RenderFlex overflowed by 694 pixels"). Trampa anotada en
  `PRUEBAS_INTEGRACION.md` §3: reescribir en un campo que perdió el foco exige tocarlo antes de `enterText`, y en el
  celular las filas de abajo no existen hasta desplazar la lista.
- **Detalle por tipo con el kit (PAN-3, 2026-11-29)**: `credential_detail_screen.dart` reescrito en celular y en el panel
  derecho del escritorio: lo más usado de cada tipo arriba (TOTP: el código grande con su anillo, `TotpCode`, y "Copiar
  código" **sin huella**, como en la lista; exportar el QR sí la pide y va en la hoja del tema claro para que se lea en oscuro;
  nota: su texto completo; contraseña, clave de API, SSH y passkey: sus campos en una `PaperCard`), cada campo con su nombre
  arriba y el valor completo abajo (baja de renglón al 200 % en vez de cortarse), revelar y copiar a la vista (los secretos con
  huella o Windows Hello, se ocultan a los 30 s y al ir a segundo plano, `SecretText` con diez puntos que no delatan el largo;
  doble cifrado con PIN como antes), estados en `StatePill` y la rotación en un `Notice`. En la barra solo favorita y editar;
  mover, ocultar, historial y borrar como botones abajo (nada en menús). Historial de contraseñas con el kit. `AuthHelper` deja
  sus dos textos fijos en español y usa `authDefaultReason` y `authCancelled`. E2E: `vault_e2e_test` abre la contraseña (diez
  puntos, pastilla de débil, copiar usuario, favorita), el TOTP (copiar código) y una llave SSH (copiar la pública, la privada
  no aparece) y la oculta desde el detalle; tras desbloquear espera la lista que se puede tocar y a que se vaya el
  desbloqueo (la de PAN-2 quedaba montada debajo de `/unlock`, la prueba se adelantaba y dejó `e2e-windows` en rojo en develop). Se borran las dos `credential_detail_screen_test` (ADR-0011) y los textos sin uso
  `detailAdvanced` y `rotationNone`; los títulos de rotación dejan las mayúsculas.
- **Cobertura del núcleo y red nueva en `PRUEBAS.md` (CAL-5, 2026-11-29)**: `rust\cobertura.ps1 [-Archivos]` mide las líneas del
  núcleo con `cargo-llvm-cov` 0.6.15 en Podman (imagen `solokey-cobertura`, de `rust/cobertura/Containerfile`), sin
  `frb_generated.rs`, contra el trinquete `tool/coverage_rust_min.txt` (77,0; medido 77,06); el job `rust` de `tests.yml` corre
  lo mismo. `PRUEBAS.md` reescrito con la red de la v2 (§La red, §Gates, reglas 1 y 7). `tool\build.ps1` marca como nuevas las
  fuentes de Rust al copiarlas: el volumen `solokey-build-target` lo comparten los worktrees y `tar` conserva las fechas, así que
  salía el DLL del núcleo de otra rama (en `flutter test`, el hash de flutter_rust_bridge no cuadraba).
- **Reducir movimiento en toda la app (DIS-9, 2026-11-28)**: el motor de Windows solo pasa el alto contraste, así que
  `ReduceMotion` (`lib/theme/reduce_motion.dart`) lee "Mostrar animaciones en Windows" (`SystemParametersInfoW`
  `SPI_GETCLIENTAREAANIMATION`, por `dart:ffi`) y, si está apagado, pone `disableAnimations` en el `MediaQuery` de la app; se
  relee al volver a la app. En Android llega solo ("Quitar animaciones"). `AppMotion.reduced(context)` y
  `AppMotion.style(context)` (`AnimationStyle.noAnimation` o el de siempre): sin animación el cambio de tema
  (`themeAnimationStyle`), `showPaperConfirm` y el aviso de copiado. La galería suma "Con movimiento / Reducido" para verlo.
- **Guardia de colores fijos (DIS-8, 2026-11-28)**: `tool/guardia_colores.dart` cuenta por archivo de `lib/` (fuera de
  `lib/theme/`, `lib/l10n/`, el puente de Rust y lo generado) los `Colors.x` (menos `transparent`), `Color(0x..)`,
  `Color.fromARGB`/`fromRGBO`, los alias de la v1 de `AppPalette` (leídos de su sección) y `AppTheme.rCard`/`rInput`/`rPill`.
  La base `tool/guardia_colores_base.txt` (865 en 33 archivos, todo pantallas de la v1) **solo baja**: falla si un archivo
  supera la suya o uno nuevo trae alguno; `--actualizar` la baja. `// color-fijo: <motivo>` exime una línea (el respaldo de
  `color_extensions.dart`). Corre en el pre-commit (tras analyze) y en `tests.yml` (paso "Colores fijos").
- **Widgets compartidos viejos a Tinta y papel (DIS-7, 2026-11-28)**: los de `lib/shared/widgets/` que las pantallas aún usan
  pasan a los tokens o delegan en el kit **sin cambiar su API** (las pantallas no se tocan): `showClipboardCountdownSnackBar`
  usa `clipboardSnackBar`; `CopyFeedbackButton` es `CopyButton`; `EmptyState` es `EmptyNote`; `PasswordStrengthIndicator` es
  `StrengthMeter`; `SoloFilterChip` es `FilterPill` y su barra ya no tiene alto fijo; `ScoreRing` toma el color del estado
  (sana, débil, filtrada) con el número en Mono; `DetailGroup`, `SectionHeader` (`SectionLabel`) y `KvRow` (se apila a 200 %),
  `StatusChip`, `TypeBadge` y `SecureTextField` con los estilos del tema. **Teclado seguro** liso: sin degradado ni
  animación, teclas con borde fino, borrar en tinta (no rojo) y arreglados la pestaña activa y "Confirmar", que en oscuro
  quedaban tinta sobre tinta. Fuera `StepIndicator`, `PasswordRequirementsChecklist` y `ClipboardCountdown` (sin uso) y las
  pruebas `kit_widgets_test` y `password_strength_indicator_test` (ADR-0011). En la galería: teclado seguro y las piezas de
  la v1.
- **Bóveda con el kit (PAN-2, 2026-11-28)**: una sola lista (`presentation/vault/vault_list.dart`, `VaultList`) en el celular y
  en el panel central del escritorio: búsqueda fija arriba; filtros como pastillas a la vista (todo, favoritas, cada tipo que
  haya en la bóveda, ahora también claves de API y notas, carpeta, ocultas y el orden, que abre sus tres opciones); con una
  carpeta elegida, su ruta "Bóveda › Trabajo › Bancos" (cada tramo sube), sus subcarpetas como pastillas y "Administrar carpeta";
  un aviso "N por revisar" (ámbar) que abre Seguridad solo si hay débiles o repetidas; y cada fila (`CredentialRow`) con
  **copiar en un toque**: usuario, código TOTP y llave pública directo, contraseña y clave de API con huella o Windows Hello
  (decisión del dueño). Celular: barra inferior **Bóveda · Seguridad · Ajustes** (`PaperBottomBar`), sin saludo ni anillo de
  salud; reordenar a mano conserva su botón en la barra. Escritorio: sale la pestaña Favoritas (la guardada como última abre la
  Bóveda); Carpetas sigue hasta PAN-5. "Mover a carpeta" deja el menú de mantener presionado y pasa al detalle
  (`move_to_folder.dart`). `VaultFilter` suma `apiKey`, `note` y `hidden` (las ocultas quedan fuera de los demás filtros) y
  `vaultFolderProvider` guarda la carpeta elegida. E2E: `vault_e2e_test` siembra datos reales y recorre búsqueda, filtro de
  tipo, carpeta y su ruta, ocultas, el aviso, copiar usuario y código (lee el portapapeles) y abrir el detalle. Se borran
  `CredentialListWidget`, `FavoritesView`, `FolderListView`, `EmptyStateWidget` y sus pruebas (`mobile_home_screen_test`,
  `credential_list_widget_test`, `vault_view_test`), los textos que dejaron sin uso y `themeDim` y `themeOled` (pedido de B).
- **Piezas que le faltaban al kit (DIS-6, 2026-11-28)**: `showPaperConfirm` / `PaperConfirm` (`kit/paper_confirm.dart`:
  confirmación lisa con título, mensaje y botones con texto; destructiva en rojo solo si no se deshace; a 200 % o en menos de
  320 de ancho los botones se apilan a lo ancho), `clipboardSnackBar` / `ClipboardNotice` (`kit/clipboard_notice.dart`: qué se
  copió y en cuántos segundos se borra, con un anillo que se vacía, todo en `onInk`) y `StrengthMeter`
  (`kit/strength_meter.dart`: cuatro marcas y una palabra; débil o sana, nunca rojo). `CopyButton.onCopy` (y los de
  `CredentialRow` y `SecretField`) es ahora `CopyAction` (`Future<dynamic> Function()`): si devuelve `false` (huella cancelada)
  no sale la palomita; los `Future<void>` de siempre siguen valiendo. Las tres piezas están en la galería.
- **Sync v2 con el canal Noise del núcleo (NUC-3, 2026-11-20)**: `SyncService` (`lib/features/sync/infrastructure/`) se
  reescribe sobre `rust/solokey-core` (`api/sync.rs`): canal `Noise_IK_25519_ChaChaPoly_SHA256` (celular inicia, escritorio
  responde) y delta LWW del núcleo. QR v2 `{v:2, ip, port, token, pub}`: el celular conoce la llave estática del escritorio y
  manda `{id, name, token}` cifrado en el primer mensaje; el escritorio fija la llave del celular (`solokey_sync2_peers`) y el
  celular la del escritorio (`solokey_sync2_desktop`). El token del QR es de **un solo uso y caduca a los 10 minutos** (otro
  celular necesita un QR nuevo); reconectar no lo pide. Dentro del canal, byte 0 = mensaje del delta y 1 = control JSON
  (`remote_unlock_token`, `approval_request`, `sync_request`, `wifi_unlock`, `ping`...); cualquiera de los dos arranca una ronda
  (`SyncSession.start`) y el otro contesta solo (`onFrame` sin bóveda + `process`). Un par con la v1 (QR sin `v` o JSON en texto)
  se rechaza con un aviso claro (`PeerVersionException`, `kPeerV1Message`, `kPeerV2Message`). E2E nueva
  `integration_test/sync_v2_test.dart` (escritorio real contra un celular hecho con el núcleo y al revés, en loopback) en el
  runner y en `tests.yml`; núcleo: `SyncInbound`, `SyncStep`, `protocol::is_summary` y tres pruebas nuevas.
- **Fuzz del archivo de bóveda y de la convergencia de la sync (SEG-2, 2026-11-28)**: `rust/solokey-core/fuzz` suma
  `boveda_archivo` (parches de bytes y truncado sobre una bóveda v2 real; abrir con la clave no entra en pánico y cada registro
  y archivo que devuelve es el original) y `sync_converge` (dos bóvedas con registros al azar: tras una ronda tienen lo mismo,
  gana `remote_wins`, los contenidos siguen a su registro, lo de `kind` con `_` no viaja y una segunda ronda no manda nada).
  Vistos en rojo con la AAD sin el id y con las lápidas ignoradas. El crate de fuzz pasa a `rusqlite` 0.41, como el núcleo
  desde NUC-2: con 0.32 no compilaba ningún objetivo. Los siete, 30 s cada uno en Podman, verdes.

- **Pantallas de acceso con el kit (PAN-1, 2026-11-20)**: primer uso en tres pasos en una sola pantalla (`setup_screen.dart`):
  crear la maestra con sus reglas como pastillas que se van cumpliendo, ver el código de recuperación una vez y **confirmar un
  grupo al azar** antes de seguir (si no coincide, el campo conserva el teclado para corregir), e importar (opcional, abre Transferir). Desbloqueo: biometría o Windows Hello primero si hay,
  debajo el campo normal de la maestra (teclado del sistema) y el teclado seguro como opción a la vista; errores, intentos y
  bloqueo en avisos dentro de la pantalla, no en snackbars. Recuperación en dos pasos con las mismas reglas que al crear. Splash
  sin animación ni espera fija de 1.8 s. Todo con `AccessLayout` (ancho completo en el celular, hoja centrada de 460 en
  escritorio, desplazable a 200 %) y sin colores fijos. E2E: `vault_e2e_test` recorre los tres pasos (grupo mal y bien), entra,
  bloquea y desbloquea con el campo; cierra el teclado antes de cada toque para que no tape el botón en Android. Se borran las
  pruebas de widgets de setup, unlock, recuperación y `RecoveryCodeDisplay` (ADR-0011) y los textos que ya nadie usaba; el
  piso de cobertura Dart baja de 60,4 a 55,6, lo medido (excepción del dueño en `docs/proceso/PRUEBAS.md`).
- **Galería del kit (DIS-3, 2026-11-20)**: `lib/main_galeria.dart` (solo debug; en release lanza `StateError`) abre
  `KitGalleryApp` (`lib/shared/gallery/kit_gallery.dart`) con todo el kit y la paleta con sus hex, y controles de tema (claro,
  oscuro, sistema), letra (100, 150, 200 %) y celular o escritorio; arranca en oscuro, 200 % y escritorio. Es un punto de entrada
  aparte y no una ruta oculta: la build release (`lib/main.dart`) no la importa. Se abre con
  `flutter run -d windows -t lib/main_galeria.dart`; CAL-1 puede montar `KitGalleryApp` tal cual.
- **La app usa la bóveda v2 del núcleo Rust (NUC-2 y NUC-6, 2026-11-20)**: `VaultStore` (`lib/core/infrastructure/vault/`)
  crea, abre (maestra o clave de la biometría), recupera, borra y lee o escribe registros por el puente; el `VaultHandle` abierto
  vive en `SessionManager` y la clave ya no pasa por Dart salvo `keyCopy()` para guardar la de la biometría. Al primer desbloqueo
  con una v1 en el equipo la migra (`migrateFromV1`: copia previa `respaldo-v1-<fecha>`, verificación, y solo entonces borra los
  originales); después borra del almacén seguro las claves de la v1 (config, metadatos, recuperación, biometría, desbloqueo por
  WiFi) y deja `recovery_reset_needed` si la v1 tenía código. Repositorios de credenciales, categorías, carpetas y archivos
  seguros sobre registros (`credential`, `category`, `folder`, `history`, `file`, archivos en `blobs`). Recuperación en dos pasos
  (`vaultCheckRecovery`, nuevo en el núcleo, y `vaultRecover`); el código de la bóveda nueva sale de `vaultCreate`. La sync
  conserva emparejamiento, canal y desbloqueo por WiFi; su delta (`DeltaSyncManager`) cruza los registros de la v2 conservando su
  fecha (LWW) y lápidas, e ignora lo de una v1. Rotación: agenda sin secretos `rotacion.json` (id, vencimiento, último aviso) que
  se rehace al desbloquear y al guardar; el aviso de fondo dice cuántas tocan, no cuáles (`notifRotationBodyCount`, decisión del
  dueño). NUC-6: `--dart-define=SOLOKEY_DATA_DIR=<ruta>` (relativa = bajo el soporte de la app; un release lo ignora) manda la
  bóveda, la v1 a migrar y un almacén en archivo (`FileSecureStorage`) a esa carpeta; `resetVault` de las E2E solo borra ahí.
  E2E nueva `integration_test/migracion_v1_test.dart` (vectores de CAL-2, maestra con `ñ` y emoji); el runner, `tests.yml` y
  `tool/build.ps1 -E2e` pasan la bandera.
- **Kit de componentes de Tinta y papel (DIS-2, 2026-11-20)**: `lib/shared/widgets/kit/` con un solo import (`kit.dart`, que
  también exporta los tokens). `PaperButton` (principal de tinta, secundario con borde, discreto e irreversible en rojo; 48 de
  alto, texto que baja de renglón), `SecretField` y `SecretText` (Mono; al revelar, números en 700 y símbolos en 500, mismo
  color; oculto muestra 10 puntos fijos) con `SecretTextController` y `secretSpans`, `CredentialRow` (icono por tipo con
  `credentialTypeIcon`, copiar en un toque a la vista con `QuickCopy`; con letra ≥ 150 % o menos de 360 de ancho los botones
  bajan a otro renglón), `CopyButton` (palomita 1.5 s, sin vibrar), `PaperCard`, `Notice` y `StatePill` sobre `SafetyTone`
  (comprometida, débil, sana, neutral, con icono además del color), `SearchField` con `KeyHint`, `FilterPill`, `SectionLabel`,
  `EmptyNote`, `PaperTopBar` (crece con la letra y su título no se topa al 134 % de Material), `PaperBottomBar` (etiquetas
  topadas al 130 %, como Android), `DesktopPanes` con `NavItem` y `TotpCode` (anillo de 30 s que crece con la letra, baja de
  renglón si no cabe y pasa a débil en los últimos 5). Los textos llegan como parámetros; ningún color fijo. El tema ya no fuerza
  la barra de desplazamiento visible en escritorio (fallaba en listas sin `ScrollController` propio); quien la quiera la pide.

- **Firma de release de Android con rotación de llave (PLA-1, 2026-11-20)**: llave propia (RSA 4096) fuera del repo, en
  `%USERPROFILE%\SoloKey-firma`, creada una sola vez con `tool\build.ps1 -GenerarLlave` en Podman. Gradle firma release con
  ella si `SOLOKEY_KEY_PROPERTIES` apunta a su `key.properties` (si no, sigue la debug) y `firmar` re-firma cada APK con la debug
  (v1/v2) y la de release con el linaje (v3, Android 9+): se instala encima de la v1 firmada con la debug sin desinstalar.
  `build_release.ps1 -Target android` exige la llave. Detalle en `docs/publicacion/PUBLICAR.md`.
- **Puente al núcleo Rust (NUC-1, 2026-11-20)**: `flutter_rust_bridge` 2.11.1 (`flutter_rust_bridge.yaml`, código generado en
  `lib/core/infrastructure/rust/` y `src/frb_generated.rs`, se regenera con `rust/puente.ps1`). `SecurityServiceImpl` llama al
  núcleo para Argon2id, AES-256-GCM, sal, verificación y SHA-256; `initRustCore()` carga la librería desde `configureDependencies`.
  Las librerías salen de `tool\build.ps1 -Nucleo -Salida rust\dist` (sin versionar); `windows/CMakeLists.txt` copia la DLL junto
  al `.exe`, Gradle toma `rust/dist/jniLibs` y los dos fallan con un aviso si faltan; `build_release.ps1` las compila antes.
  CI: los jobs de Flutter compilan el núcleo para su plataforma. Se borran `crypto_isolate.dart` y `security_service_test.dart`
  (ADR-0011); por el puente salen las mismas claves que en la v1 (vectores de CAL-2).
- **Build y E2E de Android en Podman (PLA-3, 2026-11-19)**: `tool/build/Containerfile` con etapas independientes (Rust 1.91.1
  con `cargo-ndk`, `cargo-xwin` y `flutter_rust_bridge_codegen`; Flutter de `tests.yml`; SDK y NDK de Android) que `podman build
  --jobs` construye a la vez, juntas en `localhost/solokey-build` y, con el emulador y Android 14, en `localhost/solokey-e2e`.
  `tool/build.ps1` copia el árbol al contenedor y saca el APK, el núcleo (`-Nucleo`: `.so` de tres ABI y `solokey_core.dll`) o
  corre `integration_test/` en un emulador desechable dentro del contenedor (`-E2e`, KVM de la VM). `build_release.ps1 -Target
  android` compila por ahí; Windows e Inno siguen en el host. CI: jobs `rust` (`cargo test` + clippy) y `e2e-android` (emulador
  de GitHub). Absorbe y borra `rust/Containerfile`. Limpieza en `docs/proceso/PRUEBAS.md`.
- **Fuzz del núcleo Rust (SEG-2, parte, 2026-11-19)**: crate `rust/solokey-core/fuzz` con `cargo-fuzz` 0.12.0 sobre nightly fijado,
  en Podman (`rust/fuzz.ps1`, imagen `localhost/solokey-fuzz:<nightly>`, corpus en el volumen `solokey-fuzz-corpus`). Objetivos:
  `sync_trama` (saludo del canal Noise), `sync_mensaje` (`SyncEngine::handle`), `codigo_recuperacion`, `cabecera_boveda` y
  `cabecera_kdf`. Los cuatro primeros, 30 s cada uno sin fallos; `cabecera_kdf` cae en 4 entradas por SEC-012 (los parámetros de
  Argon2id de la cabecera no se acotan: memoria de 4 TiB aborta, pasadas sin límite cuelgan, 8 KiB y 1 pasada se aceptan) y queda
  en rojo hasta que A lo arregle. CSV, `otpauth://` y `.skvault` esperan a que sus parsers existan en el núcleo.
- **Escaneo diario de dependencias (PLA-6, 2026-11-19)**: `tool/escaneo-deps.ps1` junta OSV-Scanner en Podman (v2.7.0 fijada por
  digest, `pubspec.lock` y `rust/Cargo.lock` montados de solo lectura), `flutter pub outdated` y las alertas abiertas de
  Dependabot. Hallazgo = CVSS ≥ 7 con arreglo; sale 0 limpio, 2 si hay algo que contarle al dueño y 1 si un paso falla; el
  resultado del día queda en `.claude\estado\escaneo-deps.json`. Primer escaneo: 303 paquetes, un aviso en el núcleo Rust
  (`libsqlite3-sys` 0.30.1, RUSTSEC-2026-0459, CVSS 6,8, arreglado en 0.39).
- **Teclado seguro en orden para el emulador (2026-11-19)**: `--dart-define=SECURE_KEYBOARD_ORDERED=1` deja las teclas sin
  barajar para manejar la app por `adb`; un build release lo ignora y siempre baraja (`kReleaseMode`).
- **E2E de Windows en CI (CAL-5, parte, 2026-11-15)**: job `e2e-windows` en `tests.yml` (`windows-2022`, runner desechable; `windows-latest` trae VS 18 y dos plugins no compilan):
  `app_boot_test` y dos corridas de `vault_e2e_test`, cada una en su paso. Falta Android en Podman (espera a PLA-3) y la bóveda
  aislada en local (espera a NUC-6).
- **Modelo de amenazas de la v2 (SEG-1, 2026-11-15)**: `docs/seguridad/AMENAZAS_V2.md`, por superficie (RAM, disco,
  portapapeles y pantalla, sync Noise, migración, lo que entra de fuera, recuperación, pruebas), con el estado de la v1 y el
  requisito y carril de cada fila. Hallazgos nuevos en `SEGURIDAD.md`: SEC-009 (recuperar con el código deja la bóveda ilegible,
  reproducido), SEC-010 (`bio_master_key` sin atar a la biometría) y SEC-011 (portapapeles sin marcar como sensible).
- **Sync v2 en el núcleo (NUC-3, parte Rust, 2026-11-15)**: `sync/channel.rs` (Noise `IK` con `snow`, llave del par fijada en el
  QR, tramas de saludo con `SKS2` + versión para reconocer a un par v1 u otra versión, mensajes largos partidos y juntados) y
  `sync/protocol.rs` (delta con `Summary` y `Push`, LWW con desempate determinista por lápida y hash, archivos y lápidas viajan, lo
  local no). Sin E/S: el socket queda en Flutter. Arregla en la v2 el empate de la v1, que dejaba a cada equipo con lo suyo.
- **Formato de bóveda v2 y migración desde la v1 (NUC-2, parte Rust, 2026-11-15)**: `vault.rs` (SQLite `solokey.vault`, cabecera
  versionada, DEK aleatoria envuelta por maestra y por código, sobres cifrados con AAD por id; en claro solo id y versión) y
  `migrate_v1.rs` (verifica, copia con hash, convierte desde la copia, reabre y compara todo, y solo entonces activa la v2). Probado
  con la bóveda de CAL-2: conteos, payloads, doble sobre y hash de cada archivo iguales; maestra mala o archivo alterado dejan la
  v1 intacta. Cierra SEC-009 en el núcleo. Formato en `ARQUITECTURA.md` §4.1.
- **Núcleo Rust `solokey-core`, cripto (NUC-1, parte Rust, 2026-11-15)**: workspace `rust/` con Argon2id + AES-256-GCM
  (`argon2`, `aes-gcm`, `zeroize`), lectura de las rarezas de la v1 (doble UTF-8 de la maestra, `double_enc_v1`, código de
  recuperación) y la API para `flutter_rust_bridge` (`src/api/`). `cargo test` en Podman (`rust/cargo.ps1`) con los vectores de
  CAL-2: da byte a byte lo de la v1. Imagen `localhost/solokey-rust` (`rust/Containerfile`) para el puente y las librerías nativas.

- **Vectores de prueba de la bóveda v1 (CAL-2, 2026-11-15)**: `vectores/v1/` (BD drift v10, archivos seguros, `.skvault` y
  `vectores.json` con entradas, claves, almacén seguro, filas y payloads en claro) para que el núcleo Rust pruebe la migración
  (NUC-2). Salen del código real de la v1 en Podman (`tool/vectores_v1/generar.ps1`, nunca la bóveda real) y se comprueban sin
  Dart con `tool/vectores_v1/verificar.ps1` (Python). Hallazgo: la maestra entra a Argon2id con doble codificación UTF-8.
- **CI de Linux en Podman (CAL-3, 2026-11-15)**: `tool/ci-linux.ps1` corre el job `analyze-test-coverage` de `tests.yml` con la
  misma versión de Flutter, en la imagen `localhost/solokey-ci-linux:<versión>` (`tool/ci-linux/Containerfile`, Ubuntu 24.04 y el
  tarball oficial; `ghcr.io/cirruslabs/flutter` no publica la 3.44.4) y el volumen `solokey-pub-cache`. Copia el árbol dentro
  del contenedor, pasa el script como archivo (PowerShell 5.1 rompe las comillas de los argumentos) y sale con el código del paso
  que falló.

### Arreglado

- **Los logs de `e2e-android.ps1` en UTF-8 y el canario con logs mezclados (2026-12-03)**: con PowerShell 5.1,
  `Tee-Object` escribía `build-apk.txt` en UTF-16 (la guardia de KGP no lo podía leer) y `flutter-test.txt` en UTF-16
  detrás de la marca de UTF-8: el canario (CAL-9) veía un nulo entre letra y letra y decía "limpio" aunque saliera un
  secreto. Ahora cada línea se agrega en UTF-8 sin marca (de stderr, su texto, no `RemoteException`), y el canario quita
  los nulos antes de buscar. Probado: con un log mezclado, el canario viejo dice limpio y el nuevo encuentra el secreto;
  `app_boot_test` en el emulador del equipo, verde, con la guardia y el canario leyendo los tres logs. Lo vio C.

- **El runner de E2E de Windows deja abierta "SoloKey develop" (2026-12-03)**: `Stop-SoloKey` de
  `run_integration_tests.ps1` cerraba todo proceso con "SoloKey" en el nombre, también `SoloKey-develop.exe` (PLA-19), que
  tiene su propia carpeta de datos y almacén seguro y no estorba a la prueba. Ahora la salta.

- **El runner de E2E de Windows no arrancaba tras PLA-19 (2026-12-03)**: `tool/respaldo-boveda.psm1` leia el `ProductName`
  de `Runner.rc` como texto y PLA-19 lo volvio una macro (`APP_NAME`): `run_integration_tests.ps1` paraba antes de
  respaldar (sin tocar la boveda). Ahora resuelve la macro con la rama `#else` (la que compilan las E2E, "SoloKey").
  Verificado: el runner fallaba con PLA-19; `tool\probar-respaldo-boveda.ps1` en verde con el `Runner.rc` nuevo.

- **PLA-17, el aviso de Windows en el idioma de la app y que abra la app al tocarlo (2026-12-03)**: el texto seguía el idioma
  de Windows; ahora el de Ajustes (`lib/l10n/load_app_l10n.dart`, el mismo cargador que usa SEC-010; con "Sistema", el de
  Windows). Tocar un aviso con la app cerrada no hacía nada: el instalador registra el `.exe` como servidor COM del
  activador (`HKCU\Software\Classes\CLSID\{guid}\LocalServer32`, se borra al desinstalar). Las E2E usan otro AUMID y otro
  GUID, para no dejar el registro de la app instalada apuntando a un build de prueba. Verificado con "SoloKey develop"
  (PLA-19): el dueño tocó un aviso con la app cerrada y se abrió.

- **El canario no veía `intentos_test` (2026-12-03)**: entró con un `flutter test` suelto en el runner y sin `tee` en
  `e2e-windows`; ahora pasa por `Invoke-E2e` y por `e2e-windows.log` como las demás. La regla queda en `PRUEBAS.md`.

- **CAL-6, el flake de escribir en las E2E (2026-12-02)**: en `integration_test` no hay teclado de prueba registrado y
  `enterText` manda el texto con el cliente `-1`, que el framework entrega a la conexión de teclado abierta; sin conexión
  (el foco se fue y volvió al mismo campo, y `showKeyboard` no la reabre porque `binding.focusedEditable` no cambió) o con
  la pantalla del campo aún animándose (no acepta toques ni foco), el texto se perdía (rojo de `e2e-android`, run
  46504392776). `escribir` (`support/e2e_helpers.dart`) espera la ruta quieta y arriba, olvida el campo anterior para
  forzar la conexión, espera el foco, escribe y comprueba lo que quedó, hasta tres intentos; al fallar dice el largo y el
  foco, nunca el valor. `enterByLabel`, `_type` de `vault_e2e` y las búsquedas y la paleta pasan por ahí.
  `reanudarSiFuera` sale a `e2e_helpers`. `run_integration_tests.ps1 -Solo <archivo> -Veces N` corre un archivo N veces
  y dice cuántas verdes. Rojo visto con una prueba temporal en Windows (la forma vieja pierde la segunda escritura, la
  nueva no); `vault_e2e` 5 de 5 en Windows (develop sin el cambio, 3 de 3 esa mañana) y 5 de 5 en Android (emulador de Podman).
- **Filtros de la bóveda en escritorio y el inglés mezclado (pedido de la general, capturas del dueño 2026-11-30; 2026-12-02)**:
  la fila de pastillas se deslizaba de lado y con el ratón no se llegaba a lo que no cabía ("Order: ma..." cortada en
  Windows); en escritorio ahora bajan a otra línea (`Wrap`) y en el celular siguen deslizándose. `app_en.arb` tenía 7
  textos en inglés británico ("Favourites", "Organisation"...) junto a los americanos: todos en americano.
- **`escaneo-deps` sin la alerta fantasma de Dependabot (nota de la general, 2026-11-30)**: en PowerShell 5.1
  `@($json | ConvertFrom-Json)` envuelve el `[]` en vez de desenrollarlo y contaba una alerta vacía (`ALERTA #  ():`, salida
  2 a diario). Se guarda antes en una variable. Visto con `-Forzar` en el repo real: el script viejo, 1 alerta y salida 2; el
  nuevo, 0 alertas y `LIMPIO (0)`.
- **Los registrantes de plugins ya no salen modificados tras probar (nota de la general, 2026-11-30)**: `flutter pub get` y
  `flutter test` los reescriben con LF y, con `core.autocrlf=true`, el índice guardaba el tamaño de la copia con CRLF.
  `.gitattributes` les pone `text eol=lf`. Visto: sin la regla, 7 modificados tras `pub get`; con ella, 0. En una carpeta
  ya clonada se arregla una vez sacándolos de nuevo (`git checkout --` de los siete).

- **PLA-12, icono genérico en la barra de tareas de Windows (2026-11-30)**: `localNotifier.setup(appName: 'SoloKey')`
  (`lib/main.dart`) fijaba `SoloKey` como AppUserModelID del proceso, pisando el `com.angelezequiel.solokey` de
  `windows/runner/main.cpp`, y creaba `Programs\SoloKey.lnk` con ese id; WinToast solo revisa el id de un acceso que ya
  existe, nunca su destino, y el del equipo del dueño apuntaba a un exe de junio que ya no está. La barra resolvía el botón
  y la lista del clic derecho con ese acceso: icono genérico. Ahora `setup` usa el id del runner y del instalador con
  `ShortcutPolicy.ignore` (los avisos toman nombre e icono del acceso del instalador; sin instalador salen
  sin ellos, comprobado con un aviso de prueba en el historial) y el instalador borra el acceso huérfano (`[InstallDelete]`). Visto en Windows con datos aislados: sin el arreglo,
  botón con icono genérico; con él, el botón de la barra queda en `Appid: com.angelezequiel.solokey` (UI Automation) y la
  lista muestra la S.

- **Importar ya no truena al terminar (2026-11-30, lo vio E en `e2e-android`, run 46449908959)**: `import_flow_screen.dart`
  cerraba el respaldo (`_opened` a null) antes de pasar al paso 3, y un cuadro en medio (el teclado al irse, en Android)
  construía el paso 2 con `_opened!` nulo. Ahora pasa al paso 3 y después cierra. Intermitente: la E2E de importar de
  `vault_e2e_test` es la red; no hay forma fija de forzar ese cuadro para verla en rojo.
- **CI de Linux tras PLA-10 (2026-11-30)**: el build hook de `cnativeapi` (nativeapi, de `window_manager` 0.7) corre en cada
  `dart run` y `flutter test` de Linux y compila contra GTK 3, X11 y Xi con `pkg-config`; el job `analyze-test-coverage`
  caía en la guardia de colores. `tests.yml` instala `pkg-config libgtk-3-dev libx11-dev libxi-dev`, la imagen de
  `tool/ci-linux.ps1` también (con clang), y su etiqueta lleva el hash del `Containerfile` para reconstruirse sola.
- **Firma del APK hecho en Podman (PLA-3, 2026-11-20)**: cada contenedor firmaba con una llave debug nueva y el APK no se
  podía instalar encima del del celular. `tool/build.ps1` monta la llave debug del host en solo lectura; comprobado que el
  certificado del APK es el de esa llave.

- **Parámetros de Argon2id acotados en el núcleo (SEC-012, 2026-11-20)**: `KdfParams::check` con techo de 256 MiB, 8 pasadas y 8
  hilos (`derive_key` lo aplica siempre) y piso de los de la v1 al leer la cabecera (archivo dañado si no cumple), al crear y al
  cambiar la maestra (`vault::KDF_MIN`; las pruebas unitarias usan uno barato con `cfg(test)`). Prueba `tests/cabecera_kdf.rs` con
  los casos del fuzz (vista en rojo sin el control); el fuzz `cabecera_kdf` pasa a verde y `sync_mensaje` crea su bóveda con los
  parámetros reales.

- **Respaldo del runner de integración (CAL-4, 2026-11-15)**: `run_integration_tests.ps1` no respaldaba `secure_files\` ni el
  `flutter_secure_storage.dat` de la identidad actual (la regex de `Runner.rc` no leía el formato `"valor" "\0"` y solo quedaba la
  ruta vieja `com.vaultguard`). El snapshot pasa a `tool/respaldo-boveda.psm1`: carpeta entera con hash por archivo, falla cerrado si
  no lee la identidad, sale con 2 si algo no vuelve igual y limpia los `*.e2e-backup` de cada carpeta de soporte. Prueba sobre una
  bóveda falsa: `tool/probar-respaldo-boveda.ps1` (vista en rojo sin la carpeta y con la regex vieja).

### Cambiado

- **PLA-9, `flutter_secure_storage` 11 (2026-12-02)**: solo cambia el plugin de Android, que ya no lee lo que la 9 (app 1.x)
  guardó con `EncryptedSharedPreferences`; la 10 lo migraba y el celular del dueño ya pasó por ella. `AndroidOptions` sigue con
  `resetOnError: false` y `migrateOnAlgorithmChange: true`. Un celular que salte de la 1.x a la v2.0.0 pierde la configuración
  de la v1: aviso para las notas en `docs/publicacion/PUBLICAR.md` §"Android desde la 1.x" (el dueño lo aceptó).
- **PLA-18, fuera `nsd` (2026-12-02)**: el anuncio mDNS del anfitrión no lo escuchaba nadie (la app nunca llamó a
  `startDiscovery`; el celular toma IP y puerto del QR y los guarda para reconectar). Se quitan `nsd` y sus cinco paquetes de
  plataforma, el bloqueo de multicast de `SyncHostHandler` (PLA-13) y el permiso `CHANGE_WIFI_MULTICAST_STATE`; `sync_v2_test`
  espera `{wifi, screen}`. El aviso de AGP 9 ya no nombra `nsd_android`; quedan `desktop_drop` (con PLA-11) y `workmanager`
  (sin versión arriba), en espera en `docs/sesiones/D.md`.
- **PLA-16, el CI cancela lo viejo (2026-11-30)**: `concurrency` en `tests.yml` por flujo y rama (o número de PR) con
  `cancel-in-progress` salvo en `main`: un push nuevo a `develop` o a una PR ya no deja correr la corrida anterior entera.
- **PLA-17, avisos de Windows sin `local_notifier` (2026-11-30)**: `NotificationService` muestra los avisos de sync y de
  rotación en Windows con `flutter_local_notifications` (su parte de Windows ya compilaba desde PLA-10): AUMID
  `com.angelezequiel.solokey` (el del runner y del instalador), nombre "SoloKey", icono `solokey_icon.png` de los assets junto
  al `.exe` y un GUID fijo para el activador COM del toque, que trae la ventana y navega con `decideNotificationTap`, como en
  el celular. Fuera `local_notifier` (fijaba el AUMID con su `appName` y creaba el acceso roto de PLA-12) y su `setup` en
  `main.dart`. El instalador borra al desinstalar `HKCU\Software\Classes\AppUserModelId\com.angelezequiel.solokey` y su
  `PushNotifications\Backup` (`dontcreatekey`: los escribe la app). macOS y Linux se quedan sin aviso de escritorio (PLA-2).
- **Fuera la sync de Dart (NUC-3, 2026-11-20)**: se borran `DeltaSyncManager` y el canal X25519 + AES-GCM de `SyncService`
  (claves `solokey_sync_key`, `solokey_sync_devices`, `solokey_server_device_keys` y `solokey_desktop_endpoint`, que
  `removePairingKey` también borra). Pruebas Dart borradas (ADR-0011): `delta_sync_manager_test` y `pairing_payload_test`. Una
  v1 y una v2 no sincronizan entre sí: hay que actualizar los dos equipos y volver a emparejar.
- **PLA-10, Flutter 3.50.1 (2026-11-28)**: el Flutter del equipo pasó a 3.50.1 y `pub get` dejaba de resolver (freezed 3 y
  riverpod_generator 4 contra el `test_api` del SDK). Proyecto y CI (`tests.yml`, y con él las imágenes `solokey-build` y
  `solokey-ci-linux`) a 3.50.1, con freezed 4.0, injectable 3 e injectable_generator 3.1 y json_annotation 4.12 (código generado
  rehecho; el JSON de los modelos no cambia). `package:flutter/material.dart` queda obsoleto desde la 3.47: todos los imports pasan
  a `package:material_ui/material_ui.dart` (paquete `material_ui` 1.11) y `l10n.yaml` silencia el aviso solo en lo que genera
  `gen-l10n`. Los delegados de idioma son los de `material_ui` (`lib/l10n/app_delegates.dart`): con los de
  `flutter_localizations` cada TextField fallaba en español con "No MaterialLocalizations found" (aviso del carril E). Riverpod sube a 3.5, que lanza al escribir el estado de un provider ya desechado: `refresh()` de credenciales,
  carpetas y archivos seguros mira `ref.mounted` (tres pruebas en rojo sin el arreglo). Los hooks de `.githooks/` quitan las
  variables `GIT_*` antes de correr `flutter`: con ellas, Flutter 3.50 calculaba su versión sobre este repo y guardaba
  `0.0.0-unknown` en `bin/cache/flutter.version.json`, que rompía `pub get` en todo el equipo. compileSdk 36, minSdk 24 y NDK 28.2
  no cambian.
- **PLA-10, Android a AGP 9 (2026-11-29)**: Flutter 3.50 ya no compila con Gradle 8.14 (el e2e de Android de `develop` quedó en
  rojo tras la subida del SDK). AGP 9.3.1, Gradle 9.5.0 y Kotlin 2.4.20; la app deja el plugin `kotlin-android` (AGP 9 trae Kotlin
  integrado, como la plantilla de Flutter 3.50) y fija `jvmTarget` 17 en `kotlin { compilerOptions }`. `android.builtInKotlin` y
  `android.newDsl` siguen en `false` mientras haya plugins que aplican el KGP.
- **PLA-10, grupo de win32 6 (2026-11-29)**: `share_plus` 13, `file_picker` 13 y `win32_registry` 3 suben juntos (los tres fijan
  la mayor de `win32`). `file_picker` 13 devuelve `Uri` y escribe él mismo al guardar: exportar bóveda, exportar archivo seguro,
  importar y elegir carpeta de respaldo se adaptan (la carpeta solo se acepta si es local). `launch_at_startup` (fijaba win32 5)
  sale: `lib/app/autostart.dart` escribe el mismo valor `SoloKey` en `HKCU\...\Run` (ruta entre comillas y `--minimized`) y en
  `StartupApproved\Run`, así que el interruptor de Ajustes apaga lo que dejó la v1. `screen_capturer` (sin versión para win32 6)
  sale: el runner de Windows abre el recorte del sistema (`ms-screenclip`) por el canal `solokey/screen_clip`
  (`windows/runner/screen_clip.cpp`), lee la imagen del portapapeles como BMP y lo vacía (la captura puede llevar el QR de un
  TOTP). Leer un QR de la pantalla queda solo en Windows, como ya se usaba. El selector falso de las pruebas pasa a la interfaz
  de `file_picker` 13.
- **PLA-10, escritorio sobre nativeapi (2026-11-29)**: `window_manager` 0.7, `tray_manager` 0.9 y `hotkey_manager` 0.4 dejan
  los canales de plugin por la API nativa y síncrona de `nativeapi` 0.6 (FFI; salen de los registrantes generados junto con
  `screen_retriever`). `lib/app/desktop_window.dart` es el único punto para traer al frente, esconder, minimizar y salir, y guarda
  la ventana de Flutter al arrancar: `getCurrent()` devuelve la ventana ACTIVA del proceso y, tras el menú de la bandeja, esa es
  la de nativeapi (el "Salir" no cerraba nada). La X esconde en la bandeja cancelando `WindowCloseRequestedEvent`; solo "Salir"
  cierra. Con `--minimized` (autoarranque) el runner ya no muestra la ventana en el primer frame (`flutter_window.cpp`), en vez de
  mostrarla y esconderla. El menú de la bandeja guarda sus objetos: su `NativeFinalizer` libera el nativo al recolectarse.
  `desktop_drop` sube a 0.8.4 (fuera el tope `<0.8.0` de AGP 8); la 0.9 pide `cross_file` 0.4 y `file_picker` 13 fija la 0.3.
  `flutter_local_notifications` 23.0.2: `compileSdk` pasa a 37 (`maxOf` con el de Flutter, que trae 36) y la imagen
  `solokey-build` instala `platforms;android-37.0`. Con ella el lint vital del release revienta dentro de lint
  (`NoSuchMethodError` en `JavaDocParser`, analizando `url_launcher_android`; el plugin trae su AGP 9.1.1 en el classpath): la
  app pone `lint { checkReleaseBuilds = false }` y `lint` a mano sigue disponible.
- **Logo plano (DIS-4, 2026-11-20)**: el dueño eligió en la galería la S con cerradura de siempre, sin degradado ni azul: ficha de
  tinta (`#15171A`) con la S en papel. `SoloKeyMark` (la marca en un color, por defecto la tinta del tema; usa
  `solokey_mark.png` como máscara) y `SoloKeyAppIcon` en el kit. `tool/logo/generar_iconos.dart` (`flutter test` como motor de
  pintado) regenera `solokey_icon.png`, `SoloKey.png`, `solokey_adaptive_fg.png` y los `.ico` de 16 a 256 (`SoloKey.ico` de la
  bandeja y `windows/runner/resources/app_icon.ico` del `.exe` y el instalador); los mipmaps de Android salen de
  `dart run flutter_launcher_icons` con el fondo adaptativo en `#15171A`. La galería muestra el icono a 128, 48, 32 y 16.
- **Sin vibraciones ni animaciones decorativas (DIS-5, 2026-11-20, DEC-5)**: fuera las 22 llamadas a `HapticFeedback` (bloquear,
  formulario de credencial, auditoría, fila de contraseña, selector de tipo y teclado seguro), el `ShimmerLoader` de la carga de
  la bóveda (ahora un `CircularProgressIndicator` quieto en `home_screen` y `desktop_main_layout`) y `StaggeredListItem`, que ya
  no se usaba. Se borran `shimmer_loader.dart`, `staggered_list_item.dart`, los alias `shimmerBase` y `shimmerHighlight` de
  `AppPalette` y la prueba del shimmer de `mobile_home_screen_test.dart` (ADR-0011).
- **Fuera drift (NUC-2, 2026-11-20)**: se borran `lib/core/infrastructure/database/`, `IVaultRepository`, `MasterKeyConfig`,
  `Vault` y los paquetes `drift`, `drift_flutter` y `drift_dev` (y con ellos `sqlite3_flutter_libs`). Pruebas Dart borradas
  (ADR-0011): `credential_dto_test`, `recovery_service_test`, `vault_use_cases_test`, `notification_rotation_test` y
  `delta_sync_integration_test`. `tool/vectores_v1/generar_vectores.dart` y `generar.ps1` salen de develop: corren solo con el
  código de la v1 (en `main`). Piso de cobertura recalculado a 60,4 (lo borrado pasó a `cargo test`, aprobado por el dueño; medido 60,45 con lo de B).
- **`rusqlite` 0.41.1 (2026-11-20)**: trae `libsqlite3-sys` 0.39.1 y cierra RUSTSEC-2026-0459; sin cambios de código.
- **Tinta y papel (DIS-1, 2026-11-20)**: `AppPalette` reescrita con tokens por rol (papel, hoja, elevada, hundida; tinta en cuatro
  niveles; bordes estándar, suave, de control y foco; comprometida, débil y sana con su letra y su fondo de aviso; velo y sombra),
  clara y oscura, AA comprobado (débil `#94600F` y sana `#2A7449` en claro, más oscuros que REDISENO_V2 §3 para pasar 4.5:1).
  `AppTheme` reescrito sobre esos tokens: liso (sin onda al tocar), botón principal de tinta, esquinas de 12, borde fino y sombra
  suave, cuerpo 16 en móvil y 14 en escritorio. Nuevo `app_tokens.dart` (`AppSpace`, `AppRadius`, `AppDepth`, `AppMotion`).
  Transición de pantalla de 200 ms en todas las plataformas que respeta "reducir movimiento". Temas: claro, oscuro y sistema (por
  defecto, también mientras cargan los ajustes); `dim` y `oled` guardados pasan a oscuro. Letra: Atkinson Hyperlegible Next y
  Mono (OFL, `google/fonts`, variable `wght` 200-800, sha256 `5a455d1c…` y `5ce8b169…`) instanciadas a pesos fijos (400, 500,
  600 y 700; Mono 400, 500 y 700) con fontTools 4.55.3 en Podman; fuera Inter y JetBrains Mono. Fuera `app_colors.dart`, las
  paletas dim y OLED y los 6 colores de tipo; los nombres de la v1 (`primary`, `accent`, `typeX`...) quedan como alias de los
  tokens nuevos hasta que C rehaga cada pantalla. Borrada `test/theme/theme_smoke_test.dart` (ADR-0011).
- **Piso de cobertura de 63,4 a 63,2 (NUC-1, 2026-11-20)**: al mover la cripto a Rust y borrar sus pruebas Dart; el puente
  generado no cuenta (`tool/check_coverage.dart`). Regla de esta excepción en `docs/proceso/PRUEBAS.md`.
- **Español como idioma fuente (PAN-10, 2026-11-20)**: `l10n.yaml` toma `app_es.arb` como plantilla, con los 67 metadatos
  (`@clave`); `app_en.arb` queda solo con valores. `preferred-supported-locales: [en]`: un idioma del sistema sin traducción
  sigue cayendo al inglés. 59 textos sin jerga en los dos idiomas (fuera AES-256-GCM, Argon2id, k-Anonymity, FIDO2, E2EE,
  Base32, "TOTP" como nombre de tipo, que pasa a "Autenticador", "backup" en español, "sobre doble") y acentos que faltaban.
  `integration_test/app_boot_test.dart` comprueba además el idioma de la pantalla de acceso (sistema en español, en inglés y en
  francés, que cae al inglés; vista en rojo con el respaldo en español); si el usuario fijó un idioma en Ajustes, solo
  comprueba ese. Las pruebas viejas que buscaban los textos cambiados se ajustaron.
- **PLA-4 (2026-11-19)**: dependencias mayores, una por commit. go_router 18; local_auth 3 (parámetros sueltos y
  `LocalAuthException`); flutter_secure_storage 10 con `migrateOnAlgorithmChange` y `resetOnError: false` (migra sola lo que la v9
  guardó con EncryptedSharedPreferences; `migrateWithBackup` se salta esa migración en 10.3.4); Riverpod 3 con riverpod_generator 4
  (`build.yaml` conserva los nombres `xxxNotifierProvider` y `noProviderRetry` apaga el reintento automático); freezed 3.2
  (modelos `abstract`/`sealed`, mismo JSON de la bóveda); file_picker 11 (API estática); get_it 9, equatable 3, workmanager 0.10,
  flutter_local_notifications 22, drift 2.31 (mismo esquema), y window_manager 0.5, tray_manager 0.5 y desktop_drop 0.7, las
  últimas que aceptan Flutter 3.44 y AGP 8. Se quitan `context_menus` y `screen_protector`, sin uso. Probado en el emulador:
  bóveda de la v9 → v10 migrada y abierta, y la app final desbloquea y recorre sus pestañas; APK release limpio.
- **PLA-5 (2026-11-15)**: el paquete Dart pasa de `password_manager` a `solokey` (`pubspec.yaml` e imports `package:solokey/`).
  Sin cambios en `Runner.rc`, `BINARY_NAME`, `applicationId` ni `project()` de CMake: la bóveda existente se sigue abriendo.
- **Docs y proceso (2026-11-14)**: rama `develop` de integración (CI también en `develop`); método por sesiones
  (`docs/sesiones/`, carriles A a E); plan de la v2 en `docs/diseno/REDISENO_V2.md`; guías `docs/proceso/PRUEBAS.md` y
  `RAMAS.md`; `tool/quitar-worktree.ps1` (quita un worktree sin vaciar el caché de Pub). Lo terminado de la v1 (prompts por
  pantalla, diseño Graphite Pro, roadmap y bugs) pasa a `docs/archive/v1/`.
- **Arquitectura de `docs/` (2026-11-14)**: `PENDIENTES_AGENTE.md` y `PENDIENTES_DUENO.md` en la raíz de `docs/`; documento
  central `arquitectura/ARQUITECTURA.md`; decisiones en `adr/` (0001 a 0007); `producto/PRODUCTO.md` e `IDEAS.md`;
  `seguridad/SEGURIDAD.md` con el estado de cada hallazgo (SEC-001, 002, 004, 005 y 006 arreglados; 003, 007 y 008 abiertos). Se borran
  `spec/`, `architecture/` y el informe de marzo (absorbidos); el resto se renombra por carpetas en español. El archivo pasa a
  `archive/v1/` con nombres en mayúsculas; ADR 0004 a 0007 (Flutter único, SQLite, sync P2P, calidad y CI); `.gitignore` limpio;
  emulador, celular y runners en `proceso/PRUEBAS.md`.

### Seguridad

- **NUC-13, una sola regla de contraseña débil y reusada (2026-12-03)**: la auditoría y el aviso de la lista la piden al núcleo (`password_checks`) y ya no leen las contraseñas en Dart para eso. Regla del dueño: débil si tiene menos de 8, si son solo letras y menos de 12, o si no tiene letras pero sí dígitos; reusada si otra credencial de cualquier tipo tiene la misma. Antes la auditoría marcaba `abcdefghijklmnop` y no `1234!@#$`, y la lista no contaba una semilla TOTP igual.

- **NUC-12, la sync no guarda registros con la marca de secretos (2026-12-03)**: la marca `_secrets` de SEC-007 solo vale al guardar desde Dart; si llega por la sync, el núcleo rechaza la ronda en vez de guardar la contraseña en `null`. Objetivo de fuzz nuevo, `secretos_redaccion`, para la redacción y `merge`.

- **NUC-14, los scripts de PowerShell funcionan lanzados desde Git Bash (2026-12-03)**: PowerShell 5.1 heredaba las rutas de módulos de PowerShell 7 y cargaba su `Microsoft.PowerShell.Utility` ("Get-FileHash not recognized"); el runner de E2E llegó a dejar un respaldo a medias. `tool/modulos-ps51.ps1` deja en 5.1 solo las rutas de Windows PowerShell y lo cargan `run_integration_tests.ps1`, `build_release.ps1`, `tool/build.ps1`, `tool/ci-linux.ps1` y `tool/probar-respaldo-boveda.ps1`.

- **NUC-11, el CI revisa el formato del núcleo (2026-12-03)**: paso `cargo fmt --check` en el job `rust` (`rustfmt` 1.91.1, la misma de Podman). A develop había llegado `attempts.rs` sin formato.

- **SEC-014, los secretos no salen por `Debug` y la clave abierta no va al intercambio (2026-12-03)**: `Record`,
  `VaultRecord`, `SshKeyPair`, `OtpauthLink` y `TotpNow` implementan `Debug` a mano y muestran `<oculto, N bytes>`
  en lugar de los datos, la llave privada, la semilla o el código (`tests/debug_sin_secretos.rs`, en rojo antes;
  `Zeroizing` ya se oculta solo desde `zeroize` 1.9). La DEK de la bóveda abierta pasa a `LockedKey` (`locked.rs`):
  página propia del tamaño que dice el SO, `mlock` y `MADV_DONTDUMP` en Linux y Android, `VirtualLock` en Windows;
  al soltarse se pone a cero, se desbloquea y se libera. Si el SO no deja bloquear, la bóveda abre igual.
  `tests/clave_bloqueada.rs` mide `VmLck` en Podman (sube al abrir, baja al cerrar, soltar una clave no desbloquea
  otra; en rojo sin el bloqueo). Dependencias nuevas, ya presentes en el árbol: `libc` (unix) y `windows-sys` 0.61
  (Windows). `#![deny(unsafe_code)]` en el núcleo salvo `locked.rs` y el puente generado.

- **SEC-007 parte 1, los secretos salen del núcleo solo al pedirlos (2026-12-03)**: módulos `secrets.rs` y
  `password_audit.rs`. `VaultHandle.list_redacted`/`get_redacted` dan cada registro `credential` e `history` con sus
  secretos en `null` y las rutas en `_secrets` (`password`, el cuerpo de la nota segura, `sshKeyMetadata.privateKey`,
  `sshKeyMetadata.passphrase`, `customFields.N` si `isSecret`; decisión del dueño sobre las notas). `secret(id, ruta)`
  da uno solo al revelar o copiar. `put` con un registro redactado copia los secretos guardados (ocultar, reordenar o
  mover no los borra); para borrar uno se quita de `_secrets`; la marca nunca se guarda. `password_checks` porta tal
  cual las dos reglas de débil y reusada (auditoría y lista) y HIBP va por prefijo (`hibp_prefix` y `hibp_count`, SHA-1
  de RustCrypto) sin que la contraseña llegue a Dart. En Dart: `Credential.redactedSecrets`, `hasPassword`,
  `hasSecret(SecretPath...)`, el DTO lee y escribe la marca, `VaultStore`/`ICredentialRepository.revealSecret`, y la
  versión del historial de una credencial redactada sale de lo guardado. Todavía nadie lee lo redactado: C adapta sus
  pantallas y la parte 2 voltea `getAll`. E2E `secretos_test`.

- **SEC-017, los datos de Android no se copian a la nube ni a otro equipo (2026-12-03)**: Android 12+ copia los datos
  de la app de un equipo a otro aunque `allowBackup="false"`. El manifiesto apunta ahora a `android:dataExtractionRules`
  (`res/xml/data_extraction_rules.xml`), que excluye los nueve dominios (`root`, `file`, `database`, `sharedpref`,
  `external` y los `device_*`) en `<cloud-backup>` y en `<device-transfer>`. Prueba: `tool/probar-extraccion.sh` en
  Podman (`.\tool\build.ps1 -Comando 'bash tool/probar-extraccion.sh'`) arma el APK con y sin la línea del manifiesto y
  revisa las reglas con `aapt2`: en rojo sin ella, en verde con ella. Con `-E2e` además intenta la copia con `bmgr`; el
  emulador responde "Backup is not allowed" en los dos modos, con o sin las reglas, así que esa parte solo confirma que
  nada sale. `tool/build.ps1 -E2e -Comando` (nuevo) corre un comando con el emulador arrancado. `*.sh` con LF en
  `.gitattributes` (con CRLF, bash falla en Podman).
- **SEC-010, la llave de la biometría la guarda el sistema y solo abre con la huella (2026-12-03)**: `BiometricKeyStore`
  ya no deja la llave de 32 bytes en el almacén seguro: la sella con una llave del sistema que exige la biometría
  (`SystemBiometricKey`, canal `com.solokey/biometric_key`) y guarda solo el sobre (`bio_sealed_key`). **Android**
  (`BiometricKeyHandler.kt`): llave AES-GCM del Keystore con autenticación en cada uso (huella fuerte o PIN del equipo),
  invalidada al registrar una huella nueva, y `BiometricPrompt` con `CryptoObject`. **Windows** (`biometric_key.cpp`):
  credencial de Windows Hello (`KeyCredentialManager`) que firma un reto fijo; el SHA-256 de la firma es la llave AES-GCM
  del sobre. Si la llave queda invalidada se borra y el siguiente desbloqueo con la maestra la sella de nuevo
  (`VaultStore.ensureBiometrics`: solo sella si falta algo, para no pedir la huella en cada desbloqueo); si sellar
  falla al encenderla, no queda nada a medias y Ajustes la deja apagada. El autofill de Android ya no tiene su propia
  puerta: la pone el sobre al abrirse. Los textos del aviso siguen el idioma de Ajustes (`lib/l10n/load_app_l10n.dart`).
  Con datos aislados (E2E) la llave sigue en el almacén seguro salvo `--dart-define=SOLOKEY_SYSTEM_KEY=1`. Pruebas:
  `biometria_test` (en rojo si `ensureBiometrics` sella siempre), `llave_sistema_test` nueva (sella, abre y, borrada
  la llave, el sobre no abre) en verde en Windows con Windows Hello real confirmado por el dueño, y en Android en el emulador de Podman con el PIN del equipo
  (`tool/probar-llave-sistema.sh`).
- **SEC-015, los intentos fallidos de la maestra se cuentan en el núcleo (2026-12-03)**: módulo `attempts.rs`.
  `vault_open` y `migrate_from_v1` cuentan el fallo antes de Argon2id (matar la app a media derivación no lo borra),
  bajo un candado, y con plazo devuelven `lockedOut` sin probar la maestra. La cuenta va en el archivo `intentos` junto
  a la bóveda; el plazo, en memoria con reloj monótono: atrasar la hora del sistema ya no lo acorta y reiniciar la app
  lo empieza de nuevo entero. Mismo calendario que la v1 (4 libres, 15 s que se doblan, tope 15 min). Lo borran crear,
  borrar o recuperar la bóveda y el desbloqueo con el celular; la biometría no. `vault_attempts` da fallos, libres y
  plazo a la pantalla y al borrado tras N fallos (el umbral sigue en Ajustes). Fuera `brute_force_guard.dart` y su
  prueba; las llaves `bf_*` se borran al abrir. Pruebas: 7 en `attempts.rs` (rojas con el contador sin cuenta ni
  plazo), 2 en `api/vault.rs` y la E2E nueva `intentos_test`.
- **SEC-013 y SEC-010 (parte de A), la clave de la bóveda ya no sale del núcleo (2026-12-02)**: fuera
  `VaultHandle.key_copy`, `vault_open_with_key` y `SessionManager.keyCopy`. El núcleo envuelve la DEK con una llave
  nueva de 32 bytes por uso (`VaultHandle.wrap_key(WrapPurpose)`, AAD `solokey:v2:dek:bio|duk:<vault_id>`) y abre con
  `vault_open_wrapped`: una envoltura de la biometría no abre como desbloqueo remoto ni en otra bóveda.
  **Biometría y autofill**: `VaultStore.enableBiometrics` guarda la envoltura (`bio_wrapped`) y entrega la llave a
  `BiometricKeyStore` (`protect`, `unprotect`, `clear`), que D cambia por la llave del sistema con biometría (SEC-010);
  hasta entonces va en el almacén seguro. `bio_master_key` (la DEK en base64) se borra. **Desbloqueo por WiFi**: el
  escritorio guarda la envoltura (`solokey_remote_unlock_core`) y el DUK va al celular; al recibirlo, `SyncService`
  abre en el núcleo y emite `remote_unlocked`, sin clave (antes `remote_unlock_key:<base64>`, un `String` que no se
  borra); la pantalla solo termina (`completeRemoteUnlock`). Los emparejamientos anteriores contestan `not_registered`
  hasta volver a emparejar. Pruebas: `la_envoltura_solo_abre_su_uso_y_su_boveda` y
  `cambiar_maestra_y_abrir_con_envoltura` (`vault.rs`, rojo con el mismo AAD para los dos usos), E2E nueva
  `biometria_test` y `sync_v2_test` (bloquea, un DUK equivocado no abre, el bueno sí). El fuzz `boveda_archivo` abre
  con la envoltura.
- **`snow` 0.9.6 a 0.10.2, RUSTSEC-2026-0626 (2026-12-02)**: al fallar un mensaje del saludo, 0.9.6 no restauraba el
  `CipherState` (DoS con un saludo manipulado sin autenticar y, si se reintentaba el cifrado, fuga de la llave pública
  sellada). La sync no reintenta: `Initiator::finish` y `PendingResponder::accept` consumen el `HandshakeState` y lo
  sueltan con el error. Fijada a `=0.10.2` (la aprobada) y sin funciones por defecto: solo ChaChaPoly, SHA-256 y
  Curve25519 (fuera `ring`, `p256`, `blake3` y `aes-gcm` 0.11, que 0.10 trae por defecto). En 0.10 los métodos del
  `Builder` devuelven `Result` (`sync/channel.rs`). El canal es el mismo Noise IK: un equipo con 0.9.6 y otro con 0.10.2
  se entienden. Lock del fuzz al día.
- **SEC-016, la copia de la migración sin el código de recuperación viejo (2026-12-02)**: `migrate_v1::backup` solo
  escribe en `almacen_seguro.json` las llaves de `V1_BACKUP_KEYS` (`master_key_config`, `vault_metadata`,
  `security_settings`); `recovery_encrypted_master` y `recovery_key_hash` (con el código de la v1 abrían la copia) y
  cualquier otra quedan fuera aunque Dart las pase. `v1_had_recovery` se sigue calculando con lo que entra, así que la
  app aún pide el código nuevo. Prueba `la_copia_no_lleva_el_codigo_de_recuperacion_viejo` (`tests/migracion_v1.rs`).

## [1.1.0] — 2026-07-18

### Añadido

**Companion de escritorio (Windows) + Sincronización P2P E2EE**

- Servidor de sync en LAN (WebSocket sobre Shelf) con emparejamiento por QR
  (IP + puerto + token de un solo uso) e intercambio de claves **ECDH X25519**
  → `K_sync` por dispositivo; canal cifrado AES-256-GCM, multi-peer.
- **Delta-sync bidireccional** con resolución de conflictos Last-Write-Wins
  determinista (timestamp + desempate por UUID) para credenciales y carpetas.
- **Reconexión sin QR** (resume autenticado por challenge HMAC con `K_sync`
  persistida), heartbeat, auto-sync periódico y reconexión automática (M1/R1).
- **Desbloqueo remoto del PC** desde el celular vía token DUK: la clave
  maestra viaja envuelta por el canal E2EE; la contraseña maestra nunca se
  transmite ni almacena. Variante push: el PC pide aprobación al celular con
  notificación local, sin FCM (M3).
- **Botón "Sincronizar ahora" en el escritorio**: `sync_request` E2EE a los
  celulares conectados; la ronda es bidireccional.
- **Sincronización de archivos seguros** en el mismo delta (manifest + LWW +
  re-cifrado por dispositivo vía `ISecureFileRepository.applySynced`);
  protocolo retrocompatible (claves opcionales en los mensajes).
- Resumen "qué se sincronizó" (`SyncSummary` + historial persistido cifrado) y
  notificación nativa "N cambios sincronizados"; la bóveda se refresca sola
  tras aplicar un delta (invalidación de providers).
- Escritorio: instancia única, bandeja del sistema con acciones rápidas,
  autoarranque minimizado, Windows Hello (PIN/huella/rostro), atajos globales
  remapeables, command palette, master-detail responsivo, sidebar por
  secciones, drag & drop de credenciales al árbol de carpetas y persistencia
  de ventana/pestaña/sidebar.
- **Captura de QR desde la pantalla en Windows** para dar de alta TOTP
  (screen_capturer + zxing2), además del escaneo por cámara en Android.

**Bóveda y UX**

- Rediseño visual Graphite Pro + rediseño UX pantalla por pantalla (lotes
  L0–L9): detalle por tipo con TOTP en vivo (anillo 30 s), carpetas con
  breadcrumbs/árbol, salud inline, security score, estados vacíos del kit.
- Archivos seguros: cifrado en reposo, preview de imágenes descifradas solo en
  RAM con zeroing, límite de tamaño, dedupe de nombres, drag & drop,
  **búsqueda/orden (recientes/nombre/tamaño)/notas** (pipeline puro
  `visibleSecureFiles`).
- Ocultar/archivar y reordenar credenciales (migración Drift v10:
  `isHidden`/`sortOrder`, viajan en el sync); mover a carpeta desde la card.
- Transferencia: export cifrado `.skvault` selectivo (por tipo/carpeta/ids),
  import CSV (Bitwarden/1Password/Chrome) con aviso de duplicados, import de
  autenticadores `otpauth://`, backup programado y aviso de respaldo al
  desinstalar en Windows.
- Llaves SSH (tipo + metadatos + generador) y cifrado de doble sobre por
  registro (Argon2id + AES-256-GCM; revelar exige re-autenticación).
- Notificaciones nativas de rotación de contraseñas con cooldown de 24 h,
  acciones (cambiar/posponer), chequeo en background (WorkManager en Android,
  daemon de bandeja en escritorio) sin tocar el payload cifrado.
- i18n completa **es/en** (UI + capa de servicios, incluidos isolates de
  fondo), accesibilidad (Semantics, tooltips, foco por teclado) y temas
  dark/light/dim/oled con densidad configurable.

**Calidad e infraestructura**

- Red de pruebas de 0 → **510 tests** (pirámide unit → widget behavioral →
  e2e con backup/restore verificado por hash y gate `E2E_ALLOW_WIPE`).
- **Ratchet de cobertura** (piso actual 63.4 % sin generados) aplicado en
  hooks de pre-commit (analyze + suite) y pre-push (suite + gate).
- Script único de release (`build_release.ps1`): APKs universal + split por
  ABI, instalador Inno Setup, zip portable, `SHA256SUMS.txt` y log.
- Licencia **MIT**, documentación de portfolio y plantillas legales
  (privacidad/términos) para la landing.

### Corregido

- Vinculación por QR en Windows: el fallo de mDNS/Bonjour ya no impide
  generar el QR; selección de IP no virtual y regla de firewall opt-in (B2).
- Procesos duplicados de escritorio al reabrir (instancia única, B1).
- Export agrupaba por `folderId` muerto en vez de `categoryId` (B3).
- Icono de la barra de tareas de Windows con AUMID explícito
  (`WM_SETICON` + propiedades Relaunch* en el property store).
- El switch de verificación de filtraciones (HIBP) no persistía al salir de la
  pantalla (ahora vive en `AppSecuritySettings.hibpCheckEnabled`).
- Recovery codes: colisión de `base64Url` con guiones al decodificar.
- Errores de desbloqueo tipados y localizados (sin strings hardcodeados).

### Seguridad

- Zeroing verificado por tests en desbloqueo remoto y export/import.
- Guard anti fuerza bruta con backoff exponencial y wipe opcional tras N
  intentos; contador de intentos restantes en la pantalla de desbloqueo.
- Auditoría: HIBP con k-anonymity (opt-in), exclusión de SSH/passkeys de los
  chequeos de debilidad; favicons estrictamente opt-in (antes se filtraba el
  dominio de cada credencial con sitio web).
- Refactors de decisiones sensibles a funciones puras testeables
  (auto-bloqueo al volver de fondo, ruteo de taps de notificación).

## [1.0.0] — 2026-03-31 (Beta)

Primera versión pública (solo APK Android, beta):

- Bóveda local cifrada: Argon2id (64 MB, t=3, p=4) + AES-256-GCM en isolates;
  clave maestra solo en RAM con zeroing al bloquear; verificación sin
  almacenar la clave.
- Credenciales (password/API key/nota/TOTP), carpetas jerárquicas, favoritos,
  búsqueda reactiva, generador con distribución natural.
- Auditoría de seguridad (débiles/duplicadas/antiguas), recovery code de 32 B
  (hash SHA-256), auto-bloqueo por inactividad/fondo, FLAG_SECURE, limpieza
  de portapapeles temporizada.
- Autofill nativo de Android, teclado seguro anti-keylogger con layout
  barajado, autenticación biométrica contextual al copiar/revelar.
