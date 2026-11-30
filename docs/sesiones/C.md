# Carril C · Pantallas y flujos (móvil y escritorio)

Reglas y plantilla: [`README.md`](README.md). Experiencia aprobada: [`../diseno/REDISENO_V2.md`](../diseno/REDISENO_V2.md) §4 y
[ADR-0013](../adr/0013-diseno-idioma-y-experiencia-v2.md). Las pantallas se arman con el kit de B; si falta una pieza, se pide a B
(§Necesita), no se inventa en la pantalla.

## Aprobado, para desarrollar (en orden)

PAN-10 y PAN-1 a PAN-9 hechos ([`C_HECHO`](../archive/sesiones/C_HECHO.md)). El resto empieza cuando B tenga DIS-1 y DIS-2; el dueño aprobó
(2026-11-20) hacerlas todas conforme B vaya terminando. **Cada PAN** rehace el flujo en móvil Y escritorio, con sus textos en español (fuente) e
inglés, **su prueba E2E en Android y Windows** (con el harness de E) y **borra las pruebas Dart viejas** de lo que reemplaza
([ADR-0011](../adr/0011-pruebas-e2e-principal.md)).

| # | ID | Qué | Archivos de hoy | Esf. | Estado |
|---|---|---|---|---|---|
| 1 | PAN-11 | Aviso "que SoloKey no sea tu única copia" de los secretos críticos (código de recuperación, semillas) mientras no haya auditoría externa: al crear la bóveda y en Ajustes, Respaldo | primer uso (PAN-1) y ajustes (PAN-8) | S | ☐ para la v2.0.0 (dueño 2026-11-30, [fila 6](../producto/PASSKEYS_Y_BOVEDA.md)) |

## Pedido a C por otros carriles

| De | Qué |
|---|---|
| A | Textos y pantalla de la migración; el flujo de `kRecoveryResetNeeded` (código nuevo con confirmación de un grupo) |
| B | Revisar que ninguna pantalla use los alias de la v1 ni `Colors.white` (PAN-9 ya quitó los del escritorio) |

## Necesita de otros carriles

| De | Qué | Para |
|---|---|---|
| B | Revisar lo que PAN-9 sumó al kit sin sesión de B: `NavItem.status` (segundo renglón) y `NavItem.compact`, `CommandItem.actions` con `CommandAction` | Que el kit siga siendo de B |

## No reabre

| Qué | Por qué |
|---|---|
| Carpetas como pestaña propia | DEC-7: son un filtro de la bóveda |
| Menús de tres puntos o "mantener presionado" para lo frecuente | Nada escondido (skill `solokey` §3) |
