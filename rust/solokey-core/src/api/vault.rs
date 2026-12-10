//! Boveda v2 para Flutter (NUC-2): crear, abrir, leer y escribir registros, archivos, recuperacion y migracion.
//!
//! `data_dir` es el directorio de datos que decide Flutter (NUC-6): el real del sistema o uno aislado para las
//! pruebas E2E. El nucleo nunca adivina rutas.

use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use std::sync::Mutex;

use flutter_rust_bridge::frb;
use zeroize::Zeroizing;

use crate::api::error::CoreFailure;
use crate::attempts;
use crate::crypto::KdfParams;
use crate::error::CoreError;
use crate::migrate_v1::{self, V1Location};
use crate::password_audit;
use crate::secrets;
use crate::vault::{self, Record, Vault};
// Un solo enum para el nucleo y el puente: con dos del mismo nombre, el generador elige uno al azar.
pub use crate::vault::WrapPurpose;

/// Un registro de la boveda. `data` es el JSON de la entidad.
#[derive(Clone)]
pub struct VaultRecord {
    pub id: String,
    pub kind: String,
    pub updated_at: i64,
    pub deleted: bool,
    pub data: String,
}

/// Sin `data` (SEC-014).
impl std::fmt::Debug for VaultRecord {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("VaultRecord")
            .field("id", &self.id)
            .field("kind", &self.kind)
            .field("updated_at", &self.updated_at)
            .field("deleted", &self.deleted)
            .field("data", &crate::secrets::Hidden(self.data.len()))
            .finish()
    }
}

impl From<Record> for VaultRecord {
    fn from(r: Record) -> Self {
        VaultRecord {
            id: r.id,
            kind: r.kind,
            updated_at: r.updated_at,
            deleted: r.deleted,
            data: r.data,
        }
    }
}

impl From<VaultRecord> for Record {
    fn from(r: VaultRecord) -> Self {
        Record {
            id: r.id,
            kind: r.kind,
            updated_at: r.updated_at,
            deleted: r.deleted,
            data: r.data,
        }
    }
}

/// Parametros de Argon2id (KiB, iteraciones, paralelismo).
#[derive(Debug, Clone, Copy)]
pub struct KdfConfig {
    pub memory_kib: u32,
    pub iterations: u32,
    pub parallelism: u32,
}

impl From<KdfConfig> for KdfParams {
    fn from(k: KdfConfig) -> Self {
        KdfParams {
            memory_kib: k.memory_kib,
            iterations: k.iterations,
            parallelism: k.parallelism,
        }
    }
}

/// Lo que hay en un directorio de datos.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum VaultState {
    /// No hay boveda v2.
    Missing,
    /// Hay boveda v2.
    Present,
}

/// Lo que dejo la migracion.
#[derive(Debug, Clone)]
pub struct MigrationSummary {
    pub credentials: u32,
    pub folders: u32,
    pub categories: u32,
    pub history: u32,
    pub files: u32,
    pub v1_had_recovery: bool,
    pub backup_dir: String,
}

/// Boveda abierta. `close` la pone a cero; despues cualquier llamada falla con "boveda cerrada".
#[frb(opaque)]
pub struct VaultHandle {
    inner: Mutex<Option<Vault>>,
}

/// La DEK envuelta y la llave que la abre. Dart guarda `wrapped`, entrega `key` (al SO o al celular) y la pone a
/// cero.
pub struct WrappedKey {
    pub wrapped: Vec<u8>,
    pub key: Vec<u8>,
}

/// Por que una contrasena es debil, o `Ok` (SEC-007, una sola regla desde NUC-13). Ver `password_audit.rs`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PasswordStrength {
    Ok,
    /// Menos de 8.
    TooShort,
    /// Solo letras y menos de 12.
    LettersOnly,
    /// Sin letras pero con digitos.
    NoLetters,
}

