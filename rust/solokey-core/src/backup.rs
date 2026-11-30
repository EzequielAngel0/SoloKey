//! Respaldo `.skvault` (NUC-7): escribirlo desde la boveda y leerlo hacia ella sin que el JSON pase por Dart.
//!
//! Formatos que se leen (el primero es el unico que se escribe):
//!
//! | Magia (8 bytes) | Despues | Clave |
//! |---|---|---|
//! | `SKVE3\0\0\0` | KDF (1 = Argon2id), memoria KiB, pasadas, hilos (u32 LE), sal(32), blob | Argon2id de la contrasena del respaldo, con los parametros de la cabecera ACOTADOS (como SEC-012); la cabecera entera va de AAD |
//! | `SKVE2\0\0\0` | sal(32), blob | Argon2id 64 MiB, 3, 2 de la contrasena (v1.x) |
//! | `SKVE1\0\0\0` y `VGVAULT1` | blob | La clave de la boveda v1 (marzo y abril de 2026): solo en una boveda migrada de ella |
//!
//! Blob = `nonce(12) || ct || tag(16)` de AES-256-GCM. El contenido es JSON `{credentials, folders}`: en SKVE3 cada
//! objeto ya tiene la forma del registro de la boveda (fechas en ms); en los viejos es el `toJson` de Dart (fechas
//! ISO-8601 en hora local, sin zona), que se convierte aqui.

use std::collections::{BTreeMap, BTreeSet, HashSet};

use serde::Deserialize;
use serde_json::{Map, Value};
use zeroize::Zeroizing;

use crate::crypto::{self, KdfParams, SecretKey, NONCE_LEN, SALT_LEN, TAG_LEN};
use crate::error::CoreError;
use crate::vault::{Record, Vault};

/// Magia del formato actual.
pub const MAGIC_V3: &[u8; 8] = b"SKVE3\0\0\0";
/// Magia de la v1.x (sal propia, Argon2id fijo).
pub const MAGIC_V2: &[u8; 8] = b"SKVE2\0\0\0";
/// Magia vieja, cifrada con la clave de la boveda v1.
pub const MAGIC_V1: &[u8; 8] = b"SKVE1\0\0\0";
/// Magia de marzo de 2026 (VaultGuard), cifrada con la clave de la boveda v1.
pub const MAGIC_VG: &[u8; 8] = b"VGVAULT1";
/// Identificador de Argon2id en la cabecera SKVE3.
pub const KDF_ARGON2ID: u8 = 1;
/// Largo de la cabecera SKVE3: magia, KDF, tres u32 y la sal.
pub const HEADER_V3_LEN: usize = 8 + 1 + 12 + SALT_LEN;
/// Tamano maximo de un respaldo, en bytes (lo que llega de fuera no decide cuanta memoria se gasta).
pub const MAX_BYTES: usize = 64 * 1024 * 1024;
/// Argon2id fijo de SKVE2.
pub const KDF_SKVE2: KdfParams = KdfParams {
    memory_kib: 65_536,
    iterations: 3,
    parallelism: 2,
};
/// Piso para la cabecera SKVE3: la memoria y las pasadas de la v1; el techo es [`KdfParams::MAX`]. Las pruebas
/// unitarias usan uno barato; las de `tests/` y el fuzz ven el real.
#[cfg(not(test))]
pub const KDF_MIN: KdfParams = KdfParams {
    memory_kib: 65_536,
    iterations: 3,
    parallelism: 1,
};
#[cfg(test)]
pub const KDF_MIN: KdfParams = KdfParams {
    memory_kib: 64,
    iterations: 1,
    parallelism: 1,
};
/// Clave de "sin carpeta" en los filtros (la misma que usa Dart, `kNoFolderFilterId`).
pub const NO_FOLDER: &str = "__no_folder__";
/// Version del contenido de SKVE3.
pub const CONTENT_VERSION: i64 = 3;
/// Versiones del historial que se guardan por credencial (como el repositorio de Dart).
pub const HISTORY_KEEP: usize = 10;
/// Tipos de credencial que entiende la app.
pub const CREDENTIAL_TYPES: [&str; 6] = [
    "password",
    "apiKey",
    "secureNote",
    "totp",
    "passkey",
    "sshKey",
];
/// Largo maximo de un id que entra de un respaldo.
const MAX_ID: usize = 200;

/// Que formato tenia el archivo.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum BackupFormat {
    V3,
    Skve2,
    Skve1,
    VgVault1,
    /// CSV de otro gestor (NUC-10, `importer.rs`).
    Csv,
    /// Texto con enlaces `otpauth://` (NUC-10).
    Otpauth,
}

/// Cabecera leida, sin cripto (lo que prueba el fuzz).
#[derive(Debug, PartialEq, Eq)]
pub struct Header<'a> {
    pub format: BackupFormat,
    /// Solo en SKVE3 (ya acotado) y SKVE2 (el fijo).
    pub kdf: Option<KdfParams>,
    pub salt: &'a [u8],
    /// Datos asociados del blob (la cabecera entera en SKVE3; nada en los viejos).
    pub aad: &'a [u8],
    pub blob: &'a [u8],
}

fn u32_le(b: &[u8]) -> u32 {
    u32::from_le_bytes([b[0], b[1], b[2], b[3]])
}

