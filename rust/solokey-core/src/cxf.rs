//! Exportar e importar con CXF 1.0 (Credential Exchange Format de la FIDO Alliance, Proposed Standard,
//! errata 2026-03-09): el archivo JSON con el que las passkeys y demas credenciales pasan de un gestor a otro.
//!
//! Va **en texto plano** (es lo que define el formato): las llaves quedan a la vista de quien abra el archivo. Por eso
//! lo escribe y lo lee el nucleo por ruta (`api/cxf.rs`) y el contenido no pasa por Dart.
//!
//! Se mapean: passkey (`passkey`, la llave va en PKCS#8 base64url), contrasena (`basic-auth` + `custom-fields` + `note`),
//! TOTP (`totp`), nota segura (`note`), llave de API (`api-key`) y llave SSH Ed25519, ECDSA P-256 o RSA (`ssh-key`: SoloKey
//! la guarda en OpenSSH y CXF pide PKCS#8, asi que se convierte al salir y al entrar). Las llaves SSH de otro tipo o
//! cifradas con frase no salen, las que llevan doble cifrado tampoco, y las passkeys de respaldo sin llave propia no
//! tienen que exportar. Lo que no se reconoce al importar (una llave SSH de otra curva, por ejemplo) se cuenta como omitido.

use std::collections::HashSet;

use base64::engine::general_purpose::URL_SAFE_NO_PAD as B64;
use base64::Engine;
use serde_json::{json, Map, Value};
use zeroize::Zeroizing;

use crate::error::CoreError;
use crate::passkey;
use crate::ssh;
use crate::totp;
use crate::vault::Record;

/// Version del formato que se escribe y que se lee.
pub const MAJOR: u64 = 1;
const MINOR: u64 = 0;
/// RP ID del exportador: el identificador de la app (SoloKey no tiene dominio propio).
const EXPORTER_ID: &str = "com.angelezequiel.solokey";
const EXPORTER_NAME: &str = "SoloKey";
/// Un archivo CXF mas grande que esto no es una boveda personal.
pub const MAX_FILE_BYTES: usize = 256 * 1024 * 1024;
/// Largo maximo de un id de CXF antes de codificarlo.
const MAX_ID_BYTES: usize = 64;

/// Resultado de exportar.
#[derive(Debug)]
pub struct Export {
    pub json: String,
    /// Elementos escritos.
    pub items: usize,
    /// De ellos, passkeys.
    pub passkeys: usize,
    /// Registros que no se pudieron exportar (SSH cifrada o de otro tipo, doble cifrado, passkeys sin llave propia).
    pub skipped: usize,
}

/// Resultado de importar: los registros nuevos listos para guardar.
#[derive(Debug)]
pub struct Import {
    pub records: Vec<Record>,
    pub passkeys: usize,
    /// Elementos del archivo que no se importaron (tipo desconocido, llave que no es ES256, passkey repetida...).
    pub skipped: usize,
}

fn b64(b: &[u8]) -> String {
    B64.encode(b)
}

fn str_field<'a>(d: &'a Value, k: &str) -> Option<&'a str> {
    d.get(k).and_then(Value::as_str).filter(|t| !t.is_empty())
}

fn field(kind: &str, value: &str) -> Value {
    json!({"fieldType": kind, "value": value})
}

// ── Exportar ─────────────────────────────────────────────────────────────────────────────────────────────────────

pub fn export(records: &[Record], account: &str, now_ms: i64) -> Result<Export, CoreError> {
    let mut items = Vec::new();
    let (mut passkeys, mut skipped) = (0, 0);
    for r in records
        .iter()
        .filter(|r| r.kind == "credential" && !r.deleted)
    {
        let item = serde_json::from_str::<Value>(&r.data)
            .ok()
            .and_then(|d| item_of(&r.id, &d));
        match item {
            Some((item, is_passkey)) => {
                passkeys += usize::from(is_passkey);
                items.push(item);
            }
            None => skipped += 1,
        }
    }
    let mut account_id = crate::crypto::random_bytes(16);
    account_id.truncate(MAX_ID_BYTES);
    let doc = json!({
        "version": {"major": MAJOR, "minor": MINOR},
        "exporterRpId": EXPORTER_ID,
        "exporterDisplayName": EXPORTER_NAME,
        "timestamp": now_ms.max(0) / 1000,
        "accounts": [{
            "id": b64(&account_id),
            "username": account,
            "email": "",
            "collections": [],
            "items": items,
        }],
    });
    Ok(Export {
        json: serde_json::to_string_pretty(&doc).map_err(|_| CoreError::Format)?,
        items: items_len(&doc),
        passkeys,
        skipped,
    })
}

