# ADR-0012: Todo se compila y se prueba en Podman; nada nuevo en el host

Estado: Vigente (2026-11-15; enmienda del 2026-12-03 abajo) · Decide: el dueño

## Contexto
Regla del dueño para todos sus proyectos: lo instalado en Windows deja restos que no se limpian; lo de Podman se borra con un
comando. La v2 suma Rust, el NDK y emuladores, y la idea era instalar `rustup` en el host. El dueño lo descartó: todo se prueba
dentro de Podman.

## Decisión
- **No se instala nada nuevo en el host.** Rust, `cargo-ndk`, `cargo-xwin`, el SDK y el NDK de Android y el emulador viven en
  imágenes de Podman con prefijo `solokey-` y volúmenes con nombre.
- Lo que corre en contenedor:

  | Qué | Cómo |
  |---|---|
  | Núcleo Rust: `cargo test`, fuzz, cobertura | Imagen de Rust |
  | APK de Android con el núcleo | Imagen de build (Flutter + SDK y NDK de Android + Rust + `cargo-ndk`) |
  | DLL del núcleo para Windows | Compilación cruzada con `cargo-xwin` en la misma imagen |
  | ~~E2E de Android~~ | ~~Emulador sin pantalla dentro de Podman~~: desde el 2026-12-03 va en el host (enmienda) |
  | Escaneo de dependencias | OSV-Scanner (PLA-6) |
  | CI de Linux en local | Imagen con el SDK de `tests.yml` (CAL-3) |

- **Excepciones, por qué no hay otra forma**: una app de Windows no se compila ni corre en un contenedor Linux. Quedan en el host,
  como ya estaban: **Flutter SDK, Visual Studio 2022 (C++)** e **Inno Setup 6** para compilar, probar (E2E local con bóveda
  aislada) y empaquetar Windows; **adb** de platform-tools para el celular por USB.
- **Enmienda del 2026-12-03 (dueño): las pruebas de Android van en el emulador del host.** El AVD `SoloKey_E2E` (Android 14
  como el CI, 1.5 GB de RAM, sin audio ni cámara, datos borrados en cada arranque) corre las E2E y los `tool/probar-*.sh`
  con `tool/e2e-android.ps1`, y el APK de **debug** para esas pruebas se compila en el host con el Flutter, el SDK y el JDK
  que ya estaban. Motivo: el emulador dentro de la VM de Podman, junto al build de otra sesión, la dejaba sin memoria y la
  tumbaba. Siguen en Podman el núcleo Rust (los `.so` y la DLL), el APK de **entrega** y lo demás de la tabla.
- Cada imagen y su comando de limpieza quedan en [`../proceso/PRUEBAS.md`](../proceso/PRUEBAS.md).

## Consecuencias
- El primer build de Android en Podman descarga varios GB (SDK, NDK, Rust): se guardan en volúmenes con nombre para no repetirlo.
- El APK de entrega también sale del contenedor; `build_release.ps1` lo orquesta (carril D).
- ~~El SDK de Android del host deja de hacer falta para compilar~~: desde la enmienda lo usan las pruebas de Android.
- La caché de Gradle del host (`%USERPROFILE%\.gradle`) crece con esos builds; se borra entera sin perder nada.

## Alternativas descartadas
`rustup` y el NDK en el host (lo que preveía la propuesta original de la v2), y compilar Windows solo en CI (el dueño quiere poder
probar Windows en su PC).
