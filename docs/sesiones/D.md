# Carril D · Plataforma y entrega

Reglas y plantilla: [`README.md`](README.md). Build: `.\build_release.ps1` (nunca `flutter build windows` suelto; el entregable de
Windows es el instalador de Inno Setup). Herramientas: [ADR-0012](../adr/0012-todo-en-podman.md) (todo en Podman, nada nuevo en
el host).

## Aprobado, para desarrollar (en orden)

Aprobado por el dueño el 2026-12-02, al cerrar la sesión de PLA-15 a 18 y PLA-9 ([`D_HECHO.md`](../archive/sesiones/D_HECHO.md)).
Los SEC (dueño 2026-12-02) **entran al corte de la v2.0.0** y van primero; las PLA-19 a 22 no entran salvo que el dueño lo
diga, y PLA-19 va antes que las otras porque destraba la prueba de PLA-17.

| # | ID | Qué | Esf. | Estado | Detalle |
|---|---|---|---|---|---|
| 1 | SEC-017 | `android:dataExtractionRules` que excluya todo en `cloud-backup` y `device-transfer` (Android 12+ copia los datos aunque `allowBackup="false"`) | S | ☐ (entra al corte) | [`SEGURIDAD.md`](../seguridad/SEGURIDAD.md) §2 |
| 2 | SEC-011 | Lo copiado marcado como sensible: `EXTRA_IS_SENSITIVE` en Android 13+ y fuera del historial de Windows (Win+V y su nube); C lo usa | S | ☐ (entra al corte) | [`SEGURIDAD.md`](../seguridad/SEGURIDAD.md) §2 |
| 3 | SEC-018 | Canal nativo de Windows con `SetWindowDisplayAffinity(WDA_EXCLUDEFROMCAPTURE)` mientras haya un secreto a la vista; C lo enciende y apaga | S | ☐ (entra al corte) | [`SEGURIDAD.md`](../seguridad/SEGURIDAD.md) §2 |
| 4 | SEC-010 | Llave del sistema que exige la biometría (Keystore con autenticación del usuario en Android, Windows Hello en Windows) para que el núcleo envuelva la clave con ella (SEC-013 de A) | M | ☐ (entra al corte); con A | [`SEGURIDAD.md`](../seguridad/SEGURIDAD.md) §2 |
| 5 | PLA-19 | "SoloKey develop" en Windows: instalador aparte (otro AppId, AUMID, nombre y carpeta de datos) que se instala junto a la app publicada sin tocar la bóveda real | M | ☐ | [PLA-19 a 22](#pla-19-a-22) |
| 6 | PLA-20 | Android: al arrancar, `checkUpgradeStatus()` de `flutter_secure_storage` 11; si un salto de la 1.x a la v2.0.0 perdió la configuración, decirlo y mandar a importar el respaldo en vez de arrancar como nueva | S | ☐ | [PLA-19 a 22](#pla-19-a-22) |
| 7 | PLA-22 | Guardia de KGP en el CI: falla si aparece un plugin nuevo que aplica el plugin de Kotlin (permitidos hoy `desktop_drop` y `workmanager_android`) | S | ☐ | [PLA-19 a 22](#pla-19-a-22) |
| 8 | PLA-21 | Rotación con un WorkManager propio en Kotlin, sin el plugin `workmanager` (el último con KGP sin arreglo arriba, PLA-18) | M | ☐ | [PLA-19 a 22](#pla-19-a-22) |

## Hecho, falta el dueño

| ID | Qué | Falta de ti | Luego el agente |
|---|---|---|---|
| PLA-17 | Avisos de Windows con `flutter_local_notifications`, sin `local_notifier` | Ver que el aviso de sync o de rotación salga con el nombre y la S, y que tocarlo abra la app. **Con el "SoloKey develop" de Windows (PLA-19)**: el instalador de develop normal abriría tu bóveda real y la migraría a la v2 | Si algo falla, arreglarlo; si no, nada |

## Aprobado, sin desarrollar (el dueño dice cuándo)

Nada.

## En espera

| ID | Qué | Esf. | Lo destraba |
|---|---|---|---|
| PLA-2 | Empaquetado macOS, Linux e iOS | XL | Hardware; diferido por el dueño |
| PLA-11 | `desktop_drop` 0.9 (API `onDrop` con `items`; el cambio está en [PLA-9 y PLA-10](#pla-9-y-pla-10)). La 0.9.2 ya no aplica el plugin de Kotlin: cierra también esa parte de PLA-18 | S | Una `file_picker` que acepte `cross_file` 0.4 (la 13.4.1 fija la 0.3) |

## Necesita de otros carriles

| De | Qué | Para |
|---|---|---|
| A | Estructura de `rust/` (NUC-1) | PLA-3 y el `Cargo.lock` de PLA-6 |
| C | `VaultNotifier` (`vault_state_provider.dart`) escribe el estado tras cada `await` sin mirar `ref.mounted`: con Riverpod 3.5 lanza si la pantalla se cerró antes (en `unlock`, el `catch` vuelve a escribir y lanza otra vez). Hoy ninguna prueba lo toca | Que no falle el desbloqueo al salir de la pantalla a medias |

## No reabre

| Qué | Por qué |
|---|---|
| `-ExecutionPolicy Bypass` en los scripts | Lo bloquea el clasificador; `RemoteSigned` ya permite los `.ps1` locales |
| `rustup`, NDK o SDK nuevos en el host | ADR-0012 |
| Betas intermedias publicadas | DEC-10: solo la v2.0.0 al final |

## Detalle

### PLA-19 a 22

- PLA-19: lo que hoy es fijo y chocaría con la app publicada: la carpeta de datos (`data_location.dart`; `SOLOKEY_DATA_DIR`
  no vale, solo existe fuera de release), el almacén seguro de Windows, el AUMID y el GUID del activador de PLA-17
  (`notification_service.dart`), el nombre del `.exe` y del runner, y el `AppId` de `installer/SoloKey.iss`. Como en Android
  (PLA-15): una bandera de build (`build_release.ps1 -Develop` o similar) y nada cambia sin ella. Probar que con las dos
  instaladas la publicada sigue abriendo su bóveda sin tocarla (comparar hash antes y después).
- PLA-20: `checkUpgradeStatus()` (11.2.0) informa datos perdidos por una subida directa de mayor. Se reproduce en el emulador:
  la 1.1.0 con una bóveda de prueba y encima, sin pasar por la 10, un APK de `develop`. La pantalla o el aviso, con C (y el
  texto en los ARB es/en). El aviso de las notas sigue en `publicacion/PUBLICAR.md` §"Android desde la 1.x".
- PLA-21: `main.dart` registra hoy `callbackDispatcher` con el plugin (`rotationCheck` cada 24 h) y corre
  `runBackgroundRotationCheck()` en un isolate de fondo. Un `Worker` de Kotlin puede levantar un `FlutterEngine` sin pantalla
  con un punto de entrada de Dart, como ya hace `AutofillAuthActivity` con `autofillEntrypoint`. Al quitar el plugin, el aviso
  de KGP queda solo con `desktop_drop` (PLA-11) y la guardia de PLA-22 se ajusta.
- PLA-22: el aviso sale de `flutter build apk` ("plugins that apply Kotlin Gradle Plugin (KGP): ..."); comparar esa lista con
  la permitida en el job `e2e-android`, que ya compila el APK. Ver la guardia en rojo con un plugin de más antes de mergear.

### PLA-16 a 18

- PLA-16: `concurrency` por rama o PR con `cancel-in-progress`; en `main` no se cancela nada.
- PLA-17: `local_notifier` 0.1.6 fija el AUMID con su `appName` y creaba el acceso roto de PLA-12. `flutter_local_notifications`
  ya compila su parte de Windows (`flutter_local_notifications_windows`, ver PLA-10); los avisos de escritorio viven en
  `lib/core/services/notification_service.dart`. Probar el aviso y su icono con el instalador.
- PLA-18: el aviso de KGP sale en cada build de Android con AGP 9 (PLA-10). `nsd` se quitó el 2026-12-02: el anuncio mDNS no
  lo escuchaba nadie (nunca se llamó a `startDiscovery`; el celular toma IP y puerto del QR), y con él el bloqueo de multicast
  de PLA-13 y el permiso `CHANGE_WIFI_MULTICAST_STATE`. Quedan dos, sin arreglo en nuestras manos hoy:
  - `desktop_drop`: la 0.9.2 lo quita (PR #547 de MixinNetwork), pero subir es PLA-11 y espera a `file_picker`.
  - `workmanager` 0.10: sin versión que lo quite. Arriba, issue #747 abierta (2026-11-25) y PR #744 cerrada sin merge. El
    dueño aprobó quitarlo con un WorkManager propio (PLA-21, 2026-12-02).

### PLA-9 y PLA-10

- Lo que quedó fuera de PLA-4 (hecho el 2026-11-19, ver `../archive/sesiones/D_HECHO.md`). `drift`, `cryptography` y `shelf*`
  se van con el núcleo Rust: subirlos solo si lo exige otra dependencia.
- PLA-9, hecho el 2026-12-02: la 11 ya no lee lo que la 1.x guardó en Android; aviso para las notas de la v2.0.0 en
  [`publicacion/PUBLICAR.md`](../publicacion/PUBLICAR.md) §"Android desde la 1.x".
- PLA-10, hecho el 2026-11-28 y 29 ([`../archive/sesiones/D_HECHO.md`](../archive/sesiones/D_HECHO.md)).
- PLA-11: en `secure_files_screen.dart`, `onDragDone` → `onDrop(DropDetails)` con `items.whereType<DropFileItem>()` y
  `item.file`, `onDragEntered/Exited` → `onEnter/onLeave()` y `acceptedKinds: {DropItemKind.file}`; los bytes se leen dentro de
  `onDrop` (al volver, el temporal de la transferencia ya no existe).
- Escritorio (PLA-10): lo que haga la ventana va por `lib/app/desktop_window.dart`, nunca por `getCurrent()` directo (devuelve la
  ventana activa, que tras el menú de la bandeja es la de nativeapi). Para probar sin tocar el ratón: la ventana se esconde con
  `WM_SYSCOMMAND SC_CLOSE` (un `WM_CLOSE` crudo no se puede cancelar) y el icono recibe `WM_USER+1` en la ventana oculta
  "NativeApi Host" con `uID = 0x04000000 + n`.
- PLA-10: el CI de Windows sigue en `windows-2022`: con Visual Studio 18 (`windows-latest`) `local_auth_windows` y
  `flutter_local_notifications_windows` no compilan (`<experimental/coroutine>`, aviso del carril E).

### PLA-1

Hecho el 2026-11-20 ([`../archive/sesiones/D_HECHO.md`](../archive/sesiones/D_HECHO.md)). Cómo funciona y qué respaldar:
[`publicacion/PUBLICAR.md`](../publicacion/PUBLICAR.md) §"Firma de Android". El dueño eligió rotar la llave (no desinstalar).
- La llave **no se regenera nunca**: `-GenerarLlave` se niega si existe. Sin la carpeta no hay entregable de Android.
- Si algún día `minSdk` llega a 28, la debug deja de hacer falta para firmar (v1 y v2 solo sirven para Android 8 o menos).

### PLA-3

Hecho el 2026-11-19 ([`../archive/sesiones/D_HECHO.md`](../archive/sesiones/D_HECHO.md)); cómo se usa, en
[`proceso/PRUEBAS.md`](../proceso/PRUEBAS.md) §"Build y E2E de Android en Podman".
- El E2E de Windows en el CI es el job `e2e-windows` de E (CAL-5), en `windows-2022` porque el VS 18 de `windows-latest` no
  compila dos plugins: aquí no se duplicó.
- Las librerías del núcleo salen sin símbolos exportados hasta que A genere el puente de `flutter_rust_bridge`: hoy prueban la
  cadena (NDK, tres ABI y `cargo-xwin`), no se cargan desde la app.
- Hallazgo para la v2: la app espera el permiso de notificaciones **antes** de `runApp` (`main.dart`, `notifications.initialize()`);
  en Android 13+ la primera apertura se queda en el splash hasta contestar el diálogo. El E2E lo esquiva instalando con `-g`.

## Detalle: escaneos (PLA-6 a 8)

Los corre **solo la sesión general**, a diario, al empezar (pasos 1 y 2 de su prompt). Los tres: solo lectura salvo `-Limpiar`,
`.ps1` en ASCII, salida **0 = limpio, 2 = hay algo que contarle al dueño, 1 = error**.

**PLA-6, `tool\escaneo-deps.ps1`** (hecho el 2026-11-19; imagen `ghcr.io/google/osv-scanner:v2.7.0` fijada por digest y
`-Umbral`/`-Imagen` para ver el gate en 2 y en 1)
1. OSV-Scanner en Podman, imagen fijada por versión y digest (`ghcr.io/google/osv-scanner`), repo montado de solo lectura:
   `scan source -r --format json`. Hallazgo = severidad alta o crítica **con versión que lo arregla**; sin arreglo, aviso.
   Probado a mano el 2026-11-15 con `ghcr.io/google/osv-scanner:v2.2.1 scan source --lockfile /src/pubspec.lock`
   (`MSYS_NO_PATHCONV=1` en Git Bash): 203 paquetes, sin vulnerabilidades.
2. `flutter pub outdated --json` (Flutter va en el host): cuenta lo que tiene versión nueva compatible y los mayores pendientes
   (estos últimos alimentan PLA-4).
3. `gh api repos/<dueño>/SoloKey/dependabot/alerts?state=open`: las alertas abiertas de GitHub.
4. Guarda el resultado del día en `.claude\estado\escaneo-deps.json` (local) y con `-Forzar` vuelve a medir.

**PLA-7, Dependabot** (hecho el 2026-11-30; alertas encendidas, *security updates* apagadas; el `.yml` se activa al llegar a
`main`, la rama por defecto, que es de donde Dependabot lo lee)
- `.github/dependabot.yml`: `pub` en `/` y `github-actions` en `/`; `target-branch: develop`; los lunes; minor y patch agrupados;
  `cooldown` de 7 días (14 los mayores) para no recibir versiones recién publicadas; `commit-message.prefix: chore`.
- Encender **solo las alertas** (`gh api -X PUT repos/<dueño>/SoloKey/vulnerability-alerts`). Las *security updates*
  automáticas se quedan apagadas: abren su PR contra `main`, que es del dueño; el arreglo entra por `develop` como todo.
- Las PR de Dependabot corren el CI en las máquinas de GitHub (repo público, gratis). La general las revisa: lo que mueva
  autofill, notificaciones, bandeja o cripto se prueba en el dispositivo antes de mergear.

**PLA-8, `tool\escaneo-ramas.ps1`** (hecho el 2026-11-30; el `pre-push` salta los push que solo borran ramas, y `-Limpiar`
borra todas las de `origin` en un solo push)
- Worktrees y ramas locales y remotas cuya punta ya entró a `develop` con un merge `--no-ff` (una rama recién creada desde
  `develop` NO cuenta); carpetas `..\SoloKey-*` que ya no son worktree; ramas remotas sin merge ni PR de más de 7 días.
- `-Limpiar` borra solo lo terminado y quita los worktrees con `tool\quitar-worktree.ps1` (nunca `git worktree remove` a
  secas); lo que no está mergeado se le pregunta al dueño. Antes de `-Limpiar`, `ListAgents`.
- Nunca toca `main`, `develop` ni las ramas de Dependabot con PR abierta.

**Al construirlos**: prompt de la general (`../PENDIENTES_AGENTE.md`, pasos 1 y 2), tabla de comandos de `CLAUDE.md`, regla
en la skill `solokey` §Máquina y `../seguridad/SEGURIDAD.md` §4.
