//! SEC-014: imprimir con `{:?}` un tipo que lleva secretos (un `panic!`, un `dbg!`, un log futuro) no los muestra.

use solokey_core::api::ssh::SshKeyPair;
use solokey_core::api::totp::{OtpauthLink, TotpNow};
use solokey_core::api::vault::VaultRecord;
use solokey_core::vault::Record;

const SECRETO: &str = "S3cr3to-que-no-sale";

fn sin_secreto(texto: String, visibles: &[&str]) {
    assert!(!texto.contains(SECRETO), "se ve el secreto: {texto}");
    assert!(
        !texto.contains("S3cr3to"),
        "se ve parte del secreto: {texto}"
    );
    for v in visibles {
        assert!(texto.contains(v), "falta {v} en {texto}");
    }
}

#[test]
fn los_registros_no_muestran_los_datos() {
    let data = format!(r#"{{"password":"{SECRETO}"}}"#);
    let r = Record {
        id: "id-1".into(),
        kind: "credential".into(),
        updated_at: 7,
        deleted: false,
        data: data.clone(),
    };
    sin_secreto(format!("{r:?}"), &["id-1", "credential"]);
    sin_secreto(format!("{r:#?}"), &["id-1"]);
    let v = VaultRecord {
        id: "id-2".into(),
        kind: "history".into(),
        updated_at: 7,
        deleted: true,
        data,
    };
    sin_secreto(format!("{v:?}"), &["id-2", "history"]);
}

#[test]
fn la_llave_privada_no_se_muestra() {
    let p = SshKeyPair {
        public_key: "ssh-ed25519 AAAA publica".into(),
        private_key: format!("-----BEGIN OPENSSH PRIVATE KEY-----\n{SECRETO}"),
    };
    sin_secreto(format!("{p:?}"), &["ssh-ed25519 AAAA publica"]);
}

#[test]
fn la_semilla_y_el_codigo_no_se_muestran() {
    let l = OtpauthLink {
        issuer: Some("Banco".into()),
        account: Some("ana".into()),
        field: SECRETO.into(),
        standard: true,
    };
    sin_secreto(format!("{l:?}"), &["Banco", "ana"]);
    let n = TotpNow {
        code: SECRETO.into(),
        period: 30,
        seconds_left: 12,
    };
    sin_secreto(format!("{n:?}"), &["30"]);
}

#[test]
fn el_codigo_interno_no_se_muestra() {
    let c = solokey_core::totp::Code {
        code: zeroize::Zeroizing::new(SECRETO.into()),
        period: 30,
        seconds_left: 12,
    };
    sin_secreto(format!("{c:?}"), &["30"]);
}
