# Carril B · Diseño (sistema visual)

Reglas y plantilla: [`README.md`](README.md). Decisión de diseño: [ADR-0013](../adr/0013-diseno-idioma-y-experiencia-v2.md); tokens
de partida en [`../diseno/REDISENO_V2.md`](../diseno/REDISENO_V2.md) §3. Antes de diseñar: skills `interface-design`,
`mobile-android-design` y `flutter-theming-apps`, y la skill `solokey` §3.

## Aprobado, para desarrollar (en orden)

| # | ID | Qué | Esf. | Estado | Detalle |
|---|---|---|---|---|---|
| 1 | DIS-27 | Guardia de letra: ningún tamaño ni peso de letra fijo en las pantallas, solo el tema | S | ☐ (dueño 2026-12-03) | Ver abajo |
| 2 | DIS-28 | Foco de teclado visible en todas las filas del kit (anillo de tinta de 2) | S a M | ☐ (dueño 2026-12-03) | Ver abajo |

Fuera del corte de la v2.0.0 salvo que el dueño diga otra cosa. Lo último: DIS-15, DIS-16 y los alias de la v1 ✓
(2026-11-30); DIS-18, 17, 20, 19, 21, 22, 23 y 24 ✓ (2026-12-02), en [`B_HECHO`](../archive/sesiones/B_HECHO.md). Cuando C termine PAN-18,
B borra `PaperCard` (PAN-16 y 17 ya no la usan, 2026-12-02; ver abajo).

## Necesita de otros carriles

| De | Qué | Para |
|---|---|---|
| D | DIS-24: conectar la capa monocroma que ya genera B: `adaptive_icon_monochrome: "assets/logo/solokey_adaptive_mono.png"` en `flutter_launcher_icons` de `pubspec.yaml`, `dart run flutter_launcher_icons` (suma `<monochrome>` a `mipmap-anydpi-v26/ic_launcher.xml` y los `drawable-*/ic_launcher_monochrome.png`) y verlo en el emulador con "Iconos con tema" | Icono con tema en Android 13+ |
| C | PAN-17: el campo de contraseña con `SecretField(onGenerate:, generateTooltip:)` y el largo con `LengthField` (8 a 256); fuera el botón Generar suelto y el deslizador de `password_generator_panel.dart` (DIS-16) | Formulario |
| C | PAN-16 a 18: agrupar con `PaperSection` (o `SectionHead` en listas), el código de recuperación con `SecretBlock` y fuera las cajas a mano (`AppRadius.cardAll` con fondo y borde en detalle, formulario, archivos seguros y sync). Al quedar `PaperCard` sin uso, B la borra | Sin tarjetas (DIS-15) |
| E | E2E de la galería con letra al 200% y los dos temas (CAL-1): montar `KitGalleryApp` | DIS-2 y DIS-3 |
| C | Animar solo con `AppMotion.of(context, ...)` y pasar `AppMotion.style(context)` a `showDialog`, `showModalBottomSheet` y `showSnackBar`: así respetan "reducir movimiento" (DIS-9) | Pantallas sin movimiento |
| C | Confirmar con `showPaperConfirm` (no `AlertDialog` a mano) y la fuerza con `StrengthMeter`; `CopyButton.onCopy` puede devolver `false` si no se copió | Pantallas con el kit |
| C | Ajustes con `SettingGroup` y sus filas (DIS-11): `SettingToggle`, `SettingOptions` (2 a 4, tema e idioma), `SettingChoice` (muchas, abre hoja) y `SettingLink`; fuera los `_ToggleTile`, `_SliderTile` y `_DataRow` a mano | Ajustes (PAN-8) |
| C | La cabecera de la auditoría con `HealthSummary` (DIS-12): puntaje, qué hacer y conteos que filtran la lista; fuera la tarjeta con degradado de `security_audit_screen` | Seguridad (PAN-6) |
| C | La guardia de contraste (DIS-14) falla si un tono nuevo de `app_palette.dart` no pasa AA sobre su fondo, o si rojo, ámbar y verde dejan de distinguirse con daltonismo (DIS-23): ajustar el tono, no bajar el mínimo | Paleta |
| C | "Ver en grande" junto a revelar y copiar en el detalle de una contraseña (y en el panel del escritorio): `showSecretLarge(context, value:, names: SecretCharNames(...), title:, message:)` o `SecretLarge` en línea; los cinco nombres (mayúscula, minúscula, número, símbolo, espacio) van al `.arb` (DIS-17) | Detalle |
| C | "De a un grupo" en esa hoja: `showSecretLarge(..., groups: SecretGroupLabels(open:, previous:, next:, done:, close:, position:))` con los textos al `.arb` ("De a un grupo", "Anterior", "Siguiente", "Listo", "Cerrar", "Grupo {g} de {n}") (DIS-22) | Detalle |
| C | Los fallos que se pueden volver a intentar con `ErrorNote(title:, message:, retryLabel:, onRetry:)` (DIS-20): sincronización, importación y consulta de filtraciones; el título dice qué pasó sin jerga, el mensaje qué hacer; `onRetry` puede devolver un `Future` y el botón espera. Ámbar por defecto, rojo solo si es grave | Errores |