fn items_len(doc: &Value) -> usize {
    doc.pointer("/accounts/0/items")
        .and_then(Value::as_array)
        .map_or(0, Vec::len)
}

/// Una URL para `scope`: la que ya es http(s) o un dominio pelado con `https://`.
fn url_of(site: &str) -> Option<String> {
    let s = site.trim();
    if s.is_empty() || s.contains(char::is_whitespace) {
        return None;
    }
    let lower = s.to_ascii_lowercase();
    if lower.starts_with("http://") || lower.starts_with("https://") {
        Some(s.to_owned())
    } else if s.contains("://") {
        None
    } else {
        Some(format!("https://{s}"))
    }
}

/// El elemento CXF de un registro y si es una passkey. `None` si no se puede exportar.
fn item_of(id: &str, d: &Value) -> Option<(Value, bool)> {
    if d.get("isDoubleEncrypted").and_then(Value::as_bool) == Some(true) {
        return None;
    }
    let kind = d.get("type")?.as_str()?;
    let mut creds: Vec<Value> = Vec::new();
    let mut urls: Vec<String> = str_field(d, "website")
        .and_then(url_of)
        .into_iter()
        .collect();
    let mut notes_as_note = true;
    let mut is_passkey = false;
    match kind {
        "password" => {
            let mut c = Map::new();
            c.insert("type".into(), json!("basic-auth"));
            if let Some(u) = str_field(d, "username") {
                c.insert("username".into(), field("string", u));
            }
            if let Some(p) = str_field(d, "password") {
                c.insert("password".into(), field("concealed-string", p));
            }
            creds.push(Value::Object(c));
            let fields: Vec<Value> = d
                .get("customFields")
                .and_then(Value::as_array)
                .into_iter()
                .flatten()
                .filter_map(|f| {
                    let value = f.get("value")?.as_str()?;
                    let secret = f.get("isSecret").and_then(Value::as_bool) == Some(true);
                    let mut o = field(if secret { "concealed-string" } else { "string" }, value);
                    if let Some(l) = f.get("label").and_then(Value::as_str) {
                        o["label"] = json!(l);
                    }
                    Some(o)
                })
                .collect();
            if !fields.is_empty() {
                creds.push(json!({"type": "custom-fields", "fields": fields}));
            }
        }
        "passkey" => {
            // Las de respaldo sin llave propia no tienen nada que exportar.
            let s = passkey::stored(d)?;
            let m = d.get("passkeyMetadata")?;
            urls = vec![format!("https://{}", s.rp_id)];
            creds.push(json!({
                "type": "passkey",
                "credentialId": b64(&s.credential_id),
                "rpId": s.rp_id,
                "username": str_field(d, "username").unwrap_or(""),
                "userDisplayName": m.get("userDisplayName").and_then(Value::as_str).unwrap_or(""),
                "userHandle": b64(&s.user_handle),
                "key": b64(&s.pkcs8),
            }));
            is_passkey = true;
        }
        "totp" => {
            let (secret, p) = totp::parse_field(str_field(d, "password")?)?;
            creds.push(json!({
                "type": "totp",
                "secret": base32(&secret),
                "period": p.period,
                "digits": p.digits,
                "algorithm": match p.algorithm {
                    totp::Algorithm::Sha1 => "sha1",
                    totp::Algorithm::Sha256 => "sha256",
                    totp::Algorithm::Sha512 => "sha512",
                },
                "username": str_field(d, "username"),
                "issuer": str_field(d, "title"),
            }));
        }
        "secureNote" => {
            creds.push(json!({"type": "note", "content": field("string", str_field(d, "notes")?)}));
            notes_as_note = false;
        }
        "apiKey" => {
            let mut c = Map::new();
            c.insert("type".into(), json!("api-key"));
            if let Some(k) = str_field(d, "password") {
                c.insert("key".into(), field("concealed-string", k));
            }
            if let Some(u) = str_field(d, "username") {
                c.insert("username".into(), field("string", u));
            }
            creds.push(Value::Object(c));
        }
        "sshKey" => {
            // Ed25519, ECDSA P-256 y RSA sin cifrar con frase: lo que se puede pasar a PKCS#8.
            let private = d.pointer("/sshKeyMetadata/privateKey")?.as_str()?;
            let (key_type, der, comment) = ssh::pkcs8_from_openssh(private)?;
            let mut c = json!({
                "type": "ssh-key",
                "keyType": key_type,
                "privateKey": b64(&der),
            });
            if !comment.is_empty() {
                c["keyComment"] = json!(comment);
            }
            creds.push(c);
        }
        _ => return None,
    }
    if notes_as_note {
        if let Some(n) = str_field(d, "notes") {
            creds.push(json!({"type": "note", "content": field("string", n)}));
        }
    }
    let created = d
        .get("createdAt")
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .max(0)
        / 1000;
    let modified = d
        .get("updatedAt")
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .max(created * 1000)
        / 1000;
    let mut id_bytes = id.as_bytes().to_vec();
    id_bytes.truncate(MAX_ID_BYTES);
    let mut item = json!({
        "id": b64(&id_bytes),
        "creationAt": created,
        "modifiedAt": modified,
        "title": str_field(d, "title").unwrap_or(""),
        "favorite": d.get("isFavorite").and_then(Value::as_bool).unwrap_or(false),
        "scope": {"urls": urls, "androidApps": []},
        "credentials": creds,
    });
    if let Some(u) = str_field(d, "username").filter(|_| kind != "apiKey") {
        item["subtitle"] = json!(u);
    }
    Some((item, is_passkey))
}

