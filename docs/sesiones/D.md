# Carril D · Plataforma y entrega

Reglas y plantilla: [`README.md`](README.md). Build: `.\build_release.ps1` (nunca `flutter build windows` suelto; el entregable de
Windows es el instalador de Inno Setup). Herramientas: [ADR-0012](../adr/0012-todo-en-podman.md) (todo en Podman, nada nuevo en
el host).

## Aprobado, para desarrollar (en orden)

Aprobado por el dueño el 2026-12-02, al cerrar la sesión de PLA-15 a 18 y PLA-9 ([`D_HECHO.md`](../archive/sesiones/D_HECHO.md)).
Los SEC del corte de la v2.0.0 ya están (SEC-011, 018, 017 y 010); PLA-19, 22, 20 y 21 ✓ (2026-12-03).

PLA-27 ✓ (2026-12-04, [`D_HECHO.md`](../archive/sesiones/D_HECHO.md)): el candidato de la v2.0.0 está listo; falta el dueño (DUE-11).

Aprobado por el dueño el 2026-12-03, al cerrar la sesión de PLA-21 (ninguna entra al corte de la v2.0.0):

| # | ID | Qué | Esf. |
|---|---|---|---|
| 1 | PLA-23 | CHANGELOG sin choques: `CHANGELOG.md merge=union` en `.gitattributes`, para que dos carriles que agregan entradas a la vez no choquen (pasó con PLA-21 y SEC-007). Probar que no duplica ni pierde entradas al mezclar | S |
| 2 | PLA-24 | Emulador más rápido: `e2e-android.ps1` arranca de una instantánea del AVD `SoloKey_E2E` ya encendido y limpio (hoy `-no-snapshot -wipe-data`, cerca de 1 min por corrida) sin dejar datos de una prueba a la siguiente | S |
| 3 | PLA-25 | Guardia de archivos rotos en el pre-commit: rechaza texto con bytes nulos o en UTF-16 (`.dart`, `.ps1`, `.sh`, `.md`) en el stage; el 2026-12-03 casi entra un nulo en `tool/canario.dart` | S |
| 4 | PLA-26 | Borrar las copias de E2E solo: un script que borra `%USERPROFILE%\SoloKey-e2e-backup-*` solo si su hash coincide con la bóveda real y nadie corre una E2E; nunca toca `SoloKey-respaldo-*`. Hoy se hace a mano al cerrar (skill `solokey` §2) | S |

## Hecho, falta el dueño

Nada.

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

### PLA-27

Hecho el 2026-12-04 ([`D_HECHO.md`](../archive/sesiones/D_HECHO.md)). Lo que conviene saber para la próxima vez:

- **`podman machine inspect` dice 2048 MB, pero la VM tiene 12 GB**: la máquina es WSL y su memoria sale de `%USERPROFILE%\.wslconfig`
  (`memory=12GB`). Medirla con `podman info --format "{{.Host.MemTotal}}"` (12,5 GB el 2026-12-04). Subirla no hace falta ni se debe
  parar la VM: tumba los contenedores de los demás proyectos (`unity-*`).
- **Un worktree nuevo no tiene `rust/dist`** (la DLL y los `.so`, sin versionar): `.\tool\build.ps1 -Nucleo -Salida rust\dist`
  (unos 2 min con la imagen ya hecha) antes del primer `flutter test` o commit de `.dart`, o el pre-commit sale en rojo.
- **`build_release.ps1 -Target inno -Develop` vacía `dist\`** (los artefactos de la entrega salen del mismo directorio): la entrega y
  el gemelo se compilan por separado y el gemelo después; la sesión general vuelve a generar la entrega al publicar.
- **Ensayo de la migración con el respaldo real**: con `SOLOKEY_DATA_DIR` la app lee un JSON y no el `.dat` de DPAPI, y un release lo
  ignora. La vía que no escribe secretos en claro: copiar `vault_guard_db.sqlite`, `flutter_secure_storage.dat` y `secure_files\`
  del respaldo a `%APPDATA%\Angel Ezequiel Barbosa Lomeli\SoloKey develop\` (el gemelo busca la v1 en su propia carpeta y DPAPI
  descifra el `.dat` porque es el mismo usuario), abrir el gemelo y que el dueño escriba la maestra. Antes y después, `sha256sum` de
  los 13 archivos del respaldo de origen.

### PLA-16 a 18

- PLA-16: `concurrency` por rama o PR con `cancel-in-progress`; en `main` no se cancela nada.
- PLA-17: `local_notifier` 0.1.6 fija el AUMID con su `appName` y creaba el acceso roto de PLA-12. `flutter_local_notifications`
  ya compila su parte de Windows (`flutter_local_notifications_windows`, ver PLA-10); los avisos de escritorio viven en
  `lib/core/services/notification_service.dart`. Probar el aviso y su icono con el instalador.
- PLA-18: el aviso de KGP sale en cada build de Android con AGP 9 (PLA-10). `nsd` se quitó el 2026-12-02: el anuncio mDNS no
  lo escuchaba nadie (nunca se llamó a `startDiscovery`; el celular toma IP y puerto del QR), y con él el bloqueo de multicast
  de PLA-13 y el permiso `CHANGE_WIFI_MULTICAST_STATE`. Quedan dos, sin arreglo en nuestras manos hoy:
  - `desktop_drop`: la 0.9.2 lo quita (PR #547 de MixinNetwork), pero subir es PLA-11 y espera a `file_picker`.
  - `workmanager` 0.10: sin versión que lo quite (issue #747, PR #744 cerrada sin merge). Se quitó con un WorkManager
    propio (PLA-21, 2026-12-03).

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
