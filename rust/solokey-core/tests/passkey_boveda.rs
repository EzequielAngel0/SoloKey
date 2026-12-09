//! Las passkeys con la boveda de verdad (NUC-5): se crean, se guardan cifradas, no salen en claro, sobreviven a cerrar
//! y abrir, y viajan por CXF a otra boveda sin perder la llave.

use base64::engine::general_purpose::URL_SAFE_NO_PAD as B64;
use base64::Engine;
use serde_json::{json, Value};
use solokey_core::api::cxf::{cxf_export, cxf_import};
use solokey_core::api::error::FailureCode;
use solokey_core::api::passkey::{passkey_candidates, passkey_create, passkey_sign};
use solokey_core::api::vault::{vault_create, vault_open, KdfConfig, VaultHandle};

const ORIGIN: &str = "https://login.example.com";
const PASSWORD: &[u8] = b"maestra de prueba";

fn kdf() -> KdfConfig {
    KdfConfig {
        memory_kib: 65536,
        iterations: 3,
        parallelism: 1,
    }
}

fn creation(user: &str, exclude: &[String]) -> String {
    json!({
        "rp": {"id": "example.com", "name": "Ejemplo"},
        "user": {"id": B64.encode(user.as_bytes()), "name": user, "displayName": user},
        "challenge": B64.encode(b"challenge-de-registro-0123456789"),
        "pubKeyCredParams": [{"type": "public-key", "alg": -7}],
        "excludeCredentials": exclude.iter().map(|id| json!({"type": "public-key", "id": id})).collect::<Vec<_>>(),
        "authenticatorSelection": {"userVerification": "required"},
    })
    .to_string()
}

fn request(allow: &[String]) -> String {
    json!({
        "rpId": "example.com",
        "challenge": B64.encode(b"challenge-de-login-0123456789abc"),
        "allowCredentials": allow.iter().map(|id| json!({"type": "public-key", "id": id})).collect::<Vec<_>>(),
        "userVerification": "required",
    })
    .to_string()
}

fn nueva(dir: &std::path::Path) -> VaultHandle {
    vault_create(dir.to_string_lossy().into_owned(), PASSWORD.to_vec(), kdf())
        .unwrap()
        .vault
}

fn credential_id(response: &str) -> String {
    serde_json::from_str::<Value>(response).unwrap()["id"]
        .as_str()
        .unwrap()
        .to_owned()
}

#[test]
fn crear_guardar_firmar_y_reabrir() {
    let tmp = tempfile::tempdir().unwrap();
    let dir = tmp.path().join("a");
    let v = nueva(&dir);

    let c = passkey_create(&v, creation("ana", &[]), ORIGIN.into(), None, true, 1_000).unwrap();
    let cid = credential_id(&c.response_json);

    // Guardada como credencial de tipo passkey, y la llave no sale en claro por la lista redactada.
    let lista = v.list_redacted(Some("credential".into())).unwrap();
    assert_eq!(lista.len(), 1);
    let data: Value = serde_json::from_str(&lista[0].data).unwrap();
    assert_eq!(data["type"], "passkey");
    assert_eq!(data["password"], Value::Null);
    assert_eq!(data["_secrets"], json!(["password"]));
    assert_eq!(data["passkeyMetadata"]["credentialId"], cid);
    assert_eq!(data["passkeyMetadata"]["keyFormat"], "pkcs8-es256");
    assert!(
        !lista[0].data.contains("MIGHAgEA"),
        "PKCS#8 en claro en la lista"
    );

    // Candidatas: la del servicio, con y sin allowCredentials.
    let hay = passkey_candidates(&v, request(&[]), ORIGIN.into()).unwrap();
    assert_eq!(hay.len(), 1);
    assert_eq!(
        (hay[0].id.as_str(), hay[0].rp_id.as_str()),
        (c.id.as_str(), "example.com")
    );
    assert_eq!(hay[0].user_name.as_deref(), Some("ana"));
    assert!(
        passkey_candidates(&v, request(&[B64.encode(b"otra")]), ORIGIN.into())
            .unwrap()
            .is_empty()
    );
    assert!(passkey_candidates(&v, request(&[]), "https://otro.com".into()).is_err());

    // Firma y vuelve a firmar tras cerrar y abrir: misma llave, misma firma (RFC 6979).
    let a = passkey_sign(
        &v,
        c.id.clone(),
        request(std::slice::from_ref(&cid)),
        ORIGIN.into(),
        None,
        true,
    )
    .unwrap();
    v.close();
    let v2 = vault_open(dir.to_string_lossy().into_owned(), PASSWORD.to_vec()).unwrap();
    let b = passkey_sign(
        &v2,
        c.id.clone(),
        request(&[cid]),
        ORIGIN.into(),
        None,
        true,
    )
    .unwrap();
    assert_eq!(a, b);
}

