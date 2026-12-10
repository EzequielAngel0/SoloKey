//! La promesa "viaja con la passkey": una passkey creada en una boveda pasa por la sync (canal Noise y delta, como entre
//! un celular y un escritorio) a otra, que firma lo mismo, da la misma salida de `prf` y sigue con `signCount` en cero.

use base64::engine::general_purpose::URL_SAFE_NO_PAD as B64;
use base64::Engine;
use serde_json::{json, Value};
use solokey_core::api::passkey::{passkey_candidates, passkey_create, passkey_sign};
use solokey_core::api::sync::{
    sync_generate_identity, sync_initiator_start, sync_responder_accept, SyncSession,
};
use solokey_core::api::vault::{vault_create, KdfConfig, VaultHandle};

const ORIGIN: &str = "https://login.example.com";

fn nueva(dir: &std::path::Path, password: &[u8]) -> VaultHandle {
    vault_create(
        dir.to_string_lossy().into_owned(),
        password.to_vec(),
        KdfConfig {
            memory_kib: 65536,
            iterations: 3,
            parallelism: 1,
        },
    )
    .unwrap()
    .vault
}

fn emparejar() -> (SyncSession, SyncSession) {
    let celular = sync_generate_identity();
    let escritorio = sync_generate_identity();
    let start =
        sync_initiator_start(celular.secret_key, escritorio.public_key, b"token".to_vec()).unwrap();
    let resp = sync_responder_accept(escritorio.secret_key, start.frame).unwrap();
    let done = resp.respond(b"ok".to_vec()).unwrap();
    let fin = start.initiator.finish(done.frame).unwrap();
    (fin.session, done.session)
}

/// Una ronda completa que arranca `a`.
fn sincronizar(a: (&SyncSession, &VaultHandle), b: (&SyncSession, &VaultHandle)) {
    let mut tramas = a.0.start(a.1).unwrap();
    let mut hacia_b = true;
    while !tramas.is_empty() {
        let (s, v) = if hacia_b { b } else { a };
        let mut respuesta = Vec::new();
        for t in tramas {
            if s.on_frame(t).unwrap().sync_pending {
                respuesta.extend(s.process(v).unwrap().frames);
            }
        }
        tramas = respuesta;
        hacia_b = !hacia_b;
    }
    assert!(a.0.is_complete() && b.0.is_complete());
}

fn registro(user: &str) -> String {
    json!({
        "rp": {"id": "example.com", "name": "Ejemplo"},
        "user": {"id": B64.encode(user.as_bytes()), "name": user, "displayName": user},
        "challenge": B64.encode(b"challenge-de-registro-0123456789"),
        "pubKeyCredParams": [{"type": "public-key", "alg": -7}],
        "authenticatorSelection": {"userVerification": "required"},
        "extensions": {"prf": {"eval": {"first": B64.encode(b"archivo-1")}}},
    })
    .to_string()
}

fn peticion() -> String {
    json!({
        "rpId": "example.com",
        "challenge": B64.encode(b"challenge-de-login-0123456789abc"),
        "userVerification": "required",
        "extensions": {"prf": {"eval": {
            "first": B64.encode(b"archivo-1"), "second": B64.encode(b"archivo-2")}}},
    })
    .to_string()
}

/// Firma con la unica candidata de `user` y devuelve la respuesta.
fn firmar(v: &VaultHandle, user: &str) -> Value {
    let hay = passkey_candidates(v, peticion(), ORIGIN.into()).unwrap();
    let c = hay
        .iter()
        .find(|c| c.user_name.as_deref() == Some(user))
        .expect("la passkey esta");
    let r = passkey_sign(v, c.id.clone(), peticion(), ORIGIN.into(), None, true).unwrap();
    serde_json::from_str(&r).unwrap()
}

fn sign_count(respuesta: &Value) -> u32 {
    let ad = B64
        .decode(respuesta["response"]["authenticatorData"].as_str().unwrap())
        .unwrap();
    u32::from_be_bytes(ad[33..37].try_into().unwrap())
}

#[test]
fn la_passkey_viaja_por_la_sync_y_firma_igual_con_el_mismo_prf() {
    let tmp = tempfile::tempdir().unwrap();
    let a = nueva(&tmp.path().join("a"), b"maestra del celular");
    let b = nueva(&tmp.path().join("b"), b"otra maestra");
    let (sa, sb) = emparejar();

    let creada = passkey_create(&a, registro("ana"), ORIGIN.into(), None, true, 1_000).unwrap();
    let creada: Value = serde_json::from_str(&creada.response_json).unwrap();
    let prf_al_crear = creada["clientExtensionResults"]["prf"]["results"]["first"].clone();
    assert!(prf_al_crear.is_string());
    let en_a = firmar(&a, "ana");
    assert!(passkey_candidates(&b, peticion(), ORIGIN.into())
        .unwrap()
        .is_empty());

    sincronizar((&sa, &a), (&sb, &b));
    assert_eq!(sb.report().received.len(), 1);

    // La otra boveda firma exactamente lo mismo (misma llave, RFC 6979) y su `prf` abre lo que se cifro en la primera.
    let en_b = firmar(&b, "ana");
    assert_eq!(en_a, en_b);
    assert_eq!(
        en_b["clientExtensionResults"]["prf"]["results"]["first"],
        prf_al_crear
    );
    assert!(en_b["clientExtensionResults"]["prf"]["results"]["second"].is_string());
    assert_eq!((sign_count(&en_a), sign_count(&en_b)), (0, 0));

    // Firmar no escribe nada (no hay contador): la ronda siguiente no mueve ningun registro.
    sincronizar((&sb, &b), (&sa, &a));
    assert!(sa.report().received.is_empty() && sa.report().sent.is_empty());

    // Y al reves: la que crea el escritorio llega al celular y firma igual en los dos.
    passkey_create(&b, registro("beto"), ORIGIN.into(), None, true, 2_000).unwrap();
    sincronizar((&sb, &b), (&sa, &a));
    assert_eq!(firmar(&a, "beto"), firmar(&b, "beto"));
}