/// Base32 de RFC 4648 sin relleno (lo que CXF pide para `totp.secret`).
fn base32(bytes: &[u8]) -> String {
    const A: &[u8; 32] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
    let mut out = String::with_capacity(bytes.len() * 8 / 5 + 1);
    let (mut buf, mut bits) = (0u32, 0u32);
    for &b in bytes {
        buf = (buf << 8) | u32::from(b);
        bits += 8;
        while bits >= 5 {
            bits -= 5;
            out.push(A[((buf >> bits) & 31) as usize] as char);
        }
        buf &= (1 << bits) - 1;
    }
    if bits > 0 {
        out.push(A[((buf << (5 - bits)) & 31) as usize] as char);
    }
    out
}

// ── Importar ─────────────────────────────────────────────────────────────────────────────────────────────────────

/// `existing`: ids de credencial (base64url) de las passkeys que ya hay, para no duplicarlas.
pub fn import(json: &str, existing: &HashSet<String>, now_ms: i64) -> Result<Import, CoreError> {
    if json.len() > MAX_FILE_BYTES {
        return Err(CoreError::TooLarge);
    }
    let doc: Value = serde_json::from_str(json).map_err(|_| CoreError::Format)?;
    let major = doc.pointer("/version/major").and_then(Value::as_u64);
    if major != Some(MAJOR) {
        return Err(CoreError::Unsupported);
    }
    let accounts = doc
        .get("accounts")
        .and_then(Value::as_array)
        .ok_or(CoreError::Format)?;
    let mut out = Import {
        records: Vec::new(),
        passkeys: 0,
        skipped: 0,
    };
    let mut seen: HashSet<String> = existing.clone();
    for item in accounts
        .iter()
        .filter_map(|a| a.get("items").and_then(Value::as_array))
        .flatten()
    {
        let n = out.records.len();
        import_item(item, &mut seen, now_ms, &mut out);
        if out.records.len() == n {
            out.skipped += 1;
        }
    }
    Ok(out)
}

