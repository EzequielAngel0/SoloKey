//! Redaccion y `merge` de SEC-007 (NUC-12): lo que Dart manda al guardar puede venir de cualquier pantalla y el
//! registro guardado puede ser cualquier JSON de la v1. Ninguno entra en panico, lo redactado no lleva ningun
//! secreto, redactar y volver a juntar con el guardado devuelve el original, y lo que se guarda no lleva la marca.
#![no_main]

use libfuzzer_sys::fuzz_target;
use serde_json::Value;
use solokey_core::error::CoreError;
use solokey_core::secrets::{has_marker, merge, redact, secret_at, secret_paths, MARKER};

const KINDS: [&str; 3] = ["credential", "history", "folder"];

fn etiquetas_ok(v: &Value) -> bool {
    v.get("customFields")
        .and_then(Value::as_array)
        .is_none_or(|a| {
            a.iter()
                .all(|f| f.get("label").is_some_and(Value::is_string))
        })
}

fn sin_marca(v: &Value) -> bool {
    v.as_object().is_none_or(|m| !m.contains_key(MARKER))
}

fuzz_target!(|data: &[u8]| {
    let Some((&k, rest)) = data.split_first() else {
        return;
    };
    let kind = KINDS[k as usize % KINDS.len()];
    let Ok(texto) = std::str::from_utf8(rest) else {
        return;
    };
    let (a, b) = texto.split_once('\0').unwrap_or((texto, ""));
    let Ok(guardado) = serde_json::from_str::<Value>(a) else {
        return;
    };
    if !sin_marca(&guardado) {
        return; // lo guardado nunca lleva la marca (NUC-12 la frena en la sync)
    }

    let redactado = redact(kind, &guardado);
    let texto_redactado = redactado.to_string();
    for p in secret_paths(kind, &guardado) {
        assert_eq!(
            secret_at(kind, &redactado, &p),
            Ok(None),
            "secreto en lo redactado: {p}"
        );
    }
    assert_eq!(
        has_marker(&texto_redactado),
        kind != "folder" && guardado.is_object()
    );

    match merge(kind, redactado, Some(&guardado)) {
        Ok(v) => assert_eq!(v, guardado, "redactar y juntar devuelve el original"),
        // Sin `label` no se sabe si el campo es el mismo: se rechaza en vez de adivinar. No pasa con datos reales
        // (Dart lo exige y la importacion tambien, `backup.rs`).
        Err(CoreError::Format) if !etiquetas_ok(&guardado) => {}
        Err(e) => panic!("lo redactado por el nucleo no se puede guardar: {e:?}"),
    }

    // Lo que mande Dart, contra el guardado: sin panico y nunca se guarda con la marca.
    if let Ok(entrante) = serde_json::from_str::<Value>(b) {
        if let Ok(v) = merge(kind, entrante, Some(&guardado)) {
            assert!(sin_marca(&v), "se guardaria con la marca");
        }
    }
});
