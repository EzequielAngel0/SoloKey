# Carril C · Pantallas y flujos (móvil y escritorio)

Reglas y plantilla: [`README.md`](README.md). Experiencia aprobada: [`../diseno/REDISENO_V2.md`](../diseno/REDISENO_V2.md) §4 y
[ADR-0013](../adr/0013-diseno-idioma-y-experiencia-v2.md). Las pantallas se arman con el kit de B; si falta una pieza, se pide a B
(§Necesita), no se inventa en la pantalla.

## Aprobado, para desarrollar (en orden)

PAN-1 a PAN-19 y lo de C de SEC-016 y SEC-018 hechos ([`C_HECHO`](../archive/sesiones/C_HECHO.md)). El resto empieza cuando B tenga DIS-1 y DIS-2; el dueño aprobó
(2026-11-20) hacerlas todas conforme B vaya terminando. **Cada PAN** rehace el flujo en móvil Y escritorio, con sus textos en español (fuente) e
inglés, **su prueba E2E en Android y Windows** (con el harness de E) y **borra las pruebas Dart viejas** de lo que reemplaza
([ADR-0011](../adr/0011-pruebas-e2e-principal.md)).

| # | ID | Qué | Archivos de hoy | Esf. | Estado |
|---|---|---|---|---|---|
| 1 | SEC-013, SEC-010 y SEC-015 | Cambiar las llamadas a la API nueva del núcleo: biometría, autofill y desbloqueo remoto sin la clave en Dart; contador de intentos sin `brute_force_guard.dart` | `vault_access`, `autofill`, `sync` | M | ◐ SEC-015 ✓ y SEC-013 punto 2 ✓ (2026-12-03); falta lo que sigue a SEC-010 de D: quitar el `_localAuth.authenticate` de `unlock_screen` y el mensaje si encender la biometría falla |
| 2 | SEC-007 | Revelar, copiar y el QR de exportar piden el secreto al núcleo en el momento y lo sueltan al ocultar; ningún secreto en el estado de Riverpod | detalle, formulario, exportar | M | ☐ (dueño 2026-12-02, entra al corte); tras A |

## Pedido a C por otros carriles

| De | Qué |
|---|---|
| A | **SEC-013 y SEC-010** (2026-12-02): la DEK ya no llega a Dart. A dejó hecho lo mínimo para que compile y funcione: `unlock_screen` escucha `remote_unlocked` (ya sin clave) y llama a `completeRemoteUnlock()`; Ajustes llama a `VaultStore.enableBiometrics()` y `disableBiometrics()`. Para C: (1) cuando D cambie `BiometricKeyStore.unprotect()` por la llave del sistema, ese método **ya muestra el aviso de la biometría**: quitar el `_localAuth.authenticate` de `unlock_screen` antes de `unlockWithBiometrics` (si no, se pide dos veces); (2) ✓ (C, 2026-12-03) los emparejamientos hechos antes de esto contestan `not_registered` al desbloqueo por WiFi: el celular dice que hay que volver a vincular; (3) en builds de develop la biometría se reactiva sola al abrir una vez con la maestra |
| A | **SEC-015** (2026-12-03), acordado con C: A hizo el cableado mínimo. `UnlockVaultUseCase.execute` ya no usa `BruteForceGuard` (borrado): `lockedOut` del núcleo → `VaultLockedOutException`, y el borrado tras N fallos lee `VaultStore.attempts()`. `unlock_screen._refreshLockout` lee `VaultStore.attempts()` (`failed`, `freeLeft`, `lockoutRemainingMs`). Sin textos ni diseño nuevos. Para C: revisar; si la pantalla quiere decir que el plazo vuelve a empezar al reiniciar la app (reloj monótono), es texto suyo. E2E: `intentos_test`. ✓ (C, 2026-12-03): revisado, y el aviso lo dice |
| A | **NUC-13** (2026-12-03, dueño): una sola regla de débil para la auditoría y la lista, la de la lista. Cambian dos textos: `weakLettersOnly` ahora es "solo letras y menos de 12" (`abcdefghijklmnop` ya no sale) y `weakNumbersOnly` es "sin letras" (también `1234!@#$`). La reusada cuenta contra todos los tipos (una semilla TOTP igual también). Sin cambios de pantalla: `credentialHealthProvider` sigue síncrono |
| A | **SEC-007 parte 1** (2026-12-03), acordado con C: la API ya está en develop y nadie la usa todavía. `Credential.redactedSecrets` (rutas de secretos que existen pero no vinieron), `hasPassword`, `hasSshPrivateKey`, `hasSshPassphrase`, `hasSecret(SecretPath.x)` y `isRedacted`; rutas en `SecretPath` (`password`, `notes` = cuerpo de nota segura, `sshPrivateKey`, `sshPassphrase`, `customField(i)`); `ICredentialRepository.revealSecret(id, ruta)` (también para una versión del historial) y `VaultStore.revealSecret`. Para C: detalle, formulario, copiar rápido de la lista, historial y QR de exportar piden el valor con `revealSecret` y miran la presencia con `hasX`, de modo que funcionen con credenciales completas y redactadas. Guardar una redactada conserva lo que siga vacío; para **borrar** un secreto, quitar su ruta de `redactedSecrets` y dejarlo vacío. Reordenar o borrar campos propios en una redactada falla (el índice ya no es el mismo campo): el formulario debe revelarlos antes de editar. Ver lo redactado: `VaultStore.listRedacted` + `CredentialDto.fromRecord`. Avisar a A al terminar: A voltea `getAll` (parte 2) |

## Necesita de otros carriles

| De | Qué | Para |
|---|---|---|
| B | Revisar lo que PAN-9 sumó al kit sin sesión de B: `NavItem.status` (segundo renglón) y `NavItem.compact`, `CommandItem.actions` con `CommandAction` | Que el kit siga siendo de B |

## No reabre

| Qué | Por qué |
|---|---|
| Carpetas como pestaña propia | DEC-7: son un filtro de la bóveda |
| Menús de tres puntos o "mantener presionado" para lo frecuente | Nada escondido (skill `solokey` §3) |