/// Lo que se sabe de la contrasena de una credencial, sin la contrasena (SEC-007). Ver `password_audit.rs`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PasswordCheck {
    pub id: String,
    /// `None` si el tipo no se califica (nota, TOTP, passkey, SSH).
    pub strength: Option<PasswordStrength>,
    /// Otra credencial de cualquier tipo tiene la misma (solo en contrasenas y claves API).
    pub reused: bool,
}

impl From<password_audit::PasswordCheck> for PasswordCheck {
    fn from(c: password_audit::PasswordCheck) -> Self {
        use password_audit::Strength as S;
        PasswordCheck {
            id: c.id,
            strength: c.strength.map(|s| match s {
                S::Ok => PasswordStrength::Ok,
                S::TooShort => PasswordStrength::TooShort,
                S::LettersOnly => PasswordStrength::LettersOnly,
                S::NoLetters => PasswordStrength::NoLetters,
            }),
            reused: c.reused,
        }
    }
}

/// Intentos fallidos de la maestra (SEC-015): la cuenta y el plazo viven en el nucleo, con reloj monotono.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct VaultAttempts {
    /// Fallos seguidos desde la ultima apertura buena.
    pub failed: u32,
    /// Fallos que quedan antes del primer plazo (0 si ya hay castigo).
    pub free_left: u32,
    /// Lo que falta del plazo, en milisegundos (0 si se puede intentar).
    pub lockout_remaining_ms: u64,
}

/// Una boveda recien creada y su codigo de recuperacion (mostrarlo una vez).
#[frb(non_opaque)]
pub struct CreatedVault {
    pub vault: VaultHandle,
    pub recovery_code: String,
}

/// Registro interno del nucleo (la clave de la v1): Flutter no lo ve ni lo cambia.
fn is_internal(id: &str, kind: &str) -> bool {
    id == vault::LEGACY_V1_KEY_ID || kind == vault::CORE_KIND
}

fn closed() -> CoreFailure {
    CoreFailure::closed()
}

fn path(data_dir: &str) -> PathBuf {
    vault::vault_path(Path::new(data_dir))
}

fn handle(v: Vault) -> VaultHandle {
    VaultHandle {
        inner: Mutex::new(Some(v)),
    }
}

/// Si hay boveda v2 en `data_dir`.
pub fn vault_state(data_dir: String) -> Result<VaultState, CoreFailure> {
    Ok(match vault::read_header(&path(&data_dir))? {
        Some(_) => VaultState::Present,
        None => VaultState::Missing,
    })
}

/// Crea una boveda nueva.
pub fn vault_create(
    data_dir: String,
    password: Vec<u8>,
    kdf: KdfConfig,
) -> Result<CreatedVault, CoreFailure> {
    let password = Zeroizing::new(password);
    let (v, code) = Vault::create(&path(&data_dir), &password, kdf.into())?;
    attempts::global().reset(Path::new(&data_dir))?;
    Ok(CreatedVault {
        vault: handle(v),
        recovery_code: code.as_str().to_owned(),
    })
}

/// Abre con la maestra (`utf8.encode` de lo tecleado). Con demasiados fallos, `lockedOut` sin probarla (SEC-015).
pub fn vault_open(data_dir: String, password: Vec<u8>) -> Result<VaultHandle, CoreFailure> {
    let password = Zeroizing::new(password);
    let v = attempts::global().guarded(Path::new(&data_dir), std::time::Instant::now, || {
        Vault::open(&path(&data_dir), &password)
    })?;
    Ok(handle(v))
}

/// Fallos de la maestra y plazo restante (SEC-015), para la pantalla de desbloqueo y el borrado tras N fallos.
pub fn vault_attempts(data_dir: String) -> VaultAttempts {
    let a = attempts::global().state(Path::new(&data_dir), std::time::Instant::now());
    VaultAttempts {
        failed: a.failed,
        free_left: attempts::FREE_ATTEMPTS.saturating_sub(a.failed),
        lockout_remaining_ms: u64::try_from(a.lockout_remaining.as_millis()).unwrap_or(u64::MAX),
    }
}

