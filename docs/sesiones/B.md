# Carril B · Diseño (sistema visual)

Reglas y plantilla: [`README.md`](README.md). Decisión de diseño: [ADR-0013](../adr/0013-diseno-idioma-y-experiencia-v2.md); tokens
de partida en [`../diseno/REDISENO_V2.md`](../diseno/REDISENO_V2.md) §3. Antes de diseñar: skills `interface-design`,
`mobile-android-design` y `flutter-theming-apps`, y la skill `solokey` §3.

## Aprobado, para desarrollar (en orden)

| # | ID | Qué | Esf. | Estado | Detalle |
|---|---|---|---|---|---|
| 1 | DIS-7 | Widgets compartidos viejos (`lib/shared/widgets/`) a tokens y al kit, sin cambiar su API | M | Aprobado 2026-11-28 | Las pantallas de C no cambian |
| 2 | DIS-8 | Guardia de colores fijos y alias de la v1 en el pre-commit y el CI, con base que solo baja | S | Aprobado 2026-11-28 | `tool/guardia_colores.dart` |
| 3 | DIS-9 | Reducir animaciones: respetar "Mostrar animaciones" de Windows y el ajuste de Android en toda la app | S | Aprobado 2026-11-28 | `AppMotion` |

## Necesita de otros carriles

| De | Qué | Para |
|---|---|---|
| E | E2E de la galería con letra al 200% y los dos temas (CAL-1): montar `KitGalleryApp` | DIS-2 y DIS-3 |
| C | Al rehacer cada pantalla, dejar los alias de la v1 (`palette.primary`, `accent`, `typeX`, `AppTheme.rCard`...) por los tokens de DIS-1; cuando no quede ninguno, B los borra | Quitar los alias |
| C | `Colors.white` sobre `accent` (botón guardar, formulario de credencial, archivos, emparejar) no se lee en oscuro: el principal ahora es tinta clara; usar `onInk` | Pantallas en oscuro |
| C | Confirmar con `showPaperConfirm` (no `AlertDialog` a mano) y la fuerza con `StrengthMeter`; `CopyButton.onCopy` puede devolver `false` si no se copió | Pantallas con el kit |
| C | Claves `themeDim` y `themeOled` de los `.arb` quedaron sin uso (DEC-3) | Limpiar textos |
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
