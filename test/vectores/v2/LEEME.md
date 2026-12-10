# Vectores de prueba de la v2

Lo que escribe el núcleo de la v2 y tiene que seguir leyéndose en versiones futuras. Datos de prueba: no son de nadie.

| Archivo | Qué es |
|---|---|
| `respaldo.skvault` | Un respaldo SKVE3 con las credenciales y carpetas de [`../v1/`](../v1/LEEME.md) migradas |
| `respaldo.json` | Su contraseña (con `ñ` y emoji, UTF-8 simple), el KDF y qué contiene |
| `ssh/rfc8032_test1.pub` | La pública que `ssh-keygen -y` (OpenSSH 9.2, Debian 12) sacó de la privada OpenSSH que escribe el núcleo con la llave del TEST 1 de RFC 8032 §7.1, comentario `rfc8032-test1` y `checkint` 0x01020304; también firmó con ella. **La privada no se guarda** (ninguna llave privada va al repo, ni de prueba): la prueba compara su SHA-256 |
| `ssh/rfc6979_p256.pub` | Lo mismo para ECDSA P-256 con la llave de RFC 6979 A.2.5, comentario `rfc6979-p256` y el mismo `checkint` (el núcleo no genera ECDSA: solo la convierte desde el PKCS#8 de CXF) |

Lo leen `rust/solokey-core/tests/respaldo.rs` (`skve3_de_vectores_se_sigue_leyendo`) y, sin Rust, `tool/vectores_v1/verificar.ps1`
(Python en Podman). Se regenera solo si cambia el formato, en Podman: `cargo test --test respaldo -- --ignored generar_vector`.

Las de SSH las comprueban `ssh::tests::formato_openssh_de_los_vectores` y `formato_openssh_p256_de_los_vectores`. Para volver a pasarla por OpenSSH: `cargo test --lib -- --ignored
generar_vector_ssh` (o `generar_vector_p256`) deja la privada en `build/vectores_ssh/` (fuera de git) y `ssh-keygen -y -f` en un contenedor
(`debian:bookworm-slim` + `openssh-client`) da la pública; luego se borra.

RSA no tiene vector fijo (el núcleo no la genera: solo cambia el formato). Para cruzarla con otras implementaciones, dejar
en `build/vectores_ssh/` un PKCS#8 DER de OpenSSL (`openssl pkcs8 -topk8 -nocrypt -outform DER -out openssl.der`) y una
privada de `ssh-keygen -t rsa -N "" -f sshkeygen`, y correr `cargo test --lib -- --ignored cruzar_rsa`: salen
`de_openssl` (OpenSSH, que `ssh-keygen -y` tiene que leer) y `de_sshkeygen.der` (que `openssl rsa -check` tiene que dar
por buena). Luego se borra todo.
