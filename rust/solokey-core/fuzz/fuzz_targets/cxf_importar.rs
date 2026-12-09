//! Archivo CXF de otro gestor (NUC-5): texto que no controlamos. No entra en panico y todo lo que importa son
//! registros `credential` con JSON valido, un id propio y las claves que lee Dart.
#![no_main]

use std::collections::HashSet;

use libfuzzer_sys::fuzz_target;
use solokey_core::cxf::import;

fuzz_target!(|data: &[u8]| {
    let Ok(texto) = std::str::from_utf8(data) else {
        return;
    };
    let Ok(r) = import(texto, &HashSet::new(), 1_794_752_903_340) else {
        return;
    };
    for rec in &r.records {
        assert_eq!(rec.kind, "credential");
        let v: serde_json::Value = serde_json::from_str(&rec.data).expect("JSON valido");
        assert_eq!(v["id"], rec.id.as_str(), "el id del registro y el de su JSON");
        assert!(v["type"].is_string() && v["title"].is_string(), "claves de Dart");
    }
});
