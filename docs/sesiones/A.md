# Carril A · Núcleo (cripto, bóveda, BD, sync en Rust)

Reglas y plantilla: [`README.md`](README.md). Plan: [`../diseno/REDISENO_V2.md`](../diseno/REDISENO_V2.md). Decisiones:
[ADR-0008](../adr/0008-nucleo-en-rust.md) (núcleo Rust), [0009](../adr/0009-formato-de-boveda-v2.md) (formato),
[0010](../adr/0010-sync-v2-canal-cifrado.md) (sync), [0011](../adr/0011-pruebas-e2e-principal.md) (pruebas),
[0012](../adr/0012-todo-en-podman.md) (Podman).

## Aprobado, para desarrollar (en orden)

| # | ID | Qué | Esf. | Estado | Detalle |
|---|---|---|---|---|---|
| 1 | RUSTSEC-2026-0626 | Subir `snow` de 0.9.6 a 0.10.2: un saludo manipulado tumba el emparejamiento y, si el protocolo reintenta el cifrado, filtra la clave pública sellada; revisar si `sync` reintenta | S | ☐ (dueño 2026-12-02, entra al corte, va primero) | escaneo de dependencias del 2026-12-02 (OSV) |
| 2 | SEC-016 | Sacar `recovery_encrypted_master` y `recovery_key_hash` de la copia previa de la migración (`_v1BackupKeys`, `vault_store.dart`); C suma el aviso y el botón para borrarla | S | ☐ (dueño 2026-12-02, entra al corte) | [`SEGURIDAD.md`](../seguridad/SEGURIDAD.md) §2 |
| 3 | SEC-013 y SEC-010 | El núcleo envuelve y abre con el DUK y con la llave del sistema que exige la biometría (la da D), sin devolver la clave a Dart: biometría, autofill y desbloqueo remoto de la sync; C cambia las llamadas | L | ☐ (dueño 2026-12-02, entra al corte) | [`SEGURIDAD.md`](../seguridad/SEGURIDAD.md) §2 |
| 4 | SEC-015 | Contador de intentos fallidos y plazo de espera en el núcleo, sin la hora del sistema (reloj monótono o contando intentos); C cambia la llamada | M | ☐ (dueño 2026-12-02, entra al corte) | [`SEGURIDAD.md`](../seguridad/SEGURIDAD.md) §2 |
| 5 | SEC-007 | El núcleo da el secreto (contraseña, semilla, llave privada) solo al revelar o copiar y lo suelta al ocultar; la lista y el detalle llevan solo lo que se ve, sin `Credential.password` entero en Dart (también el QR de exportar); C cambia las pantallas | L | ☐ (dueño 2026-12-02, entra al corte) | [`SEGURIDAD.md`](../seguridad/SEGURIDAD.md) §2 y [`AMENAZAS_V2.md`](../seguridad/AMENAZAS_V2.md) §RAM |
| 6 | SEC-014 | `Debug` a mano que oculte los secretos (`Record`, `VaultRecord`, `SshKeyPair`, `OtpauthLink`) con prueba que lo compruebe, y `mlock`/`VirtualLock` donde el SO deje | S | ☐ (dueño 2026-12-02, entra al corte) | [`SEGURIDAD.md`](../seguridad/SEGURIDAD.md) §2 |
| 7 | NUC-5 | Passkeys propias (WebAuthn dirección B: proveedor en Android 14+, luego Windows 11) y exportar/importar con CXF cuando salga de borrador (aprobado 2026-11-30) | XL | ⊘ después de la v2.0.0 | [`WEBAUTHN`](../seguridad/WEBAUTHN.md) y [decisiones](../producto/PASSKEYS_Y_BOVEDA.md) |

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
