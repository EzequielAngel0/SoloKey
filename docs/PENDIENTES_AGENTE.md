# Pendientes del agente

**Lo abierto que hacen las sesiones, en tablas.** Lo del dueño está en [`PENDIENTES_DUENO.md`](PENDIENTES_DUENO.md); lo cerrado
sale al archivo ([`archive/`](archive/README.md)); lo que cambió en el código, en [`../CHANGELOG.md`](../CHANGELOG.md).
Regla: [`README.md`](README.md) §"Regla de documentación". **Actualizado: 2026-12-04.**

Estado: `main` = v1.1.0 (2026-07-18). `develop` = integración de la **v2**, con todo decidido el 2026-11-15
([`diseno/REDISENO_V2.md`](diseno/REDISENO_V2.md) §1, ADR [0008 a 0013](adr/README.md)). Solo se publica la **v2.0.0 al final**.

## ▶ Orden

| # | Qué | Sesión | Estado |
|---|---|---|---|
| 0 | Decidir DEC-1 a DEC-10 y aprobar lo de cada carril | General | ✓ 2026-11-15 |
| 1 | Cimientos: renombrar el paquete (PLA-5) y subir dependencias (PLA-4), **sin otro carril tocando código**. En paralelo, ligera: CAL-4 ✓ y CAL-2 ✓ | D, y E | ✓ PLA-5 (2026-11-15) y PLA-4 (2026-11-19): **la fase 2 puede arrancar** |
| 2 | Sistema de diseño (DIS-1, 2, 3, 5) + imagen de build en Podman y escaneo (PLA-3, PLA-6) | B y D | ✓ PLA-6 y PLA-3 (2026-11-19); DIS-1, 2, 3 y 5 (2026-11-20; galería: `flutter run -d windows -t lib/main_galeria.dart`); guardia de contraste DIS-14 ✓ (2026-11-29, pre-commit y CI) |
| 3 | Núcleo cripto en Rust (NUC-1), con la imagen de PLA-3 | A | ✓ 2026-11-20: la app usa la cripto del núcleo; antes de `flutter test`, `run` o `build`, `.\tool\build.ps1 -Nucleo -Salida rust\dist` |
| 4 | Pantallas (PAN-10, luego PAN-1 a 9) + formato v2 y migración (NUC-2, NUC-6) + harness E2E (CAL-5 ✓ 2026-11-29; CAL-3 ✓) | C, A y E | ◐ PAN-10 y PAN-1 ✓ (2026-11-20), PAN-2 ✓ (2026-11-28), PAN-3 a PAN-7 ✓ (2026-11-29), PAN-8 y PAN-9 ✓ (2026-11-30): **todas las pantallas hechas**; PAN-11 (aviso de única copia) ✓ 2026-11-30; NUC-2 y NUC-6 ✓ (2026-11-20: la app usa la bóveda v2 y migra la v1 al desbloquear; **no abrir un build de develop con una bóveda real**; las E2E van con `SOLOKEY_DATA_DIR`) |
| 5 | Sync v2 (NUC-3 ✓ 2026-11-20), logo (DIS-4 ✓ 2026-11-20), firma (PLA-1 ✓ 2026-11-20), 200% y fuzz (CAL-1 ✓ 2026-12-03, SEG-2 ✓ 2026-11-30; amenazas SEG-1 ✓) | A, B, D y E | ◐ NUC-3 ✓ (2026-11-20: canal Noise del núcleo; v1 y v2 no sincronizan, hay que volver a emparejar); CAL-1 ✓ (2026-12-03): letra al 200 % y dos temas en cada pantalla, Windows y Android (PAN-12 de C sumó el resto); SEG-2 ✓ (2026-11-19 a 11-30): fuzz de sync (con convergencia), recuperación, cabecera y archivo de bóveda; encontró SEC-012 (✓ arreglado por A, 2026-11-20); `.skvault` ✓ (NUC-7, 2026-11-29: `respaldo_cabecera` y `respaldo_contenido`); campo TOTP ✓ (NUC-8, 2026-11-29: `totp_campo`; CSV y `otpauth://`, `importar_csv` e `importar_otpauth`, NUC-10 2026-11-29); los doce objetivos verdes, y el CI los compila |
| 6 | Rediseño sin tarjetas, formulario, sync entre celulares e icono (dueño 2026-11-30, [ADR-0014](adr/0014-sin-tarjetas.md)) | B, luego C; D en paralelo | ◐ DIS-15 y 16 ✓ (2026-11-30) → PAN-16 a 19; PLA-12 y 13 |
| 7 | Candidato de la v2.0.0 (PLA-27: versión, notas, checklist de dispositivos y ensayo del build), luego v2.0.0 a `main` con el permiso del dueño | D, luego General | ◐ el corte está ✓ y el CI de `develop` verde (2026-12-04); **PLA-27 ✓ (2026-12-04)**: versión 2.0.0, notas, checklist y ensayo del build y de la migración; ahora el dueño hace DUE-3, DUE-7 y DUE-11, y una general nueva publica |

