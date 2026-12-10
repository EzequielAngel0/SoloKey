//! La passkey de SoloKey firma EXACTAMENTE lo que verifica un servicio real.
//!
//! El vector (`test/vectores/passkey/asercion.json`) sale de la llave de prueba de RFC 6979 A.2.5 (P-256), que es un dato
//! publico del RFC: la privada no se guarda en el repo, vive aqui en el codigo. La firma es determinista, asi que la
//! respuesta es siempre la misma; la comprobo una libreria de WebAuthn ajena al nucleo (ver `LEEME.md` de la carpeta).
//! Se regenera solo si cambia el formato de la respuesta: `cargo test --test passkey_vectores -- --ignored generar_vector`.
//!
//! El segundo, `generar_registro_para_verificador`, deja en `build/passkey_e2e/` un registro y una autenticacion
//! reales (llave al azar) para pasarlos por esa libreria.

use std::path::PathBuf;

use base64::engine::general_purpose::URL_SAFE_NO_PAD as B64;
use base64::Engine;
use p256::ecdsa::SigningKey;
use p256::pkcs8::{DecodePrivateKey, EncodePrivateKey, EncodePublicKey};
use serde_json::{json, Value};
use solokey_core::passkey::{self, Stored};
use solokey_core::vault::Record;
use zeroize::Zeroizing;

/// Llave privada de RFC 6979 A.2.5 (P-256).
const RFC6979_PRIV: &str = "C9AFA9D845BA75166B5C215767B1D6934E50C3DB36E89B127B8A622B120F6721";
/// Su publica (Ux y Uy del mismo apendice).
const RFC6979_UX: &str = "60FED4BA255A9D31C961EB74C6356D68C049B8923B61FA6CE669622E60F29FB6";
const RFC6979_UY: &str = "7903FE1008B8BC99A41AE9E95628BC64F2F1B20C2D7E9F5177A3C294D4462299";

const ORIGIN: &str = "https://login.example.com";
const CREDENTIAL_ID: &[u8] = b"solokey-vector-credencial-0001!!";
const USER_HANDLE: &[u8] = b"usuario-de-prueba";

fn dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../test/vectores/passkey")
}

fn unhex(s: &str) -> Vec<u8> {
    (0..s.len())
        .step_by(2)
        .map(|i| u8::from_str_radix(&s[i..i + 2], 16).unwrap())
        .collect()
}

fn key() -> SigningKey {
    SigningKey::from_slice(&unhex(RFC6979_PRIV)).expect("llave del RFC")
}

fn stored() -> Stored {
    Stored {
        credential_id: CREDENTIAL_ID.to_vec(),
        user_handle: USER_HANDLE.to_vec(),
        rp_id: "example.com".into(),
        pkcs8: Zeroizing::new(key().to_pkcs8_der().unwrap().as_bytes().to_vec()),
    }
}

fn request() -> String {
    json!({
        "rpId": "example.com",
        "challenge": B64.encode(b"vector-de-challenge-solokey-0001"),
        "allowCredentials": [{"type": "public-key", "id": B64.encode(CREDENTIAL_ID)}],
        "userVerification": "required",
    })
    .to_string()
}

fn respuesta() -> String {
    let req = passkey::parse_request(&request()).unwrap();
    passkey::assert(&req, "example.com", ORIGIN, None, true, &stored()).unwrap()
}

#[test]
fn la_llave_del_rfc_tiene_la_publica_del_rfc() {
    let point = key().verifying_key().to_encoded_point(false);
    assert_eq!(point.x().unwrap().as_slice(), unhex(RFC6979_UX).as_slice());
    assert_eq!(point.y().unwrap().as_slice(), unhex(RFC6979_UY).as_slice());
}

#[test]
fn asercion_de_vectores_sigue_igual() {
    let p = dir().join("asercion.json");
    let esperado: Value = serde_json::from_str(
        &std::fs::read_to_string(&p)
            .unwrap_or_else(|e| panic!("faltan los vectores en {p:?}: {e}")),
    )
    .unwrap();
    let spki = key().verifying_key().to_public_key_der().unwrap();
    assert_eq!(esperado["publicKey"], B64.encode(spki.as_bytes()));
    assert_eq!(esperado["origin"], ORIGIN);
    assert_eq!(
        esperado["request"],
        serde_json::from_str::<Value>(&request()).unwrap()
    );
    let hoy: Value = serde_json::from_str(&respuesta()).unwrap();
    assert_eq!(esperado["response"], hoy, "la respuesta de WebAuthn cambio");
}

