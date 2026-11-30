//! Respaldo `.skvault` para Flutter (NUC-7): el contenido se arma, se cifra, se descifra y se importa aqui; a Dart
//! solo salen los bytes cifrados, una vista previa (tipo, carpeta y si ya existe) y los conteos.
//!
//! Argon2id corre fuera del candado de la boveda: exportar o abrir un respaldo no bloquea las demas llamadas.

use std::sync::Mutex;

use flutter_rust_bridge::frb;
use zeroize::Zeroizing;

use crate::api::error::CoreFailure;
use crate::api::vault::VaultHandle;
use crate::backup::{self as b, Contents, Mode};
use crate::crypto::KdfParams;

/// Que entra en el respaldo. `credential_ids` manda (y se lleva sus carpetas y ancestros); si no, `types` y
/// `folder_ids` filtran (`None` = todo; `__no_folder__` = sin carpeta).
#[derive(Debug, Clone)]
pub struct BackupFilter {
    pub credential_ids: Option<Vec<String>>,
    pub types: Option<Vec<String>>,
    pub folder_ids: Option<Vec<String>>,
}

/// Credenciales de un tipo (`password`, `totp`...).
#[derive(Debug, Clone)]
pub struct BackupTypeCount {
    pub credential_type: String,
    pub count: u32,
}

/// Respaldo cifrado listo para guardar, y lo que lleva.
#[derive(Debug, Clone)]
pub struct BackupExport {
    pub bytes: Vec<u8>,
    pub credentials: u32,
    pub folders: u32,
    pub by_type: Vec<BackupTypeCount>,
}

/// Formato del archivo leido.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum BackupFileFormat {
    /// SKVE3, el de la v2.
    Current,
    /// SKVE2, el de la v1.x.
    Skve2,
    /// SKVE1, cifrado con la clave de la v1.
    Skve1,
    /// VGVAULT1, cifrado con la clave de la v1 (marzo de 2026).
    VgVault1,
    /// CSV de otro gestor (NUC-10).
    Csv,
    /// Texto con enlaces `otpauth://` (NUC-10).
    Otpauth,
}

/// Una credencial del respaldo, sin nada secreto: para elegir que importar.
#[derive(Debug, Clone)]
pub struct BackupEntry {
    pub credential_type: String,
    pub folder_id: Option<String>,
    /// Ya hay una con el mismo id, o con el mismo titulo y usuario.
    pub duplicate: bool,
}

/// Una carpeta del respaldo.
#[derive(Debug, Clone)]
pub struct BackupFolder {
    pub id: String,
    pub name: String,
    pub parent_id: Option<String>,
}

/// Respaldo descifrado que vive en el nucleo. `close` lo pone a cero (tambien al soltarlo).
#[frb(opaque)]
pub struct OpenedBackup {
    inner: Mutex<Option<Contents>>,
}

impl OpenedBackup {
    /// Pone a cero lo descifrado.
    pub fn close(&self) {
        if let Ok(mut g) = self.inner.lock() {
            *g = None;
        }
    }
}

/// El respaldo abierto y su vista previa.
#[frb(non_opaque)]
pub struct BackupOpened {
    pub backup: OpenedBackup,
    pub format: BackupFileFormat,
    pub entries: Vec<BackupEntry>,
    pub folders: Vec<BackupFolder>,
    /// Entradas que no se entendieron y no se importaran.
    pub skipped: u32,
}

/// Combinar con lo que hay o reemplazarlo.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum BackupImportMode {
    Merge,
    Replace,
}

/// Lo que se importo.
#[derive(Debug, Clone)]
pub struct BackupImportResult {
    pub credentials: u32,
    pub folders: u32,
    pub by_type: Vec<BackupTypeCount>,
}

fn counts(s: &b::Summary) -> Vec<BackupTypeCount> {
    s.by_type
        .iter()
        .map(|(t, n)| BackupTypeCount {
            credential_type: t.clone(),
            count: *n,
        })
        .collect()
}

/// Exporta a un SKVE3 cifrado con `password` (`utf8.encode` de lo tecleado; Argon2id 64 MiB, 3, 4).
pub fn backup_export(
    vault: &VaultHandle,
    password: Vec<u8>,
    filter: BackupFilter,
    now_ms: i64,
) -> Result<BackupExport, CoreFailure> {
    let password = Zeroizing::new(password);
    let f = b::Filter {
        credential_ids: filter.credential_ids,
        types: filter.types,
        folder_ids: filter.folder_ids,
    };
    let (contents, s) = vault.with_vault(|v| b::build_contents(v, &f, now_ms))?;
    let bytes = b::seal(contents.as_bytes(), &password, KdfParams::VAULT)?;
    Ok(BackupExport {
        bytes,
        credentials: s.credentials,
        folders: s.folders,
        by_type: counts(&s),
    })
}

