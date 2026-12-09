//! Autenticador WebAuthn propio (NUC-5, direccion B de `WEBAUTHN.md`): SoloKey crea, guarda y firma sus passkeys.
//!
//! - Algoritmo: ES256 (ECDSA P-256 con SHA-256, COSE -7). Firma determinista (RFC 6979) con `p256` de RustCrypto.
//! - La llave privada va en **PKCS#8 base64url** en el campo secreto `password` del registro (lo mismo que pide CXF
//!   para `key`) y nunca sale del nucleo: Dart y Kotlin reciben solo las respuestas ya firmadas.
//! - Attestation `none` y AAGUID en ceros (no identifica a SoloKey ante el servicio).
//! - `signCount` siempre 0 y banderas BE=1, BS=1: son passkeys sincronizables (viajan por la sync entre equipos), asi que
//!   un contador por equipo daria falsos positivos de clonacion. Es lo que hacen los proveedores con passkeys
//!   sincronizadas; los servicios ignoran el contador cuando viene en cero.
//! - La verificacion del usuario (biometria) la hace la capa nativa **antes** de llamar: el nucleo solo recibe si se
//!   hizo (`user_verified`) y rechaza una peticion que la exige si no.
//!
//! Este modulo no toca la boveda: lo de leer y escribir registros esta en `api/passkey.rs`.

mod cbor;

use base64::engine::general_purpose::URL_SAFE_NO_PAD as B64;
use base64::Engine;
use p256::ecdsa::signature::Signer;
use p256::ecdsa::{Signature, SigningKey};
use p256::pkcs8::{DecodePrivateKey, EncodePrivateKey, EncodePublicKey};
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use zeroize::Zeroizing;

use crate::crypto::random_bytes;
use crate::error::CoreError;
use cbor::Cbor;

/// Valor de `passkeyMetadata.keyFormat` de una passkey que SoloKey puede firmar. Las del respaldo anterior (llave
/// opaca) no lo traen y no se listan para firmar.
pub const KEY_FORMAT: &str = "pkcs8-es256";
/// Algoritmo COSE de ES256.
pub const ES256: i64 = -7;
/// Largo del identificador de credencial que se genera.
const CREDENTIAL_ID_LEN: usize = 32;
/// WebAuthn limita el user handle a 64 bytes.
const MAX_USER_HANDLE: usize = 64;
/// Una peticion mas grande que esto no es de un servicio.
pub const MAX_REQUEST_BYTES: usize = 64 * 1024;

const FLAG_UP: u8 = 0x01;
const FLAG_UV: u8 = 0x04;
const FLAG_BE: u8 = 0x08;
const FLAG_BS: u8 = 0x10;
const FLAG_AT: u8 = 0x40;

/// Prefijo del origen de una app nativa de Android: lo verifica la capa nativa (assetlinks), no el nucleo.
const ANDROID_ORIGIN: &str = "android:apk-key-hash:";

pub fn b64(b: &[u8]) -> String {
    B64.encode(b)
}

pub fn unb64(s: &str) -> Result<Vec<u8>, CoreError> {
    B64.decode(s.trim_end_matches('='))
        .map_err(|_| CoreError::Format)
}

/// Un id de registro nuevo (UUID v4 en texto, como los que pone Dart).
pub fn new_record_id() -> String {
    let mut b = random_bytes(16);
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    let h: String = b.iter().map(|x| format!("{x:02x}")).collect();
    format!(
        "{}-{}-{}-{}-{}",
        &h[0..8],
        &h[8..12],
        &h[12..16],
        &h[16..20],
        &h[20..32]
    )
}

// ── Origen y servicio (RP ID) ────────────────────────────────────────────────────────────────────────────────────

/// El host de un origen `https://host[:puerto]` (o `http://localhost`). `None` para una app de Android.
fn origin_host(origin: &str) -> Result<Option<String>, CoreError> {
    if origin.starts_with(ANDROID_ORIGIN) {
        return Ok(None);
    }
    let (secure, rest) = if let Some(r) = origin.strip_prefix("https://") {
        (true, r)
    } else if let Some(r) = origin.strip_prefix("http://") {
        (false, r)
    } else {
        return Err(CoreError::Format);
    };
    // Un origen no lleva ruta, usuario ni consulta.
    if rest.is_empty() || rest.contains(['/', '@', '?', '#', ' ']) {
        return Err(CoreError::Format);
    }
    let host = match rest.rsplit_once(':') {
        Some((h, p)) if !p.is_empty() && p.bytes().all(|c| c.is_ascii_digit()) => h,
        _ => rest,
    };
    let host = host.to_ascii_lowercase();
    if host.is_empty() || (!secure && host != "localhost") {
        return Err(CoreError::Format);
    }
    Ok(Some(host))
}