#[test]
#[ignore = "regenera los vectores; correr a mano"]
fn generar_vector() {
    let spki = key().verifying_key().to_public_key_der().unwrap();
    let v = json!({
        "nota": "Llave de prueba de RFC 6979 A.2.5 (P-256). La privada no se guarda.",
        "origin": ORIGIN,
        "publicKey": B64.encode(spki.as_bytes()),
        "request": serde_json::from_str::<Value>(&request()).unwrap(),
        "response": serde_json::from_str::<Value>(&respuesta()).unwrap(),
    });
    std::fs::create_dir_all(dir()).unwrap();
    std::fs::write(
        dir().join("asercion.json"),
        serde_json::to_string_pretty(&v).unwrap() + "\n",
    )
    .unwrap();
}

#[test]
#[ignore = "deja un registro y una autenticacion reales para un verificador externo"]
fn generar_registro_para_verificador() {
    let out = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../build/passkey_e2e");
    std::fs::create_dir_all(&out).unwrap();
    let challenge = B64.encode(b"challenge-de-registro-0123456789");
    let creation = json!({
        "rp": {"id": "example.com", "name": "Ejemplo"},
        "user": {"id": B64.encode(USER_HANDLE), "name": "ana", "displayName": "Ana"},
        "challenge": challenge,
        "pubKeyCredParams": [{"type": "public-key", "alg": -7}],
        "authenticatorSelection": {"userVerification": "required"},
        "extensions": {"prf": {"eval": {"first": B64.encode(b"entrada uno")}}},
    })
    .to_string();
    let opts = passkey::parse_creation(&creation).unwrap();
    let c = passkey::create(&opts, "example.com", ORIGIN, None, true).unwrap();
    let st = Stored {
        credential_id: c.credential_id.clone(),
        user_handle: c.user_handle.clone(),
        rp_id: c.rp_id.clone(),
        pkcs8: c.pkcs8.clone(),
    };
    let mut request = serde_json::from_str::<Value>(&request()).unwrap();
    request["extensions"] = json!({"prf": {"eval": {
        "first": B64.encode(b"entrada uno"), "second": B64.encode(b"entrada dos")}}});
    let mut req = passkey::parse_request(&request.to_string()).unwrap();
    req.allow = vec![c.credential_id.clone()];
    let a = passkey::assert(&req, "example.com", ORIGIN, None, true, &st).unwrap();
    // El escalar de esta llave al azar (que no sale de build/): el verificador calcula `prf` por su cuenta.
    let escalar: String = SigningKey::from_pkcs8_der(&c.pkcs8)
        .unwrap()
        .to_bytes()
        .iter()
        .map(|b| format!("{b:02x}"))
        .collect();
    // Una llave SSH en CXF, para que OpenSSL la lea como PKCS#8.
    let par = solokey_core::ssh::generate("verificador");
    let ssh = Record {
        id: "ssh-1".into(),
        kind: "credential".into(),
        updated_at: 1,
        deleted: false,
        data: json!({
            "type": "sshKey", "title": "Servidor", "sshKeyMetadata": {
                "privateKey": par.private_openssh.as_str(), "publicKey": par.public_openssh,
                "passphrase": null, "keyType": "Ed25519"},
        })
        .to_string(),
    };
    // Y una ECDSA P-256, que llega por CXF y el nucleo guarda en OpenSSH.
    let p256_der = key().to_pkcs8_der().unwrap();
    let (ecdsa, _) = solokey_core::ssh::openssh_from_pkcs8(
        "ecdsa-sha2-nistp256",
        p256_der.as_bytes(),
        "verificador",
    )
    .unwrap();
    let ssh_ec = Record {
        id: "ssh-2".into(),
        kind: "credential".into(),
        updated_at: 1,
        deleted: false,
        data: json!({
            "type": "sshKey", "title": "Otro servidor", "sshKeyMetadata": {
                "privateKey": ecdsa.private_openssh.as_str(), "publicKey": ecdsa.public_openssh,
                "passphrase": null, "keyType": "ECDSA"},
        })
        .to_string(),
    };
    let cxf = solokey_core::cxf::export(&[ssh, ssh_ec], "ana", 1000).unwrap();
    std::fs::write(
        out.join("cxf_ssh.json"),
        json!({
            "cxf": serde_json::from_str::<Value>(&cxf.json).unwrap(),
            "publicKey": par.public_openssh,
            "ecdsa": {"privateKey": ecdsa.private_openssh.as_str(), "publicKey": ecdsa.public_openssh},
        })
        .to_string(),
    )
    .unwrap();
    let todo = json!({
        "prfScalar": escalar,
        "origin": ORIGIN,
        "rpId": "example.com",
        "registerChallenge": challenge,
        "register": serde_json::from_str::<Value>(&c.response_json).unwrap(),
        "authChallenge": B64.encode(b"vector-de-challenge-solokey-0001"),
        "auth": serde_json::from_str::<Value>(&a).unwrap(),
    });
    std::fs::write(
        out.join("e2e.json"),
        serde_json::to_string_pretty(&todo).unwrap(),
    )
    .unwrap();
}