#[test]
fn excluidas_servicio_y_verificacion() {
    let tmp = tempfile::tempdir().unwrap();
    let v = nueva(&tmp.path().join("a"));
    let c = passkey_create(&v, creation("ana", &[]), ORIGIN.into(), None, true, 1).unwrap();
    let cid = credential_id(&c.response_json);

    // El servicio ya tiene esa: se rechaza y no se crea otra.
    let e = passkey_create(
        &v,
        creation("ana", std::slice::from_ref(&cid)),
        ORIGIN.into(),
        None,
        true,
        2,
    )
    .unwrap_err();
    assert_eq!(e.code, FailureCode::PasskeyExcluded);
    assert_eq!(v.list_redacted(Some("credential".into())).unwrap().len(), 1);

    // Otro usuario del mismo servicio: otra passkey, y las dos son candidatas.
    passkey_create(&v, creation("beto", &[]), ORIGIN.into(), None, true, 3).unwrap();
    assert_eq!(
        passkey_candidates(&v, request(&[]), ORIGIN.into())
            .unwrap()
            .len(),
        2
    );
    assert_eq!(
        passkey_candidates(&v, request(std::slice::from_ref(&cid)), ORIGIN.into())
            .unwrap()
            .len(),
        1
    );

    // Sin verificar al usuario no firma ni crea cuando se exige.
    let e = passkey_sign(&v, c.id.clone(), request(&[]), ORIGIN.into(), None, false).unwrap_err();
    assert_eq!(e.code, FailureCode::PasskeyUvRequired);
    let e = passkey_create(&v, creation("cami", &[]), ORIGIN.into(), None, false, 4).unwrap_err();
    assert_eq!(e.code, FailureCode::PasskeyUvRequired);
    // Otro servicio no puede usar la passkey.
    let e = passkey_sign(
        &v,
        c.id.clone(),
        request(&[]).replace("example.com", "evil.com"),
        "https://evil.com".into(),
        None,
        true,
    )
    .unwrap_err();
    assert_eq!(e.code, FailureCode::PasskeyRpMismatch);
    // Un registro que no es una passkey firmable no se firma.
    let e = passkey_sign(
        &v,
        "no-existe".into(),
        request(&[]),
        ORIGIN.into(),
        None,
        true,
    )
    .unwrap_err();
    assert_eq!(e.code, FailureCode::NotFound);
}

#[test]
fn cxf_lleva_la_passkey_a_otra_boveda_con_la_misma_llave() {
    let tmp = tempfile::tempdir().unwrap();
    let a = nueva(&tmp.path().join("a"));
    let b = nueva(&tmp.path().join("b"));
    let c = passkey_create(&a, creation("ana", &[]), ORIGIN.into(), None, true, 1_000).unwrap();
    let cid = credential_id(&c.response_json);

    let archivo = tmp
        .path()
        .join("export.cxf.json")
        .to_string_lossy()
        .into_owned();
    let e = cxf_export(&a, archivo.clone(), "ana".into(), 5_000).unwrap();
    assert_eq!((e.items, e.passkeys, e.skipped), (1, 1, 0));
    // CXF va en texto plano: la llave PKCS#8 esta en el archivo (por eso lo escribe el nucleo, no Dart).
    let texto = std::fs::read_to_string(&archivo).unwrap();
    let doc: Value = serde_json::from_str(&texto).unwrap();
    assert_eq!(doc["version"]["major"], 1);
    assert_eq!(
        doc["accounts"][0]["items"][0]["credentials"][0]["type"],
        "passkey"
    );
    assert_eq!(
        doc["accounts"][0]["items"][0]["credentials"][0]["credentialId"],
        cid
    );

    let i = cxf_import(&b, archivo.clone(), 6_000).unwrap();
    assert_eq!((i.imported, i.passkeys, i.skipped), (1, 1, 0));
    // Importar otra vez no duplica la passkey.
    let otra = cxf_import(&b, archivo, 7_000).unwrap();
    assert_eq!((otra.imported, otra.passkeys, otra.skipped), (0, 0, 1));

    // La de la otra boveda firma lo mismo que la original (misma llave).
    let en_b = passkey_candidates(&b, request(std::slice::from_ref(&cid)), ORIGIN.into()).unwrap();
    assert_eq!(en_b.len(), 1);
    let sa = passkey_sign(
        &a,
        c.id.clone(),
        request(std::slice::from_ref(&cid)),
        ORIGIN.into(),
        None,
        true,
    )
    .unwrap();
    let sb = passkey_sign(
        &b,
        en_b[0].id.clone(),
        request(&[cid]),
        ORIGIN.into(),
        None,
        true,
    )
    .unwrap();
    assert_eq!(sa, sb);
}

#[test]
fn cxf_que_no_es_cxf_se_rechaza_sin_tocar_la_boveda() {
    let tmp = tempfile::tempdir().unwrap();
    let v = nueva(&tmp.path().join("a"));
    let malo = tmp.path().join("malo.json");
    std::fs::write(&malo, r#"{"version":{"major":2,"minor":0},"accounts":[]}"#).unwrap();
    let e = cxf_import(&v, malo.to_string_lossy().into_owned(), 1).unwrap_err();
    assert_eq!(e.code, FailureCode::Unsupported);
    std::fs::write(&malo, "esto no es json").unwrap();
    let e = cxf_import(&v, malo.to_string_lossy().into_owned(), 1).unwrap_err();
    assert_eq!(e.code, FailureCode::Corrupt);
    let e = cxf_import(
        &v,
        tmp.path().join("no-hay").to_string_lossy().into_owned(),
        1,
    )
    .unwrap_err();
    assert_eq!(e.code, FailureCode::Io);
    assert!(v
        .list_redacted(Some("credential".into()))
        .unwrap()
        .is_empty());
}