/// Abre un respaldo (cualquiera de los cuatro formatos) y da su vista previa contra la boveda abierta.
/// `local_offset_minutes` = `DateTime.now().timeZoneOffset.inMinutes` (fechas sin zona de los formatos viejos).
pub fn backup_open(
    vault: &VaultHandle,
    bytes: Vec<u8>,
    password: Vec<u8>,
    local_offset_minutes: i32,
) -> Result<BackupOpened, CoreFailure> {
    let password = Zeroizing::new(password);
    let format = b::parse_header(&bytes)?.format;
    let legacy = match format {
        b::BackupFormat::Skve1 | b::BackupFormat::VgVault1 => {
            vault.with_vault(|v| Ok(v.legacy_v1_key()))?
        }
        _ => None,
    };
    let contents = b::open(
        &bytes,
        &password,
        legacy.as_ref().map(|k| k.as_slice()),
        local_offset_minutes,
    )?;
    preview(vault, contents)
}

/// De donde viene un archivo de otro gestor.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ImportSource {
    /// CSV de Chrome, Bitwarden, Firefox o el generico.
    Csv,
    /// Texto con uno o mas enlaces `otpauth://`.
    Otpauth,
}

/// Abre un archivo de otro gestor (NUC-10) como un respaldo: misma vista previa y mismo [`backup_import`]; sus
/// credenciales no salen del nucleo. Archivo de mas de 16 MiB: `Corrupt` (`TooLarge`); CSV que no es UTF-8 o sin
/// cabecera: `Corrupt`; solo un `otpauth-migration://`: `Unsupported`.
pub fn import_open(
    vault: &VaultHandle,
    bytes: Vec<u8>,
    source: ImportSource,
    now_ms: i64,
) -> Result<BackupOpened, CoreFailure> {
    let bytes = Zeroizing::new(bytes);
    let contents = match source {
        ImportSource::Csv => crate::importer::csv(&bytes, now_ms)?,
        ImportSource::Otpauth => crate::importer::otpauth(&bytes, now_ms)?,
    };
    preview(vault, contents)
}

/// La vista previa de lo abierto contra la boveda (duplicados por id o por titulo y usuario).
fn preview(vault: &VaultHandle, contents: Contents) -> Result<BackupOpened, CoreFailure> {
    let (ids, keys) = vault.with_vault(|v| Ok(b::existing_keys(v)))?;
    let entries = contents
        .credentials
        .iter()
        .map(|c| BackupEntry {
            credential_type: c.credential_type.clone(),
            folder_id: c.folder_id.clone(),
            duplicate: ids.contains(&c.id) || keys.contains(&c.dup_key),
        })
        .collect();
    let folders = contents
        .folders
        .iter()
        .map(|f| BackupFolder {
            id: f.id.clone(),
            name: f.name.clone(),
            parent_id: f.parent_id.clone(),
        })
        .collect();
    Ok(BackupOpened {
        format: match contents.format {
            b::BackupFormat::V3 => BackupFileFormat::Current,
            b::BackupFormat::Skve2 => BackupFileFormat::Skve2,
            b::BackupFormat::Skve1 => BackupFileFormat::Skve1,
            b::BackupFormat::VgVault1 => BackupFileFormat::VgVault1,
            b::BackupFormat::Csv => BackupFileFormat::Csv,
            b::BackupFormat::Otpauth => BackupFileFormat::Otpauth,
        },
        skipped: contents.skipped,
        entries,
        folders,
        backup: OpenedBackup {
            inner: Mutex::new(Some(contents)),
        },
    })
}

/// Importa de `backup` las credenciales de `types` en `folder_ids` (y esas carpetas), en una transaccion.
pub fn backup_import(
    vault: &VaultHandle,
    backup: &OpenedBackup,
    mode: BackupImportMode,
    types: Vec<String>,
    folder_ids: Vec<String>,
    now_ms: i64,
) -> Result<BackupImportResult, CoreFailure> {
    let g = backup.inner.lock().map_err(|_| CoreFailure::closed())?;
    let contents = g.as_ref().ok_or_else(CoreFailure::closed)?;
    let mode = match mode {
        BackupImportMode::Merge => Mode::Merge,
        BackupImportMode::Replace => Mode::Replace,
    };
    let s = vault.with_vault(|v| b::import(v, contents, mode, &types, &folder_ids, now_ms))?;
    Ok(BackupImportResult {
        credentials: s.credentials,
        folders: s.folders,
        by_type: counts(&s),
    })
}