/// Lee la cabecera. `TooLarge` si pasa de [`MAX_BYTES`], `Format` si no es un respaldo o sus parametros de KDF
/// salen del rango, `BlobTooShort` si no cabe ni el nonce y la etiqueta.
pub fn parse_header(bytes: &[u8]) -> Result<Header<'_>, CoreError> {
    if bytes.len() > MAX_BYTES {
        return Err(CoreError::TooLarge);
    }
    if bytes.len() < 8 {
        return Err(CoreError::Format);
    }
    let magic = &bytes[..8];
    let h = if magic == MAGIC_V3 {
        if bytes.len() < HEADER_V3_LEN || bytes[8] != KDF_ARGON2ID {
            return Err(CoreError::Format);
        }
        let kdf = KdfParams {
            memory_kib: u32_le(&bytes[9..13]),
            iterations: u32_le(&bytes[13..17]),
            parallelism: u32_le(&bytes[17..21]),
        };
        // Una cabecera alterada no decide cuanta memoria o tiempo gasta abrir, ni abarata la fuerza bruta.
        kdf.check(KDF_MIN).map_err(|_| CoreError::Format)?;
        Header {
            format: BackupFormat::V3,
            kdf: Some(kdf),
            salt: &bytes[21..HEADER_V3_LEN],
            aad: &bytes[..HEADER_V3_LEN],
            blob: &bytes[HEADER_V3_LEN..],
        }
    } else if magic == MAGIC_V2 {
        if bytes.len() < 8 + SALT_LEN {
            return Err(CoreError::Format);
        }
        Header {
            format: BackupFormat::Skve2,
            kdf: Some(KDF_SKVE2),
            salt: &bytes[8..8 + SALT_LEN],
            aad: &[],
            blob: &bytes[8 + SALT_LEN..],
        }
    } else if magic == MAGIC_V1 || magic == MAGIC_VG {
        Header {
            format: if magic == MAGIC_V1 {
                BackupFormat::Skve1
            } else {
                BackupFormat::VgVault1
            },
            kdf: None,
            salt: &[],
            aad: &[],
            blob: &bytes[8..],
        }
    } else {
        return Err(CoreError::Format);
    };
    if h.blob.len() < NONCE_LEN + TAG_LEN {
        return Err(CoreError::BlobTooShort);
    }
    Ok(h)
}

/// Una credencial del respaldo, ya con la forma del registro de la boveda.
pub struct CredentialItem {
    pub id: String,
    pub credential_type: String,
    /// La carpeta (`categoryId`).
    pub folder_id: Option<String>,
    /// SHA-256 de "titulo usuario" normalizados: para avisar de duplicados sin guardar el texto.
    pub dup_key: [u8; 32],
    /// El JSON del registro.
    pub data: Zeroizing<String>,
    /// El JSON del payload (usuario, contrasena, notas...) para la foto del historial.
    pub payload: Zeroizing<String>,
}

/// Una carpeta del respaldo, con la forma del registro.
pub struct FolderItem {
    pub id: String,
    pub name: String,
    pub parent_id: Option<String>,
    pub data: Zeroizing<String>,
}

/// Lo que traia un respaldo, descifrado. Vive en el nucleo; a Dart solo sale la vista previa.
pub struct Contents {
    pub format: BackupFormat,
    pub credentials: Vec<CredentialItem>,
    pub folders: Vec<FolderItem>,
    /// Entradas que no se entendieron y se dejaron fuera.
    pub skipped: u32,
}

/// Descifra un respaldo. `legacy_key` es la clave de la v1 (solo para SKVE1 y VGVAULT1); `local_offset_minutes`,
/// la zona del equipo, para las fechas sin zona de los formatos viejos.
///
/// Contrasena incorrecta (o archivo alterado) en SKVE3 y SKVE2: `WrongPassword`. SKVE1 y VGVAULT1 sin la clave de
/// la v1 o con otra: `LegacyBackup`.
pub fn open(
    bytes: &[u8],
    password: &[u8],
    legacy_key: Option<&[u8]>,
    local_offset_minutes: i32,
) -> Result<Contents, CoreError> {
    let h = parse_header(bytes)?;
    let pt = match h.format {
        BackupFormat::V3 | BackupFormat::Skve2 => {
            let kdf = h.kdf.ok_or(CoreError::Format)?;
            let key = crypto::derive_key(password, h.salt, kdf)?;
            crypto::decrypt_with_aad(h.blob, key.as_ref(), h.aad)
                .map_err(|_| CoreError::WrongPassword)?
        }
        BackupFormat::Skve1 | BackupFormat::VgVault1 => {
            let key = legacy_key.ok_or(CoreError::LegacyBackup)?;
            crypto::decrypt(h.blob, key).map_err(|_| CoreError::LegacyBackup)?
        }
        BackupFormat::Csv | BackupFormat::Otpauth => return Err(CoreError::Format),
    };
    parse_contents(&pt, h.format, local_offset_minutes)
}

/// Convierte el JSON descifrado. Publica para el fuzz.
pub fn parse_contents(
    plaintext: &[u8],
    format: BackupFormat,
    local_offset_minutes: i32,
) -> Result<Contents, CoreError> {
    let root: Value = serde_json::from_slice(plaintext).map_err(|_| CoreError::Format)?;
    let Value::Object(root) = root else {
        return Err(CoreError::Format);
    };
    if format == BackupFormat::V3
        && root.get("formato").and_then(Value::as_i64) != Some(CONTENT_VERSION)
    {
        return Err(CoreError::Format);
    }
    let list = |k: &str| -> Result<&Vec<Value>, CoreError> {
        match root.get(k) {
            Some(Value::Array(a)) => Ok(a),
            _ => Err(CoreError::Format),
        }
    };
    let offset_ms = i64::from(local_offset_minutes) * 60_000;
    let mut out = Contents {
        format,
        credentials: Vec::new(),
        folders: Vec::new(),
        skipped: 0,
    };
    let mut seen = BTreeSet::new();
    for v in list("credentials")? {
        match credential(v, offset_ms) {
            Some(c) if seen.insert(c.id.clone()) => out.credentials.push(c),
            _ => out.skipped += 1,
        }
    }
    // VGVAULT1 siempre traia carpetas, pero un respaldo sin ellas sigue siendo valido.
    let empty = Vec::new();
    let folders = match root.get("folders") {
        None => &empty,
        Some(_) => list("folders")?,
    };
    for v in folders {
        match folder(v, offset_ms) {
            Some(f) if seen.insert(f.id.clone()) => out.folders.push(f),
            _ => out.skipped += 1,
        }
    }
    Ok(out)
}

/// Un id que puede entrar: no vacio, acotado y sin el `_` de los registros internos.
fn valid_id(v: Option<&Value>) -> Option<String> {
    let s = v?.as_str()?;
    (!s.is_empty() && s.len() <= MAX_ID && !s.starts_with('_')).then(|| s.to_owned())
}