fn import_item(item: &Value, seen: &mut HashSet<String>, now_ms: i64, out: &mut Import) {
    let creds: Vec<&Value> = item
        .get("credentials")
        .and_then(Value::as_array)
        .map(|c| c.iter().collect())
        .unwrap_or_default();
    let by = |t: &str| -> Vec<&Value> {
        creds
            .iter()
            .copied()
            .filter(|c| c.get("type").and_then(Value::as_str) == Some(t))
            .collect()
    };
    let secs = |k: &str| {
        item.get(k)
            .and_then(Value::as_i64)
            .map(|s| s.saturating_mul(1000))
    };
    let created = secs("creationAt").unwrap_or(now_ms);
    let updated = secs("modifiedAt").unwrap_or(created);
    let title = str_field(item, "title").unwrap_or("").to_owned();
    let favorite = item
        .get("favorite")
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let site = item
        .pointer("/scope/urls/0")
        .and_then(Value::as_str)
        .map(str::to_owned);
    let notes = by("note")
        .into_iter()
        .find_map(|n| n.pointer("/content/value").and_then(Value::as_str))
        .filter(|n| !n.is_empty())
        .map(str::to_owned);
    let value = |c: &Value, k: &str| {
        c.pointer(&format!("/{k}/value"))
            .and_then(Value::as_str)
            .filter(|t| !t.is_empty())
            .map(str::to_owned)
    };

    let mut recs: Vec<Record> = Vec::new();
    let mut push = |kind: &str, new: NewRecord| {
        let id = passkey::new_record_id();
        let data = record(&id, kind, new, favorite, created, updated).to_string();
        recs.push(Record {
            id,
            kind: "credential".into(),
            updated_at: updated,
            deleted: false,
            data,
        });
    };

    let mut imported = false;
    let mut passkeys = 0;
    // Passkeys: cada una es un registro.
    for p in by("passkey") {
        let (Some(cid), Some(rp), Some(handle), Some(key)) = (
            str_field(p, "credentialId").and_then(|c| passkey::unb64(c).ok()),
            str_field(p, "rpId"),
            str_field(p, "userHandle").and_then(|c| passkey::unb64(c).ok()),
            str_field(p, "key").and_then(|c| passkey::unb64(c).ok()),
        ) else {
            continue;
        };
        let cid_text = b64(&cid);
        if cid.is_empty() || !passkey::check_pkcs8(&key) || !seen.insert(cid_text.clone()) {
            continue;
        }
        let meta = json!({
            "rpId": rp,
            "rpName": null,
            "credentialId": cid_text,
            "aaguid": null,
            "userDisplayName": str_field(p, "userDisplayName"),
            "userVerificationRequired": true,
            "userHandle": b64(&handle),
            "keyFormat": passkey::KEY_FORMAT,
        });
        push(
            "passkey",
            NewRecord {
                title: if title.is_empty() {
                    rp.to_owned()
                } else {
                    title.clone()
                },
                username: str_field(p, "username").map(str::to_owned),
                password: Some(b64(&key)),
                website: Some(site.clone().unwrap_or_else(|| format!("https://{rp}"))),
                notes: notes.clone(),
                passkey_meta: Some(meta),
                ..NewRecord::default()
            },
        );
        passkeys += 1;
        imported = true;
    }
    // Contrasena (con sus campos propios y la nota del mismo elemento).
    if let Some(b) = by("basic-auth").first() {
        let custom: Vec<Value> = by("custom-fields")
            .into_iter()
            .filter_map(|c| c.get("fields").and_then(Value::as_array))
            .flatten()
            .filter_map(|f| {
                let v = f.get("value")?.as_str()?;
                let secret = f.get("fieldType").and_then(Value::as_str) == Some("concealed-string");
                Some(json!({
                    "label": f.get("label").and_then(Value::as_str).unwrap_or(""),
                    "value": v,
                    "isSecret": secret,
                }))
            })
            .collect();
        push(
            "password",
            NewRecord {
                title: title.clone(),
                username: value(b, "username"),
                password: value(b, "password"),
                website: site.clone(),
                notes: notes.clone(),
                custom,
                ..NewRecord::default()
            },
        );
        imported = true;
    }
    // TOTP: un registro propio.
    for t in by("totp") {
        if let Some(field) = totp_field(t) {
            push(
                "totp",
                NewRecord {
                    title: title.clone(),
                    username: str_field(t, "username").map(str::to_owned),
                    password: Some(field),
                    website: site.clone(),
                    ..NewRecord::default()
                },
            );
            imported = true;
        }
    }
    for k in by("api-key") {
        push(
            "apiKey",
            NewRecord {
                title: title.clone(),
                username: value(k, "username"),
                password: value(k, "key"),
                website: value(k, "url").or_else(|| site.clone()),
                notes: notes.clone(),
                ..NewRecord::default()
            },
        );
        imported = true;
    }
    // Llaves SSH: un registro cada una.
    for k in by("ssh-key") {
        if let Some(meta) = ssh_meta(k) {
            push(
                "sshKey",
                NewRecord {
                    title: title.clone(),
                    website: site.clone(),
                    notes: notes.clone(),
                    ssh_meta: Some(meta),
                    ..NewRecord::default()
                },
            );
            imported = true;
        }
    }
    // Una nota sola (sin contrasena ni nada mas) es una nota segura.
    if !imported && notes.is_some() {
        push(
            "secureNote",
            NewRecord {
                title: title.clone(),
                notes: notes.clone(),
                ..NewRecord::default()
            },
        );
    }
    out.records.extend(recs);
    out.passkeys += passkeys;
}

/// El `sshKeyMetadata` de una credencial `ssh-key`: Ed25519, ECDSA P-256 o RSA con la llave en PKCS#8. El nucleo la guarda
/// en OpenSSH, como la que genera; otra curva u otro tipo no se importan.
fn ssh_meta(k: &Value) -> Option<Value> {
    let der = Zeroizing::new(passkey::unb64(str_field(k, "privateKey")?).ok()?);
    let (pair, key_type) = ssh::openssh_from_pkcs8(
        str_field(k, "keyType")?,
        &der,
        str_field(k, "keyComment").unwrap_or(""),
    )?;
    Some(json!({
        "privateKey": pair.private_openssh.as_str(),
        "publicKey": pair.public_openssh,
        "passphrase": null,
        "keyType": key_type,
    }))
}

