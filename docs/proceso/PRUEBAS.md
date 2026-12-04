# Pruebas de SoloKey

Qué se prueba, con qué y cómo se sabe que una prueba protege de verdad. El motor de
integración (Windows y Android, patrones anti-flaky) está en
[`PRUEBAS_INTEGRACION.md`](PRUEBAS_INTEGRACION.md); la checklist PC + celular, en
[`PRUEBAS_EN_DISPOSITIVOS.md`](PRUEBAS_EN_DISPOSITIVOS.md).

> **La red de la v2** (ADR-0011, desde 2026-11-15): E2E en Android y Windows por flujo como red principal y pruebas unitarias
> **solo en Rust**. Las pruebas Dart que quedan son de la v1 y se borran al reescribir cada parte, en la misma rama que trae su
> E2E. Todo corre en Podman salvo lo que Windows exige y las pruebas de Android, que van en el emulador del equipo ([ADR-0012](../adr/0012-todo-en-podman.md), enmienda del 2026-12-03).

## La red

| Nivel | Dónde | Cómo se corre | Notas |
|---|---|---|---|
| E2E en Windows | `integration_test/**` | `.\run_integration_tests.ps1` (local) · job `e2e-windows` (CI, `windows-2022`) | Con datos aislados (`--dart-define=SOLOKEY_DATA_DIR=<carpeta>`, NUC-6): las que borran (`vault_e2e_test`, `migracion_v1_test` con los vectores de CAL-2, `sync_v2_test` contra un par del núcleo en loopback, `letra_200_test`) solo tocan esa carpeta y sin la bandera se omiten. `captura_test` (SEC-018, solo Windows) no toca la bóveda. `llave_sistema_test` (SEC-010) usa Windows Hello de verdad: el runner le pasa `SOLOKEY_SYSTEM_KEY=1` y alguien tiene que confirmar Hello dos veces (`-Solo llave_sistema_test.dart`); sin la bandera se omite. El runner además respalda con hash la bóveda real y la restaura en `finally` (cinturón). Un archivo por invocación (instancia única) |
| E2E en Android | `integration_test/**` | `.\tool\e2e-android.ps1` (emulador `SoloKey_E2E` del equipo) · job `e2e-android` (CI, Android 14) | Compila el APK de debug en el equipo, pasa la guardia de KGP y corre todos los `*_test.dart`, uno por vez; el emulador arranca de la instantánea `limpio` del AVD (PLA-24: ya encendido y sin datos, ~30 s en vez de ~150 s en frío; no se guarda al apagar, así ninguna corrida deja nada a la siguiente), la crea sola la primera vez (~3 min), y se apaga al final. `-RehacerInstantanea` la vuelve a crear (tras actualizar el emulador o la imagen del sistema) y `-SinInstantanea` arranca en frío como antes. `-Pruebas integration_test/<archivo>.dart` corre solo ese. Con `-Script tool/probar-<x>.sh [-Argumentos ...]` corre ese script con el emulador listo: `probar-llave-sistema.sh` (SEC-010, la llave del Keystore con el PIN del emulador), `probar-extraccion.sh` (SEC-017) , `probar-config-v1.sh <APK de la 1.1.0>` (PLA-20: de la 1.1.0 real con bóveda al APK de ahora, sale el aviso) y `probar-rotacion.sh <APK de la 1.1.0>` (PLA-21: el trabajo del plugin se cancela; con el reloj adelantado `RotacionWorker` corre y avisa solo si vence algo). Necesita `rust\dist\jniLibs` (`.\tool\build.ps1 -Nucleo -Salida rust\dist`, en Podman) |
| Letra al 200 % y temas (CAL-1) | `integration_test/letra_200_test.dart` + `RevisionLetraYTemas` en `support/e2e_helpers.dart` | Con las E2E de arriba | Cada pantalla de la v2, en claro y oscuro, en español e inglés, con letra x2 y sus errores a la vista; un desborde dice pantalla, tema e idioma. En claro y oscuro pasa además las guías de accesibilidad (etiquetas, 48 × 48 y contraste en Android; en Windows la captura del contraste sale sin el texto; PAN-13, `support/accesibilidad.dart`) y `terminar()` las dice todas. Cada PAN suma su recorrido |
| Guardia de KGP (PLA-22) | `tool/guardia_kgp.dart` | `e2e-android`, sobre la salida de `flutter build apk` | Falla si un plugin fuera de la lista permitida (hoy solo `desktop_drop`, PLA-11) aplica el plugin de Kotlin; a mano: `dart tool/guardia_kgp.dart <salida del build>` |
| Canario de secretos (CAL-9) | `tool/canario.dart` + `integration_test/support/secretos_e2e.dart` | Al final de `run_integration_tests.ps1`, `tool\e2e-android.ps1`, `e2e-windows` y `e2e-android` | Busca en la salida de `flutter test` (y el logcat en Android) cada secreto de las E2E y las maestras de `vectores/v1`, tal cual, escapado en JSON y, si lleva acentos, su tramo ASCII más largo; si sale alguno, rojo con nombre, archivo y línea (nunca el valor). Un secreto nuevo de una E2E va como `const` en `secretos_e2e.dart`. Una E2E nueva de Windows entra con `Invoke-E2e` en el runner y con `shell: bash` y `2>&1 | tee -a e2e-windows.log` en el CI; un `& flutter test` suelto o un paso sin `tee` no lo ve el canario |
| Lo que protege sin verse (CAL-8) | `integration_test/seguridad_e2e_test.dart` | Con las E2E de arriba (borra: `E2E_ALLOW_WIPE`) | Lo copiado se borra al bloquear a mano, a los N s y al bloquear por inactividad; el bloqueo por inactividad llega solo. Con los mínimos de la app (10 s y 1 minuto) en tiempo real: unos 2 minutos. Hay dos temporizadores de inactividad (`AutoLockManager` en escritorio y `AppLifecycleObserver`): basta uno para que pase |
| Núcleo Rust | `rust/solokey-core/` (`src/**` y `tests/**`) | `.\rust\cargo.ps1 test` · job `rust` | En Podman; las pruebas de la v1 leen `vectores/v1/`. Clippy: `.\rust\cargo.ps1 clippy --all-targets -- -D warnings` |
| Cobertura del núcleo | `tool/coverage_rust_min.txt` | `.\rust\cobertura.ps1 [-Archivos]` · job `rust` | `cargo-llvm-cov` en Podman (imagen `solokey-cobertura`), sin `frb_generated.rs`; trinquete de líneas |
| Fuzz del núcleo | `rust/solokey-core/fuzz/` | `.\rust\fuzz.ps1 [-Objetivo <o>] [-Segundos 60]` | En Podman; un fallo deja su entrada en `fuzz/artifacts/<o>/` y se repite con `-Reproducir`. Objetivos: lo que entra de fuera ([`AMENAZAS_V2.md`](../seguridad/AMENAZAS_V2.md)) |
| Vectores de la v1 | [`vectores/v1/`](../../vectores/v1/LEEME.md) | `.\tool\vectores_v1\verificar.ps1` | Python en Podman, sin Dart; los usan `cargo test` y `migracion_v1_test`. Se regeneran desde `main` |
| Respaldo del runner | `tool/respaldo-boveda.psm1` | `.\tool\probar-respaldo-boveda.ps1` | Sobre una bóveda falsa en `%TEMP%`; correrla al tocar el módulo o `Runner.rc`. También prueba `tool\borrar-copias-e2e.ps1` (PLA-26), que borra las copias `%USERPROFILE%\SoloKey-e2e-backup-*` solo si la bóveda de hoy coincide con su `MANIFEST.json` (hash) y no corre ninguna E2E; nunca toca `SoloKey-respaldo-*`. `-Simular` solo lo dice; salida 0 = no queda ninguna, 2 = se dejó alguna |
| Dart de la v1 (se retira) | `test/**` | `flutter test` | Unitarias y de widgets de lo que aún no se reescribe; no se agregan nuevas |
| Dispositivos | PC + celular en la misma red | a mano | [`PRUEBAS_EN_DISPOSITIVOS.md`](PRUEBAS_EN_DISPOSITIVOS.md) |

