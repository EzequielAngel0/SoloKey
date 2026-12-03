# Carril A · Núcleo (cripto, bóveda, BD, sync en Rust)

Reglas y plantilla: [`README.md`](README.md). Plan: [`../diseno/REDISENO_V2.md`](../diseno/REDISENO_V2.md). Decisiones:
[ADR-0008](../adr/0008-nucleo-en-rust.md) (núcleo Rust), [0009](../adr/0009-formato-de-boveda-v2.md) (formato),
[0010](../adr/0010-sync-v2-canal-cifrado.md) (sync), [0011](../adr/0011-pruebas-e2e-principal.md) (pruebas),
[0012](../adr/0012-todo-en-podman.md) (Podman).

## Aprobado, para desarrollar (en orden)

| # | ID | Qué | Esf. | Estado | Detalle |
|---|---|---|---|---|---|
| 1 | SEC-007 | El núcleo da el secreto (contraseña, semilla, llave privada) solo al revelar o copiar y lo suelta al ocultar; la lista y el detalle llevan solo lo que se ve, sin `Credential.password` entero en Dart (también el QR de exportar); C cambia las pantallas | L | ◐ parte 1 ✓ (2026-12-03: API del núcleo y presencia en `Credential`); falta la parte 2 (voltear `getAll`, auditoría, salud, autocompletar y borrar sus pruebas Dart) tras las pantallas de C | [`SEGURIDAD.md`](../seguridad/SEGURIDAD.md) §2 y [`AMENAZAS_V2.md`](../seguridad/AMENAZAS_V2.md) §RAM |
| 2 | NUC-11 | `cargo fmt --check` en el job de Rust del CI (a develop llegó código sin formato) | S | ☐ (dueño 2026-12-03) | `tests.yml` |
| 3 | NUC-14 | `run_integration_tests.ps1` y `tool/build.ps1` fijan su `PSModulePath`: lanzados desde Git Bash fallaban con "Get-FileHash not recognized" y dejaban un respaldo a medias | S | ☐ (dueño 2026-12-03) | memoria del runner |
| 4 | NUC-12 | Lo que llega por la sync no guarda la marca `_secrets` de SEC-007 (el núcleo la quita al aplicar), con prueba; objetivo de fuzz para la redacción y `merge` | S | ☐ (dueño 2026-12-03) | `secrets.rs`, `sync/protocol.rs` |
| 5 | NUC-13 | Una sola regla de contraseña débil y reusada en el núcleo (hoy la auditoría y el aviso de la lista no coinciden: `abcdefghij`); el dueño elige cuál; C ajusta textos si hace falta | S | ☐ (dueño 2026-12-03) | `password_audit.rs` |
| 6 | NUC-5 | Passkeys propias (WebAuthn dirección B: proveedor en Android 14+, luego Windows 11) y exportar/importar con CXF cuando salga de borrador (aprobado 2026-11-30) | XL | ⊘ después de la v2.0.0 | [`WEBAUTHN`](../seguridad/WEBAUTHN.md) y [decisiones](../producto/PASSKEYS_Y_BOVEDA.md) |

## Necesita de otros carriles

| De | Qué | Para |
|---|---|---|
| C | La llave SSH privada generada pasa por el formulario (campo editable) y se guarda como el resto de la credencial. Si se quiere que no toque Dart: el formulario pide al núcleo "generar y guardar" y solo muestra la pública | Cerrar del todo el "privada ya cifrada" de NUC-9 |
| D | `cargo install --locked cargo-expand --version 1.0.127` en la etapa Rust de `solokey-build`: `rust/puente.ps1` lo instala en cada corrida (la última pide rustc 1.96) | Regenerar el puente rápido |
| E | Las E2E necesitan `--dart-define=SOLOKEY_DATA_DIR` (ya en el runner, `tests.yml` y `tool/build.ps1 -E2e`); sin ella, las que borran se omiten. CAL-5 puede quitar el respaldo de la bóveda real del runner | Ya no tocan la bóveda real |
| E | Los vectores de la v1 se regeneran desde `main` (`generar_vectores.dart` salió de develop con drift) | Saberlo si se rehacen |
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
