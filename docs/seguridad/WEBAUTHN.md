# Passkeys reales (WebAuthn / FIDO2): plan por fases

Lo que cuesta pasar del respaldo a passkeys que de verdad firman, y lo que ya está hecho. La dirección y el orden elegidos
están en [`../producto/PASSKEYS_Y_BOVEDA.md`](../producto/PASSKEYS_Y_BOVEDA.md). **Hecho: el autenticador en el núcleo (§6).
Falta: conectarlo al sistema (Fases 2 y 3).**

## 1. Qué hay hoy

- El núcleo Rust **es un autenticador WebAuthn**: crea, guarda y firma passkeys ES256 y las exporta e importa con CXF (§6).
  Todavía no hay quien le hable: ni el proveedor de Android ni el de Windows están construidos.
- Las passkeys **de respaldo** (de la v1, importadas de un respaldo) siguen siendo datos cifrados con una "clave privada"
  opaca: no firman. Se distinguen porque no traen `passkeyMetadata.keyFormat`.

## 2. Qué implica

| Ceremonia | Qué hace el autenticador |
|---|---|
| Registro (`navigator.credentials.create`) | Genera un par de llaves (normalmente ES256 P-256, a veces EdDSA), guarda la privada y devuelve la pública con un `attestationObject` (CBOR/COSE) |
| Autenticación (`navigator.credentials.get`) | Firma el `clientDataHash` con la privada y devuelve `authenticatorData` y firma |

Además de la criptografía (ECDSA, llaves COSE, CBOR, `authenticatorData` con el hash del RP ID, banderas y contador), exige
código nativo por plataforma (Kotlin en Android, FFI o C++ en Windows) y garantías de seguridad: la privada **nunca** sale en
claro (idealmente en StrongBox o TPM), `signCount` contra clonaciones y verificación del usuario atada a cada firma.

## 3. Dos direcciones de producto

| | A. Cliente | B. Proveedor (autenticador) |
|---|---|---|
| Qué hace | Usa passkeys del **sistema** para entrar a servicios | SoloKey **crea, guarda y firma** con sus propias passkeys |
| Android | `androidx.credentials`, `GetCredential` (API 28+) | `CredentialProviderService` (**API 34+**) |
| Windows | `webauthn.dll` (`WebAuthNAuthenticatorGetAssertion`) | Plugin de autenticador de Windows 11 **24H2+**, muy nuevo |
| Valor para un gestor | Bajo: el navegador y el sistema ya lo hacen | **Alto** |
| Esfuerzo | Medio | **Muy alto** (varios meses, seguridad crítica) |

## 4. Riesgos y restricciones

| Riesgo | Detalle |
|---|---|
| Superficie nativa grande | Poco se reutiliza entre Android y Windows |
| Seguridad crítica | Un fallo filtra o clona una llave FIDO2. La cripto va en el núcleo y en el código nativo, nunca en la presentación |
| Sincronización | Las privadas entrarían a la sync: mismo canal cifrado y una política de `signCount` entre equipos para no dar falsos positivos de clonación |
| Versiones altas del sistema | Android 14 y Windows 11 24H2 recortan el público; en lo viejo se queda el respaldo actual |
| Attestation | La mayoría de servicios acepta `none`; `packed` es trabajo extra si alguno lo exige |

## 5. Fases

| Fase | Qué | Esfuerzo |
|---|---|---|
| 0. Preparación | Contrato `IPasskeyAuthenticator` en `lib/features/passkeys/domain/`, con su implementación sobre el núcleo (`CorePasskeyAuthenticator`) | ✓ Hecha |
| 1. Cliente en Android | `CredentialManager` por un `MethodChannel`; sin custodiar llaves. **No se hará** (aporta poco). Hoy hay un `PasskeyHandler.kt` de esta dirección que la Fase 2 reemplaza | Medio |
| 2a. Núcleo | Par ES256, privada cifrada en la bóveda, firma, CBOR/COSE, `signCount`, CXF (§6) | ✓ Hecha |
| 2b. Proveedor en Android 14+ | `CredentialProviderService` (Kotlin): verificar el origen, pedir la biometría y llamar a `IPasskeyAuthenticator` | Alto, pendiente |
| 3. Windows | Plugin de autenticador de Windows 11 24H2, cuando su API esté estable | Alto, pendiente |
| 4. iOS y macOS | `ASCredentialProviderExtension`. Fuera de alcance mientras esas plataformas no se compilen | Alto |

## 6. Lo construido en el núcleo (decisiones)

Código: `rust/solokey-core/src/passkey/` (ceremonias), `src/cxf.rs`, `src/api/passkey.rs`, `src/api/cxf.rs`.