## Gates

| Gate | Qué exige | Dónde |
|---|---|---|
| `pre-commit` | **antes que nada, en todo commit** la guardia de archivos rotos (`tool/guardia_archivos.sh`, PLA-25: bytes nulos, BOM de UTF-16 y caracteres de control en los `.dart`, `.ps1`, `.sh` y `.md` del stage); luego `flutter analyze` en 0, la guardia de colores (`tool/guardia_colores.dart`, DIS-8), la de contraste (`tool/guardia_contraste.dart`, DIS-14: AA en claro y oscuro; DIS-23: rojo, ámbar y verde distinguibles con daltonismo) y `flutter test` verde (solo si el commit toca `.dart`) | `.githooks/` (activar: `git config core.hooksPath .githooks`; quitan las variables `GIT_*` antes de `flutter`, ver PLA-10 en el CHANGELOG) |
| `pre-push` | `flutter test --coverage` sobre el piso de `tool/coverage_min.txt` (no corre si el push solo borra ramas o solo cambia `docs/` y `.md`, PLA-14). Necesita el núcleo en `rust\dist` (`.\tool\build.ps1 -Nucleo -Salida rust\dist`) | `.githooks/` + `tool/check_coverage.dart` |
| Antes de commitear Rust | `.\rust\cargo.ps1 test` verde (y `.\rust\fuzz.ps1` si tocaste algo que lee de fuera) | a mano, en Podman |
| CI | `analyze-test-coverage` (Dart, con las guardias de colores y de contraste); `rust`: `cargo test`, clippy, que los objetivos de fuzz compilen y cobertura de líneas sobre `tool/coverage_rust_min.txt`; `e2e-windows` y `e2e-android`. En `main`, `develop` y PRs, salvo si solo cambian `docs/` y `.md`; cachés de Gradle, NDK y Flutter en Android (PLA-14). Un push nuevo a la misma rama o PR cancela la corrida que iba, salvo en `main` (PLA-16) | `.github/workflows/tests.yml` (Flutter 3.50.1) |

