# Vectores de las passkeys (NUC-5)

| Archivo | Qué es |
|---|---|
| `asercion.json` | Una respuesta de autenticación de WebAuthn firmada por el núcleo con la llave de prueba de RFC 6979 A.2.5 (P-256), con la pública, la petición y el origen. **La privada no se guarda**: es un dato público del RFC y vive en el código de la prueba |

La firma es determinista (RFC 6979): la respuesta es siempre la misma. La lee `rust/solokey-core/tests/passkey_vectores.rs`
(`asercion_de_vectores_sigue_igual`). Se regenera solo si cambia el formato de la respuesta, en Podman:
`cargo test --test passkey_vectores -- --ignored generar_vector`.

Dos implementaciones ajenas la comprueban con `tool/vectores_passkey/verificar.ps1`: py_webauthn y
`@simplewebauthn/server` aceptan un registro y una autenticación reales del núcleo, y OpenSSL verifica este vector y rechaza un mensaje alterado.
