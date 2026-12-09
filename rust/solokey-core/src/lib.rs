//! Nucleo de SoloKey (ADR-0008): cripto, formato de boveda, BD y sync.
//!
//! Solo crates auditados (RustCrypto, `zeroize`); nada de cripto propia. Todo lo que toca un secreto
//! vive en tipos que se ponen a cero al soltarse (`Zeroizing`). Sin `unsafe` salvo `locked.rs` (bloquear la DEK
//! en RAM, SEC-014).
#![deny(unsafe_code)]

pub mod api;
pub mod attempts;
pub mod backup;
pub mod crypto;
pub mod cxf;
pub mod error;
pub mod importer;
pub mod locked;
pub mod migrate_v1;
pub mod passkey;
pub mod password_audit;
pub mod secrets;
pub mod ssh;
pub mod sync;
pub mod totp;
pub mod v1;
pub mod vault;

pub use error::CoreError;
#[allow(unsafe_code)] // codigo del puente generado por flutter_rust_bridge
mod frb_generated; /* AUTO INJECTED BY flutter_rust_bridge. This line may not be accurate, and you can change it according to your needs. */
