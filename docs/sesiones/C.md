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
| 1 | PAN-14 | Practicar el código de recuperación: cada 3 meses, tras desbloquear, pedir un grupo sin mostrar el código; si falla, ofrecer generar uno nuevo (`RecoveryCodeConfirm`, `RecoveryService`); hoy no hay recordatorio | `vault_access` y el guardia de rutas | S | ☐ (dueño 2026-11-30) |
| 2 | PAN-15 | Tableta y plegable: con más de 720 de ancho Android usa el diseño de escritorio (`ResponsiveLayout.isDesktop`) y ninguna E2E lo prueba; sumar un AVD de tableta a la E2E y ajustar lo que falle | `home_screen.dart`, `desktop_main_layout.dart` | M | ☐ (dueño 2026-11-30) |
| 3 | PAN-16 | **Primer uso sin tarjetas** ([ADR-0014](../adr/0014-sin-tarjetas.md)): los tres pasos directo sobre el papel, con las piezas de DIS-15 (hoy una tarjeta centrada en Windows) | `features/vault_access/presentation/` (primer uso) | M | ☐ (dueño 2026-11-30), espera a DIS-15 |
| 4 | PAN-17 | **Formulario de credencial rediseñado**: sin tarjetas, Generar dentro del campo y longitud 8 a 256 (DIS-16); lo que no es de todos los días, plegado abajo | `features/credentials/presentation/` (formulario) | M | ☐ (dueño 2026-11-30), espera a DIS-15 y 16 |
| 5 | PAN-18 | **Sin tarjetas en el resto** de las pantallas (bóveda, detalle, Seguridad, Sincronización, Ajustes, carpetas, respaldo, archivos seguros, escritorio) | las que usan `PaperCard` | L | ☐ (dueño 2026-11-30), espera a DIS-15 |
| 6 | PAN-19 | **Sincronizar entre celulares sin la PC**: cualquier equipo puede mostrar el QR o escanearlo (hoy la pantalla fija la PC como servidor, `_isServer`); el canal del núcleo ya es simétrico | `sync_screen.dart`, `sync_service.dart` | M | ☐ (dueño 2026-11-30), con PLA-13 |
| 7 | PAN-12 | Letra al 200 % en todas las pantallas: sumar a `letra_200_test` el formulario, Seguridad, Sincronización, carpetas, respaldo e importar y archivos seguros (hoy revisa primer uso, desbloqueo, recuperación, bóveda, detalle, Ajustes y escritorio) | `integration_test/letra_200_test.dart` y lo que desborde | M | ☐ (dueño 2026-11-30) |
| 8 | PAN-13 | Lector de pantalla (TalkBack y Narrador): etiqueta en cada botón de solo icono, orden de lectura y tamaño de toque, con las guías de accesibilidad de Flutter (`meetsGuideline`) en la E2E; hoy ninguna E2E las revisa | pantallas de la v2 y una E2E nueva | M | ☐ (dueño 2026-11-30) |

## Pedido a C por otros carriles

| De | Qué |
|---|---|
| General | Capturas del dueño 2026-11-30 en Windows: la pastilla "Order: ma..." sale cortada en la columna de la bóveda, e inglés mezclado ("Favourites" en el filtro, "Favorite" en el formulario, "Organisation") |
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