Los dos pisos de cobertura son **trinquetes**: se suben al cubrir más y nunca se bajan para que pase un cambio. El de Dart
(`coverage_min.txt`) tiene una excepción del dueño (2026-11-20): la rama que mueve código a Rust y borra sus pruebas Dart
(ADR-0011), la de C que reescribe una pantalla y borra sus pruebas de widgets, o la de B que suma una pieza al kit sin pruebas
Dart (dueño, 2026-11-29; la cubre la E2E de la galería, CAL-1), fija el piso en lo medido, redondeado hacia abajo a un decimal, y
lo dice en su CHANGELOG (NUC-1: de 63,4 a 63,2; PAN-1: de 60,4 a 55,6; DIS-11 y 12: de 48,9 a 48,1; NUC-7: de 48,1 a 47,2; DIS-13: de 47,2 a 46,5; NUC-8: de 46,5 a 46,1; NUC-9: de 46,1 a 45,8; NUC-10: de 45,8 a 44,2; PAN-5 con NUC-8, 9 y 10 al juntarse en develop: 42,7). Se retira cuando no queden pruebas Dart.
El de Rust (`coverage_rust_min.txt`, CAL-5) no tiene excepción.

**Runners**: el CI corre en máquinas de GitHub (`ubuntu-latest` y `windows-2022`), gratis por ser un repo público. **No hay
runners propios**: nada que encender ni apagar; esperar el resultado con `gh run watch`. Por qué: [ADR-0007](../adr/0007-red-de-calidad-y-ci.md).

## Reglas