/// Copia `k` si es del tipo esperado (o nulo / ausente: entonces nulo). `None` si es de otro tipo.
fn copy(
    m: &Map<String, Value>,
    out: &mut Map<String, Value>,
    k: &str,
    ok: fn(&Value) -> bool,
) -> Option<()> {
    let v = m.get(k).cloned().unwrap_or(Value::Null);
    if !v.is_null() && !ok(&v) {
        return None;
    }
    out.insert(k.into(), v);
    Some(())
}

fn is_str(v: &Value) -> bool {
    v.is_string()
}
fn is_bool(v: &Value) -> bool {
    v.is_boolean()
}
fn is_int(v: &Value) -> bool {
    v.is_i64()
}

/// Fecha en ms: un entero tal cual, o un texto ISO-8601. `None` si no se entiende.
fn date(v: Option<&Value>, offset_ms: i64) -> Option<i64> {
    match v? {
        Value::Number(n) => n.as_i64(),
        Value::String(s) => parse_iso8601(s, offset_ms),
        _ => None,
    }
}

fn custom_fields_ok(v: &Value) -> bool {
    v.as_array().is_some_and(|a| {
        a.iter().all(|f| {
            f.get("label").is_some_and(Value::is_string)
                && f.get("value").is_some_and(Value::is_string)
                && f.get("isSecret")
                    .is_none_or(|b| b.is_boolean() || b.is_null())
        })
    })
}

fn passkey_ok(v: &Value) -> bool {
    v.get("rpId").is_some_and(Value::is_string)
        && v.get("credentialId").is_some_and(Value::is_string)
}

fn ssh_ok(v: &Value) -> bool {
    v.get("privateKey").is_some_and(Value::is_string)
        && v.get("publicKey").is_some_and(Value::is_string)
}

/// Claves del payload de una credencial (las que tambien van a la foto del historial).
const PAYLOAD_KEYS: [&str; 7] = [
    "username",
    "password",
    "website",
    "notes",
    "customFields",
    "passkeyMetadata",
    "sshKeyMetadata",
];

fn payload_check(k: &str) -> fn(&Value) -> bool {
    match k {
        "customFields" => custom_fields_ok,
        "passkeyMetadata" => passkey_ok,
        "sshKeyMetadata" => ssh_ok,
        _ => is_str,
    }
}

/// Normaliza una credencial a la forma del registro (`CredentialDto.toRecord` de Dart). `None` si no sirve.
pub(crate) fn credential(v: &Value, offset_ms: i64) -> Option<CredentialItem> {
    let m = v.as_object()?;
    let id = valid_id(m.get("id"))?;
    let t = m.get("type")?.as_str()?;
    if !CREDENTIAL_TYPES.contains(&t) {
        return None;
    }
    let created = date(m.get("createdAt"), offset_ms)?;
    let updated = date(m.get("updatedAt"), offset_ms)?;
    let prompted = match m.get("lastRotationPromptedAt") {
        None | Some(Value::Null) => Value::Null,
        v => Value::from(date(v, offset_ms)?),
    };

    let mut payload = Map::new();
    for k in PAYLOAD_KEYS {
        copy(m, &mut payload, k, payload_check(k))?;
    }
    if payload["customFields"].is_null() {
        payload.insert("customFields".into(), Value::Array(Vec::new()));
    }

    let mut out = payload.clone();
    out.insert("id".into(), Value::String(id.clone()));
    out.insert("type".into(), Value::String(t.to_owned()));
    let title = m
        .get("title")
        .cloned()
        .unwrap_or(Value::String(String::new()));
    if !title.is_string() {
        return None;
    }
    out.insert("title".into(), title);
    copy(m, &mut out, "categoryId", is_str)?;
    copy(m, &mut out, "folderId", is_str)?;
    for k in ["isFavorite", "isDoubleEncrypted", "isHidden"] {
        copy(m, &mut out, k, is_bool)?;
        if out[k].is_null() {
            out.insert(k.into(), Value::Bool(false));
        }
    }
    copy(m, &mut out, "sortOrder", is_int)?;
    if out["sortOrder"].is_null() {
        out.insert("sortOrder".into(), Value::from(0));
    }
    out.insert("createdAt".into(), Value::from(created));
    out.insert("updatedAt".into(), Value::from(updated));
    copy(m, &mut out, "rotationInterval", is_str)?;
    if out["rotationInterval"].is_null() {
        out.insert("rotationInterval".into(), Value::String("none".into()));
    }
    copy(m, &mut out, "customRotationDays", is_int)?;
    out.insert("lastRotationPromptedAt".into(), prompted);

    let folder_id = out["categoryId"].as_str().map(str::to_owned);
    let dup_key = dup_key(
        out["title"].as_str().unwrap_or(""),
        out["username"].as_str().unwrap_or(""),
    );
    Some(CredentialItem {
        id,
        credential_type: t.to_owned(),
        folder_id,
        dup_key,
        data: Zeroizing::new(serde_json::to_string(&Value::Object(out)).ok()?),
        payload: Zeroizing::new(serde_json::to_string(&Value::Object(payload)).ok()?),
    })
}

/// Normaliza una carpeta a la forma del registro (`FolderRepositoryImpl._to`). `None` si no sirve.
fn folder(v: &Value, offset_ms: i64) -> Option<FolderItem> {
    let m = v.as_object()?;
    let id = valid_id(m.get("id"))?;
    let name = m.get("name")?.as_str()?.to_owned();
    let parent = match m.get("parentId") {
        None | Some(Value::Null) => None,
        Some(Value::String(s)) => Some(s.clone()),
        _ => return None,
    };
    let created = date(m.get("createdAt"), offset_ms)?;
    let mut out = Map::new();
    out.insert("id".into(), Value::String(id.clone()));
    out.insert(
        "parentId".into(),
        parent.clone().map(Value::String).unwrap_or(Value::Null),
    );
    out.insert("name".into(), Value::String(name.clone()));
    copy(m, &mut out, "icon", is_str)?;
    copy(m, &mut out, "colorHex", is_str)?;
    copy(m, &mut out, "isFavorite", is_bool)?;
    if out["isFavorite"].is_null() {
        out.insert("isFavorite".into(), Value::Bool(false));
    }
    out.insert("createdAt".into(), Value::from(created));
    Some(FolderItem {
        id,
        name,
        parent_id: parent,
        data: Zeroizing::new(serde_json::to_string(&Value::Object(out)).ok()?),
    })
}