### Corte de la v2.0.0 (dueño 2026-11-30)

**Cuando todo esto esté ✓, conviene publicar la v2.0.0.** Lo que no está aquí va después (NUC-5 con CXF, PLA-2, PLA-11, DIS-27 y 28; DIS-17 a 24 ✓ 2026-12-02).
Lo nuevo que se apruebe a partir de hoy entra al corte solo si el dueño lo dice. **El 2026-12-02 el dueño metió al corte SEC-007, 010, 011 y 013 a 018** (lo abierto del repaso de amenazas, en A, C y D).

| Quién | Qué | Estado |
|---|---|---|
| A | `snow` 0.10.2 ✓ (RUSTSEC-2026-0626, 2026-12-02), SEC-016 ✓ (2026-12-02, la copia de la migración sin el código viejo), SEC-013 y 010 ✓ en A (2026-12-02, la clave no pasa por Dart; falta la llave del sistema de D), SEC-015 ✓ (2026-12-03, intentos en el núcleo con reloj monótono), SEC-007 ✓ (2026-12-03: el núcleo da los secretos solo al revelar o copiar; la app lee todo redactado), SEC-014 ✓ (2026-12-03, `Debug` sin secretos y la DEK en página bloqueada); NUC-11 a 14 ✓ (2026-12-03: fmt en el CI, la sync rechaza la marca de SEC-007, una sola regla de débil y reusada desde el núcleo, los scripts desde Git Bash) | ✓ (2026-12-03: todo lo del corte de A) |
| B | DIS-15 sin tarjetas en el kit, DIS-16 campo de contraseña con Generar dentro (8 a 256) | ✓ (2026-11-30) |
| C | PAN-14 ✓ practicar el código, PAN-15 ✓ tableta, PAN-16 ✓ primer uso, PAN-17 ✓ formulario, PAN-18 ✓ sin tarjetas en el resto, PAN-19 ✓ sync entre celulares, PAN-12 ✓ letra al 200 % en todo, PAN-13 ✓ lector de pantalla; SEC-016 ✓ (aviso y botón para borrar la copia de la v1), SEC-011 (nada de C: lo hace `ClipboardService`) y SEC-018 ✓ (`CaptureShield`), SEC-015 ✓, SEC-013 y 010 ✓ (un solo aviso de biometría, Ajustes dice por qué no se encendió) y 007 ✓ (pantallas que piden el secreto al núcleo) | ✓ (PAN-11 a 19 y SEC-016, 018, 015, 013, 010 y 007); PAN-20 a 24 aprobadas (2026-12-03) |
| D | PLA-12 ✓ icono de la barra de tareas, PLA-13 ✓ Android como anfitrión de la sync, el falso positivo de `escaneo-deps` ✓, PLA-14 ✓ CI más corto, PLA-15 ✓ APK develop aparte, PLA-17 ✓ avisos de Windows (idioma de la app y abre al tocarlo, visto por el dueño), PLA-19 ✓ "SoloKey develop" en Windows, PLA-22 ✓ guardia de KGP, PLA-20 ✓ aviso si se perdió la config de la 1.x, PLA-21 ✓ rotación sin el plugin `workmanager`; SEC-011 ✓ portapapeles sensible, SEC-018 ✓ canal sin capturas en Windows (C lo enciende), SEC-017 ✓ sin copia de Android a la nube ni a otro equipo, SEC-010 ✓ llave del sistema con biometría | ✓; **PLA-27 ✓ candidato de la v2.0.0 (2026-12-04; notas en [`publicacion/NOTAS_2.0.0.md`](publicacion/NOTAS_2.0.0.md))**; PLA-23, 24, 25 y 26 ✓ (2026-12-04); PLA-28 a 31 aprobadas (2026-12-04) (dueño 2026-12-03, fuera del corte) |
| E | CAL-1 ✓ (2026-12-03, cada pantalla al 200 % y en dos temas), CAL-8 ✓ (portapapeles y bloqueo), CAL-9 ✓ (canario de secretos), CAL-6 ✓ (flake de escribir) | ✓ |
| Dueño | DUE-11 (revisar la app en la PC y en el emulador con la checklist de la v2 de PLA-27 en [`proceso/PRUEBAS_EN_DISPOSITIVOS.md`](proceso/PRUEBAS_EN_DISPOSITIVOS.md)); DUE-3 (llave de firma) y DUE-7 (`.skvault`) | ☐ |
| General | PR `develop` → `main`, `.\build_release.ps1` y [`publicacion/PUBLICAR.md`](publicacion/PUBLICAR.md), con su permiso; solo cuando PLA-27 y el dueño estén ✓ | ⊘ |


