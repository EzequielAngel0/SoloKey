//! Respaldo `.skvault` (NUC-7) con los vectores de CAL-2: lo que escribio la v1 (SKVE2, y SKVE1 y VGVAULT1 con la
//! clave de su boveda) se lee y da EXACTAMENTE los registros que deja la migracion de esa misma boveda; el SKVE3
//! nuevo va y vuelve sin perder nada. Siempre sobre copias en un temporal.

use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};

use serde_json::Value;
use solokey_core::backup::{self, BackupFormat, Filter, Mode, CREDENTIAL_TYPES, NO_FOLDER};
use solokey_core::crypto::KdfParams;
use solokey_core::migrate_v1::{migrate, V1Location};
use solokey_core::vault::{self, Vault};
use solokey_core::CoreError;

fn vectores_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../test/vectores")
}

fn vectores() -> Value {
    serde_json::from_str(&fs::read_to_string(vectores_dir().join("v1/vectores.json")).unwrap())
        .unwrap()
}

fn copy_dir(from: &Path, to: &Path) {
    fs::create_dir_all(to).unwrap();
    for e in fs::read_dir(from).unwrap() {
        let e = e.unwrap();
        if e.file_type().unwrap().is_dir() {
            copy_dir(&e.path(), &to.join(e.file_name()));
        } else {
            fs::copy(e.path(), to.join(e.file_name())).unwrap();
        }
    }
}

/// La boveda v1 de los vectores, migrada a una v2 en un temporal (con la misma maestra).
fn migrada() -> (tempfile::TempDir, Vault, Value) {
    let d = vectores();
    let tmp = tempfile::tempdir().unwrap();
    let v1dir = tmp.path().join("v1");
    copy_dir(&vectores_dir().join("v1/boveda"), &v1dir);
    let almacen: BTreeMap<String, String> = d["boveda"]["secureStorage"]
        .as_object()
        .unwrap()
        .iter()
        .map(|(k, v)| (k.clone(), v.as_str().unwrap().to_owned()))
        .collect();
    let pw = d["boveda"]["masterPassword"].as_str().unwrap();
    let dest = vault::vault_path(&tmp.path().join("v2"));
    migrate(
        &V1Location {
            db: v1dir.join("vault_guard_db.sqlite"),
            secure_files_dir: v1dir.join("secure_files"),
        },
        &almacen["master_key_config"],
        &almacen,
        pw,
        &dest,
        &tmp.path().join("copia"),
    )
    .unwrap();
    let v = Vault::open(&dest, pw.as_bytes()).unwrap();
    (tmp, v, d)
}

fn vacia() -> (tempfile::TempDir, Vault) {
    let tmp = tempfile::tempdir().unwrap();
    let (v, _) = Vault::create(&vault::vault_path(tmp.path()), b"otra", KdfParams::VAULT).unwrap();
    (tmp, v)
}

fn json(s: &str) -> Value {
    serde_json::from_str(s).unwrap()
}

/// Cada credencial y carpeta del respaldo es identica al registro que dejo la migracion.
fn igual_a_la_migracion(c: &backup::Contents, v: &Vault, d: &Value) {
    let f = &d["filas"];
    assert_eq!(
        c.credentials.len(),
        f["credential_entries"].as_array().unwrap().len()
    );
    assert_eq!(
        c.folders.len(),
        f["folder_entries"].as_array().unwrap().len()
    );
    assert_eq!(c.skipped, 0);
    for x in &c.credentials {
        assert_eq!(
            json(&x.data),
            json(&v.get(&x.id).unwrap().data),
            "credencial {}",
            x.id
        );
    }
    for x in &c.folders {
        assert_eq!(
            json(&x.data),
            json(&v.get(&x.id).unwrap().data),
            "carpeta {}",
            x.id
        );
    }
}

#[test]
fn skve2_de_la_v1_da_lo_mismo_que_la_migracion() {
    let (_t, v, d) = migrada();
    let bytes = fs::read(vectores_dir().join("v1/boveda/export.skvault")).unwrap();
    let pw = d["export"]["password"].as_str().unwrap().as_bytes();
    // Los vectores se generaron en un contenedor en UTC: la hora local sin zona es UTC.
    let c = backup::open(&bytes, pw, None, 0).unwrap();
    assert_eq!(c.format, BackupFormat::Skve2);
    igual_a_la_migracion(&c, &v, &d);
    assert_eq!(
        backup::open(&bytes, b"no es la contrasena", None, 0).err(),
        Some(CoreError::WrongPassword)
    );
}