/// Abre con una envoltura de `VaultHandle::wrap_key` (biometria o desbloqueo remoto). La DEK no cruza el puente.
pub fn vault_open_wrapped(
    data_dir: String,
    purpose: WrapPurpose,
    wrapped: Vec<u8>,
    key: Vec<u8>,
) -> Result<VaultHandle, CoreFailure> {
    let key = Zeroizing::new(key);
    let v = Vault::open_wrapped(&path(&data_dir), purpose, &wrapped, &key)?;
    // Abrir con el celular emparejado prueba que es el dueno: borra la cuenta, como hacia la v1. La biometria no.
    if purpose == WrapPurpose::RemoteUnlock {
        attempts::global().reset(Path::new(&data_dir))?;
    }
    Ok(handle(v))
}

/// Abre con el codigo de recuperacion y pone una maestra nueva.
pub fn vault_recover(
    data_dir: String,
    recovery_code: String,
    new_password: Vec<u8>,
    kdf: KdfConfig,
) -> Result<VaultHandle, CoreFailure> {
    let (code, new_password) = (Zeroizing::new(recovery_code), Zeroizing::new(new_password));
    let v = Vault::recover(&path(&data_dir), &code, &new_password, kdf.into())?;
    attempts::global().reset(Path::new(&data_dir))?;
    Ok(handle(v))
}

/// Comprueba el codigo de recuperacion sin cambiar nada; `wrongPassword` si no sirve, `noRecovery` si no hay.
pub fn vault_check_recovery(data_dir: String, recovery_code: String) -> Result<(), CoreFailure> {
    let code = Zeroizing::new(recovery_code);
    Ok(Vault::check_recovery(&path(&data_dir), &code)?)
}

/// Borra la boveda del directorio (el archivo y sus diarios).
pub fn vault_wipe(data_dir: String) -> Result<(), CoreFailure> {
    vault::wipe(&path(&data_dir))?;
    Ok(attempts::global().reset(Path::new(&data_dir))?)
}

/// Migra la v1 a `data_dir`. Ver `migrate_v1::migrate`.
#[allow(clippy::too_many_arguments)]
pub fn migrate_from_v1(
    v1_db_path: String,
    v1_secure_files_dir: String,
    master_key_config_json: String,
    secure_storage_backup: Vec<(String, String)>,
    password: String,
    data_dir: String,
    backup_dir: String,
) -> Result<MigrationSummary, CoreFailure> {
    let password = Zeroizing::new(password);
    let src = V1Location {
        db: PathBuf::from(v1_db_path),
        secure_files_dir: PathBuf::from(v1_secure_files_dir),
    };
    let backup: BTreeMap<String, String> = secure_storage_backup.into_iter().collect();
    // La maestra de la v1 tambien cuenta: sin esto, un equipo sin migrar se saltaria el plazo (SEC-015).
    let r = attempts::global().guarded(Path::new(&data_dir), std::time::Instant::now, || {
        migrate_v1::migrate(
            &src,
            &master_key_config_json,
            &backup,
            &password,
            &path(&data_dir),
            Path::new(&backup_dir),
        )
    })?;
    Ok(MigrationSummary {
        credentials: r.credentials as u32,
        folders: r.folders as u32,
        categories: r.categories as u32,
        history: r.history as u32,
        files: r.files as u32,
        v1_had_recovery: r.v1_had_recovery,
        backup_dir: r.backup_dir.to_string_lossy().into_owned(),
    })
}

fn parse(data: &str) -> Result<serde_json::Value, CoreError> {
    serde_json::from_str(data).map_err(|_| CoreError::Format)
}

fn redacted(r: Record) -> Result<VaultRecord, CoreError> {
    let mut out: VaultRecord = r.into();
    if secrets::has_secrets(&out.kind) {
        let data = Zeroizing::new(std::mem::take(&mut out.data));
        out.data = secrets::redact(&out.kind, &parse(&data)?).to_string();
    }
    Ok(out)
}

