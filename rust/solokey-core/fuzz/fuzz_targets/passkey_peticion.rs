//! Peticiones de WebAuthn que llegan de un servicio por el proveedor: `PublicKeyCredentialCreationOptionsJSON`,
//! `PublicKeyCredentialRequestOptionsJSON` y el origen. No entran en panico con cualquier texto y, si se leen,
//! un servicio que no corresponde al origen nunca resuelve (el RP ID sale del origen o es un sufijo suyo por puntos).
//! Lo que se lee tambien se atiende (crear y firmar, con la extension `prf` incluida) sin panico y con JSON valido.
#![no_main]

use std::sync::OnceLock;

use libfuzzer_sys::fuzz_target;
use solokey_core::passkey::{
    assert, create, parse_creation, parse_request, resolve_rp_id, Stored,
};

const ORIGEN: &str = "https://example.com";

/// Una passkey fija (llave al azar) con la que se firma lo que se lea.
fn guardada() -> &'static Stored {
    static S: OnceLock<Stored> = OnceLock::new();
    S.get_or_init(|| {
        let opts = parse_creation(
            r#"{"rp":{"id":"example.com"},"user":{"id":"dXNlcg","name":"u"},"challenge":"Y2hhbGxlbmdlLTAxMjM0NTY3ODk"}"#,
        )
        .expect("creacion fija");
        let c = create(&opts, "example.com", ORIGEN, None, true).expect("crear");
        Stored {
            credential_id: c.credential_id.clone(),
            user_handle: c.user_handle.clone(),
            rp_id: c.rp_id.clone(),
            pkcs8: c.pkcs8.clone(),
        }
    })
}

fuzz_target!(|data: &[u8]| {
    let Ok(texto) = std::str::from_utf8(data) else {
        return;
    };
    if let Ok(opts) = parse_creation(texto) {
        // Atenderla: o sale una respuesta de registro en JSON o un error, nunca un panico.
        if let Ok(c) = create(&opts, "example.com", ORIGEN, None, true) {
            serde_json::from_str::<serde_json::Value>(&c.response_json).expect("JSON de registro");
        }
    }
    if let Ok(req) = parse_request(texto) {
        let s = guardada();
        for uv in [false, true] {
            if let Ok(r) = assert(&req, "example.com", ORIGEN, None, uv, s) {
                let v: serde_json::Value = serde_json::from_str(&r).expect("JSON de autenticacion");
                if !uv {
                    // Sin verificar al usuario la salida de `prf` no se entrega nunca.
                    assert!(v["clientExtensionResults"]["prf"].get("results").is_none());
                }
            }
        }
    }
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
