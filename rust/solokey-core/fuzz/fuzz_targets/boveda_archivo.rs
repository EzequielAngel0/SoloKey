//! Archivo de boveda v2 cambiado en disco (bytes sueltos o truncado). Abrirlo con la clave correcta no puede
//! entrar en panico y, si abre, cada registro y cada archivo que devuelve es exactamente el original: un cambio
//! en disco nunca llega como dato valido (AES-GCM con el id y la version como AAD; AMENAZAS_V2.md, "Disco").
//! Que falten filas no se detecta (no hay un MAC de todo el archivo) y aqui no se exige.
//!
//! La entrada son parches de 5 bytes: posicion (u32 little endian, modulo el largo) y byte nuevo. Si sobran
//! bytes, el primero de ellos trunca el archivo a esa fraccion (n/256) de su largo.
#![no_main]

use std::cell::RefCell;
use std::collections::BTreeMap;
use std::path::PathBuf;

use libfuzzer_sys::fuzz_target;
use solokey_core::crypto::KdfParams;
use solokey_core::vault::{vault_path, Record, Vault, WrapPurpose};

struct Base {
    _dir: tempfile::TempDir,
    archivo: Vec<u8>,
    /// Envoltura de la biometria y su llave: abrir sin Argon2id en cada entrada.
    clave: (Vec<u8>, Vec<u8>),
    registros: BTreeMap<String, Record>,
    contenidos: BTreeMap<String, Vec<u8>>,
    trabajo: PathBuf,
}

/// Una boveda real con registros de varios tamanos (algunos ocupan mas de una pagina de SQLite) y dos archivos.
fn base() -> Base {
    let dir = tempfile::tempdir().expect("tempdir");
    let ruta = vault_path(dir.path());
    let (mut v, _codigo) = Vault::create(&ruta, b"fuzz", KdfParams::VAULT).expect("crear");
    let mut registros = BTreeMap::new();
    for i in 0..24u32 {
        let largo = [8usize, 300, 5_000][(i % 3) as usize];
        let r = Record {
            id: format!("r{i:02}"),
            kind: ["credential", "folder", "file", "history"][(i % 4) as usize].into(),
            updated_at: 1_700_000_000_000 + i64::from(i),
            deleted: i % 7 == 6,
            data: format!("{{\"titulo\":\"{}\"}}", "x".repeat(largo)),
        };
        registros.insert(r.id.clone(), r);
    }
    v.put_many(&registros.values().cloned().collect::<Vec<_>>())
        .expect("put_many");
    let mut contenidos = BTreeMap::new();
    contenidos.insert("r02".to_owned(), vec![0xAB; 12_000]);
    contenidos.insert("r06".to_owned(), b"contenido corto".to_vec());
    for (id, b) in &contenidos {
        v.put_blob(id, b).expect("put_blob");
    }
    let (envuelta, llave) = v.wrap_key(WrapPurpose::Biometric).expect("wrap_key");
    let clave = (envuelta, llave.to_vec());
    drop(v);
    let archivo = std::fs::read(&ruta).expect("leer la boveda");
    let trabajo = vault_path(&dir.path().join("trabajo"));
    std::fs::create_dir_all(trabajo.parent().unwrap()).expect("carpeta de trabajo");
    Base {
        _dir: dir,
        archivo,
        clave,
        registros,
        contenidos,
        trabajo,
    }
}

thread_local! {
    static BASE: RefCell<Option<Base>> = const { RefCell::new(None) };
}

fuzz_target!(|entrada: &[u8]| {
    BASE.with(|b| {
        let mut b = b.borrow_mut();
        let base = b.get_or_insert_with(base);

        let mut archivo = base.archivo.clone();
        let parches = entrada.chunks_exact(5);
        let resto = parches.remainder();
        for p in parches {
            let pos = u32::from_le_bytes([p[0], p[1], p[2], p[3]]) as usize % archivo.len();
            archivo[pos] = p[4];
        }
        if let Some(&n) = resto.first() {
            let largo = archivo.len() * usize::from(n) / 256;
            archivo.truncate(largo);
        }
        for sufijo in ["-journal", "-wal", "-shm"] {
            let mut p = base.trabajo.clone().into_os_string();
            p.push(sufijo);
            let _ = std::fs::remove_file(p);
        }
        std::fs::write(&base.trabajo, &archivo).expect("escribir");

        let Ok(mut v) =
            Vault::open_wrapped(&base.trabajo, WrapPurpose::Biometric, &base.clave.0, &base.clave.1)
        else {
            return;
        };
        for r in v.list(None, true) {
            let original = base
                .registros
                .get(&r.id)
                .unwrap_or_else(|| panic!("aparecio un registro que no existia: {}", r.id));
            assert_eq!(&r, original, "un registro cambiado en disco se leyo como valido");
        }
        for (id, original) in &base.contenidos {
            if let Ok(Some(leido)) = v.get_blob(id) {
                assert_eq!(&leido[..], &original[..], "un archivo cambiado en disco se leyo como valido");
            }
        }
        // Escribir sobre un archivo danado puede fallar, pero no entrar en panico.
        let _ = v.put(Record {
            id: "nuevo".into(),
            kind: "credential".into(),
            updated_at: 1,
            deleted: false,
            data: "{}".into(),
        });
    });
});
