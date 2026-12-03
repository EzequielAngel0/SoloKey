# Carril C · Pantallas y flujos (móvil y escritorio)

Reglas y plantilla: [`README.md`](README.md). Experiencia aprobada: [`../diseno/REDISENO_V2.md`](../diseno/REDISENO_V2.md) §4 y
[ADR-0013](../adr/0013-diseno-idioma-y-experiencia-v2.md). Las pantallas se arman con el kit de B; si falta una pieza, se pide a B
(§Necesita), no se inventa en la pantalla.

## Aprobado, para desarrollar (en orden)

PAN-10, PAN-1 a PAN-9, PAN-11, PAN-12, PAN-13, PAN-14, PAN-15 y PAN-19 hechos ([`C_HECHO`](../archive/sesiones/C_HECHO.md)). El resto empieza cuando B tenga DIS-1 y DIS-2; el dueño aprobó
(2026-11-20) hacerlas todas conforme B vaya terminando. **Cada PAN** rehace el flujo en móvil Y escritorio, con sus textos en español (fuente) e
inglés, **su prueba E2E en Android y Windows** (con el harness de E) y **borra las pruebas Dart viejas** de lo que reemplaza
([ADR-0011](../adr/0011-pruebas-e2e-principal.md)).

| # | ID | Qué | Archivos de hoy | Esf. | Estado |
|---|---|---|---|---|---|
| 3 | PAN-16 | **Primer uso sin tarjetas** ([ADR-0014](../adr/0014-sin-tarjetas.md)): los tres pasos directo sobre el papel, con las piezas de DIS-15 (hoy una tarjeta centrada en Windows) | `features/vault_access/presentation/` (primer uso) | M | ☐ (dueño 2026-11-30); DIS-15 en develop |
| 4 | PAN-17 | **Formulario de credencial rediseñado**: sin tarjetas, Generar dentro del campo y longitud 8 a 256 (DIS-16); lo que no es de todos los días, plegado abajo | `features/credentials/presentation/` (formulario) | M | ☐ (dueño 2026-11-30); DIS-15 y 16 en develop |
| 5 | PAN-18 | **Sin tarjetas en el resto** de las pantallas (bóveda, detalle, Seguridad, Sincronización, Ajustes, carpetas, respaldo, archivos seguros, escritorio) | las que usan `PaperCard` | L | ☐ (dueño 2026-11-30); DIS-15 en develop |
| 6 | SEC-016 | Tras migrar, avisar dónde quedó la copia de la v1 y dar un botón para borrarla (A saca de ella el código de recuperación viejo) | `features/vault_access/`, Ajustes | S | ☐ (dueño 2026-12-02, entra al corte) |
| 7 | SEC-011 y SEC-018 | Usar lo que da D: lo copiado marcado como sensible y la ventana fuera de las capturas mientras haya un secreto a la vista | `ClipboardService`, revelar | S | ☐ (dueño 2026-12-02, entra al corte); tras D |
| 8 | SEC-013, SEC-010 y SEC-015 | Cambiar las llamadas a la API nueva del núcleo: biometría, autofill y desbloqueo remoto sin la clave en Dart; contador de intentos sin `brute_force_guard.dart` | `vault_access`, `autofill`, `sync` | M | ☐ (dueño 2026-12-02, entra al corte); tras A |
| 9 | SEC-007 | Revelar, copiar y el QR de exportar piden el secreto al núcleo en el momento y lo sueltan al ocultar; ningún secreto en el estado de Riverpod | detalle, formulario, exportar | M | ☐ (dueño 2026-12-02, entra al corte); tras A |

## Pedido a C por otros carriles

| De | Qué |
|---|---|
| A | **SEC-013 y SEC-010** (2026-12-02): la DEK ya no llega a Dart. A dejó hecho lo mínimo para que compile y funcione: `unlock_screen` escucha `remote_unlocked` (ya sin clave) y llama a `completeRemoteUnlock()`; Ajustes llama a `VaultStore.enableBiometrics()` y `disableBiometrics()`. Para C: (1) cuando D cambie `BiometricKeyStore.unprotect()` por la llave del sistema, ese método **ya muestra el aviso de la biometría**: quitar el `_localAuth.authenticate` de `unlock_screen` antes de `unlockWithBiometrics` (si no, se pide dos veces); (2) los emparejamientos hechos antes de esto contestan `not_registered` al desbloqueo por WiFi (hay que volver a emparejar): que el celular lo diga claro; (3) en builds de develop la biometría se reactiva sola al abrir una vez con la maestra |
| A | **SEC-015** (2026-12-03), acordado con C: A hizo el cableado mínimo. `UnlockVaultUseCase.execute` ya no usa `BruteForceGuard` (borrado): `lockedOut` del núcleo → `VaultLockedOutException`, y el borrado tras N fallos lee `VaultStore.attempts()`. `unlock_screen._refreshLockout` lee `VaultStore.attempts()` (`failed`, `freeLeft`, `lockoutRemainingMs`). Sin textos ni diseño nuevos. Para C: revisar; si la pantalla quiere decir que el plazo vuelve a empezar al reiniciar la app (reloj monótono), es texto suyo. E2E: `intentos_test` |

## Necesita de otros carriles

| De | Qué | Para |
|---|---|---|
| B | Revisar lo que PAN-9 sumó al kit sin sesión de B: `NavItem.status` (segundo renglón) y `NavItem.compact`, `CommandItem.actions` con `CommandAction` | Que el kit siga siendo de B |

## No reabre

| Qué | Por qué |
|---|---|
| Carpetas como pestaña propia | DEC-7: son un filtro de la bóveda |
| Menús de tres puntos o "mantener presionado" para lo frecuente | Nada escondido (skill `solokey` §3) |
