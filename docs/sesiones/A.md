# Carril A · Núcleo (cripto, bóveda, BD, sync en Rust)

Reglas y plantilla: [`README.md`](README.md). Plan: [`../diseno/REDISENO_V2.md`](../diseno/REDISENO_V2.md). Decisiones:
[ADR-0008](../adr/0008-nucleo-en-rust.md) (núcleo Rust), [0009](../adr/0009-formato-de-boveda-v2.md) (formato),
[0010](../adr/0010-sync-v2-canal-cifrado.md) (sync), [0011](../adr/0011-pruebas-e2e-principal.md) (pruebas),
[0012](../adr/0012-todo-en-podman.md) (Podman).

## Aprobado, para desarrollar (en orden)

| # | ID | Qué | Esf. | Estado | Detalle |
|---|---|---|---|---|---|
| 1 | NUC-7 | Respaldo `.skvault` en el núcleo: formato versionado con KDF acotado, lee SKVE1, SKVE2 y VGVAULT1 con vectores; el JSON no pasa por Dart | L | ☐ aprobado 2026-11-28 | [ver](#nuc-7) |
| 2 | NUC-8 | TOTP en el núcleo: el núcleo da el código, el secreto no sale de Rust (ayuda a SEC-007); fuera el paquete `otp` | M | ☐ aprobado 2026-11-28 | [ver](#nuc-8) |
| 3 | NUC-9 | Llaves SSH Ed25519 en el núcleo (`ed25519-dalek` + `zeroize`); fuera `cryptography`, la última cripto de Dart | M | ☐ aprobado 2026-11-28 | [ver](#nuc-9) |
| 4 | NUC-10 | Importadores CSV y `otpauth://` en el núcleo, con límites de tamaño y fuzz; nunca un secreto en un campo en claro | L | ☐ aprobado 2026-11-28 | [ver](#nuc-10) |
| 5 | NUC-5 | Passkeys reales (WebAuthn, proveedor de Credential Manager en Android) | XL | ⊘ después de la v2.0.0 | [`../seguridad/WEBAUTHN.md`](../seguridad/WEBAUTHN.md) |

## Necesita de otros carriles

| De | Qué | Para |
|---|---|---|
| D | `cargo-expand` en la etapa Rust de `solokey-build`: `rust/puente.ps1` lo instala en cada corrida | Regenerar el puente rápido |
| C | Tras migrar, si el almacén tiene `recovery_reset_needed` (`kRecoveryResetNeeded`), pedir generar un código nuevo (`RecoveryService.generateRecoveryCode`) y borrar la marca; textos de la migración (avance, éxito, error con la v1 intacta) | Que la bóveda migrada vuelva a tener código |
| C | El aviso agrupado de rotación abre la app (`NotificationTapKind.openApp`): mostrar dentro, tras desbloquear, cuáles toca cambiar | Decisión del dueño 2026-11-20: el aviso de fondo no lleva nombres |
| E | Las E2E necesitan `--dart-define=SOLOKEY_DATA_DIR` (ya en el runner, `tests.yml` y `tool/build.ps1 -E2e`); sin ella, las que borran se omiten. CAL-5 puede quitar el respaldo de la bóveda real del runner | Ya no tocan la bóveda real |
| E | Los vectores de la v1 se regeneran desde `main` (`generar_vectores.dart` salió de develop con drift) | Saberlo si se rehacen |
| C | Pantalla del QR: el token es de un uso y caduca a los 10 min; tras `pairing_token_used` o al caducar, botón "QR nuevo" (`startServer` otra vez) para otro celular | Emparejar un segundo celular (NUC-3) |
| C | Pasar a l10n `kPeerV1Message` y `kPeerV2Message` (`pairing_payload.dart`) y avisar tras actualizar que hay que volver a emparejar (la v2 borra el emparejamiento de la v1) | Aviso entre v1 y v2 (NUC-3) |
| D | El volumen `solokey-build-target` compartido + `tar` que conserva fechas: cargo puede dar por frescas fuentes cambiadas si otra sesión compiló después. Hoy: `touch` a los `.rs` cambiados antes de `tool/build.ps1 -Nucleo` | Que `rust/dist` no salga viejo ("Content hash ... different") |

## No reabre

| Qué | Por qué |
|---|---|
| Nube o servidor propio para sincronizar | Local-first es la promesa del producto (ADR-0001) |
| NUC-0, prototipo comparativo de R1 | El dueño eligió R1 directo (2026-11-15) |
| NUC-4, endurecer el borrado en Dart | Era para R0; con el núcleo en Rust no aplica |
| `rustup` en el host | Todo Rust en Podman (ADR-0012) |

## Detalle

Aprobadas por el dueño el 2026-11-28. Cada una borra
sus pruebas Dart y el código Dart que reemplaza en su misma rama (ADR-0011), con pruebas en Rust que se ven en rojo primero.

### NUC-7

Hoy `lib/core/services/vault_export_service.dart` arma SKVE2 (magia, sal de 32, Argon2id 64 MiB/3/2, AES-GCM del JSON) con las
primitivas del núcleo. Al núcleo: escribir y leer el respaldo (formato nuevo con versión y KDF en la cabecera, acotado como
SEC-012), leer SKVE1, SKVE2 y VGVAULT1 con vectores sacados de `main`, y meter o sacar registros de la bóveda sin JSON en Dart.
Fuzz de la cabecera del respaldo (con E, SEG-2).

### NUC-8

Hoy `credential_card.dart` y `credential_detail_screen.dart` llaman a `OTP.generateTOTPCodeString` con el secreto en Dart. Al
núcleo: `totp(id_registro, ahora)` con HMAC-SHA1/256/512 de RustCrypto y los vectores del RFC 6238; el parseo de `otpauth://`
(`otpauth.dart`) entra con NUC-10.

### NUC-9

Hoy `ssh_key_generator_service.dart` genera Ed25519 con `cryptography`. Al núcleo: generar el par y dar la pública en formato
OpenSSH y la privada ya cifrada dentro del registro; vectores del RFC 8032. Quitar `cryptography` del `pubspec.yaml`.

### NUC-10

Hoy `csv_import_service.dart` y `otpauth_import_service.dart` parsean en Dart. Al núcleo: CSV (Chrome, Bitwarden, Firefox y el
genérico que hay) y `otpauth://` con tamaño máximo de archivo, de fila y de campo; objetivos de fuzz nuevos; el resultado va
directo a la bóveda.