/// Hash de "titulo usuario" recortados y en minusculas (lo mismo que comparaba Dart).
pub fn dup_key(title: &str, username: &str) -> [u8; 32] {
    let s = Zeroizing::new(format!(
        "{} {}",
        title.trim().to_lowercase(),
        username.trim().to_lowercase()
    ));
    crypto::sha256(s.as_bytes())
}

// ── Fechas ────────────────────────────────────────────────────────────────────────────────────────────────────

/// Dias desde 1970-01-01 (calendario gregoriano proleptico; algoritmo de H. Hinnant).
fn days_from_civil(y: i64, m: i64, d: i64) -> i64 {
    let y = if m <= 2 { y - 1 } else { y };
    let era = if y >= 0 { y } else { y - 399 } / 400;
    let yoe = y - era * 400;
    let mp = (m + 9) % 12;
    let doy = (153 * mp + 2) / 5 + d - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    era * 146_097 + doe - 719_468
}

fn days_in_month(y: i64, m: i64) -> i64 {
    match m {
        1 | 3 | 5 | 7 | 8 | 10 | 12 => 31,
        4 | 6 | 9 | 11 => 30,
        _ if (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 => 29,
        _ => 28,
    }
}

/// Lee lo que escribe `DateTime.toIso8601String()` de Dart (y lo que acepta `DateTime.parse`):
/// `[+-]AAAA[AA]-MM-DD[(T| )HH:MM[:SS[(.|,)fraccion]]][Z|+-HH[:]MM]`. Sin zona es hora local del equipo
/// (`offset_ms` = su desfase con UTC). Devuelve ms desde epoch (UTC); `None` si no se entiende.
pub fn parse_iso8601(s: &str, offset_ms: i64) -> Option<i64> {
    let b = s.as_bytes();
    if b.len() > 64 {
        return None;
    }
    let mut i = 0;
    let num = |i: &mut usize, min: usize, max: usize| -> Option<i64> {
        let start = *i;
        while *i < b.len() && *i - start < max && b[*i].is_ascii_digit() {
            *i += 1;
        }
        if *i - start < min {
            return None;
        }
        std::str::from_utf8(&b[start..*i]).ok()?.parse().ok()
    };
    let expect =
        |i: &mut usize, c: u8| -> Option<()> { (*i < b.len() && b[*i] == c).then(|| *i += 1) };
    let sign = match b.first() {
        Some(b'+') => {
            i += 1;
            1
        }
        Some(b'-') => {
            i += 1;
            -1
        }
        _ => 1,
    };
    let year = sign * num(&mut i, 4, 6)?;
    expect(&mut i, b'-')?;
    let month = num(&mut i, 2, 2)?;
    expect(&mut i, b'-')?;
    let day = num(&mut i, 2, 2)?;
    if !(1..=12).contains(&month) || day < 1 || day > days_in_month(year, month) {
        return None;
    }
    let (mut hour, mut minute, mut second, mut millis) = (0, 0, 0, 0);
    let mut zone: Option<i64> = None;
    if i < b.len() {
        if b[i] != b'T' && b[i] != b't' && b[i] != b' ' {
            return None;
        }
        i += 1;
        hour = num(&mut i, 2, 2)?;
        expect(&mut i, b':')?;
        minute = num(&mut i, 2, 2)?;
        if i < b.len() && b[i] == b':' {
            i += 1;
            second = num(&mut i, 2, 2)?;
            if i < b.len() && (b[i] == b'.' || b[i] == b',') {
                i += 1;
                let start = i;
                while i < b.len() && b[i].is_ascii_digit() {
                    i += 1;
                }
                let digits = &b[start..i];
                if digits.is_empty() || digits.len() > 9 {
                    return None;
                }
                for k in 0..3 {
                    millis = millis * 10 + digits.get(k).map_or(0, |d| i64::from(d - b'0'));
                }
            }
        }
        if hour > 23 || minute > 59 || second > 59 {
            return None;
        }
        if i < b.len() {
            match b[i] {
                b'Z' | b'z' => {
                    i += 1;
                    zone = Some(0);
                }
                c @ (b'+' | b'-') => {
                    i += 1;
                    let zh = num(&mut i, 2, 2)?;
                    if i < b.len() && b[i] == b':' {
                        i += 1;
                    }
                    let zm = num(&mut i, 2, 2)?;
                    if zh > 23 || zm > 59 {
                        return None;
                    }
                    let z = (zh * 60 + zm) * 60_000;
                    zone = Some(if c == b'+' { z } else { -z });
                }
                _ => return None,
            }
        }
        if i != b.len() {
            return None;
        }
    }
    let local = days_from_civil(year, month, day) * 86_400_000
        + ((hour * 60 + minute) * 60 + second) * 1000
        + millis;
    Some(local - zone.unwrap_or(offset_ms))
}

// ── Exportar ──────────────────────────────────────────────────────────────────────────────────────────────────

/// Que entra en un respaldo. `credential_ids` manda sobre lo demas (y se lleva las carpetas que las contienen).
#[derive(Debug, Clone, Default)]
pub struct Filter {
    pub credential_ids: Option<Vec<String>>,
    pub types: Option<Vec<String>>,
    /// Carpetas (y [`NO_FOLDER`] para las credenciales sin carpeta).
    pub folder_ids: Option<Vec<String>>,
}

/// Conteo de lo exportado o importado.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Summary {
    pub credentials: u32,
    pub folders: u32,
    /// Credenciales por tipo, en orden de tipo.
    pub by_type: BTreeMap<String, u32>,
}

#[derive(Deserialize)]
struct CredMeta<'a> {
    #[serde(rename = "type", borrow, default)]
    credential_type: Option<std::borrow::Cow<'a, str>>,
    #[serde(rename = "categoryId", borrow, default)]
    category_id: Option<std::borrow::Cow<'a, str>>,
}