**Flutter 3.50.1 desde el 2026-11-28 (PLA-10)**: el equipo y `develop` usan 3.50.1, con `material_ui` en vez de
`package:flutter/material.dart`. Cada carril trae `develop` a su rama **antes de su próximo commit de `.dart`**: el
pre-commit viejo rompe la caché de Flutter de todo el equipo (CHANGELOG, PLA-10).

**Como mucho dos sesiones pesadas a la vez** (build de Flutter, Rust, Podman o emulador) y una ligera. Abrir una sesión por
prompt; `ListAgents` antes de tocar el emulador o el celular. Reglas y plantilla: [`sesiones/README.md`](sesiones/README.md).

## Prompts

En orden de carril (General, A a E); **el orden en que se abren es el del ▶**: C cierra PAN-16 a 18 (en su rama) y E cerró CAL-1 (2026-12-03); A y D
arrancan los SEC del corte (2026-12-02) en paralelo, y C cambia las llamadas cuando terminen.

Reglas comunes a todos los carriles (van dentro de cada prompt): skill `solokey`; worktree propio; **todo lo que se pueda, en
Podman, nada nuevo en el host** ([ADR-0012](adr/0012-todo-en-podman.md)); **sin pruebas unitarias ni de widgets nuevas en Dart**,
y al reescribir algo se borran sus pruebas viejas y entra su E2E ([ADR-0011](adr/0011-pruebas-e2e-principal.md)); commit de una
línea sin acentos ni firma; merge `--no-ff` a develop y `pull --ff-only` en la carpeta principal; **las propuestas nuevas (3 a
5) AL TERMINAR, no al empezar** ([`sesiones/README.md`](sesiones/README.md) regla 3, dueño 2026-11-30); resumen al final con el CI
terminado.

### General

```text
SESION GENERAL de SoloKey (C:\Proyectos\Flutter\SoloKey; la carpeta principal es SOLO tuya). NO desarrollas: decides con el
dueno, verificas y publicas con su permiso.
Carga la skill solokey. ListAgents (el emulador y el celular los comparten otras sesiones).
1. RAMAS: .\tool\escaneo-ramas.ps1 (PLA-8, solo lectura; 0 limpio, 2 hay algo, 1 error): lo ya mergeado se borra con
   -Limpiar tras ListAgents; lo viejo sin merge y las carpetas sueltas, preguntarle. En cada worktree abierto, git log
   origin/develop..: mergear lo terminado y verificado o preguntarle. Quitar worktrees solo con .\tool\quitar-worktree.ps1. Las PR de Dependabot (PLA-7) van contra develop: lo que
   mueva autofill, notificaciones, bandeja o cripto, al dispositivo antes de mergear.
2. DEPENDENCIAS: .\tool\escaneo-deps.ps1 (OSV en Podman, pub outdated y Dependabot; 0 limpio, 2 contarselo al dueno, 1 error)
   Lo de seguridad, contarselo.
3. DECISIONES: docs/PENDIENTES_DUENO.md y lo marcado ◇ en docs/sesiones/*.md, con AskUserQuestion y la recomendada primero. Lo
   aprobado pasa a "Aprobado, para desarrollar" de su carril, con orden; una decision de fondo, ademas, a docs/adr/ (siguiente
   libre en docs/adr/README.md).
4. VERIFICACIONES: lo que dejaron los carriles, en la app (Windows y el celular); lo que pida cambiar va a su carril.
   Checklist PC + celular: docs/proceso/PRUEBAS_EN_DISPOSITIVOS.md. Para DUE-11 genera ANTES los builds de develop
   (build_release.ps1 -Target all -Aab y el gemelo -Target inno -Develop; copiar dist\SoloKey-1.1.0-* fuera de dist\ antes).
   Si el clasificador bloquea los .ps1: reglas en .claude/settings.local.json o que el dueno los corra con !.
5. PUBLICAR a main: solo la v2.0.0 y solo con su permiso en esta sesion (PR develop -> main, .\build_release.ps1;
   docs/publicacion/PUBLICAR.md).
Al cerrar: actualizar el ▶ de docs/PENDIENTES_AGENTE.md, estos prompts y PENDIENTES_DUENO; el resumen para el dueno va AL
FINAL, cuando el CI del ultimo push termine.
```