/// El RP ID que vale para este origen: el pedido (si el host es el mismo o un subdominio suyo) o el host. Una app de
/// Android confia en lo que verifico la capa nativa y exige que el servicio venga en la peticion.
///
/// No hay lista de sufijos publicos: la comprobacion es el sufijo por puntos y un RP ID con al menos un punto. La lista
/// la aplica quien llama con el origen verificado (el navegador o Credential Manager).
pub fn resolve_rp_id(requested: Option<&str>, origin: &str) -> Result<String, CoreError> {
    let host = origin_host(origin)?;
    let req = requested.map(|r| r.to_ascii_lowercase());
    match (host, req) {
        (None, Some(r)) if valid_rp_chars(&r) => Ok(r),
        (None, _) => Err(CoreError::PasskeyRpMismatch),
        (Some(h), None) => Ok(h),
        (Some(h), Some(r)) => {
            let literal_ip = h.starts_with('[') || h.parse::<std::net::IpAddr>().is_ok();
            let suffix = !literal_ip && r.contains('.') && h.ends_with(&format!(".{r}"));
            if valid_rp_chars(&r) && (h == r || suffix) {
                Ok(r)
            } else {
                Err(CoreError::PasskeyRpMismatch)
            }
        }
    }
}

fn valid_rp_chars(r: &str) -> bool {
    !r.is_empty()
        && r.len() <= 253
        && r.bytes()
            .all(|c| c.is_ascii_alphanumeric() || c == b'.' || c == b'-')
}

// ── Peticiones (JSON de WebAuthn) ────────────────────────────────────────────────────────────────────────────────

/// `userVerification` de la peticion.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum UserVerification {
    Required,
    Preferred,
    Discouraged,
}

fn uv_of(v: Option<&Value>) -> UserVerification {
    match v.and_then(Value::as_str) {
        Some("required") => UserVerification::Required,
        Some("discouraged") => UserVerification::Discouraged,
        _ => UserVerification::Preferred,
    }
}

/// `PublicKeyCredentialCreationOptionsJSON` (lo que SoloKey usa de el).
#[derive(Debug, Clone)]
pub struct CreationOptions {
    pub rp_id: Option<String>,
    pub rp_name: Option<String>,
    pub user_handle: Vec<u8>,
    pub user_name: String,
    pub user_display_name: String,
    pub challenge: String,
    pub exclude: Vec<Vec<u8>>,
    pub uv: UserVerification,
    pub cred_props: bool,
}

/// `PublicKeyCredentialRequestOptionsJSON` (lo que SoloKey usa de el).
#[derive(Debug, Clone)]
pub struct RequestOptions {
    pub rp_id: Option<String>,
    pub challenge: String,
    pub allow: Vec<Vec<u8>>,
    pub uv: UserVerification,
}

fn parse_json(json: &str) -> Result<Value, CoreError> {
    if json.len() > MAX_REQUEST_BYTES {
        return Err(CoreError::TooLarge);
    }
    serde_json::from_str(json).map_err(|_| CoreError::Format)
}

fn text(v: &Value, k: &str) -> Option<String> {
    v.get(k).and_then(Value::as_str).map(str::to_owned)
}

fn challenge_of(v: &Value) -> Result<String, CoreError> {
    let c = text(v, "challenge").ok_or(CoreError::Format)?;
    // Tiene que ser base64url valido: se copia tal cual a `clientDataJSON`.
    if unb64(&c)?.is_empty() {
        return Err(CoreError::Format);
    }
    Ok(c)
}

fn ids_of(v: &Value, key: &str) -> Result<Vec<Vec<u8>>, CoreError> {
    let Some(list) = v.get(key) else {
        return Ok(Vec::new());
    };
    let list = list.as_array().ok_or(CoreError::Format)?;
    list.iter()
        .map(|d| {
            unb64(
                d.get("id")
                    .and_then(Value::as_str)
                    .ok_or(CoreError::Format)?,
            )
        })
        .collect()
}