1. **Toca código, toca su prueba**: lo del núcleo, `cargo test` (y un objetivo de fuzz si lee algo de fuera); una pantalla o un
   flujo, su E2E en Android y Windows, revisada con `RevisionLetraYTemas`. Nada de pruebas unitarias ni de widgets nuevas en Dart.
2. **Prueba que tu prueba falla.** Después de escribirla, revierte el arreglo, mírala en ROJO y restaura. Un test que nunca se vio en rojo no ha demostrado nada.
3. **El modo de fallo importa.** "Sin red" es una conexión que LANZA, no un par que contesta con un campo vacío; un archivo corrupto no es un archivo ausente. Cada guard vive en uno solo de esos caminos.
4. **Fixtures con datos reales.** Antes de inventar el formato de un campo, míralo en lo que la app guarda o el par manda de verdad (blob cifrado, payload de sync, fecha).
5. **Rojo en CI y verde en local casi siempre es el sistema operativo** (CI es Linux, el equipo es Windows): reprodúcelo en un contenedor Linux con el SDK de `tests.yml` antes de subir timeouts o llamarlo "flaky". Busca `Platform.isX`, rutas, fuentes y rasterizado.
6. **CI verde no prueba que el gate siga vivo.** Si un cambio de dependencias deja un paso sin analizar nada, sigue en verde: lee la salida, no solo el código de salida.
7. **Letra al 200 % y modo oscuro**: cada pantalla de la v2 pasa por `RevisionLetraYTemas.revisar` con datos LARGOS (y sus
   errores a la vista) en los dos temas y los dos idiomas. La pantalla vacía casi nunca se desborda; la que trae datos sí.

## Trampas conocidas

- No `pumpAndSettle` con timers vivos (el anillo de TOTP usa `Timer.periodic`): avanza con `pump(duration)`.
- Tras `enterText` en la búsqueda, avanza más de 250 ms (debounce).
- En Windows, `integration_test` corre **un archivo por invocación** (instancia única de la app).
- El build de prueba de escritorio comparte el almacenamiento con la app instalada (`%APPDATA%\<CompanyName>\<ProductName>` de `Runner.rc`, el `.dat` de `flutter_secure_storage` y la v1 en `Documents\vault_guard_db.sqlite`) salvo con `SOLOKEY_DATA_DIR`. **Un build de develop sin la bandera migra la bóveda v1 al desbloquear**: nunca con la del dueño.

## Dispositivos y emulador

**Antes de tocar el emulador, el celular o un build pesado: `ListAgents`** (son de todo el equipo, también de otros proyectos).

| Para | Cómo |
|---|---|
| Ver qué hay conectado | `flutter devices` (Windows, el emulador y el celular por USB o `adb pair`) |
| Emulador de Android | AVD `Pixel_9`: `C:\Android\Sdk\emulator\emulator.exe -avd Pixel_9` (Android Studio no hace falta) |
| Emulador de las E2E | AVD `SoloKey_E2E`: API 34 `google_apis` x86_64 como el CI, 1.5 GB de RAM, 2 núcleos, sin audio ni cámara, datos de 3 GB y arranque en frío sin instantáneas (2026-11-30: ocupa ~20 MB apagado y vacío) |
| Correr en debug | `flutter run -d <id>`; en Windows, `flutter run -d windows` **abre la bóveda REAL** del dueño (comparte el almacenamiento): leer sí, nada destructivo |
| APK para el emulador | `flutter build apk --debug --dart-define=SECURE_KEYBOARD_ORDERED=1` (o el mismo `--dart-define` en `flutter run`): teclado seguro en orden para manejarlo por `adb`. Un build release lo ignora y siempre baraja (dueño, 2026-11-19) |
| Solo el emulador | El celular W555 **no** se usa en este proyecto (dueño, 2026-11-19). Las pruebas usan `SoloKey_E2E` en `emulator-5560` (`tool\e2e-android.ps1` fija `ANDROID_SERIAL`); el puerto 5554 es del emulador de otro proyecto |
| Letra al 200% | `adb shell settings put system font_scale 2.0`; al terminar, de vuelta a `1.0` |
| Modo oscuro | `adb shell cmd uimode night yes` (y `no` para volver) |
| El celular del dueño | Es su teléfono con su bóveda: **nunca desinstalar la app** (borra la bóveda). Instalar encima con `adb install -r`; si la firma no coincide, parar y preguntarle |
| Al terminar | Dejar la app corriendo (emulador o Windows) para que él la vea, letra al 100%; sin capturas, solo decirle dónde está |