### A · Núcleo en Rust (SEC del corte, luego NUC-5)

```text
SESION A de SoloKey (Nucleo: cripto, boveda, BD y sync en Rust). Desarrollas COMPLETO lo aprobado de tu carril y nada de otro.
Worktree: git worktree add ..\SoloKey-A -b feat/a-nucleo-cripto origin/develop.
Carga la skill solokey. Lee docs/sesiones/README.md, docs/sesiones/A.md, docs/adr/0003, 0008, 0009, 0010, 0011 y 0012,
docs/arquitectura/ARQUITECTURA.md y docs/seguridad/SEGURIDAD.md. ListAgents y avisa que eres el carril A.
AL EMPEZAR, confirma con el dueno (AskUserQuestion) el orden de docs/sesiones/A.md, todo dentro del corte de la v2.0.0:
primero snow 0.9.6 a 0.10.2 (RUSTSEC-2026-0626, con el fuzz de sync en verde), luego
SEC-016 (copia de la migracion sin el codigo de recuperacion viejo), SEC-013 y SEC-010 (el nucleo envuelve y abre con el
DUK y la llave del sistema con biometria que da D, sin devolver la clave a Dart), SEC-015 (intentos en el nucleo, sin la
hora del sistema), SEC-007 (el secreto solo al revelar o copiar, nada
entero en Dart) y SEC-014 (Debug sin secretos y mlock). Detalle: docs/seguridad/SEGURIDAD.md §2. Cada uno con su prueba
en rojo primero; lo que C tiene que cambiar, a C.md §"Pedido a C". AL TERMINAR propon 3 a 5 mejoras (comprobando que no
existen) como ◇ en A.md y con AskUserQuestion.
- Rust NO se instala en el host: cargo test, fuzz y builds en Podman (rust\cargo.ps1 para cargo test; clippy, .so y DLL
  con tool\build.ps1 y la imagen solokey-build de PLA-3). La DLL de Windows sale cruzada con cargo-xwin (tool\build.ps1 -Nucleo).
- Solo crates auditados (RustCrypto, zeroize, snow); nada de cripto propia. Las pruebas unitarias viven SOLO en Rust; al
  reemplazar la cripto o la BD de Dart, borra sus pruebas Dart en la misma rama.
- NUC-2: formato v2 propio desde el inicio, migracion unica con copia previa; probar con los vectores de CAL-2 y con una COPIA
  de una boveda real, NUNCA con la real del dueno (vive en este equipo).
Gates: cargo test verde en Podman, flutter analyze en 0, lo que quede de flutter test en verde; prueba que tu prueba falla.
Rama corta por ID, commit de una linea sin acentos ni firma, merge --no-ff a develop y push; luego
git -C C:\Proyectos\Flutter\SoloKey pull --ff-only origin develop (si esta en develop y limpia).
Al cerrar cada ID: CHANGELOG [Unreleased], lo hecho a docs/archive/sesiones/A_HECHO.md, el ▶ de docs/PENDIENTES_AGENTE.md,
docs/arquitectura/ARQUITECTURA.md y docs/seguridad/SEGURIDAD.md. Quita tu worktree con .\tool\quitar-worktree.ps1 al final.
Resumen AL FINAL, con el CI terminado.
```