pub fn parse_creation(json: &str) -> Result<CreationOptions, CoreError> {
    let v = parse_json(json)?;
    // Sin ES256 en la lista no se puede crear. Lista vacia o ausente: el valor por omision de WebAuthn incluye ES256.
    if let Some(params) = v.get("pubKeyCredParams").and_then(Value::as_array) {
        let es256 = params
            .iter()
            .any(|p| p.get("alg").and_then(Value::as_i64) == Some(ES256));
        if !params.is_empty() && !es256 {
            return Err(CoreError::Unsupported);
        }
    }
    let rp = v.get("rp").ok_or(CoreError::Format)?;
    let user = v.get("user").ok_or(CoreError::Format)?;
    let user_handle = unb64(&text(user, "id").ok_or(CoreError::Format)?)?;
    if user_handle.is_empty() || user_handle.len() > MAX_USER_HANDLE {
        return Err(CoreError::Format);
    }
    let user_name = text(user, "name").unwrap_or_default();
    let selection = v.get("authenticatorSelection");
    Ok(CreationOptions {
        rp_id: text(rp, "id"),
        rp_name: text(rp, "name"),
        user_handle,
        user_display_name: text(user, "displayName").unwrap_or_else(|| user_name.clone()),
        user_name,
        challenge: challenge_of(&v)?,
        exclude: ids_of(&v, "excludeCredentials")?,
        uv: uv_of(selection.and_then(|s| s.get("userVerification"))),
        cred_props: v
            .pointer("/extensions/credProps")
            .and_then(Value::as_bool)
            .unwrap_or(false),
    })
}

pub fn parse_request(json: &str) -> Result<RequestOptions, CoreError> {
    let v = parse_json(json)?;
    Ok(RequestOptions {
        rp_id: text(&v, "rpId"),
        challenge: challenge_of(&v)?,
        allow: ids_of(&v, "allowCredentials")?,
        uv: uv_of(v.get("userVerification")),
    })
}

// ── Ceremonias ───────────────────────────────────────────────────────────────────────────────────────────────────

/// Una passkey recien creada: lo que va a la boveda y la respuesta para el servicio.
pub struct Created {
    pub credential_id: Vec<u8>,
    /// PKCS#8 DER de la llave privada.
    pub pkcs8: Zeroizing<Vec<u8>>,
    pub rp_id: String,
    pub rp_name: Option<String>,
    pub user_handle: Vec<u8>,
    pub user_name: String,
    pub user_display_name: String,
    pub uv_required: bool,
    /// `RegistrationResponseJSON`.
    pub response_json: String,
}

/// Una passkey guardada, lista para firmar.
pub struct Stored {
    pub credential_id: Vec<u8>,
    pub user_handle: Vec<u8>,
    pub rp_id: String,
    pub pkcs8: Zeroizing<Vec<u8>>,
}

/// `clientDataJSON` y su hash. Con `client_data_hash` (un navegador que ya armo el suyo) se firma ese y el JSON va vacio.
fn client_data(
    kind: &str,
    challenge: &str,
    origin: &str,
    hash: Option<&[u8]>,
) -> Result<(String, [u8; 32]), CoreError> {
    if let Some(h) = hash {
        let h: [u8; 32] = h.try_into().map_err(|_| CoreError::Format)?;
        return Ok((String::new(), h));
    }
    let json = json!({
        "type": kind,
        "challenge": challenge,
        "origin": origin,
        "crossOrigin": false,
    })
    .to_string();
    let h = Sha256::digest(json.as_bytes()).into();
    Ok((json, h))
}

fn auth_data(rp_id: &str, flags: u8, attested: Option<(&[u8], &[u8])>) -> Vec<u8> {
    let mut d = Vec::with_capacity(160);
    d.extend_from_slice(&Sha256::digest(rp_id.as_bytes()));
    d.push(flags);
    d.extend_from_slice(&0u32.to_be_bytes()); // signCount: siempre 0 (ver la cabecera)
    if let Some((cred_id, cose)) = attested {
        d.extend_from_slice(&[0u8; 16]); // AAGUID
        d.extend_from_slice(&(cred_id.len() as u16).to_be_bytes());
        d.extend_from_slice(cred_id);
        d.extend_from_slice(cose);
    }
    d
}

fn flags(uv: bool, attested: bool) -> u8 {
    let mut f = FLAG_UP | FLAG_BE | FLAG_BS;
    if uv {
        f |= FLAG_UV;
    }
    if attested {
        f |= FLAG_AT;
    }
    f
}

fn check_uv(want: UserVerification, done: bool) -> Result<(), CoreError> {
    if want == UserVerification::Required && !done {
        return Err(CoreError::PasskeyUvRequired);
    }
    Ok(())
}

fn new_key() -> SigningKey {
    loop {
        let seed = Zeroizing::new(random_bytes(32));
        if let Ok(k) = SigningKey::from_slice(&seed) {
            return k;
        }
    }
}