| Tema | Decisión | Por qué |
|---|---|---|
| Algoritmo | Solo **ES256** (P-256, COSE -7). Una petición sin ES256 en `pubKeyCredParams` se rechaza (`unsupported`); la lista vacía vale | Es el que aceptan todos los servicios; `p256` de RustCrypto, firma determinista (RFC 6979) |
| Dónde vive la llave | PKCS#8 base64url en el campo secreto `password` del registro, con `passkeyMetadata.keyFormat = "pkcs8-es256"` y `userHandle`. **Sin cambio de formato de bóveda** | Se cifra y se redacta como cualquier secreto (SEC-007) y es el mismo formato de `key` en CXF |
| Quién firma | El núcleo. La llave nunca llega a Dart ni a Kotlin: salen respuestas de WebAuthn ya firmadas | Regla del proyecto: la cripto vive en el núcleo |
| `signCount` | Siempre **0**, con las banderas BE=1 y BS=1 (passkey sincronizable) | Las passkeys viajan por la sync entre equipos: un contador por equipo daría falsos positivos de clonación. Los servicios ignoran el contador en cero. py_webauthn lo acepta como `multi_device` |
| Attestation | `none` | Ningún servicio exige otra cosa; `packed` sería trabajo extra |
| AAGUID | Propio y fijo: `9e5f3fa7-40d4-42b9-9c85-34a1e505c016` (`passkey::AAGUID`), también en `passkeyMetadata.aaguid` de lo que SoloKey crea. Las passkeys que entran por CXF lo dejan vacío | Que un servicio muestre "SoloKey" al listar la passkey. **A cambio lo identifica** (antes iba en ceros por privacidad). Con attestation `none` el navegador puede volver a ponerlo en ceros. Para que las listas lo nombren falta registrarlo en la lista comunitaria de AAGUID de proveedores de passkeys (un PR a un repo ajeno, con nombre e iconos) |
| Verificación del usuario | La hace la capa nativa **antes** y pasa `user_verified`; el núcleo rechaza (`passkeyUvRequired`) una petición que la exige sin ella | La biometría es del sistema; el núcleo no puede verificar a nadie |
| Origen y servicio | El RP ID es el host del origen o un sufijo suyo por puntos (con al menos un punto; una IP solo igual). `https`, o `http://localhost` | Sin la lista de sufijos públicos: quien llama (navegador o Credential Manager) ya la aplicó |
| Apps de Android | Origen `android:apk-key-hash:...`: el núcleo confía en el RP ID de la petición, así que **quien llama debe haber verificado `assetlinks.json`** | La capa nativa es la única que ve la app que pide |
| `clientDataHash` | Si un navegador manda su hash (32 bytes), se firma ese y `clientDataJSON` va vacío; si no, el núcleo arma el JSON | Es lo que pide Credential Manager con navegadores privilegiados |
| Repetidas | `excludeCredentials` rechaza (`passkeyExcluded`). Un mismo usuario y servicio puede tener dos passkeys: no se sobrescribe ninguna en silencio | Perder una llave por un registro repetido es peor que verla duplicada |
| Extensiones | `credProps` (`rk: true`) y `prf`. Sin `largeBlob` | Se agregan cuando un servicio las exija |
| `prf` y `hmac-secret` | El secreto de cada passkey es `HMAC-SHA-256(escalar de su llave, "SoloKey passkey prf v1")` y la salida, `HMAC-SHA-256(secreto, SHA-256("WebAuthn PRF" ‖ 0x00 ‖ entrada))`: lo que da `hmac-secret` con la sal de WebAuthn. Soporta `eval` y `evalByCredential` (gana el de la credencial), `first` y `second`. En el registro declara `hmac-secret` (bandera ED y `{"hmac-secret": true}` en `authenticatorData`), responde `prf.enabled` y, si pidieron `eval`, `results` | Sale de la llave que ya vive cifrada y redactada: no hay un secreto nuevo que guardar ni cambio de formato, y viaja con la passkey por la sync |
| `prf` sin verificar al usuario | No da `results`: solo `prf: {}` | La biometría es lo que protege lo que el servicio cifra con la salida; el proveedor de Android siempre la pide |
| `prf` y CXF | Al sacar la passkey con CXF solo va la llave de firma: el otro gestor no puede reproducir las salidas de `prf`, y lo que un servicio cifró con ellas no se abre allí | CXF 1.0 no tiene dónde llevar el secreto. La interfaz de exportar debería avisarlo |
| CXF | Formato 1.0 (*Proposed Standard*, errata 2026-03-09): passkey, `basic-auth`, `custom-fields`, `note`, `totp`, `api-key` y `ssh-key` (Ed25519, ECDSA P-256 y RSA de 1024 a 8192 bits sin cifrar con frase: la privada OpenSSH sale como PKCS#8, con `keyType` `ssh-ed25519`, `ecdsa-sha2-nistp256` o `ssh-rsa` y `keyComment`; al importar se vuelve a OpenSSH). Una llave SSH de otra curva u otro tipo no se importa y una cifrada con frase no se exporta: cuentan como omitidas. Con RSA solo se cambia de formato, sin firmar ni descifrar (`rsa` 0.10, ya sin RUSTSEC-2023-0071). En texto plano, escrito y leído por el núcleo por ruta | Que las passkeys y las llaves no queden atrapadas. El archivo lleva las llaves a la vista: la interfaz tiene que avisarlo |

**Comprobación independiente**: `tool/vectores_passkey/verificar.ps1` pasa un registro y una autenticación reales (con `prf`)
por py_webauthn y por `@simplewebauthn/server` (dos librerías de servicio ajenas al núcleo), calcula las salidas de `prf` con `hmac` y `hashlib` de Python, hace que
OpenSSL lea el PKCS#8 de una llave SSH exportada y verifica el vector fijo de `test/vectores/passkey/` con OpenSSL.

**Lo que falta para el usuario** (no es del núcleo): el proveedor de Android 14+ (Kotlin, `CredentialProviderService`: elegir
la passkey, pedir la biometría y llamar al contrato), la pantalla de exportar e importar con CXF y el mismo en Windows 11.