### B · Diseño (DIS-27 y 28)

```text
SESION B de SoloKey (Diseno, sistema visual). Desarrollas COMPLETO lo aprobado de tu carril y nada de otro.
Worktree: git worktree add ..\SoloKey-B -b feat/b-<algo> origin/develop.
Carga la skill solokey (§3 gustos del dueno) y las skills interface-design, mobile-android-design y flutter-theming-apps. Lee
docs/sesiones/README.md, docs/sesiones/B.md, docs/adr/0013 y docs/diseno/REDISENO_V2.md §3 y §4. ListAgents y avisa que eres B.
AL EMPEZAR, confirma con el dueno (AskUserQuestion) el orden de docs/sesiones/B.md: DIS-27 (guardia de letra: ningun
tamano ni peso fijo en las pantallas), DIS-28 (foco de teclado visible en todas las filas del kit) y DIS-25 (ver como
daltonico en la galeria, aprobada el 2026-12-04; DIS-26 no). Si C ya cerro PAN-18 y PaperCard no tiene uso, borrala del kit. Galeria para el dueno: receta en B.md §Detalle. AL TERMINAR,
propon 3 a 5 mejoras (cada una comprobando que no existe) con AskUserQuestion; lo que elija queda aprobado en B.md.
- Decidido, no re-preguntar: Tinta y papel, Atkinson Hyperlegible Next y Mono, claro + oscuro + sistema, sin vibraciones,
  todo liso, esquinas de 12, borde fino y sombra suave, sin tarjetas con la forma "Titulo y linea" (ADR-0014, DIS-15).
- El dueno revisa en la app: deja la galeria corriendo en Windows (copia del build fuera del worktree) y dile donde abrirla.
  Letra al 200% y modo oscuro siempre. Sin pruebas unitarias ni de widgets nuevas (ADR-0011).
Gates: flutter analyze en 0, las guardias de colores y de contraste (tool/guardia_colores.dart y guardia_contraste.dart) y
flutter test en verde; antes de flutter test,
.\tool\build.ps1 -Nucleo -Salida rust\dist. Rama corta por ID, commit de una linea sin acentos ni firma, merge --no-ff a
develop y push; luego git -C C:\Proyectos\Flutter\SoloKey pull --ff-only origin develop (si esta en develop y limpia).
Al cerrar cada ID: CHANGELOG [Unreleased], lo hecho a docs/archive/sesiones/B_HECHO.md y el ▶ de docs/PENDIENTES_AGENTE.md.
Quita tu worktree con .\tool\quitar-worktree.ps1 al final. Resumen AL FINAL, con el CI terminado.
```

### C · Pantallas (fase 4)

```text
SESION C de SoloKey (Pantallas y flujos, movil y escritorio). Desarrollas COMPLETO lo aprobado de tu carril y nada de otro.
Worktree: git worktree add ..\SoloKey-C -b feat/c-<pan> origin/develop.
Carga la skill solokey (§3) y las skills interface-design, mobile-android-design y flutter-build-responsive-layout. Lee
docs/sesiones/README.md, docs/sesiones/C.md, docs/adr/0011 y 0013 y docs/diseno/REDISENO_V2.md §4. ListAgents y avisa que eres C.
Antes de empezar comprueba en el ▶ que B termino DIS-1 y DIS-2; si no, no toques pantallas.
AL EMPEZAR, confirma con el dueno (AskUserQuestion) que se hace hoy, en el orden de docs/sesiones/C.md (hoy
PAN-21, 20, 22, 24 y 23, aprobadas el 2026-12-03); un secreto
nuevo a la vista va dentro de CaptureShield (SEC-018);
los SEC entran al corte (dueno 2026-12-02, docs/seguridad/SEGURIDAD.md §2). Sin tarjetas (ADR-0014): PaperSection,
SecretBlock y lineas finas. letra_200_test revisa cada pantalla al
200 % y con las guias de accesibilidad (PAN-12 y 13): cada pantalla nueva entra ahi con RevisionLetraYTemas.revisar.
AL TERMINAR, propon 3 a 5 mejoras de pantallas (comprobando que no existen) como ◇ en C.md y con AskUserQuestion.
- Solo piezas del kit de B; si falta una, pidela a B en su doc. Solo tokens del tema, ningun color fijo.
- Cada PAN: movil Y escritorio, textos en espanol (fuente) e ingles, su E2E en Android y Windows con el harness de E (CAL-5), y
  borra las pruebas Dart viejas de lo que reemplaza. Sin pruebas unitarias ni de widgets nuevas.
- Dejala corriendo en Windows (y en el celular si ListAgents lo permite) y dile al dueno donde verla; letra al 200% y oscuro.
Gates: flutter analyze en 0, flutter gen-l10n si tocas .arb, E2E en verde. Rama corta por PAN, commit de una linea sin acentos
ni firma, merge --no-ff a develop y push; luego git -C C:\Proyectos\Flutter\SoloKey pull --ff-only origin develop.
Al cerrar cada PAN: CHANGELOG [Unreleased], lo hecho a docs/archive/sesiones/C_HECHO.md, el ▶ de docs/PENDIENTES_AGENTE.md y
docs/producto/PRODUCTO.md si cambio lo que la app hace. Quita tu worktree con .\tool\quitar-worktree.ps1 al final. Resumen AL
FINAL, con el CI terminado.
```