La prueba física de la v2 en la PC y el emulador (sync incluida) tiene su checklist: [`PRUEBAS_EN_DISPOSITIVOS.md`](PRUEBAS_EN_DISPOSITIVOS.md).

## Reproducir CI en Linux (Podman)

`tool/ci-linux.ps1` (CAL-3) corre los pasos del job `analyze-test-coverage` de `tests.yml` (pub get, analyze, test con
cobertura y su gate) en Podman, con la misma versión de Flutter, leída de `tests.yml`:

| Para | Comando |
|---|---|
| El CI entero | `.\tool\ci-linux.ps1` (dice VERDE o ROJO y sale con el código del paso que falló) |
| Otra cosa | `.\tool\ci-linux.ps1 -Comando 'flutter test test/core'` |
| Sacar archivos | `-Salida <carpeta>`: se monta en `/out` (así salen los vectores de CAL-2) |
| Tras subir Flutter en `tests.yml` o cambiar el `Containerfile` | Nada: la etiqueta lleva la versión y el hash del `Containerfile`, la imagen nueva se construye sola; la vieja se borra con `podman rmi` |
| Borrarlo todo | `podman rmi localhost/solokey-ci-linux:<versión>-<hash>; podman volume rm solokey-pub-cache` |

La imagen `localhost/solokey-ci-linux:<versión>` sale de `tool/ci-linux/Containerfile` (Ubuntu 24.04 y el tarball oficial de
Flutter): `ghcr.io/cirruslabs/flutter` no publica las versiones que usamos. El árbol se copia dentro del contenedor en vez de compilar sobre el
montaje, porque `pub get` escribe rutas de Linux en `.dart_tool` y dejaría el árbol de Windows sin poder correr sus tests.

Para el núcleo en Rust ([ADR-0008](../adr/0008-nucleo-en-rust.md)) nada va al host:

