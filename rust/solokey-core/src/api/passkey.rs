//! Passkeys para Flutter y para la capa nativa (NUC-5): el nucleo crea el par, lo guarda cifrado en la boveda y firma.
//! La llave privada nunca cruza el puente: salen las respuestas de WebAuthn ya firmadas (JSON) y datos sin secretos.
//!
//! Quien llama (el proveedor de Android o, mas adelante, el de Windows) tiene que haber hecho antes: verificar el
//! origen del que pide (para una app nativa, `assetlinks.json`), pedir la biometria si hace falta y pasar el resultado
//! en `user_verified`. Detalle en `docs/seguridad/WEBAUTHN.md`.

use serde_json::Value;

use crate::api::error::CoreFailure;
use crate::api::vault::VaultHandle;
use crate::error::CoreError;
use crate::passkey::{self, Summary};
use crate::vault::Record;

/// Una passkey que SoloKey puede firmar, sin la llave.
#[derive(Debug, Clone)]
pub struct PasskeySummary {
    /// Id del registro en la boveda.
    pub id: String,
    /// Identificador de la credencial (base64url).
    pub credential_id: String,
    pub rp_id: String,
    pub rp_name: Option<String>,
    pub user_name: Option<String>,
    pub user_display_name: Option<String>,
    /// User handle (base64url).
    pub user_handle: String,
    /// Milisegundos desde epoch.
    pub created_at: i64,
}

impl From<Summary> for PasskeySummary {
    fn from(s: Summary) -> Self {
        PasskeySummary {
            id: s.id,
            credential_id: s.credential_id,
            rp_id: s.rp_id,
            rp_name: s.rp_name,
            user_name: s.user_name,
            user_display_name: s.user_display_name,
            user_handle: s.user_handle,
            created_at: s.created_at,
        }
    }
}

/// Una passkey creada: el registro nuevo y la respuesta que va al servicio.
#[derive(Debug, Clone)]
pub struct PasskeyCreated {
    /// Id del registro nuevo.
    pub id: String,
    /// `RegistrationResponseJSON` (no lleva secretos).
    pub response_json: String,
}

/// Los registros `credential` vivos de tipo passkey, con su JSON leido.
fn live(v: &crate::vault::Vault) -> Vec<(String, Value)> {
    v.list(Some("credential"), false)
        .into_iter()
        .filter_map(|r| {
            let data: Value = serde_json::from_str(&r.data).ok()?;
            (data.get("type")?.as_str()? == "passkey").then_some((r.id, data))
        })
        .collect()
}

/// Las passkeys que sirven para una peticion de autenticacion (`PublicKeyCredentialRequestOptionsJSON`) hecha desde
/// `origin`: las del servicio, filtradas por `allowCredentials` si lo trae. Solo las que SoloKey puede firmar.
pub fn passkey_candidates(
    vault: &VaultHandle,
    request_json: String,
    origin: String,
) -> Result<Vec<PasskeySummary>, CoreFailure> {
    let req = passkey::parse_request(&request_json)?;
    let rp_id = passkey::resolve_rp_id(req.rp_id.as_deref(), &origin)?;
    vault.with_vault(|v| {
        Ok(live(v)
            .into_iter()
            .filter_map(|(id, data)| passkey::summary(&id, &data))
            .filter(|s| s.rp_id == rp_id)
            .filter(|s| {
                req.allow.is_empty()
                    || passkey::unb64(&s.credential_id).is_ok_and(|c| req.allow.contains(&c))
            })
            .map(Into::into)
            .collect())
    })
}

/// Crea una passkey para `PublicKeyCredentialCreationOptionsJSON`: genera el par ES256, guarda el registro (con la
/// llave privada cifrada) y devuelve la respuesta de registro. `PasskeyExcluded` si el servicio ya tiene una de las
/// `excludeCredentials`; `Unsupported` si la peticion no admite ES256; `PasskeyUvRequired` si exige verificar al usuario
/// y `user_verified` es falso. `client_data_hash` solo si un navegador ya armo `clientDataJSON` (32 bytes).
pub fn passkey_create(
    vault: &VaultHandle,
    request_json: String,
    origin: String,
    client_data_hash: Option<Vec<u8>>,
    user_verified: bool,
    now_ms: i64,
) -> Result<PasskeyCreated, CoreFailure> {
    let opts = passkey::parse_creation(&request_json)?;
    let rp_id = passkey::resolve_rp_id(opts.rp_id.as_deref(), &origin)?;
    vault.with_vault(|v| {
        // Las de respaldo (sin llave propia) tambien cuentan como existentes.
        let duplicated = live(v).iter().any(|(_, d)| {
            let m = d.get("passkeyMetadata");
            m.and_then(|m| m.get("rpId")).and_then(Value::as_str) == Some(rp_id.as_str())
                && m.and_then(|m| m.get("credentialId"))
                    .and_then(Value::as_str)
                    .and_then(|c| passkey::unb64(c).ok())
                    .is_some_and(|c| opts.exclude.contains(&c))
        });
        if duplicated {
            return Err(CoreError::PasskeyExcluded);
        }
        let created = passkey::create(
            &opts,
            &rp_id,
            &origin,
            client_data_hash.as_deref(),
            user_verified,
        )?;
        let id = passkey::new_record_id();
        v.put_many(&[Record {
            id: id.clone(),
            kind: "credential".into(),
            updated_at: now_ms,
            deleted: false,
            data: passkey::record_data(&created, &id, now_ms).to_string(),
        }])?;
        Ok(PasskeyCreated {
            id,
            response_json: created.response_json,
        })
    })
}

/// Firma una peticion de autenticacion con la passkey del registro `id` y devuelve `AuthenticationResponseJSON`
/// (sin secretos). `NotFound` si el registro no es una passkey firmable o no esta en `allowCredentials`;
/// `PasskeyRpMismatch` si el servicio no es el de la passkey o no corresponde al origen.
pub fn passkey_sign(
    vault: &VaultHandle,
    id: String,
    request_json: String,
    origin: String,
    client_data_hash: Option<Vec<u8>>,
    user_verified: bool,
) -> Result<String, CoreFailure> {
    let req = passkey::parse_request(&request_json)?;
    let rp_id = passkey::resolve_rp_id(req.rp_id.as_deref(), &origin)?;
    vault.with_vault(|v| {
        let data = v.live_data(&id, "credential").ok_or(CoreError::NotFound)?;
        let data: Value = serde_json::from_str(data).map_err(|_| CoreError::Format)?;
        let stored = passkey::stored(&data).ok_or(CoreError::NotFound)?;
        passkey::assert(
            &req,
            &rp_id,
            &origin,
            client_data_hash.as_deref(),
            user_verified,
            &stored,
        )
    })
}
