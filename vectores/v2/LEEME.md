# Vectores de prueba de la v2

Lo que escribe el núcleo de la v2 y tiene que seguir leyéndose en versiones futuras. Datos de prueba: no son de nadie.

| Archivo | Qué es |
|---|---|
| `respaldo.skvault` | Un respaldo SKVE3 (NUC-7) con las credenciales y carpetas de [`../v1/`](../v1/LEEME.md) migradas |
| `respaldo.json` | Su contraseña (con `ñ` y emoji, UTF-8 simple), el KDF y qué contiene |

Lo leen `rust/solokey-core/tests/respaldo.rs` (`skve3_de_vectores_se_sigue_leyendo`) y, sin Rust, `tool/vectores_v1/verificar.ps1`
(Python en Podman). Se regenera solo si cambia el formato, en Podman: `cargo test --test respaldo -- --ignored generar_vector`.
