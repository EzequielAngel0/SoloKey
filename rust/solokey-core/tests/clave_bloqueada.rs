//! SEC-014: la DEK de la boveda abierta queda bloqueada en RAM (no va al intercambio). Se mide con `VmLck` del
//! proceso, en Linux (Podman); en Windows `VirtualLock` solo se compila. Archivo propio: corre en su proceso.

#![cfg(target_os = "linux")]

use solokey_core::api::vault::{vault_create, KdfConfig};
use solokey_core::crypto::{generate_key, KdfParams};
use solokey_core::locked::LockedKey;

/// KiB bloqueados del proceso.
fn vm_lck() -> u64 {
    let s = std::fs::read_to_string("/proc/self/status").unwrap();
    let l = s.lines().find(|l| l.starts_with("VmLck:")).unwrap();
    l.split_whitespace().nth(1).unwrap().parse().unwrap()
}

#[test]
fn la_clave_abierta_queda_bloqueada_y_se_suelta() {
    let antes = vm_lck();
    let k = LockedKey::new(&generate_key());
    assert!(k.is_locked(), "el SO no dejo bloquear (RLIMIT_MEMLOCK)");
    assert!(vm_lck() > antes);
    let otra = LockedKey::new(&generate_key());
    drop(k);
    assert!(vm_lck() > antes, "soltar una clave no desbloquea la otra");
    assert_ne!(otra.as_ref(), &[0u8; 32]);
    drop(otra);
    assert_eq!(vm_lck(), antes);

    // La boveda abierta la usa.
    let d = tempfile::tempdir().unwrap();
    // El piso real de Argon2id (las pruebas de `tests/` no tienen el barato de `cfg(test)`).
    let p = KdfParams::VAULT;
    let kdf = KdfConfig {
        memory_kib: p.memory_kib,
        iterations: p.iterations,
        parallelism: p.parallelism,
    };
    let v = vault_create(d.path().to_string_lossy().into_owned(), b"m".to_vec(), kdf)
        .unwrap()
        .vault;
    assert!(vm_lck() > antes);
    v.close();
    assert_eq!(vm_lck(), antes);
}
