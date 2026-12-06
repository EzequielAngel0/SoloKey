//! Dos bovedas con registros al azar hacen una ronda de sync v2. Al terminar las dos tienen lo mismo, cada registro
//! es el que gana por "la ultima escritura" (`remote_wins`), los archivos siguen a su registro, lo local de cada
//! equipo (`kind` con `_`) no viaja y una segunda ronda no manda nada (ADR-0010; AMENAZAS_V2.md, "Sync").
//!
//! La entrada son registros de 3 bytes: lado e id; fecha (0 a 7, para que haya empates); lapida y datos.
//! El tipo sale del id, como en la app (un id es de un solo registro).
#![no_main]

use std::cell::RefCell;
use std::collections::BTreeMap;

use libfuzzer_sys::fuzz_target;
use solokey_core::crypto::{sha256, KdfParams};
use solokey_core::sync::protocol::{remote_wins, Meta, SyncEngine};
use solokey_core::vault::{vault_path, Record, Vault};

/// Los de `f` son archivos seguros (con contenido); los de `l`, locales del equipo.
const IDS: [&str; 8] = ["c0", "c1", "f2", "c3", "f4", "c5", "l6", "l7"];
const DATOS: [&str; 5] = ["{}", "{\"t\":\"a\"}", "{\"t\":\"b\"}", "{\"t\":\"\u{f1}\"}", "[1,2]"];

fn tipo(id: &str) -> &'static str {
    match id.as_bytes()[0] {
        b'f' => "file",
        b'l' => "_local",
        _ => "credential",
    }
}

fn contenido(r: &Record) -> Option<Vec<u8>> {
    (r.kind == "file" && !r.deleted).then(|| format!("contenido {}", r.data).into_bytes())
}

fn meta(r: &Record) -> Meta {
    Meta {
        updated_at: r.updated_at,
        deleted: r.deleted,
        hash: sha256(r.data.as_bytes()).iter().map(|b| format!("{b:02x}")).collect(),
    }
}

fn cargar(v: &mut Vault, regs: &BTreeMap<String, Record>) {
    v.clear().expect("vaciar");
    v.put_many(&regs.values().cloned().collect::<Vec<_>>()).expect("put_many");
    for r in regs.values() {
        if let Some(c) = contenido(r) {
            v.put_blob(&r.id, &c).expect("put_blob");
        }
    }
}

fn ronda(a: &mut Vault, b: &mut Vault) -> (Vec<String>, Vec<String>) {
    let (mut ea, mut eb) = (SyncEngine::new(), SyncEngine::new());
    let sa = ea.start(a).expect("resumen de a");
    let sb = eb.start(b).expect("resumen de b");
    let pa = ea.handle(a, &sb).expect("a recibe el resumen");
    let pb = eb.handle(b, &sa).expect("b recibe el resumen");
    for m in pb {
        assert!(ea.handle(a, &m).expect("a aplica").is_empty());
    }
    for m in pa {
        assert!(eb.handle(b, &m).expect("b aplica").is_empty());
    }
    assert!(ea.is_complete() && eb.is_complete(), "la ronda no termino");
    (ea.report().sent.clone(), eb.report().sent.clone())
}

fn foto(v: &Vault) -> BTreeMap<String, (Record, Option<Vec<u8>>)> {
    v.list(None, true)
        .into_iter()
        .map(|r| {
            let c = v.get_blob(&r.id).expect("get_blob").map(|c| c.to_vec());
            (r.id.clone(), (r, c))
        })
        .collect()
}

thread_local! {
    static BOVEDAS: RefCell<Option<(tempfile::TempDir, Vault, Vault)>> = const { RefCell::new(None) };
}

fuzz_target!(|entrada: &[u8]| {
    let mut lados: [BTreeMap<String, Record>; 2] = [BTreeMap::new(), BTreeMap::new()];
    for t in entrada.chunks_exact(3).take(32) {
        let id = IDS[usize::from(t[0] >> 1) % IDS.len()];
        let deleted = t[2] & 1 == 1;
        let r = Record {
            id: id.into(),
            kind: tipo(id).into(),
            updated_at: i64::from(t[1] % 8),
            deleted,
            data: if deleted { "null".into() } else { DATOS[usize::from(t[2] >> 1) % DATOS.len()].into() },
        };
        lados[usize::from(t[0] & 1)].insert(id.into(), r);
    }

    // Lo que tiene que quedar: por id sincronizable, el que gana; lo local, cada uno lo suyo.
    let mut esperado: BTreeMap<String, Record> = BTreeMap::new();
    for r in lados[0].values().chain(lados[1].values()) {
        if r.kind.starts_with('_') {
            continue;
        }
        match esperado.get(&r.id) {
            Some(actual) if !remote_wins(&meta(actual), &meta(r)) => {}
            _ => {
                esperado.insert(r.id.clone(), r.clone());
            }
        }
    }

    BOVEDAS.with(|b| {
        let mut b = b.borrow_mut();
        let (_, va, vb) = b.get_or_insert_with(|| {
            let dir = tempfile::tempdir().expect("tempdir");
            let crear = |n: &str| {
                Vault::create(&vault_path(&dir.path().join(n)), b"fuzz", KdfParams::VAULT).expect("crear").0
            };
            let (a, b) = (crear("a"), crear("b"));
            (dir, a, b)
        });
        cargar(va, &lados[0]);
        cargar(vb, &lados[1]);

        ronda(va, vb);

        for (v, propios, lado) in [(&*va, &lados[0], "a"), (&*vb, &lados[1], "b")] {
            let f = foto(v);
            let sinc: BTreeMap<_, _> = f.iter().filter(|(_, (r, _))| !r.kind.starts_with('_')).collect();
            assert_eq!(
                sinc.keys().map(|k| k.as_str()).collect::<Vec<_>>(),
                esperado.keys().map(|k| k.as_str()).collect::<Vec<_>>(),
                "{lado}: no tiene los mismos registros que gana la sync"
            );
            for (id, (r, c)) in sinc {
                let e = &esperado[id];
                assert_eq!(r, e, "{lado}: {id} no es el que gana");
                assert_eq!(c, &contenido(e), "{lado}: el contenido de {id} no sigue a su registro");
            }
            for (id, (r, _)) in f.iter().filter(|(_, (r, _))| r.kind.starts_with('_')) {
                assert_eq!(propios.get(id), Some(r), "{lado}: un registro local viajo o cambio: {id}");
            }
            assert_eq!(
                f.values().filter(|(r, _)| r.kind.starts_with('_')).count(),
                propios.values().filter(|r| r.kind.starts_with('_')).count(),
                "{lado}: llego un registro local del otro"
            );
        }

        let (sa, sb) = ronda(va, vb);
        assert!(sa.is_empty() && sb.is_empty(), "la segunda ronda mando {sa:?} y {sb:?}");
    });
});
