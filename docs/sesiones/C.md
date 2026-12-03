# Carril C · Pantallas y flujos (móvil y escritorio)

Reglas y plantilla: [`README.md`](README.md). Experiencia aprobada: [`../diseno/REDISENO_V2.md`](../diseno/REDISENO_V2.md) §4 y
[ADR-0013](../adr/0013-diseno-idioma-y-experiencia-v2.md). Las pantallas se arman con el kit de B; si falta una pieza, se pide a B
(§Necesita), no se inventa en la pantalla.

## Aprobado, para desarrollar (en orden)

PAN-1 a PAN-19 hechos ([`C_HECHO`](../archive/sesiones/C_HECHO.md)). El resto empieza cuando B tenga DIS-1 y DIS-2; el dueño aprobó
(2026-11-20) hacerlas todas conforme B vaya terminando. **Cada PAN** rehace el flujo en móvil Y escritorio, con sus textos en español (fuente) e
inglés, **su prueba E2E en Android y Windows** (con el harness de E) y **borra las pruebas Dart viejas** de lo que reemplaza
([ADR-0011](../adr/0011-pruebas-e2e-principal.md)).

| # | ID | Qué | Archivos de hoy | Esf. | Estado |
|---|---|---|---|---|---|
| 1 | SEC-016 | Tras migrar, avisar dónde quedó la copia de la v1 y dar un botón para borrarla (A saca de ella el código de recuperación viejo) | `features/vault_access/`, Ajustes | S | ☐ (dueño 2026-12-02, entra al corte) |
| 2 | SEC-011 y SEC-018 | Usar lo que da D: lo copiado marcado como sensible y la ventana fuera de las capturas mientras haya un secreto a la vista | `ClipboardService`, revelar | S | ☐ (dueño 2026-12-02, entra al corte); tras D |
| 3 | SEC-013, SEC-010 y SEC-015 | Cambiar las llamadas a la API nueva del núcleo: biometría, autofill y desbloqueo remoto sin la clave en Dart; contador de intentos sin `brute_force_guard.dart` | `vault_access`, `autofill`, `sync` | M | ☐ (dueño 2026-12-02, entra al corte); tras A |
| 4 | SEC-007 | Revelar, copiar y el QR de exportar piden el secreto al núcleo en el momento y lo sueltan al ocultar; ningún secreto en el estado de Riverpod | detalle, formulario, exportar | M | ☐ (dueño 2026-12-02, entra al corte); tras A |

## Pedido a C por otros carriles

| De | Qué |
|---|---|
| | Nada |

## Necesita de otros carriles

| De | Qué | Para |
|---|---|---|
| B | Revisar lo que PAN-9 sumó al kit sin sesión de B: `NavItem.status` (segundo renglón) y `NavItem.compact`, `CommandItem.actions` con `CommandAction` | Que el kit siga siendo de B |

## No reabre

| Qué | Por qué |
|---|---|
| Carpetas como pestaña propia | DEC-7: son un filtro de la bóveda |
| Menús de tres puntos o "mantener presionado" para lo frecuente | Nada escondido (skill `solokey` §3) |