fn cose_public(key: &SigningKey) -> Vec<u8> {
    let point = key.verifying_key().to_encoded_point(false);
    // Un punto sin comprimir siempre trae x e y.
    let x = point.x().map(|x| x.to_vec()).unwrap_or_default();
    let y = point.y().map(|y| y.to_vec()).unwrap_or_default();
    Cbor::Map(vec![
        (Cbor::Int(1), Cbor::Int(2)),     // kty: EC2
        (Cbor::Int(3), Cbor::Int(ES256)), // alg
        (Cbor::Int(-1), Cbor::Int(1)),    // crv: P-256
        (Cbor::Int(-2), Cbor::Bytes(x)),
        (Cbor::Int(-3), Cbor::Bytes(y)),
    ])
    .encode()
}

/// Crea el par y arma la respuesta de registro. `rp_id` ya viene resuelto con [`resolve_rp_id`].
pub fn create(
    opts: &CreationOptions,
    rp_id: &str,
    origin: &str,
    client_data_hash: Option<&[u8]>,
    user_verified: bool,
) -> Result<Created, CoreError> {
    check_uv(opts.uv, user_verified)?;
    let (cd_json, cd_hash) =
        client_data("webauthn.create", &opts.challenge, origin, client_data_hash)?;
    let _ = cd_hash; // el registro con attestation `none` no firma el hash
    let key = new_key();
    let credential_id = random_bytes(CREDENTIAL_ID_LEN);
    let cose = cose_public(&key);
    let data = auth_data(
        rp_id,
        flags(user_verified, true),
        Some((&credential_id, &cose)),
    );
    let attestation = Cbor::Map(vec![
        (Cbor::text("fmt"), Cbor::text("none")),
        (Cbor::text("attStmt"), Cbor::Map(vec![])),
        (Cbor::text("authData"), Cbor::Bytes(data.clone())),
    ])
    .encode();
    let spki = key
        .verifying_key()
        .to_public_key_der()
        .map_err(|_| CoreError::Encrypt)?;
    let pkcs8 = key.to_pkcs8_der().map_err(|_| CoreError::Encrypt)?;
    let id = b64(&credential_id);
    let response = json!({
        "id": id,
        "rawId": id,
        "type": "public-key",
        "authenticatorAttachment": "platform",
        "response": {
            "clientDataJSON": b64(cd_json.as_bytes()),
            "attestationObject": b64(&attestation),
            "transports": ["internal", "hybrid"],
            "publicKeyAlgorithm": ES256,
            "publicKey": b64(spki.as_bytes()),
            "authenticatorData": b64(&data),
        },
        "clientExtensionResults": if opts.cred_props { json!({"credProps": {"rk": true}}) } else { json!({}) },
    });
    Ok(Created {
        credential_id,
        pkcs8: Zeroizing::new(pkcs8.as_bytes().to_vec()),
        rp_id: rp_id.to_owned(),
        rp_name: opts.rp_name.clone(),
        user_handle: opts.user_handle.clone(),
        user_name: opts.user_name.clone(),
        user_display_name: opts.user_display_name.clone(),
        uv_required: opts.uv != UserVerification::Discouraged,
        response_json: response.to_string(),
    })
}

/// Firma la peticion de autenticacion con la passkey guardada y arma `AuthenticationResponseJSON`. `rp_id` ya viene
/// resuelto con [`resolve_rp_id`]; tiene que ser el de la passkey y estar permitida por `allowCredentials`.
pub fn assert(
    req: &RequestOptions,
    rp_id: &str,
    origin: &str,
    client_data_hash: Option<&[u8]>,
    user_verified: bool,
    stored: &Stored,
) -> Result<String, CoreError> {
    check_uv(req.uv, user_verified)?;
    if stored.rp_id != rp_id {
        return Err(CoreError::PasskeyRpMismatch);
    }
    if !req.allow.is_empty() && !req.allow.contains(&stored.credential_id) {
        return Err(CoreError::NotFound);
    }
    let key = SigningKey::from_pkcs8_der(&stored.pkcs8).map_err(|_| CoreError::Format)?;
    let (cd_json, cd_hash) = client_data("webauthn.get", &req.challenge, origin, client_data_hash)?;
    let data = auth_data(rp_id, flags(user_verified, false), None);
    let mut msg = data.clone();
    msg.extend_from_slice(&cd_hash);
    let sig: Signature = key.sign(&msg);
    let id = b64(&stored.credential_id);
    Ok(json!({
        "id": id,
        "rawId": id,
        "type": "public-key",
        "authenticatorAttachment": "platform",
        "response": {
            "clientDataJSON": b64(cd_json.as_bytes()),
            "authenticatorData": b64(&data),
            "signature": b64(sig.to_der().as_bytes()),
            "userHandle": b64(&stored.user_handle),
        },
        "clientExtensionResults": {},
    })
    .to_string())
}

