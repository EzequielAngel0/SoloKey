//! CSV de otro gestor (NUC-10): bytes cualesquiera. No entra en panico y lo que sale tiene la forma del registro:
//! un tipo conocido, un titulo y un id distinto en cada credencial.
#![no_main]

use std::collections::HashSet;

use libfuzzer_sys::fuzz_target;
use solokey_core::backup::CREDENTIAL_TYPES;
use solokey_core::importer::csv;

fuzz_target!(|data: &[u8]| {
    let Ok(c) = csv(data, 0) else {
        return;
    };
    let mut ids = HashSet::new();
    for cred in &c.credentials {
        let v: serde_json::Value = serde_json::from_str(&cred.data).expect("JSON del registro");
        assert!(CREDENTIAL_TYPES.contains(&v["type"].as_str().expect("tipo")));
        assert!(v["title"].is_string(), "titulo");
        assert!(ids.insert(cred.id.clone()), "id repetido");
    }
});
