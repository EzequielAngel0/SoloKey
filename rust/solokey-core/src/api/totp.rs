//! TOTP para Flutter (NUC-8): Dart pide el codigo de una credencial por su id y el nucleo lee la semilla del registro;
//! la semilla nunca cruza el puente. Sale solo el codigo (que se muestra) y el tiempo que le queda. El formulario lee
//! aqui el enlace `otpauth://` de un QR (NUC-10).

use flutter_rust_bridge::frb;
use zeroize::Zeroizing;

use crate::api::error::CoreFailure;
use crate::api::vault::VaultHandle;
use crate::totp;

/// El codigo de este momento.
#[derive(Clone)]
pub struct TotpNow {
    pub code: String,
    /// Segundos que dura cada codigo.
    pub period: u32,
    /// Segundos que le quedan a este.
    pub seconds_left: u32,
}

/// Sin el codigo (SEC-014).
impl std::fmt::Debug for TotpNow {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("TotpNow")
            .field("code", &crate::secrets::Hidden(self.code.len()))
            .field("period", &self.period)
            .field("seconds_left", &self.seconds_left)
            .finish()
    }
}

/// El codigo de la credencial `id` en `now_ms`. `None` si no es un TOTP, si la semilla no es base32 o si va con
/// doble cifrado (esa la abre el PIN en Dart).
pub fn totp_now(
    vault: &VaultHandle,
    id: String,
    now_ms: i64,
) -> Result<Option<TotpNow>, CoreFailure> {
    vault.with_vault(|v| {
        Ok(totp::for_record(v, &id, now_ms).map(|c| TotpNow {
            code: c.code.as_str().to_owned(),
            period: c.period,
            seconds_left: c.seconds_left,
        }))
    })
}

/// Un enlace `otpauth://totp/...` leido para el formulario (escanear un QR o pegar el enlace).
#[derive(Clone)]
pub struct OtpauthLink {
    pub issuer: Option<String>,
    pub account: Option<String>,
    /// Lo que va al campo del TOTP: la semilla si es SHA-1, 6 digitos y 30 s; si no, el enlace entero (el nucleo
    /// lo lee con sus parametros).
    pub field: String,
    /// SHA-1, 6 digitos y 30 s.
    pub standard: bool,
}

/// Sin la semilla (SEC-014).
impl std::fmt::Debug for OtpauthLink {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("OtpauthLink")
            .field("issuer", &self.issuer)
            .field("account", &self.account)
            .field("field", &crate::secrets::Hidden(self.field.len()))
            .field("standard", &self.standard)
            .finish()
    }
}

/// Lee un enlace `otpauth://totp/...`. `None` si no es TOTP, no trae semilla valida o no se puede generar.
#[frb(sync)]
pub fn otpauth_parse(text: String) -> Option<OtpauthLink> {
    let text = Zeroizing::new(text);
    crate::importer::parse_link(&text).map(|l| OtpauthLink {
        issuer: l.issuer,
        account: l.account,
        // Para el formulario, que la muestra y la guarda en el registro.
        field: l.field.as_str().to_owned(),
        standard: l.standard,
    })
}