// ── Registro de la boveda ────────────────────────────────────────────────────────────────────────────────────────

/// El registro `credential` (mismas claves que escribe Dart) de una passkey recien creada.
pub fn record_data(c: &Created, id: &str, now_ms: i64) -> Value {
    json!({
        "id": id,
        "type": "passkey",
        "title": c.rp_name.clone().unwrap_or_else(|| c.rp_id.clone()),
        "username": c.user_name,
        "password": b64(&c.pkcs8),
        "website": format!("https://{}", c.rp_id),
        "notes": null,
        "customFields": [],
        "passkeyMetadata": {
            "rpId": c.rp_id,
            "rpName": c.rp_name,
            "credentialId": b64(&c.credential_id),
            "aaguid": null,
            "userDisplayName": c.user_display_name,
            "userVerificationRequired": c.uv_required,
            "userHandle": b64(&c.user_handle),
            "keyFormat": KEY_FORMAT,
        },
        "sshKeyMetadata": null,
        "categoryId": null,
        "folderId": null,
        "isFavorite": false,
        "isDoubleEncrypted": false,
        "isHidden": false,
        "sortOrder": 0,
        "createdAt": now_ms,
        "updatedAt": now_ms,
        "rotationInterval": "none",
        "customRotationDays": null,
        "lastRotationPromptedAt": null,
    })
}

/// Lo que se ve de una passkey que SoloKey puede firmar (sin la llave).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Summary {
    pub id: String,
    pub credential_id: String,
    pub rp_id: String,
    pub rp_name: Option<String>,
    pub user_name: Option<String>,
    pub user_display_name: Option<String>,
    pub user_handle: String,
    pub created_at: i64,
}

fn meta(data: &Value) -> Option<&Value> {
    if data.get("type")?.as_str()? != "passkey" {
        return None;
    }
    let m = data.get("passkeyMetadata")?;
    // Solo las que SoloKey creo o importo con su llave: las de respaldo (llave opaca) no firman.
    (m.get("keyFormat")?.as_str()? == KEY_FORMAT).then_some(m)
}

pub fn summary(id: &str, data: &Value) -> Option<Summary> {
    let m = meta(data)?;
    Some(Summary {
        id: id.to_owned(),
        credential_id: text(m, "credentialId")?,
        rp_id: text(m, "rpId")?,
        rp_name: text(m, "rpName"),
        user_name: text(data, "username"),
        user_display_name: text(m, "userDisplayName"),
        user_handle: text(m, "userHandle")?,
        created_at: data.get("createdAt").and_then(Value::as_i64).unwrap_or(0),
    })
}

/// La passkey para firmar. `None` si el registro no es una passkey firmable o le falta algo.
pub fn stored(data: &Value) -> Option<Stored> {
    let m = meta(data)?;
    Some(Stored {
        credential_id: unb64(&text(m, "credentialId")?).ok()?,
        user_handle: unb64(&text(m, "userHandle")?).ok()?,
        rp_id: text(m, "rpId")?,
        pkcs8: Zeroizing::new(unb64(&text(data, "password")?).ok()?),
    })
}

/// Una llave PKCS#8 valida de P-256 (lo que entra por CXF).
pub fn check_pkcs8(der: &[u8]) -> bool {
    SigningKey::from_pkcs8_der(der).is_ok()
}

#[cfg(test)]
mod tests {
    use super::*;
    use p256::ecdsa::signature::Verifier;
    use p256::ecdsa::VerifyingKey;
    use p256::pkcs8::DecodePublicKey;

    const ORIGIN: &str = "https://login.example.com";

    fn creation(extra: Value) -> String {
        let mut v = json!({
            "rp": {"id": "example.com", "name": "Ejemplo"},
            "user": {"id": b64(b"user-1"), "name": "ana", "displayName": "Ana"},
            "challenge": b64(b"challenge-de-prueba-0123456789"),
            "pubKeyCredParams": [{"type": "public-key", "alg": -7}, {"type": "public-key", "alg": -257}],
            "excludeCredentials": [],
            "authenticatorSelection": {"userVerification": "preferred"},
        });
        if let (Some(a), Some(b)) = (v.as_object_mut(), extra.as_object()) {
            a.extend(b.clone());
        }
        v.to_string()
    }