## Propuestas de la sesión (◇)

| ID | Qué | Para qué | Esf. |
|---|---|---|---|
| DIS-25 | "Ver como daltónico" en la galería: Normal, protanopia, deuteranopia, tritanopia sobre todo el kit | Juzgar los estados a ojo, no solo con la guardia de DIS-23. Comprobado: nada en `lib/` simula daltonismo | S |
| DIS-26 | Deletrear en "de a un grupo": una palabra corta bajo cada letra ("T de Toledo") | Dictarla por teléfono sin confundir letras. Comprobado: no existe | S |

## No reabre

| Qué | Por qué |
|---|---|
| Degradados, vidrio, brillos, biseles | El dueño los rechazó: todo liso |
| Otra dirección o letra (Tinta azul, Latón, Grafito; Inter, Plex, Geist) | Decidido el 2026-11-15 (ADR-0013) |
| Temas dim y OLED | DEC-3: solo claro, oscuro y sistema |

## Detalle

Tokens vigentes: `lib/theme/app_palette.dart` (color) y `lib/theme/app_tokens.dart` (espacio, esquinas, sombra, movimiento).
Componentes: `lib/shared/widgets/kit/` (un import, `kit.dart`; textos por parámetro). Galería para afinarlos en la app:
`flutter run -d windows -t lib/main_galeria.dart` (solo debug). Lo hecho: [`../archive/sesiones/B_HECHO.md`](../archive/sesiones/B_HECHO.md).
Para dejarla corriendo al dueño: `flutter build windows --debug -t lib/main_galeria.dart`, copiar `build\windows\x64\runner\Debug`
a `%USERPROFILE%\SoloKey-galeria-B` y renombrar el `.exe` a `Galeria-B.exe` (el runner de integración cierra todo lo que se
llame "SoloKey").

### DIS-27
Como la guardia de colores (DIS-8): un `tool/guardia_letra.dart` en el pre-commit y el CI que falle si una pantalla
(`lib/features/*/presentation/`, `lib/core/presentation/`) pone `fontSize:` o `FontWeight.wNNN` a mano, con base por archivo
que solo baja; la letra vive en `AppTheme` y el kit. Comprobado el 2026-12-03: 0 tamaños y 4 pesos fijos en las pantallas; en
`tool/` solo hay guardias de colores y contraste. Si C los necesita, se suman estilos con nombre al tema.

### DIS-28
En escritorio, recorrer el kit con Tab y que todo lo que recibe foco muestre el anillo de tinta de 2 (`AppDepth.focusRing`),
como ya hacen campos y botones. Comprobado el 2026-12-03: `SheetActionTile` es un `InkWell` sin anillo (solo el `focusColor`
del tema); revisar también `CredentialRow`, las filas de ajustes, las pastillas de filtro y la paleta de comandos.
