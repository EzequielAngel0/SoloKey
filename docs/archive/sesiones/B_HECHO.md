# Carril B · Hecho

Lo terminado del carril B ([`../../sesiones/B.md`](../../sesiones/B.md)), una o dos líneas por ID. Detalle técnico en
[`../../../CHANGELOG.md`](../../../CHANGELOG.md).

| ID | Qué | Fecha | Verificado |
|---|---|---|---|
| DIS-1 | Tokens Tinta y papel por rol (claro y oscuro, AA), `AppTheme` reescrito, `app_tokens.dart`, claro + oscuro + sistema, Atkinson Hyperlegible Next y Mono a pesos fijos; fuera `app_colors.dart`, dim, OLED y colores de tipo (alias v1 hasta las PAN) | 2026-11-20 | analyze 0, 497 pruebas, cobertura 63.6 %; en la app, con la galería (DIS-3) |
| DIS-2 | Kit liso en `lib/shared/widgets/kit/` (`kit.dart`): botones, campo y texto secreto, fila de credencial con copiar a la vista, tarjeta, aviso y pastilla de estado, búsqueda y filtros, barras del celular, tres paneles de escritorio, TOTP | 2026-11-20 | analyze 0, 480 pruebas; claro, oscuro, 100 y 200 %, celular y escritorio sin desbordes (capturas de prueba, no versionadas) |
| DIS-3 | Galería del kit en `lib/main_galeria.dart` (solo debug, punto de entrada aparte en vez de ruta oculta): paleta con hex, todos los componentes, tema, letra 100/150/200 % y celular o escritorio | 2026-11-20 | analyze 0, 480 pruebas; sin errores en claro, oscuro, 100 y 200 %; corriendo en Windows para el dueño |
| DIS-5 | Fuera las 22 vibraciones, el shimmer de carga (ahora un indicador quieto) y la animación escalonada (DEC-5) | 2026-11-20 | analyze 0, 479 pruebas (se borró la del shimmer) |
| DIS-4 | Logo plano elegido por el dueño en la galería (S de siempre en ficha de tinta); `SoloKeyMark` y `SoloKeyAppIcon`; iconos de app, bandeja, instalador y Android regenerados con `tool/logo/generar_iconos.dart` | 2026-11-20 | analyze 0; píxeles del adaptativo y del icono revisados; en la galería a 128, 48, 32 y 16 |
| DIS-6 | Piezas que faltaban al kit: confirmar (`showPaperConfirm`), aviso de copiado con cuenta atrás y medidor de fuerza; `CopyButton` sin palomita si no se copió (pedido de C) | 2026-11-28 | analyze 0, pruebas verdes; en la galería en claro, oscuro y 200 % |
| DIS-7 | Widgets compartidos viejos a tokens y al kit sin cambiar su API; teclado seguro liso (arregladas la pestaña activa y Confirmar, invisibles en oscuro); fuera los sin uso | 2026-11-28 | analyze 0, pruebas verdes; en la galería en claro, oscuro y 200 % |
| DIS-8 | Guardia de colores fijos y alias de la v1 (`tool/guardia_colores.dart`) en el pre-commit y el CI, con base por archivo que solo baja | 2026-11-28 | Verde con la base (865 en 33); roja con un `Colors.red` y un `p.accent` de prueba |
| DIS-9 | Reducir movimiento: la app lee "Mostrar animaciones en Windows" (el motor no lo pasa) y Android ya lo daba; `AppMotion.style` quita la animación de tema, confirmar y aviso de copiado | 2026-11-28 | analyze 0, pruebas verdes; en la galería con "Reducido" |
| DIS-10 | Hoja inferior del kit: `showPaperSheet` (contenido libre) y `showPaperActions` (acciones con icono, la que no se deshace en rojo, palomita en la vigente); esquinas de 12, ancho máximo 560, sin animación si se pide | 2026-11-29 | analyze 0, guardia de colores y pruebas verdes |
| DIS-11 | Filas de ajustes con el valor de hoy a la vista: `SettingToggle`, `SettingOptions` (pastillas), `SettingChoice` (abre la hoja de DIS-10) y `SettingLink` (resumen, destructiva en rojo), dentro de `SettingGroup` | 2026-11-29 | analyze 0, guardia de colores y pruebas verdes |
| DIS-12 | Resumen de salud (`HealthSummary`): puntaje en su anillo, una frase de qué hacer y un conteo por estado que filtra; el color solo si hay algo que decir, los números en tinta | 2026-11-29 | analyze 0, guardia de colores y pruebas verdes |