/// Lo que va en el campo de un TOTP: la semilla si es SHA-1, 6 y 30 s; si no, el enlace `otpauth://`.
fn totp_field(t: &Value) -> Option<String> {
    let secret: String = str_field(t, "secret")?
        .chars()
        .filter(|c| !c.is_whitespace() && *c != '=')
        .collect::<String>()
        .to_ascii_uppercase();
    totp::decode_secret(&secret)?;
    let algorithm = t
        .get("algorithm")
        .and_then(Value::as_str)
        .unwrap_or("sha1")
        .to_ascii_lowercase();
    let digits = t.get("digits").and_then(Value::as_u64).unwrap_or(6);
    let period = t.get("period").and_then(Value::as_u64).unwrap_or(30);
    if algorithm == "sha1" && digits == 6 && period == 30 {
        return Some(secret);
    }
    let link = format!(
        "otpauth://totp/x?secret={secret}&algorithm={}&digits={digits}&period={period}",
        algorithm.to_ascii_uppercase()
    );
    // Si el nucleo no lo sabe generar (otro algoritmo, 12 digitos), no se importa.
    totp::parse_field(&link)?;
    Some(link)
}

/// Lo que cambia de un registro `credential` a otro al importar.
#[derive(Default)]
struct NewRecord {
    title: String,
    username: Option<String>,
    password: Option<String>,
    website: Option<String>,
    notes: Option<String>,
    custom: Vec<Value>,
    passkey_meta: Option<Value>,
    ssh_meta: Option<Value>,
}