impl VaultHandle {
    fn with<T>(
        &self,
        f: impl FnOnce(&mut Vault) -> Result<T, CoreError>,
    ) -> Result<T, CoreFailure> {
        let mut g = self.inner.lock().map_err(|_| CoreFailure::closed())?;
        let v = g.as_mut().ok_or_else(closed)?;
        Ok(f(v)?)
    }

    /// Cierra y pone a cero la clave y el indice.
    pub fn close(&self) {
        if let Ok(mut g) = self.inner.lock() {
            *g = None;
        }
    }

    /// Relee la boveda del disco con la misma clave: lo que guardo otro motor de Flutter (la actividad que crea una
    /// passkey) pasa a verse sin volver a pedir la maestra. `wrongPassword` si el archivo ya es de otra boveda.
    pub fn reload(&self) -> Result<(), CoreFailure> {
        self.with(|v| v.reload())
    }

    pub fn is_open(&self) -> bool {
        self.inner.lock().map(|g| g.is_some()).unwrap_or(false)
    }

    pub fn list(
        &self,
        kind: Option<String>,
        include_deleted: bool,
    ) -> Result<Vec<VaultRecord>, CoreFailure> {
        self.with(|v| {
            Ok(v.list(kind.as_deref(), include_deleted)
                .into_iter()
                .filter(|r| r.kind != vault::CORE_KIND)
                .map(Into::into)
                .collect())
        })
    }

    pub fn get(&self, id: String) -> Result<Option<VaultRecord>, CoreFailure> {
        self.with(|v| {
            Ok(v.get(&id)
                .filter(|r| r.kind != vault::CORE_KIND)
                .map(Into::into))
        })
    }

    /// Inserta o reemplaza varios registros en una transaccion. Los internos del nucleo no se tocan desde aqui.
    /// Un registro redactado (con `_secrets`, de `list_redacted`) conserva los secretos guardados (SEC-007).
    pub fn put(&self, records: Vec<VaultRecord>) -> Result<(), CoreFailure> {
        let records: Vec<Record> = records.into_iter().map(Into::into).collect();
        if records.iter().any(|r| is_internal(&r.id, &r.kind)) {
            return Err(CoreError::Format.into());
        }
        self.with(|v| {
            let mut merged = Vec::with_capacity(records.len());
            for mut r in records {
                if r.data.contains(secrets::MARKER) {
                    let incoming = parse(&r.data)?;
                    let stored = v.get(&r.id).filter(|s| s.kind == r.kind && !s.deleted);
                    let stored = stored.map(|s| parse(&s.data)).transpose()?;
                    r.data = secrets::merge(&r.kind, incoming, stored.as_ref())?.to_string();
                }
                merged.push(r);
            }
            v.put_many(&merged)
        })
    }

    /// Como `list`, pero con los secretos en `null` y sus rutas en `_secrets` (SEC-007): lo que pide la lista.
    pub fn list_redacted(&self, kind: Option<String>) -> Result<Vec<VaultRecord>, CoreFailure> {
        self.with(|v| {
            v.list(kind.as_deref(), false)
                .into_iter()
                .filter(|r| r.kind != vault::CORE_KIND)
                .map(redacted)
                .collect()
        })
    }

    /// Como `get`, redactado (SEC-007).
    pub fn get_redacted(&self, id: String) -> Result<Option<VaultRecord>, CoreFailure> {
        self.with(|v| {
            v.get(&id)
                .filter(|r| r.kind != vault::CORE_KIND)
                .map(redacted)
                .transpose()
        })
    }

    /// Un secreto del registro `id` en el momento de revelar o copiar (SEC-007): `password`, `notes` (nota
    /// segura), `sshKeyMetadata.privateKey`, `sshKeyMetadata.passphrase` o `customFields.N`. `None` si esta
    /// vacio o no hay registro; `Format` si la ruta no es un secreto.
    pub fn secret(&self, id: String, path: String) -> Result<Option<String>, CoreFailure> {
        self.with(|v| {
            let Some(r) = v
                .get(&id)
                .filter(|r| !r.deleted && secrets::has_secrets(&r.kind))
            else {
                return Ok(None);
            };
            secrets::secret_at(&r.kind, &parse(&r.data)?, &path)
        })
    }