| Qué | Imagen | Comando | Borrarlo |
|---|---|---|---|
| `cargo test` | `docker.io/library/rust:1.91-slim-bookworm` | `.\rust\cargo.ps1 test` | `podman volume rm solokey-cargo-registry solokey-cargo-target` |
| Clippy (la imagen `slim` no lo trae) | `localhost/solokey-build` | `.\tool\build.ps1 -Comando 'cd rust && cargo clippy --locked --all-targets -- -D warnings'` | ver abajo |
| `.so` por ABI y `solokey_core.dll` | `localhost/solokey-build` | `.\tool\build.ps1 -Nucleo -Salida rust\dist` → `rust\dist\jniLibs\<abi>\` y `rust\dist\solokey_core.dll`. **Hace falta antes de `flutter test`, `run` o `build`** (NUC-1): la app carga el núcleo desde ahí | ver abajo |
| Puente `flutter_rust_bridge` | `localhost/solokey-build` | `.\rust\puente.ps1` regenera `lib/core/infrastructure/rust/` y `src/frb_generated.rs` tras cambiar `src/api/` | ver abajo |
| Fuzz (SEG-2) | `localhost/solokey-fuzz:<nightly>` (`rust/solokey-core/fuzz/Containerfile`: nightly fijado y `cargo-fuzz`) | `.\rust\fuzz.ps1` | `podman rmi localhost/solokey-fuzz:<nightly>; podman volume rm solokey-fuzz-corpus solokey-fuzz-target` |

## Build y E2E de Android en Podman (PLA-3)

Ni el SDK ni el NDK de Android ni Rust van al host ([ADR-0012](../adr/0012-todo-en-podman.md)). `tool/build.ps1` construye la
imagen si falta, copia el árbol dentro del contenedor (como `ci-linux.ps1`) y deja lo que sale en `build\podman\`:

| Para | Comando |
|---|---|
| APK release | `.\tool\build.ps1` → `build\podman\app-release.apk` |
| APK "SoloKey develop" (PLA-15) | `.\tool\build.ps1 -Develop` → `build\podman\SoloKey-develop.apk`: id `com.angelezequiel.solokey.develop` y ese nombre, con su propia bóveda; se instala junto a la app publicada sin tocarla (firmado como el release). Gradle lo toma de `SOLOKEY_DEVELOP=1` |
| Instalador "SoloKey develop" de Windows (PLA-19) | `.\build_release.ps1 -Target inno -Develop` (en el host, como el normal) → `dist\SoloKey-develop-<ver>-setup.exe`: otro `.exe`, nombre, carpeta de datos y almacén seguro, AUMID y `AppId`; se instala junto a la app publicada y no ve su bóveda. Para probar en este equipo lo que toca la bóveda (avisos, Hello, arranque) |
| Entregable de Android | `.\build_release.ps1 -Target android [-Aab] [-Obfuscate]` (usa `tool\build.ps1`; Windows e Inno siguen en el host) |
| Otra cosa | `.\tool\build.ps1 -Comando '<bash>'`; lo que se copie a `$SALIDA` sale en `build\podman\` (o en `-Salida <carpeta>`) |
| E2E de Android | **Ya no va aquí** (dueño, 2026-12-03): `.\tool\e2e-android.ps1`, en el emulador del equipo (fila "E2E en Android" arriba). `-E2e` sigue en `tool\build.ps1` mientras las sesiones se pasan; no usarlo para pruebas nuevas |
| Borrarlo todo | `podman images --filter reference=localhost/solokey-e2e -q \| % { podman rmi $_ }; podman images --filter reference=localhost/solokey-build -q \| % { podman rmi $_ }; podman volume rm solokey-gradle solokey-xwin solokey-build-target` |

Las imágenes salen de `tool/build/Containerfile` (etapa `build`: Ubuntu 24.04, Flutter de `tests.yml`, JDK 17, SDK y NDK de
Android, Rust 1.91.1 con `cargo-ndk`, `cargo-xwin` y `flutter_rust_bridge_codegen`; etapa `e2e`: la de build más el emulador y
la imagen de sistema de Android 14). La etiqueta es `<flutter>-<hash de la receta>`: tocar el `Containerfile` construye una
imagen nueva y la vieja queda para `podman rmi`. Cachés en volúmenes con nombre: `solokey-pub-cache` (compartido con
`ci-linux.ps1`), `solokey-gradle`, `solokey-cargo-registry` (compartido con `rust/cargo.ps1`), `solokey-xwin` (el CRT y el SDK de
Windows que baja `cargo-xwin`) y `solokey-build-target`.

Firma: `tool/build.ps1` monta en solo lectura la llave debug del host (`%USERPROFILE%\.android\debug.keystore`). Sin ella
cada contenedor crea una llave nueva y el APK no se instala encima del que ya está en el celular (habría que desinstalar, y eso
borra la bóveda). Para comprobarlo: `apksigner verify --print-certs` dentro de la imagen y `keytool -list -v` sobre la llave. La llave de
release (PLA-1) y la rotación desde la debug: [`publicacion/PUBLICAR.md`](../publicacion/PUBLICAR.md) §"Firma de Android".

| Escaneo | Imagen | Comando | Borrarlo |
|---|---|---|---|
| Dependencias (PLA-6) | `ghcr.io/google/osv-scanner:v2.7.0` (fijada por digest en el script) | `.\tool\escaneo-deps.ps1 [-Forzar]` | `podman rmi ghcr.io/google/osv-scanner:v2.7.0` |