#[derive(Deserialize)]
struct FolderMeta<'a> {
    #[serde(rename = "parentId", borrow, default)]
    parent_id: Option<std::borrow::Cow<'a, str>>,
}

/// Arma el contenido en claro del respaldo desde la boveda abierta, sin copiar el JSON fuera de `Zeroizing`.
pub fn build_contents(
    vault: &Vault,
    filter: &Filter,
    now_ms: i64,
) -> Result<(Zeroizing<String>, Summary), CoreError> {
    let folders: Vec<(&str, &str, Option<String>)> = vault
        .live("folder")
        .map(|(id, data)| {
            let m: FolderMeta = serde_json::from_str(data).map_err(|_| CoreError::Format)?;
            Ok((id, data, m.parent_id.map(|p| p.into_owned())))
        })
        .collect::<Result<_, CoreError>>()?;
    let mut creds = Vec::new();
    for (id, data) in vault.live("credential") {
        let m: CredMeta = serde_json::from_str(data).map_err(|_| CoreError::Format)?;
        let t = m
            .credential_type
            .map(|t| t.into_owned())
            .unwrap_or_default();
        let folder = m.category_id.map(|c| c.into_owned());
        let keep = match &filter.credential_ids {
            Some(ids) => ids.iter().any(|x| x == id),
            None => {
                filter.types.as_ref().is_none_or(|ts| ts.contains(&t))
                    && filter.folder_ids.as_ref().is_none_or(|fs| {
                        fs.iter()
                            .any(|f| f == folder.as_deref().unwrap_or(NO_FOLDER))
                    })
            }
        };
        if keep {
            creds.push((data, t, folder));
        }
    }
    let keep_folders: HashSet<&str> = match (&filter.credential_ids, &filter.folder_ids) {
        // Por credencial: sus carpetas y los ancestros, para que se importen en su sitio.
        (Some(_), _) => {
            let parent: BTreeMap<&str, Option<&str>> = folders
                .iter()
                .map(|(id, _, p)| (*id, p.as_deref()))
                .collect();
            let mut keep = HashSet::new();
            for (_, _, f) in &creds {
                let mut cur = f.as_deref();
                while let Some(id) = cur {
                    if !parent.contains_key(id) || !keep.insert(id) {
                        break;
                    }
                    cur = parent[id];
                }
            }
            keep
        }
        (None, Some(fs)) => folders
            .iter()
            .map(|(id, _, _)| *id)
            .filter(|id| fs.iter().any(|f| f == id))
            .collect(),
        (None, None) => folders.iter().map(|(id, _, _)| *id).collect(),
    };

    let mut s = Summary::default();
    let mut out = Zeroizing::new(String::with_capacity(
        64 + creds.iter().map(|(d, _, _)| d.len() + 1).sum::<usize>(),
    ));
    out.push_str(&format!(
        "{{\"formato\":{CONTENT_VERSION},\"exportedAt\":{now_ms},\"credentials\":["
    ));
    for (i, (data, t, _)) in creds.iter().enumerate() {
        if i > 0 {
            out.push(',');
        }
        out.push_str(data);
        s.credentials += 1;
        *s.by_type.entry(t.clone()).or_default() += 1;
    }
    out.push_str("],\"folders\":[");
    let mut first = true;
    for (id, data, _) in &folders {
        if keep_folders.contains(id) {
            if !first {
                out.push(',');
            }
            first = false;
            out.push_str(data);
            s.folders += 1;
        }
    }
    out.push_str("]}");
    Ok((out, s))
}

/// Cifra el contenido en un SKVE3 con la contrasena del respaldo (UTF-8) y `kdf` (acotado).
pub fn seal(contents: &[u8], password: &[u8], kdf: KdfParams) -> Result<Vec<u8>, CoreError> {
    if password.is_empty() {
        return Err(CoreError::EmptyPassword);
    }
    kdf.check(KDF_MIN)?;
    if contents.len() + HEADER_V3_LEN + NONCE_LEN + TAG_LEN > MAX_BYTES {
        return Err(CoreError::TooLarge);
    }
    let salt = crypto::generate_salt();
    let mut header = Vec::with_capacity(HEADER_V3_LEN);
    header.extend_from_slice(MAGIC_V3);
    header.push(KDF_ARGON2ID);
    header.extend_from_slice(&kdf.memory_kib.to_le_bytes());
    header.extend_from_slice(&kdf.iterations.to_le_bytes());
    header.extend_from_slice(&kdf.parallelism.to_le_bytes());
    header.extend_from_slice(&salt);
    let key: SecretKey = crypto::derive_key(password, &salt, kdf)?;
    let blob = crypto::encrypt_with_aad(contents, key.as_ref(), &header)?;
    header.extend_from_slice(&blob);
    Ok(header)
}

// ── Importar ──────────────────────────────────────────────────────────────────────────────────────────────────

/// Combinar con lo que hay, o reemplazarlo (las credenciales y carpetas que habia quedan como lapidas).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Mode {
    Merge,
    Replace,
}

/// Lo seleccionado del respaldo: tipos y carpetas (con [`NO_FOLDER`]).
pub fn select<'a>(
    c: &'a Contents,
    types: &[String],
    folder_keys: &[String],
) -> (Vec<&'a CredentialItem>, Vec<&'a FolderItem>) {
    let creds = c
        .credentials
        .iter()
        .filter(|x| {
            types.contains(&x.credential_type)
                && folder_keys
                    .iter()
                    .any(|f| f == x.folder_id.as_deref().unwrap_or(NO_FOLDER))
        })
        .collect();
    let folders = c
        .folders
        .iter()
        .filter(|f| folder_keys.contains(&f.id))
        .collect();
    (creds, folders)
}

#[derive(Deserialize)]
struct HistMeta<'a> {
    #[serde(rename = "credentialId", borrow, default)]
    credential_id: Option<std::borrow::Cow<'a, str>>,
    #[serde(rename = "createdAt", default)]
    created_at: Option<i64>,
}

pub(crate) fn new_uuid() -> String {
    let mut b = crypto::random_bytes(16);
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    let h = crate::v1::hex_encode(&b);
    format!(
        "{}-{}-{}-{}-{}",
        &h[0..8],
        &h[8..12],
        &h[12..16],
        &h[16..20],
        &h[20..32]
    )
}