    fn assertion() -> String {
        json!({
            "rpId": "example.com",
            "challenge": b64(b"otro-challenge-0123456789abcdef"),
            "allowCredentials": [],
            "userVerification": "required",
        })
        .to_string()
    }

    fn parts(resp: &str) -> (Value, Vec<u8>) {
        let v: Value = serde_json::from_str(resp).unwrap();
        let ad = unb64(v["response"]["authenticatorData"].as_str().unwrap()).unwrap();
        (v, ad)
    }

    fn do_create(extra: Value, uv: bool) -> Created {
        let opts = parse_creation(&creation(extra)).unwrap();
        let rp = resolve_rp_id(opts.rp_id.as_deref(), ORIGIN).unwrap();
        create(&opts, &rp, ORIGIN, None, uv).unwrap()
    }

    #[test]
    fn registro_arma_authdata_y_llave_publica() {
        let c = do_create(json!({}), true);
        let (v, ad) = parts(&c.response_json);
        assert_eq!(&ad[..32], Sha256::digest(b"example.com").as_slice());
        assert_eq!(ad[32], FLAG_UP | FLAG_UV | FLAG_BE | FLAG_BS | FLAG_AT);
        assert_eq!(&ad[33..37], &[0, 0, 0, 0]);
        assert_eq!(&ad[37..53], &[0u8; 16]);
        assert_eq!(
            u16::from_be_bytes([ad[53], ad[54]]) as usize,
            CREDENTIAL_ID_LEN
        );
        assert_eq!(&ad[55..55 + CREDENTIAL_ID_LEN], c.credential_id.as_slice());
        // La llave COSE (77 bytes, a5 01 02 03 26 20 01 21 58 20 x 22 58 20 y) coincide con la SPKI publicada.
        let cose = &ad[55 + CREDENTIAL_ID_LEN..];
        assert_eq!(cose.len(), 77);
        assert_eq!(
            &cose[..10],
            &[0xa5, 0x01, 0x02, 0x03, 0x26, 0x20, 0x01, 0x21, 0x58, 0x20]
        );
        let spki = unb64(v["response"]["publicKey"].as_str().unwrap()).unwrap();
        let vk = VerifyingKey::from_public_key_der(&spki).unwrap();
        let pt = vk.to_encoded_point(false);
        assert_eq!(&cose[10..42], pt.x().unwrap().as_slice());
        assert_eq!(&cose[45..77], pt.y().unwrap().as_slice());
        assert_eq!(v["response"]["publicKeyAlgorithm"], -7);
        assert_eq!(v["id"], v["rawId"]);
        // El clientDataJSON lleva lo que debe.
        let cd: Value = serde_json::from_slice(
            &unb64(v["response"]["clientDataJSON"].as_str().unwrap()).unwrap(),
        )
        .unwrap();
        assert_eq!(cd["type"], "webauthn.create");
        assert_eq!(cd["origin"], ORIGIN);
        assert_eq!(cd["challenge"], b64(b"challenge-de-prueba-0123456789"));
    }

    #[test]
    fn la_attestation_es_none_y_trae_el_mismo_authdata() {
        let c = do_create(json!({}), false);
        let (v, ad) = parts(&c.response_json);
        let att = unb64(v["response"]["attestationObject"].as_str().unwrap()).unwrap();
        // a3 | 63 "fmt" 64 "none" | 67 "attStmt" a0 | 68 "authData" 58 xx ...
        assert_eq!(att[0], 0xa3);
        assert_eq!(&att[1..4], &[0x63, b'f', b'm']);
        let nada = [0x64, b'n', b'o', b'n', b'e', 0x67];
        assert!(att.windows(nada.len()).any(|w| w == nada));
        assert!(att.windows(ad.len()).any(|w| w == ad.as_slice()));
        assert_eq!(ad[32] & FLAG_UV, 0);
    }