### D · Plataforma y entrega (PLA-23 a 26)

```text
SESION D de SoloKey (Plataforma y entrega). Desarrollas COMPLETO lo aprobado de tu carril y nada de otro.
Worktree: git worktree add ..\SoloKey-D -b chore/d-<id> origin/develop (la carpeta principal es de la general).
Carga la skill solokey. Lee docs/sesiones/README.md, docs/sesiones/D.md, docs/adr/0011 y 0012, y
docs/arquitectura/ARQUITECTURA.md. ListAgents y avisa que eres el carril D.
AL EMPEZAR, confirma con el dueno (AskUserQuestion) el orden de docs/sesiones/D.md: PRIMERO PLA-27 (candidato de la
v2.0.0: version 2.0.0, notas, checklist de dispositivos de la v2 y ensayo del build con la migracion sobre una COPIA; entra al
corte; no publicas nada), luego PLA-23 (CHANGELOG sin choques),
PLA-24 (emulador desde instantanea), PLA-25 (guardia de nulos y UTF-16) y PLA-26 (borrar copias de E2E verificadas);
esas cuatro no entran al corte. Antes del build de PLA-27, ListAgents y la memoria de la VM de Podman. Mira tambien
si se destrabo algo de "En espera" (PLA-11: una file_picker que acepte cross_file 0.4). AL TERMINAR,
propon 3 a 5 mejoras de plataforma y entrega (cada una comprobando que no existe) con AskUserQuestion; lo elegido, a D.md.
- Si `flutter --version` dice 0.0.0-unknown: borra C:\Proyectos\Flutter\flutter\bin\cache\flutter.version.json (CHANGELOG PLA-10).
Gates: flutter analyze en 0 y las pruebas que existan en verde; build_runner si tocas freezed/riverpod; prueba que tu
prueba falla. Rama corta, commit de una linea sin acentos ni firma, merge --no-ff a develop y push; luego
git -C C:\Proyectos\Flutter\SoloKey pull --ff-only origin develop (si esta en develop y limpia).
Al cerrar cada ID: CHANGELOG [Unreleased], lo hecho a docs/archive/sesiones/D_HECHO.md, el ▶ de docs/PENDIENTES_AGENTE.md y el
doc de docs/ que describa lo que cambiaste.
Quita tu worktree con .\tool\quitar-worktree.ps1 cuando todo este mergeado. Resumen AL FINAL, con el CI terminado.
```

### E · Calidad y seguridad (fases 4 y 5; la fase 1 ya está: CAL-4, CAL-3, CAL-2, SEG-1)

