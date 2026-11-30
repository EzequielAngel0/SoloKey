# Carril B · Diseño (sistema visual)

Reglas y plantilla: [`README.md`](README.md). Decisión de diseño: [ADR-0013](../adr/0013-diseno-idioma-y-experiencia-v2.md); tokens
de partida en [`../diseno/REDISENO_V2.md`](../diseno/REDISENO_V2.md) §3. Antes de diseñar: skills `interface-design`,
`mobile-android-design` y `flutter-theming-apps`, y la skill `solokey` §3.

## Aprobado, para desarrollar (en orden)

| # | ID | Qué | Esf. | Estado | Detalle |
|---|---|---|---|---|---|
| 1 | DIS-15 | **Sin tarjetas** ([ADR-0014](../adr/0014-sin-tarjetas.md)): `PaperCard` sale del kit; pieza de sección (título, espacio, línea fina) y avisos y bloques de secreto sin caja. Proponer 3 o 4 formas en la galería antes de construir | M | ☐ (dueño 2026-11-30) | primer uso y formulario en las capturas del dueño |

Antes: lo aprobado el 2026-11-29 (DIS-10 a 14) está ✓ en [`B_HECHO`](../archive/sesiones/B_HECHO.md).

## Necesita de otros carriles

| De | Qué | Para |
|---|---|---|
| C | PAN-17: el campo de contraseña con `SecretField(onGenerate:, generateTooltip:)` y el largo con `LengthField` (8 a 256); fuera el botón Generar suelto y el deslizador de `password_generator_panel.dart` (DIS-16) | Formulario |
| E | E2E de la galería con letra al 200% y los dos temas (CAL-1): montar `KitGalleryApp` | DIS-2 y DIS-3 |
| C | Listo el 2026-11-30: ninguna pantalla usa los alias de la v1 ni `Colors.white` (guardia de colores en 0) y las hojas van con `showPaperSheet` (solo el teclado seguro usa `showModalBottomSheet`: no es una hoja). Falta que B borre los alias del tema | Quitar los alias |
| C | Animar solo con `AppMotion.of(context, ...)` y pasar `AppMotion.style(context)` a `showDialog`, `showModalBottomSheet` y `showSnackBar`: así respetan "reducir movimiento" (DIS-9) | Pantallas sin movimiento |
| C | Confirmar con `showPaperConfirm` (no `AlertDialog` a mano) y la fuerza con `StrengthMeter`; `CopyButton.onCopy` puede devolver `false` si no se copió | Pantallas con el kit |
| C | Ajustes con `SettingGroup` y sus filas (DIS-11): `SettingToggle`, `SettingOptions` (2 a 4, tema e idioma), `SettingChoice` (muchas, abre hoja) y `SettingLink`; fuera los `_ToggleTile`, `_SliderTile` y `_DataRow` a mano | Ajustes (PAN-8) |
| C | La cabecera de la auditoría con `HealthSummary` (DIS-12): puntaje, qué hacer y conteos que filtran la lista; fuera la tarjeta con degradado de `security_audit_screen` | Seguridad (PAN-6) |
| C | La guardia de contraste (DIS-14) falla si un tono nuevo de `app_palette.dart` no pasa AA sobre su fondo: ajustar el tono, no bajar el mínimo | Paleta |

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
