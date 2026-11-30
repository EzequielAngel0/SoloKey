# Vectores de prueba de la v2

Lo que escribe el núcleo de la v2 y tiene que seguir leyéndose en versiones futuras. Datos de prueba: no son de nadie.

| Archivo | Qué es |
|---|---|
| `respaldo.skvault` | Un respaldo SKVE3 (NUC-7) con las credenciales y carpetas de [`../v1/`](../v1/LEEME.md) migradas |
| `respaldo.json` | Su contraseña (con `ñ` y emoji, UTF-8 simple), el KDF y qué contiene |
| `ssh/rfc8032_test1.pub` | La pública que `ssh-keygen -y` (OpenSSH 9.2, Debian 12) sacó de la privada OpenSSH que escribe el núcleo (NUC-9) con la llave del TEST 1 de RFC 8032 §7.1, comentario `rfc8032-test1` y `checkint` 0x01020304; también firmó con ella. **La privada no se guarda** (dueño 2026-11-29: ninguna llave privada en el repo, ni de prueba): la prueba compara su SHA-256 |

Lo leen `rust/solokey-core/tests/respaldo.rs` (`skve3_de_vectores_se_sigue_leyendo`) y, sin Rust, `tool/vectores_v1/verificar.ps1`
(Python en Podman). Se regenera solo si cambia el formato, en Podman: `cargo test --test respaldo -- --ignored generar_vector`.

La de SSH la comprueba `ssh::tests::formato_openssh_de_los_vectores`. Para volver a pasarla por OpenSSH: `cargo test --lib -- --ignored
generar_vector_ssh` deja la privada en `build/vectores_ssh/` (fuera de git) y `ssh-keygen -y -f` en un contenedor
(`debian:bookworm-slim` + `openssh-client`) da la pública; luego se borra.
