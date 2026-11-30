//! TOTP para Flutter (NUC-8): Dart pide el codigo de una credencial por su id y el nucleo lee la semilla del registro;
//! la semilla nunca cruza el puente. Sale solo el codigo (que se muestra) y el tiempo que le queda.

use crate::api::error::CoreFailure;
use crate::api::vault::VaultHandle;
use crate::totp;

/// El codigo de este momento.
#[derive(Debug, Clone)]
pub struct TotpNow {
    pub code: String,
    /// Segundos que dura cada codigo.
    pub period: u32,
    /// Segundos que le quedan a este.
    pub seconds_left: u32,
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