    /// Debil y reusada de cada credencial con contrasena, sin las contrasenas (SEC-007).
    pub fn password_checks(&self) -> Result<Vec<PasswordCheck>, CoreFailure> {
        self.with(|v| {
            let creds: Vec<(String, serde_json::Value)> = v
                .list(Some("credential"), false)
                .into_iter()
                .map(|r| Ok((r.id, parse(&r.data)?)))
                .collect::<Result<_, CoreError>>()?;
            Ok(password_audit::check_all(&creds)
                .into_iter()
                .map(Into::into)
                .collect())
        })
    }

    /// Prefijo (5 hex) para preguntar a HIBP por la contrasena de `id`; `None` si no tiene (SEC-007).
    pub fn hibp_prefix(&self, id: String) -> Result<Option<String>, CoreFailure> {
        Ok(self
            .secret(id, "password".into())?
            .map(|p| password_audit::hibp_prefix(&Zeroizing::new(p))))
    }

    /// Cuantas veces esta la contrasena de `id` en el cuerpo de `range/<prefijo>` que bajo Dart (SEC-007).
    pub fn hibp_count(&self, id: String, range_body: String) -> Result<u32, CoreFailure> {
        Ok(self.secret(id, "password".into())?.map_or(0, |p| {
            password_audit::hibp_count(&Zeroizing::new(p), &range_body)
        }))
    }

    /// Borra dejando lapida (la sync propaga el borrado).
    pub fn remove(&self, id: String, at: i64) -> Result<(), CoreFailure> {
        if is_internal(&id, "") {
            return Err(CoreError::Format.into());
        }
        self.with(|v| v.remove(&id, at))
    }

    /// Borra sin lapida.
    pub fn purge(&self, id: String) -> Result<(), CoreFailure> {
        if is_internal(&id, "") {
            return Err(CoreError::Format.into());
        }
        self.with(|v| v.purge(&id))
    }

    /// Vacia la boveda (misma maestra).
    pub fn clear(&self) -> Result<(), CoreFailure> {
        self.with(|v| v.clear())
    }

    pub fn put_blob(&self, id: String, bytes: Vec<u8>) -> Result<(), CoreFailure> {
        let bytes = Zeroizing::new(bytes);
        self.with(|v| v.put_blob(&id, &bytes))
    }

    pub fn get_blob(&self, id: String) -> Result<Option<Vec<u8>>, CoreFailure> {
        self.with(|v| Ok(v.get_blob(&id)?.map(|b| b.to_vec())))
    }

    pub fn delete_blob(&self, id: String) -> Result<(), CoreFailure> {
        self.with(|v| v.delete_blob(&id))
    }

    pub fn change_password(
        &self,
        new_password: Vec<u8>,
        kdf: KdfConfig,
    ) -> Result<(), CoreFailure> {
        let new_password = Zeroizing::new(new_password);
        self.with(|v| v.change_password(&new_password, kdf.into()))
    }

    /// Codigo de recuperacion nuevo (invalida el anterior). Mostrarlo una vez.
    pub fn reset_recovery(&self) -> Result<String, CoreFailure> {
        self.with(|v| Ok(v.reset_recovery()?.as_str().to_owned()))
    }

    pub fn remove_recovery(&self) -> Result<(), CoreFailure> {
        self.with(|v| v.remove_recovery())
    }

    pub fn has_recovery(&self) -> Result<bool, CoreFailure> {
        self.with(|v| Ok(v.header().has_recovery))
    }

    pub fn vault_id(&self) -> Result<String, CoreFailure> {
        self.with(|v| Ok(v.header().vault_id.clone()))
    }