    #[test]
    fn la_firma_verifica_con_la_llave_publica_del_registro() {
        let c = do_create(json!({}), true);
        let (v, _) = parts(&c.response_json);
        let spki = unb64(v["response"]["publicKey"].as_str().unwrap()).unwrap();
        let vk = VerifyingKey::from_public_key_der(&spki).unwrap();
        let st = Stored {
            credential_id: c.credential_id.clone(),
            user_handle: c.user_handle.clone(),
            rp_id: c.rp_id.clone(),
            pkcs8: c.pkcs8.clone(),
        };
        let req = parse_request(&assertion()).unwrap();
        let out = assert(&req, "example.com", ORIGIN, None, true, &st).unwrap();
        let (a, ad) = parts(&out);
        assert_eq!(ad.len(), 37);
        assert_eq!(ad[32], FLAG_UP | FLAG_UV | FLAG_BE | FLAG_BS);
        let cd = unb64(a["response"]["clientDataJSON"].as_str().unwrap()).unwrap();
        let mut msg = ad.clone();
        msg.extend_from_slice(&Sha256::digest(&cd));
        let sig =
            Signature::from_der(&unb64(a["response"]["signature"].as_str().unwrap()).unwrap())
                .unwrap();
        vk.verify(&msg, &sig).expect("la firma verifica");
        // Un bit cambiado ya no verifica.
        msg[0] ^= 1;
        assert!(vk.verify(&msg, &sig).is_err());
        assert_eq!(
            unb64(a["response"]["userHandle"].as_str().unwrap()).unwrap(),
            b"user-1"
        );
        let cdv: Value = serde_json::from_slice(&cd).unwrap();
        assert_eq!(cdv["type"], "webauthn.get");
        // Determinista (RFC 6979): misma entrada, misma firma.
        let again = assert(&req, "example.com", ORIGIN, None, true, &st).unwrap();
        assert_eq!(out, again);
    }

    #[test]
    fn con_client_data_hash_se_firma_ese_hash_y_el_json_va_vacio() {
        let c = do_create(json!({}), true);
        let (v, _) = parts(&c.response_json);
        let vk = VerifyingKey::from_public_key_der(
            &unb64(v["response"]["publicKey"].as_str().unwrap()).unwrap(),
        )
        .unwrap();
        let st = Stored {
            credential_id: c.credential_id.clone(),
            user_handle: c.user_handle.clone(),
            rp_id: c.rp_id.clone(),
            pkcs8: c.pkcs8.clone(),
        };
        let hash = [7u8; 32];
        let req = parse_request(&assertion()).unwrap();
        let out = assert(&req, "example.com", ORIGIN, Some(&hash), true, &st).unwrap();
        let (a, ad) = parts(&out);
        assert_eq!(a["response"]["clientDataJSON"], "");
        let mut msg = ad;
        msg.extend_from_slice(&hash);
        let sig =
            Signature::from_der(&unb64(a["response"]["signature"].as_str().unwrap()).unwrap())
                .unwrap();
        vk.verify(&msg, &sig).unwrap();
        // Un hash que no mide 32 no es un hash.
        assert_eq!(
            assert(&req, "example.com", ORIGIN, Some(&[1, 2, 3]), true, &st).unwrap_err(),
            CoreError::Format
        );
    }

    #[test]
    fn la_llave_pkcs8_vuelve_a_firmar() {
        let c = do_create(json!({}), true);
        assert!(check_pkcs8(&c.pkcs8));
        assert!(!check_pkcs8(b"no es una llave"));
        let data = record_data(&c, "id-1", 5);
        let s = stored(&data).unwrap();
        assert_eq!(s.credential_id, c.credential_id);
        assert_eq!(s.pkcs8.as_slice(), c.pkcs8.as_slice());
        let sm = summary("id-1", &data).unwrap();
        assert_eq!(sm.rp_id, "example.com");
        assert_eq!(sm.user_name.as_deref(), Some("ana"));
    }

    #[test]
    fn las_de_respaldo_sin_llave_propia_no_firman() {
        let data = json!({
            "type": "passkey", "username": "ana", "password": "opaco",
            "passkeyMetadata": {"rpId": "example.com", "credentialId": "abc"},
        });
        assert!(summary("x", &data).is_none());
        assert!(stored(&data).is_none());
    }

    #[test]
    fn peticiones_que_no_se_pueden_atender() {
        // Sin ES256 en la lista.
        let sin = creation(json!({"pubKeyCredParams": [{"type": "public-key", "alg": -257}]}));
        assert_eq!(parse_creation(&sin).unwrap_err(), CoreError::Unsupported);
        // Lista vacia: vale el valor por omision.
        assert!(parse_creation(&creation(json!({"pubKeyCredParams": []}))).is_ok());
        // User handle de 65 bytes.
        let largo = creation(json!({"user": {"id": b64(&[1u8; 65]), "name": "a"}}));
        assert_eq!(parse_creation(&largo).unwrap_err(), CoreError::Format);
        // Challenge que no es base64url, o enorme.
        assert!(parse_creation(&creation(json!({"challenge": "***"}))).is_err());
        assert_eq!(
            parse_creation(&" ".repeat(MAX_REQUEST_BYTES + 1)).unwrap_err(),
            CoreError::TooLarge
        );
        assert!(parse_request("{}").is_err());
    }