/// El registro `credential` con las claves que escribe Dart.
fn record(id: &str, kind: &str, n: NewRecord, favorite: bool, created: i64, updated: i64) -> Value {
    json!({
        "id": id,
        "type": kind,
        "title": n.title,
        "username": n.username,
        "password": n.password,
        "website": n.website,
        "notes": n.notes,
        "customFields": n.custom,
        "passkeyMetadata": n.passkey_meta,
        "sshKeyMetadata": n.ssh_meta,
        "categoryId": null,
        "folderId": null,
        "isFavorite": favorite,
        "isDoubleEncrypted": false,
        "isHidden": false,
        "sortOrder": 0,
        "createdAt": created,
        "updatedAt": updated,
        "rotationInterval": "none",
        "customRotationDays": null,
        "lastRotationPromptedAt": null,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn rec(id: &str, data: Value) -> Record {
        Record {
            id: id.into(),
            kind: "credential".into(),
            updated_at: 5000,
            deleted: false,
            data: data.to_string(),
        }
    }

    fn pass(kind: &str, extra: Value) -> Value {
        let n = NewRecord {
            title: "Correo".into(),
            username: Some("ana".into()),
            password: Some("s3cr3t-Larga!".into()),
            website: Some("example.com".into()),
            notes: Some("una nota".into()),
            ..NewRecord::default()
        };
        let mut v = record("x", kind, n, true, 1_000_000, 2_000_000);
        v.as_object_mut()
            .unwrap()
            .extend(extra.as_object().unwrap().clone());
        v
    }

    #[test]
    fn base32_rfc4648() {
        assert_eq!(base32(b""), "");
        assert_eq!(base32(b"f"), "MY");
        assert_eq!(base32(b"fo"), "MZXQ");
        assert_eq!(base32(b"foo"), "MZXW6");
        assert_eq!(base32(b"foobar"), "MZXW6YTBOI");
        assert_eq!(
            base32(b"12345678901234567890"),
            "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
        );
    }

    #[test]
    fn exporta_la_forma_de_cxf() {
        let data = pass(
            "password",
            json!({
                "customFields": [{"label": "PIN", "value": "1234", "isSecret": true}, {"label": "Region", "value": "MX", "isSecret": false}],
            }),
        );
        let e = export(
            &[rec("11111111-1111-4111-8111-111111111111", data)],
            "ana",
            9_000,
        )
        .unwrap();
        let v: Value = serde_json::from_str(&e.json).unwrap();
        assert_eq!(v["version"], json!({"major": 1, "minor": 0}));
        assert_eq!(v["timestamp"], 9);
        assert!(v["exporterRpId"].is_string() && v["exporterDisplayName"].is_string());
        let a = &v["accounts"][0];
        assert_eq!(a["username"], "ana");
        assert!(a["email"].is_string() && a["collections"].is_array());
        let it = &a["items"][0];
        assert_eq!(it["creationAt"], 1000);
        assert_eq!(it["modifiedAt"], 2000);
        assert_eq!(it["favorite"], true);
        assert_eq!(it["scope"]["urls"][0], "https://example.com");
        let c = &it["credentials"];
        assert_eq!(c[0]["type"], "basic-auth");
        assert_eq!(
            c[0]["username"],
            json!({"fieldType": "string", "value": "ana"})
        );
        assert_eq!(
            c[0]["password"],
            json!({"fieldType": "concealed-string", "value": "s3cr3t-Larga!"})
        );
        assert_eq!(c[1]["type"], "custom-fields");
        assert_eq!(c[1]["fields"][0]["fieldType"], "concealed-string");
        assert_eq!(c[2]["type"], "note");
        // El id es base64url del id del registro y cabe en 64 bytes.
        assert_eq!(
            passkey::unb64(it["id"].as_str().unwrap()).unwrap().len(),
            36
        );
    }

    #[test]
    fn exporta_y_vuelve_a_importar_sin_perder_nada() {
        let mut recs = vec![
            rec(
                "a",
                pass(
                    "password",
                    json!({"customFields": [{"label": "PIN", "value": "1234", "isSecret": true}]}),
                ),
            ),
            rec(
                "b",
                pass(
                    "totp",
                    json!({"password": "JBSWY3DPEHPK3PXP", "notes": null}),
                ),
            ),
            rec(
                "c",
                pass(
                    "secureNote",
                    json!({"username": null, "password": null, "website": null}),
                ),
            ),
            rec(
                "d",
                pass("apiKey", json!({"username": "svc", "website": null})),
            ),
            rec("e", pass("sshKey", json!({}))),
            rec("f", pass("password", json!({"isDoubleEncrypted": true}))),
        ];
        let created = {
            let opts = passkey::parse_creation(
                &json!({
                    "rp": {"id": "example.com", "name": "Ejemplo"},
                    "user": {"id": b64(b"u1"), "name": "ana", "displayName": "Ana"},
                    "challenge": b64(b"0123456789abcdef"),
                })
                .to_string(),
            )
            .unwrap();
            passkey::create(&opts, "example.com", "https://example.com", None, true).unwrap()
        };
        recs.push(rec("g", passkey::record_data(&created, "g", 7000)));
        // Passkey de respaldo sin llave propia: no sale.
        recs.push(rec(
            "h",
            pass(
                "passkey",
                json!({"passkeyMetadata": {"rpId": "x.com", "credentialId": "zz"}}),
            ),
        ));
        recs.push(Record {
            deleted: true,
            ..rec("i", pass("password", json!({})))
        });

        let e = export(&recs, "ana", 1000).unwrap();
        assert_eq!((e.items, e.passkeys, e.skipped), (5, 1, 3));

        let back = import(&e.json, &HashSet::new(), 1000).unwrap();
        assert_eq!((back.records.len(), back.passkeys, back.skipped), (5, 1, 0));
        let by_type = |t: &str| -> Value {
            let r = back
                .records
                .iter()
                .find(|r| r.data.contains(&format!("\"type\":\"{t}\"")))
                .unwrap();
            serde_json::from_str(&r.data).unwrap()
        };
        let p = by_type("password");
        assert_eq!(
            (p["username"].as_str(), p["password"].as_str()),
            (Some("ana"), Some("s3cr3t-Larga!"))
        );
        assert_eq!(p["website"], "https://example.com");
        assert_eq!(p["notes"], "una nota");
        assert_eq!(
            p["customFields"][0],
            json!({"label": "PIN", "value": "1234", "isSecret": true})
        );
        assert_eq!(p["isFavorite"], true);
        assert_eq!(p["createdAt"], 1_000_000);
        assert_eq!(by_type("totp")["password"], "JBSWY3DPEHPK3PXP");
        assert_eq!(by_type("secureNote")["notes"], "una nota");
        assert_eq!(by_type("apiKey")["password"], "s3cr3t-Larga!");
        // La passkey vuelve firmable y con la misma llave.
        let k = by_type("passkey");
        let s = passkey::stored(&k).expect("firmable");
        assert_eq!(s.credential_id, created.credential_id);
        assert_eq!(s.pkcs8.as_slice(), created.pkcs8.as_slice());
        assert_eq!(s.user_handle, b"u1");
        // Ids nuevos y distintos.
        let ids: HashSet<_> = back.records.iter().map(|r| r.id.clone()).collect();
        assert_eq!(ids.len(), 5);
        // Importar otra vez sin duplicar la passkey.
        let existing: HashSet<String> = [b64(&created.credential_id)].into();
        let again = import(&e.json, &existing, 1000).unwrap();
        assert_eq!((again.passkeys, again.skipped), (0, 1));
    }

    fn ssh_record(id: &str, pair: &ssh::KeyPair) -> Record {
        rec(
            id,
            pass(
                "sshKey",
                json!({"password": null, "sshKeyMetadata": {
                    "privateKey": pair.private_openssh.as_str(), "publicKey": pair.public_openssh,
                    "passphrase": null, "keyType": "Ed25519"}}),
            ),
        )
    }

    #[test]
    fn la_llave_ssh_sale_en_pkcs8_y_vuelve_con_la_misma_publica() {
        let seed = [3u8; 32];
        let par = ssh::from_seed(&seed, "ana@equipo", 5);
        let e = export(&[ssh_record("s", &par)], "ana", 0).unwrap();
        assert_eq!((e.items, e.skipped), (1, 0));
        let v: Value = serde_json::from_str(&e.json).unwrap();
        let c = &v["accounts"][0]["items"][0]["credentials"][0];
        assert_eq!(c["type"], "ssh-key");
        assert_eq!(c["keyType"], "ssh-ed25519");
        assert_eq!(c["keyComment"], "ana@equipo");
        // privateKey: PKCS#8 DER de 48 bytes en base64url, con la semilla al final.
        let der = passkey::unb64(c["privateKey"].as_str().unwrap()).unwrap();
        assert_eq!((der.len(), &der[16..]), (48, &seed[..]));

        let back = import(&e.json, &HashSet::new(), 0).unwrap();
        assert_eq!((back.records.len(), back.skipped), (1, 0));
        let d: Value = serde_json::from_str(&back.records[0].data).unwrap();
        assert_eq!(d["type"], "sshKey");
        assert_eq!(
            d["sshKeyMetadata"]["publicKey"],
            par.public_openssh.as_str()
        );
        assert_eq!(d["sshKeyMetadata"]["keyType"], "Ed25519");
        assert_eq!(d["sshKeyMetadata"]["passphrase"], Value::Null);
        // La privada que se guarda es una OpenSSH que el nucleo vuelve a leer: misma semilla y comentario.
        let (s, c) =
            ssh::parse_openssh_ed25519(d["sshKeyMetadata"]["privateKey"].as_str().unwrap())
                .unwrap();
        assert_eq!((s[..] == seed[..], c.as_str()), (true, "ana@equipo"));
        assert_eq!(d["notes"], "una nota");
    }

    #[test]
    fn la_llave_ssh_que_no_se_puede_pasar_a_pkcs8_no_sale_ni_entra() {
        // Una privada que no es OpenSSH sin cifrar (aqui, con otra marca) o con doble cifrado: no salen.
        let par = ssh::from_seed(&[3u8; 32], "c", 5);
        let mut cifrada = ssh_record("a", &par);
        cifrada.data = cifrada.data.replace("OPENSSH", "ENCRYPTED");
        let rsa = rec(
            "b",
            pass(
                "sshKey",
                json!({"sshKeyMetadata": {"privateKey": "-----BEGIN RSA PRIVATE KEY-----\nAAAA\n-----END RSA PRIVATE KEY-----",
                    "publicKey": "ssh-rsa AAAA", "keyType": "RSA"}}),
            ),
        );
        let doble = {
            let mut r = ssh_record("c", &par);
            r.data = r
                .data
                .replace("\"isDoubleEncrypted\":false", "\"isDoubleEncrypted\":true");
            r
        };
        let e = export(&[cifrada, rsa, doble], "ana", 0).unwrap();
        assert_eq!((e.items, e.skipped), (0, 3));
        // Entrar: una que dice ser RSA y no lo es, una con un PKCS#8 corto y una sin tipo se omiten; la Ed25519 buena entra.
        let ok = ssh::pkcs8_from_seed(&[3u8; 32]);
        let f = json!({"version": {"major": 1, "minor": 0}, "exporterRpId": "x", "exporterDisplayName": "X", "timestamp": 1,
            "accounts": [{"id": "a", "username": "u", "email": "e", "collections": [], "items": [
                {"id": "1", "title": "RSA", "credentials": [{"type": "ssh-key", "keyType": "ssh-rsa", "privateKey": b64(&ok)}]},
                {"id": "2", "title": "Corta", "credentials": [{"type": "ssh-key", "keyType": "ssh-ed25519", "privateKey": b64(&ok[..40])}]},
                {"id": "3", "title": "Sin tipo", "credentials": [{"type": "ssh-key", "privateKey": b64(&ok)}]},
                {"id": "4", "title": "Buena", "credentials": [{"type": "ssh-key", "keyType": "SSH-ED25519", "privateKey": b64(&ok)}]},
            ]}]})
        .to_string();
        let r = import(&f, &HashSet::new(), 0).unwrap();
        assert_eq!((r.records.len(), r.skipped), (1, 3));
        let d: Value = serde_json::from_str(&r.records[0].data).unwrap();
        assert_eq!(d["title"], "Buena");
        assert_eq!(
            d["sshKeyMetadata"]["publicKey"],
            par.public_openssh.as_str()
        );
    }

    #[test]
    fn la_llave_ecdsa_p256_sale_en_pkcs8_y_vuelve() {
        let (par, _) =
            ssh::openssh_from_pkcs8("ecdsa-sha2-nistp256", &p256_pkcs8(), "ana@equipo").unwrap();
        let e = export(&[ssh_record("s", &par)], "ana", 0).unwrap();
        assert_eq!((e.items, e.skipped), (1, 0));
        let v: Value = serde_json::from_str(&e.json).unwrap();
        let c = &v["accounts"][0]["items"][0]["credentials"][0];
        assert_eq!(c["keyType"], "ecdsa-sha2-nistp256");
        assert_eq!(c["keyComment"], "ana@equipo");
        let back = import(&e.json, &HashSet::new(), 0).unwrap();
        assert_eq!((back.records.len(), back.skipped), (1, 0));
        let d: Value = serde_json::from_str(&back.records[0].data).unwrap();
        assert_eq!(
            d["sshKeyMetadata"]["publicKey"],
            par.public_openssh.as_str()
        );
        assert_eq!(d["sshKeyMetadata"]["keyType"], "ECDSA");
    }

    fn p256_pkcs8() -> Vec<u8> {
        use p256::pkcs8::EncodePrivateKey;
        let key = p256::ecdsa::SigningKey::from_slice(&[7u8; 32]).unwrap();
        key.to_pkcs8_der().unwrap().as_bytes().to_vec()
    }

    #[test]
    fn totp_con_otros_parametros_va_como_enlace() {
        let data = pass(
            "totp",
            json!({"password": "otpauth://totp/x?secret=JBSWY3DPEHPK3PXP&algorithm=SHA256&digits=8&period=60"}),
        );
        let e = export(&[rec("t", data)], "ana", 0).unwrap();
        let v: Value = serde_json::from_str(&e.json).unwrap();
        let t = &v["accounts"][0]["items"][0]["credentials"][0];
        assert_eq!(
            (
                t["algorithm"].as_str(),
                t["digits"].as_u64(),
                t["period"].as_u64()
            ),
            (Some("sha256"), Some(8), Some(60))
        );
        let back = import(&e.json, &HashSet::new(), 0).unwrap();
        let d: Value = serde_json::from_str(&back.records[0].data).unwrap();
        let (_, p) = totp::parse_field(d["password"].as_str().unwrap()).unwrap();
        assert_eq!(
            (p.algorithm, p.digits, p.period),
            (totp::Algorithm::Sha256, 8, 60)
        );
    }

    #[test]
    fn rechaza_lo_que_no_es_cxf_1() {
        let nuevo = json!({"version": {"major": 2, "minor": 0}, "accounts": []}).to_string();
        assert_eq!(
            import(&nuevo, &HashSet::new(), 0).unwrap_err(),
            CoreError::Unsupported
        );
        assert_eq!(
            import("no es json", &HashSet::new(), 0).unwrap_err(),
            CoreError::Format
        );
        let sin = json!({"version": {"major": 1, "minor": 0}}).to_string();
        assert_eq!(
            import(&sin, &HashSet::new(), 0).unwrap_err(),
            CoreError::Format
        );
    }

    #[test]
    fn omite_lo_que_no_conoce_y_la_llave_que_no_es_es256() {
        let f = json!({"version": {"major": 1, "minor": 3}, "exporterRpId": "x", "exporterDisplayName": "X", "timestamp": 1,
            "accounts": [{"id": "a", "username": "u", "email": "e", "collections": [], "items": [
                {"id": "1", "title": "Tarjeta", "credentials": [{"type": "credit-card"}]},
                {"id": "2", "title": "Ed25519", "credentials": [{"type": "passkey", "credentialId": "AQID", "rpId": "x.com",
                    "username": "u", "userDisplayName": "U", "userHandle": "AQ", "key": "AAAA"}]},
                {"id": "3", "title": "Sin credenciales"},
                {"id": "4", "title": "Con extra", "credentials": [{"type": "wifi"}, {"type": "basic-auth",
                    "password": {"fieldType": "concealed-string", "value": "pw"}}]},
            ]}]}).to_string();
        let r = import(&f, &HashSet::new(), 5).unwrap();
        assert_eq!((r.records.len(), r.skipped, r.passkeys), (1, 3, 0));
        // Sin fechas en el archivo, la fecha de importacion.
        let d: Value = serde_json::from_str(&r.records[0].data).unwrap();
        assert_eq!(d["createdAt"], 5);
    }
}
