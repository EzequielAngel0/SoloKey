# ADR-0014: Sin tarjetas en el diseño

Estado: Vigente (2026-11-30) · Decide: el dueño · Cambia la fila "Forma" de [ADR-0013](0013-diseno-idioma-y-experiencia-v2.md)

## Contexto
La v2 se armó con tarjetas (caja con fondo de superficie, borde fino y sombra suave) para agrupar: el primer uso es una tarjeta
centrada, y el formulario de credencial apila tres. Al verlo en la app el 2026-11-30, el dueño pidió no usar tarjetas.

## Decisión

| Tema | Decisión |
|---|---|
| Agrupar | **Sin tarjetas**: el contenido va directo sobre el papel. Se agrupa con un título de sección, espacio y, si hace falta, una línea fina (el token Borde) |
| Superficie | Solo para lo que se superpone a la pantalla: hojas inferiores, diálogos, paleta de comandos y paneles del escritorio |
| Campos y botones | Conservan su contorno fino y sus esquinas de 12: son controles, no tarjetas |
| Alcance | **Todas las pantallas antes de la v2.0.0** (dueño 2026-11-30): se quita la tarjeta del kit (DIS-15) y se pasa cada pantalla (PAN-16 a 18) |

## Consecuencias
- `PaperCard` sale del kit; las pantallas que la usan pasan a secciones con título.
- Los avisos (`Notice`) y los bloques de secreto (código de recuperación) se resuelven sin caja. **Forma elegida (dueño
  2026-11-30, DIS-15): "Título y línea"**: título con línea fina debajo (`PaperSection`), aviso con una raya del color del
  estado al margen y el código entre dos líneas finas (`SecretBlock`).
- La revisión de pantallas (letra al 200 % y modo oscuro) suma "ninguna tarjeta".

## Alternativas descartadas
Tarjetas con sombra suave (ADR-0013, fila "Forma"); tarjetas solo en el escritorio; aplicar la regla solo a las pantallas que se
rediseñan y dejar el resto para después de la v2.0.0.
