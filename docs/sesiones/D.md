# Carril D · Plataforma y entrega

Reglas y plantilla: [`README.md`](README.md). Build: `.\build_release.ps1` (nunca `flutter build windows` suelto; el entregable de
Windows es el instalador de Inno Setup). Herramientas: [ADR-0012](../adr/0012-todo-en-podman.md) (todo en Podman, nada nuevo en
el host).

## Aprobado, para desarrollar (en orden)

| # | ID | Qué | Esf. | Estado | Detalle |
|---|---|---|---|---|---|
| 1 | PLA-12 | **Icono de la barra de tareas** de Windows: la lista que abre el clic derecho muestra un icono genérico junto a "SoloKey" (captura del dueño 2026-11-30). Sospecha: el AUMID que fija la ventana para los avisos no tiene acceso directo registrado fuera del instalador; probar con el build de develop y con el instalado | S | ☐ (dueño 2026-11-30) | `windows/runner/`, `installer/` |
| 2 | PLA-13 | **Android como anfitrión de la sync** (para PAN-19): que un celular pueda abrir el servidor y anunciarse en la red (bloqueo de multicast de Wi-Fi, permisos, servidor vivo mientras la pantalla está abierta) | M | ☐ (dueño 2026-11-30) | `sync_service.dart` (`startServer`, `startDiscovery`), `android/` |
| 3 | PLA-14 | **CI más corto**: no correr `tests.yml` ni el pre-push cuando el cambio es solo `docs/` o `.md`, y bajar los ~18 min de las E2E (hoy Android 18 y Windows 16; Dart 3 y Rust 4): caché de Gradle y de cargo, emulador más ligero | M | ☐ (dueño 2026-11-30) | `.github/workflows/tests.yml`, `.githooks/pre-push` |
| 4 | | Lo de "Necesita de otros carriles": el falso positivo de `escaneo-deps` y los registrantes de plugins con fin de línea | S | ☐ | abajo |

Antes: lo aprobado está hecho ([`D_HECHO.md`](../archive/sesiones/D_HECHO.md)).

## Aprobado, sin desarrollar (el dueño dice cuándo)

Nada.

## En espera

| ID | Qué | Esf. | Lo destraba |
|---|---|---|---|
| PLA-2 | Empaquetado macOS, Linux e iOS | XL | Hardware; diferido por el dueño |
| PLA-9 | `flutter_secure_storage` 11 | S | Que el celular del dueño haya abierto un build con la 10 (la 11 ya no lee EncryptedSharedPreferences de la v9) |
| PLA-11 | `desktop_drop` 0.9 (API `onDrop` con `items`; el cambio está en [PLA-9 y PLA-10](#pla-9-y-pla-10)) | S | Una `file_picker` que acepte `cross_file` 0.4 (la 13.4.1 fija la 0.3) |

## Necesita de otros carriles

| De | Qué | Para |
|---|---|---|
| A | Estructura de `rust/` (NUC-1) | PLA-3 y el `Cargo.lock` de PLA-6 |
| General | `escaneo-deps.ps1` cuenta 1 alerta de Dependabot con la lista vacía (imprime `ALERTA # ():`, 2026-11-30): en PowerShell 5.1 `@($json \| ConvertFrom-Json)` envuelve el `[]` en vez de desenrollarlo | Que la salida 2 sea real y no diaria |
| General | `flutter test` y `pub get` reescriben con LF los cinco registrantes de plugins (`linux/flutter/generated_*`, `macos/Flutter/GeneratedPluginRegistrant.swift`, `windows/flutter/generated_*`) y con `core.autocrlf=true` salen modificados en cada carpeta; sumarlos a `.gitattributes` con `text eol=lf` | Que `git status` quede limpio tras probar |
| C | `VaultNotifier` (`vault_state_provider.dart`) escribe el estado tras cada `await` sin mirar `ref.mounted`: con Riverpod 3.5 lanza si la pantalla se cerró antes (en `unlock`, el `catch` vuelve a escribir y lanza otra vez). Hoy ninguna prueba lo toca | Que no falle el desbloqueo al salir de la pantalla a medias |

## No reabre

| Qué | Por qué |
|---|---|
| `-ExecutionPolicy Bypass` en los scripts | Lo bloquea el clasificador; `RemoteSigned` ya permite los `.ps1` locales |
| `rustup`, NDK o SDK nuevos en el host | ADR-0012 |
| Betas intermedias publicadas | DEC-10: solo la v2.0.0 al final |

## Detalle

### PLA-9 y PLA-10

- Lo que quedó fuera de PLA-4 (hecho el 2026-11-19, ver `../archive/sesiones/D_HECHO.md`). `drift`, `cryptography` y `shelf*`
  se van con el núcleo Rust: subirlos solo si lo exige otra dependencia.
- PLA-9: con la 10 instalada, la 11 solo cambia el plugin de Android; probar la subida 9 → 10 → 11 en el emulador antes de mergear.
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
