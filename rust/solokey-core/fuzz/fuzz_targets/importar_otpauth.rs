//! Texto con enlaces `otpauth://` (NUC-10) y el enlace del formulario: bytes cualesquiera. No entra en panico, y
//! cada TOTP que sale da un codigo con lo que guardo en su campo.
#![no_main]

use libfuzzer_sys::fuzz_target;
use solokey_core::importer::{otpauth, parse_link};
use solokey_core::totp::{parse_field, totp};

const AHORA: i64 = 1_794_752_903_340;

fn genera(campo: &str) {
    let (s, p) = parse_field(campo).expect("el campo se vuelve a leer");
    assert!(totp(&s, p, AHORA).is_some(), "da codigo");
}

fuzz_target!(|data: &[u8]| {
    if let Ok(texto) = std::str::from_utf8(data) {
        if let Some(l) = parse_link(texto) {
            genera(&l.field);
        }
    }
    let Ok(c) = otpauth(data, 0) else {
        return;
    };
    for cred in &c.credentials {
        let v: serde_json::Value = serde_json::from_str(&cred.data).expect("JSON del registro");
        assert_eq!(v["type"], "totp");
        genera(v["password"].as_str().expect("campo"));
    }
});
