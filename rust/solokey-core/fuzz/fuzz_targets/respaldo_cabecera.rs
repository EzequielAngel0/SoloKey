//! Archivo `.skvault` manipulado (NUC-7): leer la cabecera no puede entrar en panico, y si la acepta, sus parametros
//! de Argon2id estan acotados (piso de la v1, techo `KdfParams::MAX`) antes de derivar nada. Los formatos viejos
//! (SKVE1, VGVAULT1) se descifran con una clave fija: un blob cualquiera no puede abrir ni tumbar el proceso.
#![no_main]

use libfuzzer_sys::fuzz_target;
use solokey_core::backup::{self, BackupFormat};
use solokey_core::crypto::KdfParams;

const PISO: KdfParams = KdfParams { memory_kib: 65_536, iterations: 3, parallelism: 1 };

fuzz_target!(|archivo: &[u8]| {
    let Ok(h) = backup::parse_header(archivo) else {
        return;
    };
    match h.format {
        BackupFormat::V3 => {
            let k = h.kdf.expect("SKVE3 trae KDF");
            assert!(k.check(PISO).is_ok(), "KDF fuera de rango aceptado: {k:?}");
            assert_eq!(h.salt.len(), 32);
            assert_eq!(h.aad.len(), backup::HEADER_V3_LEN);
        }
        BackupFormat::Skve2 => assert_eq!(h.kdf, Some(backup::KDF_SKVE2)),
        BackupFormat::Skve1 | BackupFormat::VgVault1 => {
            assert!(h.kdf.is_none());
            let _ = backup::open(archivo, b"", Some(&[7u8; 32]), 0);
        }
        // CSV y otpauth salen del importador (NUC-10), nunca de una cabecera de respaldo.
        BackupFormat::Csv | BackupFormat::Otpauth => panic!("parse_header devolvio {:?}", h.format),
    }
});
