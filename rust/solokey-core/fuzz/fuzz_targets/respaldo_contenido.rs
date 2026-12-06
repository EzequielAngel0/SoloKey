//! Contenido descifrado de un respaldo (NUC-7), como si la clave fuera buena pero el JSON lo hubiera armado otro:
//! convertirlo no entra en panico, nunca deja pasar un id interno (`_...`) y lo que sale tiene la forma del registro
//! (objeto JSON con id, tipo conocido y fechas en ms). Byte 0 = formato; 1 y 2 = desfase horario; el resto, el JSON.
#![no_main]

use libfuzzer_sys::fuzz_target;
use serde_json::Value;
use solokey_core::backup::{self, BackupFormat, CREDENTIAL_TYPES};

fuzz_target!(|entrada: &[u8]| {
    if entrada.len() < 3 {
        return;
    }
    let formato = match entrada[0] % 4 {
        0 => BackupFormat::V3,
        1 => BackupFormat::Skve2,
        2 => BackupFormat::Skve1,
        _ => BackupFormat::VgVault1,
    };
    let desfase = i32::from(i16::from_le_bytes([entrada[1], entrada[2]])) % (24 * 60);
    let json = &entrada[3..];
    if let Ok(s) = std::str::from_utf8(json) {
        let _ = backup::parse_iso8601(s, i64::from(desfase) * 60_000);
    }
    let Ok(c) = backup::parse_contents(json, formato, desfase) else {
        return;
    };
    for x in &c.credentials {
        assert!(!x.id.is_empty() && !x.id.starts_with('_'));
        assert!(CREDENTIAL_TYPES.contains(&x.credential_type.as_str()));
        let d: Value = serde_json::from_str(&x.data).expect("JSON del registro");
        assert_eq!(d["id"].as_str(), Some(x.id.as_str()));
        assert!(d["createdAt"].is_i64() && d["updatedAt"].is_i64());
        assert!(d["customFields"].is_array());
        let p: Value = serde_json::from_str(&x.payload).expect("JSON del payload");
        assert!(p.is_object());
    }
    for f in &c.folders {
        assert!(!f.id.is_empty() && !f.id.starts_with('_'));
        let d: Value = serde_json::from_str(&f.data).expect("JSON de la carpeta");
        assert!(d["createdAt"].is_i64());
    }
});
