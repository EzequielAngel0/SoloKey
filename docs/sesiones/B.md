# Carril B · Diseño (sistema visual)

Reglas y plantilla: [`README.md`](README.md). Decisión de diseño: [ADR-0013](../adr/0013-diseno-idioma-y-experiencia-v2.md); tokens
de partida en [`../diseno/REDISENO_V2.md`](../diseno/REDISENO_V2.md) §3. Antes de diseñar: skills `interface-design`,
`mobile-android-design` y `flutter-theming-apps`, y la skill `solokey` §3.

## Aprobado, para desarrollar (en orden)

Aprobado por el dueño el 2026-11-29 (propuestas de la sesión B; DIS-10 a 13 ✓ en [`B_HECHO`](../archive/sesiones/B_HECHO.md)).

| # | ID | Qué | Esf. | Estado | Detalle |
|---|---|---|---|---|---|
| 1 | DIS-14 | Guardia de contraste: cada texto sobre cada fondo, claro y oscuro, AA, en el pre-commit y el CI | S | ☐ | `tool/guardia_contraste.dart` |

## Necesita de otros carriles

| De | Qué | Para |
|---|---|---|
| E | E2E de la galería con letra al 200% y los dos temas (CAL-1): montar `KitGalleryApp` | DIS-2 y DIS-3 |
| C | Al rehacer cada pantalla, dejar los alias de la v1 (`palette.primary`, `accent`, `typeX`, `AppTheme.rCard`...) por los tokens de DIS-1; cuando no quede ninguno, B los borra | Quitar los alias |
| C | `Colors.white` sobre `accent` (botón guardar, formulario de credencial, archivos, emparejar) no se lee en oscuro: el principal ahora es tinta clara; usar `onInk` | Pantallas en oscuro |
| C | Animar solo con `AppMotion.of(context, ...)` y pasar `AppMotion.style(context)` a `showDialog`, `showModalBottomSheet` y `showSnackBar`: así respetan "reducir movimiento" (DIS-9) | Pantallas sin movimiento |
| C | La guardia de colores (DIS-8) falla si una pantalla suma colores fijos o alias; al bajarlos, `dart run tool/guardia_colores.dart --actualizar` en la misma rama | Quitar los alias |
| C | Confirmar con `showPaperConfirm` (no `AlertDialog` a mano) y la fuerza con `StrengthMeter`; `CopyButton.onCopy` puede devolver `false` si no se copió | Pantallas con el kit |
| C | Hojas inferiores con `showPaperSheet` o `showPaperActions` (DIS-10), no `showModalBottomSheet` a mano: hoy 11 archivos la arman con radio 20 y alias | Carpetas y ajustes (PAN-5, PAN-8) |
| C | Ajustes con `SettingGroup` y sus filas (DIS-11): `SettingToggle`, `SettingOptions` (2 a 4, tema e idioma), `SettingChoice` (muchas, abre hoja) y `SettingLink`; fuera los `_ToggleTile`, `_SliderTile` y `_DataRow` a mano | Ajustes (PAN-8) |
| C | La cabecera de la auditoría con `HealthSummary` (DIS-12): puntaje, qué hacer y conteos que filtran la lista; fuera la tarjeta con degradado de `security_audit_screen` | Seguridad (PAN-6) |
| C | Ctrl+K con `showCommandPanel` y `CommandPanel` (DIS-13): C arma los grupos (acciones y credenciales) y decide cuándo cerrar; fuera el `Colors.black` y la lógica de teclado de `command_palette.dart` | Escritorio (PAN-9) |
| C | Cambiar `Image.asset('assets/logo/solokey_mark.png')` y `SoloKey.png` (arranque, crear bóveda, desbloqueo, menú de escritorio, vacío) por `SoloKeyMark`: sin teñir sale la S azul de la v1 | Logo plano en la app |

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