    #[test]
    fn exige_verificacion_cuando_la_peticion_la_pide() {
        let opts = parse_creation(&creation(
            json!({"authenticatorSelection": {"userVerification": "required"}}),
        ))
        .unwrap();
        assert_eq!(
            create(&opts, "example.com", ORIGIN, None, false).err(),
            Some(CoreError::PasskeyUvRequired)
        );
        assert!(create(&opts, "example.com", ORIGIN, None, true).is_ok());
    }

    #[test]
    fn el_servicio_tiene_que_corresponder_al_origen() {
        let ok = |rp: Option<&str>, o: &str| resolve_rp_id(rp, o);
        assert_eq!(ok(Some("example.com"), ORIGIN).unwrap(), "example.com");
        assert_eq!(ok(None, ORIGIN).unwrap(), "login.example.com");
        assert_eq!(
            ok(Some("EXAMPLE.com"), "https://Example.com:8443").unwrap(),
            "example.com"
        );
        // Sufijo sin punto: otro dominio.
        assert_eq!(
            ok(Some("example.com"), "https://evilexample.com"),
            Err(CoreError::PasskeyRpMismatch)
        );
        // El servicio no puede ser mas especifico que el origen.
        assert_eq!(
            ok(Some("login.example.com"), "https://example.com"),
            Err(CoreError::PasskeyRpMismatch)
        );
        // Un solo segmento (com, localhost como sufijo) no vale.
        assert_eq!(ok(Some("com"), ORIGIN), Err(CoreError::PasskeyRpMismatch));
        // IP: solo igual.
        assert_eq!(
            ok(Some("0.1"), "https://10.0.0.1"),
            Err(CoreError::PasskeyRpMismatch)
        );
        assert_eq!(
            ok(Some("10.0.0.1"), "https://10.0.0.1").unwrap(),
            "10.0.0.1"
        );
        // http solo en localhost; ruta, usuario o esquema raro no son un origen.
        assert!(ok(None, "http://localhost:3000").is_ok());
        for malo in [
            "http://example.com",
            "https://example.com/ruta",
            "https://user@example.com",
            "ftp://example.com",
            "https://",
            "example.com",
        ] {
            assert_eq!(ok(None, malo), Err(CoreError::Format), "{malo}");
        }
        // App de Android: el servicio sale de la peticion (la capa nativa verifico assetlinks).
        let apk = "android:apk-key-hash:abcDEF123";
        assert_eq!(ok(Some("example.com"), apk).unwrap(), "example.com");
        assert_eq!(ok(None, apk), Err(CoreError::PasskeyRpMismatch));
        assert_eq!(ok(Some("a/b"), apk), Err(CoreError::PasskeyRpMismatch));
    }

    #[test]
    fn allow_credentials_y_servicio_se_respetan_al_firmar() {
        let c = do_create(json!({}), true);
        let st = Stored {
            credential_id: c.credential_id.clone(),
            user_handle: c.user_handle.clone(),
            rp_id: c.rp_id.clone(),
            pkcs8: c.pkcs8.clone(),
        };
        let mut req = parse_request(&assertion()).unwrap();
        req.allow = vec![vec![9, 9, 9]];
        assert_eq!(
            assert(&req, "example.com", ORIGIN, None, true, &st).unwrap_err(),
            CoreError::NotFound
        );
        req.allow = vec![c.credential_id.clone()];
        assert!(assert(&req, "example.com", ORIGIN, None, true, &st).is_ok());
        assert_eq!(
            assert(&req, "otro.com", "https://otro.com", None, true, &st).unwrap_err(),
            CoreError::PasskeyRpMismatch
        );
    }

    #[test]
    fn credprops_solo_si_se_pide() {
        let sin = do_create(json!({}), true);
        let con = do_create(json!({"extensions": {"credProps": true}}), true);
        let a: Value = serde_json::from_str(&sin.response_json).unwrap();
        let b: Value = serde_json::from_str(&con.response_json).unwrap();
        assert_eq!(a["clientExtensionResults"], json!({}));
        assert_eq!(b["clientExtensionResults"]["credProps"]["rk"], true);
    }

    #[test]
    fn id_de_registro_es_un_uuid_v4() {
        let id = new_record_id();
        assert_eq!(id.len(), 36);
        assert_eq!(&id[14..15], "4");
        assert!(matches!(&id[19..20], "8" | "9" | "a" | "b"));
        assert_ne!(id, new_record_id());
    }
}