```text
SESION E de SoloKey (Calidad y seguridad). Desarrollas COMPLETO lo aprobado de tu carril y nada de otro.
Worktree: git worktree add ..\SoloKey-E -b test/e-<id> origin/develop.
Carga la skill solokey. Lee docs/sesiones/README.md, docs/sesiones/E.md, docs/seguridad/AMENAZAS_V2.md, docs/adr/0011 y 0012,
docs/proceso/PRUEBAS.md y PRUEBAS_INTEGRACION.md. ListAgents y avisa que eres el carril E.
AL EMPEZAR, confirma con el dueno (AskUserQuestion) que se hace hoy, en el orden de docs/sesiones/E.md: CAL-10 (candado
del runner), CAL-11 (el CI revisa que cada E2E pase por el canario), CAL-13 (secretos de la corrida en el canario), CAL-7,
CAL-14 (candado de Gradle) y CAL-12 (errores al 200 %). Ninguno bloquea la v2.0.0. Revisa cada SEC al cerrarse.
AL TERMINAR, propon 3 a 5 mejoras (comprobando que no existen) como ◇ en E.md y con AskUserQuestion.
- Reproducir el CI de Linux: .\tool\ci-linux.ps1. Vectores de la v1: vectores/v1 (no regenerar sin motivo).
- La boveda real vive en este equipo: nada de vault_e2e_test a mano. Sin pruebas unitarias ni de widgets nuevas en Dart: la
  red de la v2 son E2E (Android en Podman, Windows en local con boveda aislada y en windows-2022 en CI) y cargo test en Podman.
Rama corta por ID, commit de una linea sin acentos ni firma, merge --no-ff a develop y push; luego
git -C C:\Proyectos\Flutter\SoloKey pull --ff-only origin develop (si esta en develop y limpia).
Al cerrar cada ID: CHANGELOG [Unreleased], lo hecho a docs/archive/sesiones/E_HECHO.md, el ▶ de docs/PENDIENTES_AGENTE.md y
docs/proceso/PRUEBAS.md o docs/seguridad/SEGURIDAD.md segun toque. Quita tu worktree con .\tool\quitar-worktree.ps1 al final.
Resumen AL FINAL, con el CI terminado (gh run watch).
```

## Por carril

| Carril | Doc | Aprobado, en orden |
|---|---|---|
| A · Núcleo | [`sesiones/A.md`](sesiones/A.md) | `snow` 0.10.2 (RUSTSEC-2026-0626), SEC-016, SEC-013 y 010, SEC-015, SEC-007, SEC-014 (dueño 2026-12-02, entran al corte); NUC-5 (con CXF) después de la v2.0.0 (NUC-1, 2, 3, 6, 7, 8, 9 y 10 ✓) |
| B · Diseño | [`sesiones/B.md`](sesiones/B.md) | DIS-27 guardia de letra, DIS-28 foco de teclado visible (dueño 2026-12-03) y DIS-25 ver como daltónico (dueño 2026-12-04), fuera del corte; borrar `PaperCard`: C cerró PAN-16 a 18 y ya no la usa nada (DIS-15 a 24 y alias ✓; DIS-24 espera a que D la conecte) |
| C · Pantallas | [`sesiones/C.md`](sesiones/C.md) | PAN-21, 20, 22, 24 y 23 (dueño 2026-12-03; PAN-1 a 19 y SEC-016, 018, 015, 013, 010 y 007 ✓) |
| D · Plataforma y entrega | [`sesiones/D.md`](sesiones/D.md) | **PLA-27 candidato de la v2.0.0 (dueño 2026-12-04, va primero, entra al corte)**; SEC-011, 018, 017 y 010 ✓ (corte de la v2.0.0); PLA-19 ✓ "SoloKey develop" en Windows, PLA-22 ✓ guardia de KGP, PLA-20 ✓ aviso si se perdió la config de la 1.x, PLA-21 ✓ WorkManager propio (dueño 2026-12-02); PLA-23 a 26 (dueño 2026-12-03: CHANGELOG sin choques, emulador desde instantánea, guardia de nulos, borrar copias de E2E); PLA-15, 16, 9, 17 y 18 (`nsd`) ✓; PLA-11 en espera |
| E · Calidad y seguridad | [`sesiones/E.md`](sesiones/E.md) | CAL-10, 11, 13, 7, 14 y 12, en ese orden (dueño 2026-12-02 y 12-03, fuera del corte: no bloquean la v2.0.0); revisar cada SEC al cerrarse (SEC-007, 010, 011 y 013 a 018 aprobados en A, C y D, 2026-12-02) (CAL-1 y CAL-8 ✓ 2026-12-03, CAL-6 y CAL-9 ✓ 2026-12-02, SEG-3 ✓ 2026-11-30, SEG-2, CAL-5, CAL-4, CAL-3, CAL-2 y SEG-1 ✓) |