#[test]
fn skve1_y_vgvault1_abren_con_la_clave_que_guardo_la_migracion() {
    let (_t, v, d) = migrada();
    let key = v
        .legacy_v1_key()
        .expect("la migracion guarda la clave de la v1");
    assert_eq!(
        key.iter().map(|b| format!("{b:02x}")).collect::<String>(),
        d["boveda"]["derivedKeyHex"].as_str().unwrap()
    );
    let (_t2, nueva) = vacia();
    assert!(nueva.legacy_v1_key().is_none());
    for (archivo, formato) in [
        ("skve1.skvault", BackupFormat::Skve1),
        ("vgvault1.skvault", BackupFormat::VgVault1),
    ] {
        let bytes = fs::read(vectores_dir().join("v1/respaldos").join(archivo)).unwrap();
        let c = backup::open(&bytes, b"", Some(key.as_slice()), 0).unwrap();
        assert_eq!(c.format, formato);
        igual_a_la_migracion(&c, &v, &d);
        // En una boveda que no salio de esa v1 no se abre, con un error que lo dice.
        assert_eq!(
            backup::open(&bytes, b"", None, 0).err(),
            Some(CoreError::LegacyBackup)
        );
    }
}

#[test]
fn la_clave_de_la_v1_no_se_va_al_vaciar_ni_viaja() {
    let (_t, mut v, _) = migrada();
    assert!(v
        .list(None, true)
        .iter()
        .any(|r| r.id == vault::LEGACY_V1_KEY_ID && r.kind.starts_with('_')));
    v.clear().unwrap();
    assert!(v.legacy_v1_key().is_some());
    assert_eq!(v.list(None, true).len(), 1);
}

#[test]
fn skve3_va_y_vuelve_e_importa_igual() {
    let (_t, v, d) = migrada();
    let (pt, s) = backup::build_contents(&v, &Filter::default(), 1).unwrap();
    assert_eq!(
        s.credentials as usize,
        d["filas"]["credential_entries"].as_array().unwrap().len()
    );
    let bytes = backup::seal(pt.as_bytes(), "respaldo ñ 🔑".as_bytes(), KdfParams::VAULT).unwrap();
    assert_eq!(&bytes[..8], backup::MAGIC_V3);
    // En el archivo no hay nada en claro.
    for fila in d["filas"]["credential_entries"].as_array().unwrap() {
        let t = fila["title"].as_str().unwrap().as_bytes();
        assert!(!bytes.windows(t.len()).any(|w| w == t), "titulo en claro");
    }
    let c = backup::open(&bytes, "respaldo ñ 🔑".as_bytes(), None, 0).unwrap();
    assert_eq!(c.format, BackupFormat::V3);
    igual_a_la_migracion(&c, &v, &d);

    let (_t2, mut w) = vacia();
    let tipos: Vec<String> = CREDENTIAL_TYPES.iter().map(|s| s.to_string()).collect();
    let mut carpetas: Vec<String> = c.folders.iter().map(|f| f.id.clone()).collect();
    carpetas.push(NO_FOLDER.into());
    let r = backup::import(&mut w, &c, Mode::Merge, &tipos, &carpetas, 7).unwrap();
    assert_eq!(r.credentials, s.credentials);
    for x in &c.credentials {
        let got = w.get(&x.id).unwrap();
        assert_eq!(got.kind, "credential");
        assert_eq!(json(&got.data), json(&v.get(&x.id).unwrap().data));
    }
    // Con la boveda reabierta sigue todo.
    let p = w.path().to_owned();
    drop(w);
    let w = Vault::open(&p, b"otra").unwrap();
    assert_eq!(w.list(Some("credential"), false).len(), c.credentials.len());
}

#[test]
fn skve3_de_vectores_se_sigue_leyendo() {
    let dir = vectores_dir().join("v2");
    let meta: Value =
        serde_json::from_str(&fs::read_to_string(dir.join("respaldo.json")).unwrap()).unwrap();
    let bytes = fs::read(dir.join("respaldo.skvault")).unwrap();
    let c = backup::open(
        &bytes,
        meta["password"].as_str().unwrap().as_bytes(),
        None,
        0,
    )
    .unwrap();
    assert_eq!(c.format, BackupFormat::V3);
    let (_t, v, d) = migrada();
    igual_a_la_migracion(&c, &v, &d);
}

/// Escribe `test/vectores/v2/respaldo.skvault`. Solo si cambia el formato: `cargo test -- --ignored generar_vector`.
#[test]
#[ignore]
fn generar_vector_skve3() {
    let (_t, v, _) = migrada();
    let pw = "respaldo de prueba v2 ñ 🔑";
    let (pt, _) = backup::build_contents(&v, &Filter::default(), 1_795_000_000_000).unwrap();
    let bytes = backup::seal(pt.as_bytes(), pw.as_bytes(), KdfParams::VAULT).unwrap();
    let dir = vectores_dir().join("v2");
    fs::create_dir_all(&dir).unwrap();
    fs::write(dir.join("respaldo.skvault"), bytes).unwrap();
    fs::write(
        dir.join("respaldo.json"),
        serde_json::to_string_pretty(&serde_json::json!({
            "formato": "SKVE3",
            "password": pw,
            "kdf": {"memoryKiB": 65536, "iterations": 3, "parallelism": 4},
            "contenido": "las credenciales y carpetas de test/vectores/v1 migradas (forma del registro de la boveda v2)"
        }))
        .unwrap(),
    )
    .unwrap();
}
