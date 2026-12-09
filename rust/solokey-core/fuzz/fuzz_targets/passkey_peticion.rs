//! Peticiones de WebAuthn que llegan de un servicio por el proveedor (NUC-5): `PublicKeyCredentialCreationOptionsJSON`,
//! `PublicKeyCredentialRequestOptionsJSON` y el origen. No entran en panico con cualquier texto y, si se leen,
//! un servicio que no corresponde al origen nunca resuelve (el RP ID sale del origen o es un sufijo suyo por puntos).
#![no_main]

use libfuzzer_sys::fuzz_target;
use solokey_core::passkey::{parse_creation, parse_request, resolve_rp_id};

fuzz_target!(|data: &[u8]| {
    let Ok(texto) = std::str::from_utf8(data) else {
        return;
    };
    let _ = parse_creation(texto);
    let _ = parse_request(texto);
    // El primer renglon es el origen y el resto el RP ID pedido.
    let (origen, rp) = texto.split_once('\n').unwrap_or((texto, ""));
    if let Ok(resuelto) = resolve_rp_id(Some(rp), origen) {
        let host = origen
            .strip_prefix("https://")
            .or_else(|| origen.strip_prefix("http://"))
            .and_then(|r| r.split(':').next());
        if let Some(h) = host {
            let h = h.to_ascii_lowercase();
            assert!(
                h == resuelto || h.ends_with(&format!(".{resuelto}")),
                "un servicio ajeno al origen se acepto"
            );
        }
    }
});