/// Escribe lo seleccionado en la boveda en UNA transaccion: carpetas, credenciales (con su foto en el historial,
/// como `CredentialRepositoryImpl.save`, recortado a [`HISTORY_KEEP`]) y, al reemplazar, las lapidas de lo que habia.
pub fn import(
    vault: &mut Vault,
    c: &Contents,
    mode: Mode,
    types: &[String],
    folder_keys: &[String],
    now_ms: i64,
) -> Result<Summary, CoreError> {
    let (creds, folders) = select(c, types, folder_keys);
    let incoming: HashSet<&str> = creds
        .iter()
        .map(|x| x.id.as_str())
        .chain(folders.iter().map(|f| f.id.as_str()))
        .collect();
    let mut out: Vec<Record> = Vec::new();
    if mode == Mode::Replace {
        for kind in ["credential", "folder"] {
            for (id, _) in vault.live(kind) {
                if !incoming.contains(id) {
                    out.push(Record {
                        id: id.to_owned(),
                        kind: kind.into(),
                        updated_at: now_ms,
                        deleted: true,
                        data: "null".into(),
                    });
                }
            }
        }
    }
    // Historial vivo por credencial: (fecha, id).
    let mut history: BTreeMap<String, Vec<(i64, String)>> = BTreeMap::new();
    for (id, data) in vault.live("history") {
        if let Ok(h) = serde_json::from_str::<HistMeta>(data) {
            if let Some(cid) = h.credential_id {
                history
                    .entry(cid.into_owned())
                    .or_default()
                    .push((h.created_at.unwrap_or(0), id.to_owned()));
            }
        }
    }
    let mut s = Summary::default();
    for f in &folders {
        out.push(Record {
            id: f.id.clone(),
            kind: "folder".into(),
            updated_at: now_ms,
            deleted: false,
            data: f.data.as_str().to_owned(),
        });
        s.folders += 1;
    }
    for x in &creds {
        out.push(Record {
            id: x.id.clone(),
            kind: "credential".into(),
            updated_at: now_ms,
            deleted: false,
            data: x.data.as_str().to_owned(),
        });
        let hid = new_uuid();
        let inner = x.payload.trim_end_matches('}');
        let sep = if inner.len() > 1 { "," } else { "" };
        out.push(Record {
            id: hid.clone(),
            kind: "history".into(),
            updated_at: now_ms,
            deleted: false,
            data: format!(
                "{inner}{sep}\"id\":\"{hid}\",\"credentialId\":{},\"createdAt\":{now_ms}}}",
                serde_json::to_string(&x.id).map_err(|_| CoreError::Format)?
            ),
        });
        let h = history.entry(x.id.clone()).or_default();
        h.push((now_ms, hid));
        h.sort_by(|a, b| b.0.cmp(&a.0));
        for (_, old) in h.drain(HISTORY_KEEP.min(h.len())..) {
            out.push(Record {
                id: old,
                kind: "history".into(),
                updated_at: now_ms,
                deleted: true,
                data: "null".into(),
            });
        }
        s.credentials += 1;
        *s.by_type.entry(x.credential_type.clone()).or_default() += 1;
    }
    let r = vault.put_many(&out);
    for rec in &mut out {
        zeroize::Zeroize::zeroize(&mut rec.data);
    }
    r?;
    Ok(s)
}

