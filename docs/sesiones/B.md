# Carril B · Diseño (sistema visual)

Reglas y plantilla: [`README.md`](README.md). Decisión de diseño: [ADR-0013](../adr/0013-diseno-idioma-y-experiencia-v2.md); tokens
de partida en [`../diseno/REDISENO_V2.md`](../diseno/REDISENO_V2.md) §3. Antes de diseñar: skills `interface-design`,
`mobile-android-design` y `flutter-theming-apps`, y la skill `solokey` §3.

## Aprobado, para desarrollar (en orden)

| # | ID | Qué | Esf. | Estado | Detalle |
|---|---|---|---|---|---|
| 1 | DIS-21 | Contraseña en grande: marca de mayúscula en las letras que se parecen en los dos tamaños (c o s u v w x z k p) | S | ☐ (dueño 2026-12-02) | Ver abajo |
| 2 | DIS-22 | Contraseña en grande "de a un grupo": 4 caracteres enormes y "Siguiente" | S | ☐ (dueño 2026-12-02) | Ver abajo |
| 3 | DIS-23 | Guardia de daltonismo: rojo, ámbar y verde se distinguen en los tres tipos | S | ☐ (dueño 2026-12-02) | Ver abajo |
| 4 | DIS-24 | Icono monocromo de Android 13+ (iconos con tema) | S | ☐ (dueño 2026-12-02) | Ver abajo |

Fuera del corte de la v2.0.0 salvo que el dueño diga otra cosa. Lo último: DIS-15, DIS-16 y los alias de la v1 ✓
(2026-11-30); DIS-18, 17, 20 y 19 ✓ (2026-12-02), en [`B_HECHO`](../archive/sesiones/B_HECHO.md). Cuando C termine PAN-18,
B borra `PaperCard` (PAN-16 y 17 ya no la usan, 2026-12-02; ver abajo).

## Necesita de otros carriles

| De | Qué | Para |
|---|---|---|
| C | PAN-17: el campo de contraseña con `SecretField(onGenerate:, generateTooltip:)` y el largo con `LengthField` (8 a 256); fuera el botón Generar suelto y el deslizador de `password_generator_panel.dart` (DIS-16) | Formulario |
| C | PAN-16 a 18: agrupar con `PaperSection` (o `SectionHead` en listas), el código de recuperación con `SecretBlock` y fuera las cajas a mano (`AppRadius.cardAll` con fondo y borde en detalle, formulario, archivos seguros y sync). Al quedar `PaperCard` sin uso, B la borra | Sin tarjetas (DIS-15) |
| E | E2E de la galería con letra al 200% y los dos temas (CAL-1): montar `KitGalleryApp` | DIS-2 y DIS-3 |
| C | Animar solo con `AppMotion.of(context, ...)` y pasar `AppMotion.style(context)` a `showDialog`, `showModalBottomSheet` y `showSnackBar`: así respetan "reducir movimiento" (DIS-9) | Pantallas sin movimiento |
| C | Confirmar con `showPaperConfirm` (no `AlertDialog` a mano) y la fuerza con `StrengthMeter`; `CopyButton.onCopy` puede devolver `false` si no se copió | Pantallas con el kit |
| C | Ajustes con `SettingGroup` y sus filas (DIS-11): `SettingToggle`, `SettingOptions` (2 a 4, tema e idioma), `SettingChoice` (muchas, abre hoja) y `SettingLink`; fuera los `_ToggleTile`, `_SliderTile` y `_DataRow` a mano | Ajustes (PAN-8) |
| C | La cabecera de la auditoría con `HealthSummary` (DIS-12): puntaje, qué hacer y conteos que filtran la lista; fuera la tarjeta con degradado de `security_audit_screen` | Seguridad (PAN-6) |
| C | La guardia de contraste (DIS-14) falla si un tono nuevo de `app_palette.dart` no pasa AA sobre su fondo: ajustar el tono, no bajar el mínimo | Paleta |
| C | "Ver en grande" junto a revelar y copiar en el detalle de una contraseña (y en el panel del escritorio): `showSecretLarge(context, value:, names: SecretCharNames(...), title:, message:)` o `SecretLarge` en línea; los cinco nombres (mayúscula, minúscula, número, símbolo, espacio) van al `.arb` (DIS-17) | Detalle |
| C | Los fallos que se pueden volver a intentar con `ErrorNote(title:, message:, retryLabel:, onRetry:)` (DIS-20): sincronización, importación y consulta de filtraciones; el título dice qué pasó sin jerga, el mensaje qué hacer; `onRetry` puede devolver un `Future` y el botón espera. Ámbar por defecto, rojo solo si es grave | Errores |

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

### DIS-21
Hoy, en `SecretLarge`, la mayúscula de c, o, s, u, v, w, x, z, k y p solo se nota por la altura junto a sus vecinas. Una marca
fina (una rayita sobre la celda o "MAY" pequeño en tinta suave) solo en esas letras, sin color; el lector ya dice "mayúscula".
Comprobado el 2026-12-02: `secret_large.dart` no marca nada.

### DIS-22
Para teclearla en la tele o la consola desde el sillón: en la hoja de DIS-17, un modo con un solo grupo de 4 a pantalla
completa, "Anterior" y "Siguiente" grandes (y flechas en escritorio) y "grupo 3 de 16" a la vista. Comprobado: no existe.

### DIS-23
`guardia_contraste.dart` solo mide claro contra oscuro. Sumar la simulación de protanopia, deuteranopia y tritanopia (matrices
de Machado 2009) y exigir que `breach`, `weak` y `sound` se separen entre sí sobre `paper`, en las cuatro paletas. El icono del
estado ya va siempre; esto es la red. Comprobado: nada en `tool/` ni `lib/` mide daltonismo.

### DIS-24
`android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml` no tiene capa `<monochrome>`: con los iconos con tema de Android
13+ SoloKey sale tal cual. Generar la S plana en un color con `tool/logo/generar_iconos.dart` (DIS-4) y sumarla. Toca
`android/` (de D): B genera el recurso y avisa a D. Comprobado el 2026-12-02.
