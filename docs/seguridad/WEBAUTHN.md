# Passkeys reales (WebAuthn / FIDO2): plan por fases

Evaluación de lo que cuesta pasar del respaldo actual a passkeys que de verdad firman. **Nada de esto está construido**; la
dirección y el orden elegidos están en [`../producto/PASSKEYS_Y_BOVEDA.md`](../producto/PASSKEYS_Y_BOVEDA.md).

## 1. Qué hay hoy

- Un tipo de credencial "passkey" con sus datos (`PasskeyMetadata`: rpId, credentialId, verificación).
- Son **solo datos cifrados de respaldo**: la "clave privada" guardada es un identificador opaco y **no se firma ninguna
  ceremonia**. SoloKey no es todavía un autenticador ni un cliente de un servicio.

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
| 0. Preparación | Contrato `IPasskeyAuthenticator` (`register`, `assert`) en `features/passkeys`, con una implementación que responde "no disponible" | Bajo |
| 1. Cliente en Android | `CredentialManager` por un `MethodChannel`; sin custodiar llaves. **No se hará** (aporta poco) | Medio |
| 2. Proveedor en Android 14+ | `CredentialProviderService`; par ES256, privada cifrada en la bóveda, firma, CBOR/COSE, biometría por cada firma y `signCount` | Alto |
| 3. Windows | Plugin de autenticador de Windows 11 24H2, cuando su API esté estable | Alto |
| 4. iOS y macOS | `ASCredentialProviderExtension`. Fuera de alcance mientras esas plataformas no se compilen | Alto |