/// Huellas de duplicado de lo que ya hay en la boveda: ids y [`dup_key`] de cada credencial viva.
pub fn existing_keys(vault: &Vault) -> (HashSet<String>, HashSet<[u8; 32]>) {
    #[derive(Deserialize)]
    struct T<'a> {
        #[serde(borrow, default)]
        title: Option<std::borrow::Cow<'a, str>>,
        #[serde(borrow, default)]
        username: Option<std::borrow::Cow<'a, str>>,
    }
    let mut ids = HashSet::new();
    let mut keys = HashSet::new();
    for (id, data) in vault.live("credential") {
        ids.insert(id.to_owned());
        if let Ok(t) = serde_json::from_str::<T>(data) {
            keys.insert(dup_key(
                t.title.as_deref().unwrap_or(""),
                t.username.as_deref().unwrap_or(""),
            ));
        }
    }
    (ids, keys)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::vault::{vault_path, Vault};

    fn fast() -> KdfParams {
        KdfParams {
            memory_kib: 64,
            iterations: 1,
            parallelism: 1,
        }
    }

    fn rec(id: &str, kind: &str, data: &str) -> Record {
        Record {
            id: id.into(),
            kind: kind.into(),
            updated_at: 1,
            deleted: false,
            data: data.into(),
        }
    }

    fn cred(id: &str, t: &str, folder: Option<&str>, title: &str) -> String {
        serde_json::json!({
            "id": id, "type": t, "title": title, "username": "ana", "password": "s3cr3t",
            "website": null, "notes": null, "customFields": [], "passkeyMetadata": null, "sshKeyMetadata": null,
            "categoryId": folder, "folderId": null, "isFavorite": false, "isDoubleEncrypted": false,
            "isHidden": false, "sortOrder": 0, "createdAt": 1000, "updatedAt": 2000,
            "rotationInterval": "none", "customRotationDays": null, "lastRotationPromptedAt": null
        })
        .to_string()
    }

    fn fold(id: &str, parent: Option<&str>) -> String {
        serde_json::json!({"id": id, "parentId": parent, "name": format!("c-{id}"), "icon": "folder",
            "colorHex": "#000000", "isFavorite": false, "createdAt": 5})
        .to_string()
    }

    fn vault() -> (tempfile::TempDir, Vault) {
        let d = tempfile::tempdir().unwrap();
        let (mut v, _) = Vault::create(&vault_path(d.path()), b"m", fast()).unwrap();
        v.put_many(&[
            rec("f1", "folder", &fold("f1", None)),
            rec("f2", "folder", &fold("f2", Some("f1"))),
            rec("f3", "folder", &fold("f3", None)),
            rec(
                "a",
                "credential",
                &cred("a", "password", Some("f2"), "Banco"),
            ),
            rec("b", "credential", &cred("b", "totp", None, "Correo")),
            rec("c", "credential", &cred("c", "apiKey", Some("f3"), "Nube")),
        ])
        .unwrap();
        (d, v)
    }

    fn ida_y_vuelta(v: &Vault, f: &Filter) -> (Contents, Summary) {
        let (pt, s) = build_contents(v, f, 99).unwrap();
        let bytes = seal(pt.as_bytes(), b"respaldo", fast()).unwrap();
        (open(&bytes, b"respaldo", None, 0).unwrap(), s)
    }

    #[test]
    fn todo_ida_y_vuelta_igual() {
        let (_d, v) = vault();
        let (c, s) = ida_y_vuelta(&v, &Filter::default());
        assert_eq!((s.credentials, s.folders), (3, 3));
        assert_eq!(c.format, BackupFormat::V3);
        assert_eq!(c.skipped, 0);
        for x in &c.credentials {
            let a: Value = serde_json::from_str(&x.data).unwrap();
            let b: Value = serde_json::from_str(&v.get(&x.id).unwrap().data).unwrap();
            assert_eq!(a, b, "{}", x.id);
        }
        for f in &c.folders {
            let a: Value = serde_json::from_str(&f.data).unwrap();
            let b: Value = serde_json::from_str(&v.get(&f.id).unwrap().data).unwrap();
            assert_eq!(a, b);
        }
    }

    #[test]
    fn por_credencial_se_lleva_sus_carpetas_y_ancestros() {
        let (_d, v) = vault();
        let f = Filter {
            credential_ids: Some(vec!["a".into()]),
            ..Default::default()
        };
        let (c, s) = ida_y_vuelta(&v, &f);
        assert_eq!(s.credentials, 1);
        let mut ids: Vec<_> = c.folders.iter().map(|f| f.id.as_str()).collect();
        ids.sort();
        assert_eq!(ids, ["f1", "f2"]);
    }

    #[test]
    fn por_tipo_y_carpeta() {
        let (_d, v) = vault();
        let f = Filter {
            types: Some(vec!["totp".into(), "apiKey".into()]),
            folder_ids: Some(vec![NO_FOLDER.into()]),
            ..Default::default()
        };
        let (c, s) = ida_y_vuelta(&v, &f);
        assert_eq!(s.credentials, 1);
        assert_eq!(c.credentials[0].id, "b");
        assert!(c.folders.is_empty());
        assert_eq!(s.by_type.get("totp"), Some(&1));
    }

    #[test]
    fn contrasena_equivocada_y_cabecera_alterada() {
        let (_d, v) = vault();
        let (pt, _) = build_contents(&v, &Filter::default(), 1).unwrap();
        let bytes = seal(pt.as_bytes(), b"bien", fast()).unwrap();
        assert_eq!(
            open(&bytes, b"mal", None, 0).err(),
            Some(CoreError::WrongPassword)
        );
        // La cabecera va de AAD: cambiar la sal (o los parametros) no abre aunque la contrasena sea buena.
        let mut alterado = bytes.clone();
        alterado[30] ^= 1;
        assert_eq!(
            open(&alterado, b"bien", None, 0).err(),
            Some(CoreError::WrongPassword)
        );
        assert_eq!(
            seal(b"{}", b"", fast()).err(),
            Some(CoreError::EmptyPassword)
        );
    }

    #[test]
    fn cabecera_acotada() {
        let (_d, v) = vault();
        let (pt, _) = build_contents(&v, &Filter::default(), 1).unwrap();
        let bytes = seal(pt.as_bytes(), b"x", fast()).unwrap();
        for (off, val) in [(9usize, u32::MAX), (13, u32::MAX), (17, 0u32), (9, 8)] {
            let mut b = bytes.clone();
            b[off..off + 4].copy_from_slice(&val.to_le_bytes());
            assert_eq!(
                parse_header(&b).err(),
                Some(CoreError::Format),
                "{off}={val}"
            );
        }
        let mut b = bytes.clone();
        b[8] = 2;
        assert_eq!(parse_header(&b).err(), Some(CoreError::Format));
        assert_eq!(parse_header(b"SKVE3").err(), Some(CoreError::Format));
        assert_eq!(parse_header(b"NOVALIDO").err(), Some(CoreError::Format));
        assert_eq!(
            parse_header(&bytes[..HEADER_V3_LEN + 10]).err(),
            Some(CoreError::BlobTooShort)
        );
        assert_eq!(
            parse_header(&vec![0u8; MAX_BYTES + 1]).err(),
            Some(CoreError::TooLarge)
        );
    }

    #[test]
    fn viejos_sin_clave_de_la_v1() {
        let key = crypto::generate_key();
        let blob = crypto::encrypt(br#"{"credentials":[],"folders":[]}"#, key.as_ref()).unwrap();
        for magic in [MAGIC_V1, MAGIC_VG] {
            let bytes = [magic.as_slice(), &blob].concat();
            assert_eq!(
                open(&bytes, b"", None, 0).err(),
                Some(CoreError::LegacyBackup)
            );
            let otra = crypto::generate_key();
            assert_eq!(
                open(&bytes, b"", Some(otra.as_ref()), 0).err(),
                Some(CoreError::LegacyBackup)
            );
            assert!(open(&bytes, b"", Some(key.as_ref()), 0).is_ok());
        }
    }

    #[test]
    fn importar_combinar_y_reemplazar() {
        let (_d, v) = vault();
        let (c, _) = ida_y_vuelta(&v, &Filter::default());
        let d2 = tempfile::tempdir().unwrap();
        let (mut w, _) = Vault::create(&vault_path(d2.path()), b"m", fast()).unwrap();
        w.put(rec("z", "credential", &cred("z", "password", None, "Otra")))
            .unwrap();
        let all_types: Vec<String> = CREDENTIAL_TYPES.iter().map(|s| s.to_string()).collect();
        let keys = vec!["f1".into(), "f2".into(), NO_FOLDER.into()];
        let s = import(&mut w, &c, Mode::Merge, &all_types, &keys, 500).unwrap();
        // f3 no esta seleccionada: ni ella ni "c" entran.
        assert_eq!((s.credentials, s.folders), (2, 2));
        assert!(w.get("c").is_none() && w.get("f3").is_none());
        assert!(!w.get("z").unwrap().deleted);
        let a = w.get("a").unwrap();
        assert_eq!(a.updated_at, 500);
        // Foto en el historial, como al guardar desde la app.
        let hist: Vec<_> = w.list(Some("history"), false);
        assert_eq!(hist.len(), 2);
        let h: Value = serde_json::from_str(&hist[0].data).unwrap();
        assert_eq!(h["password"], "s3cr3t");
        assert_eq!(h["createdAt"], 500);
        assert!(h["credentialId"] == "a" || h["credentialId"] == "b");

        let s = import(&mut w, &c, Mode::Replace, &all_types, &keys, 600).unwrap();
        assert_eq!(s.credentials, 2);
        assert!(
            w.get("z").unwrap().deleted,
            "lo que habia queda como lapida"
        );
        assert!(!w.get("a").unwrap().deleted);
    }

    #[test]
    fn historial_recortado() {
        let (_d, v) = vault();
        let (c, _) = ida_y_vuelta(&v, &Filter::default());
        let d2 = tempfile::tempdir().unwrap();
        let (mut w, _) = Vault::create(&vault_path(d2.path()), b"m", fast()).unwrap();
        let t = vec!["password".to_string()];
        let k = vec!["f2".to_string()];
        for i in 0..(HISTORY_KEEP as i64 + 3) {
            import(&mut w, &c, Mode::Merge, &t, &k, 1000 + i).unwrap();
        }
        let vivos = w.list(Some("history"), false);
        assert_eq!(vivos.len(), HISTORY_KEEP);
        assert_eq!(w.list(Some("history"), true).len(), HISTORY_KEEP + 3);
    }

    #[test]
    fn duplicados_por_id_o_por_titulo_y_usuario() {
        let (_d, v) = vault();
        let (ids, keys) = existing_keys(&v);
        assert!(ids.contains("a"));
        assert!(keys.contains(&dup_key("  banco ", "ANA")));
        assert!(!keys.contains(&dup_key("banco", "otro")));
    }

    #[test]
    fn contenido_v1_de_dart_se_convierte() {
        let json = serde_json::json!({
            "version": 2, "exportedAt": "2026-11-15T14:28:23.340884",
            "credentials": [
                {"id": "x", "type": "password", "title": "T", "username": "u", "password": "p",
                 "customFields": [{"label": "l", "value": "v", "isSecret": true}],
                 "categoryId": "f", "isFavorite": true, "sortOrder": 3,
                 "createdAt": "2026-11-15T14:28:23.340884", "updatedAt": "2026-11-15T14:28:23.341Z",
                 "rotationInterval": "monthly", "lastRotationPromptedAt": null, "otro": "fuera"},
                {"id": "_core_v1_key", "type": "password", "createdAt": 1, "updatedAt": 1},
                {"id": "y", "type": "desconocido", "createdAt": 1, "updatedAt": 1},
                {"id": "w", "type": "password", "createdAt": "no es fecha", "updatedAt": 1},
                {"id": "v", "type": "password", "isHidden": "si", "createdAt": 1, "updatedAt": 1},
                {"id": "x", "type": "password", "createdAt": 1, "updatedAt": 1}
            ],
            "folders": [{"id": "f", "name": "Trabajo", "createdAt": "2026-01-01T00:00:00.000"}]
        });
        // Hora de Mexico (UTC-6): la hora local sin zona se corre 6 h.
        let c = parse_contents(json.to_string().as_bytes(), BackupFormat::Skve2, -360).unwrap();
        assert_eq!(c.credentials.len(), 1);
        assert_eq!(c.skipped, 5);
        let d: Value = serde_json::from_str(&c.credentials[0].data).unwrap();
        let base = parse_iso8601("2026-11-15T14:28:23.340Z", 0).unwrap();
        assert_eq!(d["createdAt"], base + 6 * 3_600_000);
        assert_eq!(d["updatedAt"], base + 1);
        assert_eq!(d["isHidden"], false);
        assert_eq!(d["customFields"][0]["isSecret"], true);
        assert!(d.get("otro").is_none(), "lo desconocido no entra");
        assert_eq!(c.folders[0].name, "Trabajo");
        let f: Value = serde_json::from_str(&c.folders[0].data).unwrap();
        assert_eq!(f["createdAt"], 1_767_225_600_000i64 + 6 * 3_600_000);
        // SKVE3 exige su version.
        assert_eq!(
            parse_contents(br#"{"credentials":[]}"#, BackupFormat::V3, 0).err(),
            Some(CoreError::Format)
        );
        assert_eq!(
            parse_contents(b"[]", BackupFormat::Skve2, 0).err(),
            Some(CoreError::Format)
        );
    }

    #[test]
    fn fechas_iso8601() {
        let z = |s| parse_iso8601(s, 0);
        assert_eq!(z("1970-01-01T00:00:00.000Z"), Some(0));
        assert_eq!(z("1970-01-01"), Some(0));
        assert_eq!(z("2000-02-29T12:30:00Z"), Some(951_827_400_000));
        assert_eq!(z("2026-11-15T14:28:23.340884"), Some(1_794_752_903_340));
        assert_eq!(z("2026-11-15 08:28:23,340-06:00"), Some(1_794_752_903_340));
        assert_eq!(z("2026-11-15T20:28:23.340+0600"), Some(1_794_752_903_340));
        assert_eq!(z("1969-12-31T23:59:59.000Z"), Some(-1000));
        assert_eq!(z("+010000-01-01T00:00:00.000Z"), Some(253_402_300_800_000));
        assert_eq!(parse_iso8601("1970-01-01T00:00:00", 60_000), Some(-60_000));
        for mal in [
            "",
            "2026",
            "2026-13-01",
            "2026-02-30",
            "2026-11-15T24:00",
            "2026-11-15T10",
            "2026-11-15X10:00",
            "2026-11-15T10:00:00.",
            "2026-11-15T10:00Zx",
            "2026-11-15T10:00+25:00",
            "abcd-ef-gh",
        ] {
            assert_eq!(z(mal), None, "{mal}");
        }
    }
}