    /// Envuelve la DEK con una llave nueva para `purpose` (SEC-013): la DEK no sale del nucleo.
    pub fn wrap_key(&self, purpose: WrapPurpose) -> Result<WrappedKey, CoreFailure> {
        self.with(|v| {
            let (wrapped, key) = v.wrap_key(purpose)?;
            Ok(WrappedKey {
                wrapped,
                key: key.to_vec(),
            })
        })
    }

    pub(crate) fn with_vault<T>(
        &self,
        f: impl FnOnce(&mut Vault) -> Result<T, CoreError>,
    ) -> Result<T, CoreFailure> {
        self.with(f)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::api::error::FailureCode;

    fn fast() -> KdfConfig {
        KdfConfig {
            memory_kib: 64,
            iterations: 1,
            parallelism: 1,
        }
    }

    fn code<T>(r: Result<T, CoreFailure>) -> Option<FailureCode> {
        r.err().map(|e| e.code)
    }

    #[test]
    fn reload_ve_lo_que_guardo_otra_instancia_y_no_acepta_otra_boveda() {
        let tmp = tempfile::tempdir().unwrap();
        let dir = tmp.path().to_string_lossy().into_owned();
        let app = vault_create(dir.clone(), b"maestra".to_vec(), fast())
            .unwrap()
            .vault;
        let actividad = vault_open(dir.clone(), b"maestra".to_vec()).unwrap();
        let nuevo = VaultRecord {
            id: "pk-1".into(),
            kind: "credential".into(),
            updated_at: 1,
            deleted: false,
            data: r#"{"title":"nueva"}"#.into(),
        };
        actividad.put(vec![nuevo]).unwrap();
        actividad
            .change_password(b"otra maestra".to_vec(), fast())
            .unwrap();
        assert!(app.get("pk-1".into()).unwrap().is_none());
        app.reload().unwrap();
        assert_eq!(app.get("pk-1".into()).unwrap().unwrap().kind, "credential");

        // Borrada y creada de nuevo: la clave ya no es la suya y se queda con lo que tenia.
        actividad.close();
        vault_wipe(dir.clone()).unwrap();
        assert_eq!(code(app.reload()), Some(FailureCode::NotFound));
        vault_create(dir, b"maestra".to_vec(), fast()).unwrap();
        assert_eq!(code(app.reload()), Some(FailureCode::WrongPassword));
        assert!(app.get("pk-1".into()).unwrap().is_some());
        app.close();
        assert!(app.reload().is_err());
    }

    /// SEC-015 por la API que llama Flutter: tras 5 fallos ni la maestra buena abre hasta que pase el plazo, y el
    /// plazo no lo decide Dart.
    #[test]
    fn vault_open_cuenta_los_fallos_y_bloquea() {
        let d = tempfile::tempdir().unwrap();
        let dir = d.path().to_string_lossy().into_owned();
        let created = vault_create(dir.clone(), b"buena".to_vec(), fast()).unwrap();
        created.vault.close();
        for i in 1..=4 {
            assert_eq!(
                code(vault_open(dir.clone(), b"mala".to_vec())),
                Some(FailureCode::WrongPassword)
            );
            let a = vault_attempts(dir.clone());
            assert_eq!(
                (a.failed, a.free_left, a.lockout_remaining_ms),
                (i, 4 - i, 0)
            );
        }
        assert_eq!(
            code(vault_open(dir.clone(), b"mala".to_vec())),
            Some(FailureCode::WrongPassword)
        );
        let a = vault_attempts(dir.clone());
        assert_eq!((a.failed, a.free_left), (5, 0));
        assert!(a.lockout_remaining_ms > 0 && a.lockout_remaining_ms <= 15_000);
        assert_eq!(
            code(vault_open(dir.clone(), b"buena".to_vec())),
            Some(FailureCode::LockedOut)
        );

        // Borrar la boveda borra la cuenta: la nueva abre a la primera.
        vault_wipe(dir.clone()).unwrap();
        assert_eq!(vault_attempts(dir.clone()).failed, 0);
        vault_create(dir.clone(), b"otra".to_vec(), fast())
            .unwrap()
            .vault
            .close();
        assert!(vault_open(dir.clone(), b"otra".to_vec()).unwrap().is_open());
    }

    /// SEC-007 por la API: la lista redactada no lleva el secreto, revelar si, y escribir lo redactado (ocultar,
    /// mover de carpeta) no lo borra.
    #[test]
    fn lo_redactado_no_lleva_secretos_y_no_los_borra() {
        let d = tempfile::tempdir().unwrap();
        let dir = d.path().to_string_lossy().into_owned();
        let v = vault_create(dir, b"m".to_vec(), fast()).unwrap().vault;
        let rec = |data: &str| VaultRecord {
            id: "c1".into(),
            kind: "credential".into(),
            updated_at: 1,
            deleted: false,
            data: data.into(),
        };
        v.put(vec![rec(
            r#"{"id":"c1","type":"password","title":"Banco","password":"S3cr3to-pass"}"#,
        )])
        .unwrap();

        let lista = v.list_redacted(Some("credential".into())).unwrap();
        assert_eq!(lista.len(), 1);
        assert!(!lista[0].data.contains("S3cr3to-pass"));
        assert!(!v
            .get_redacted("c1".into())
            .unwrap()
            .unwrap()
            .data
            .contains("S3cr3to-pass"));
        assert_eq!(
            v.secret("c1".into(), "password".into()).unwrap().as_deref(),
            Some("S3cr3to-pass")
        );
        assert_eq!(
            code(v.secret("c1".into(), "title".into())),
            Some(FailureCode::Corrupt)
        );

        // Ocultar con el registro redactado: la contrasena sigue.
        let mut data: serde_json::Value = serde_json::from_str(&lista[0].data).unwrap();
        data["isHidden"] = serde_json::json!(true);
        v.put(vec![rec(&data.to_string())]).unwrap();
        assert_eq!(
            v.secret("c1".into(), "password".into()).unwrap().as_deref(),
            Some("S3cr3to-pass")
        );
        let guardado = v.get("c1".into()).unwrap().unwrap().data;
        assert!(!guardado.contains(secrets::MARKER) && guardado.contains("\"isHidden\":true"));

        // Salud y HIBP sin la contrasena en Dart.
        let checks = v.password_checks().unwrap();
        assert_eq!(checks.len(), 1);
        assert_eq!(checks[0].strength, Some(PasswordStrength::Ok));
        let prefijo = v.hibp_prefix("c1".into()).unwrap().unwrap();
        assert_eq!(prefijo.len(), 5);
        assert_eq!(v.hibp_count("c1".into(), "nada:1".into()).unwrap(), 0);
        assert_eq!(v.hibp_prefix("nadie".into()).unwrap(), None);
    }

    /// El desbloqueo con el celular borra la cuenta (como en la v1); la biometria no.
    #[test]
    fn el_celular_borra_la_cuenta_y_la_biometria_no() {
        let d = tempfile::tempdir().unwrap();
        let dir = d.path().to_string_lossy().into_owned();
        let v = vault_create(dir.clone(), b"buena".to_vec(), fast())
            .unwrap()
            .vault;
        let bio = v.wrap_key(WrapPurpose::Biometric).unwrap();
        let duk = v.wrap_key(WrapPurpose::RemoteUnlock).unwrap();
        v.close();
        for _ in 0..2 {
            let _ = vault_open(dir.clone(), b"mala".to_vec());
        }
        vault_open_wrapped(dir.clone(), WrapPurpose::Biometric, bio.wrapped, bio.key)
            .unwrap()
            .close();
        assert_eq!(vault_attempts(dir.clone()).failed, 2);
        vault_open_wrapped(dir.clone(), WrapPurpose::RemoteUnlock, duk.wrapped, duk.key)
            .unwrap()
            .close();
        assert_eq!(vault_attempts(dir.clone()).failed, 0);
    }
}
