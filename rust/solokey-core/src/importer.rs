//! Importar de otro gestor (NUC-10): CSV (Chrome, Bitwarden, Firefox y el generico de la v1) y texto con enlaces
//! `otpauth://` (Aegis, 2FAS, Google Authenticator por enlace...). El archivo entra en bytes y sale como el mismo
//! [`Contents`] de un respaldo `.skvault`, con cada credencial ya en la forma del registro: la vista previa y la
//! importacion son las del respaldo y ningun secreto vuelve a Dart.
//!
//! Limites: [`MAX_FILE_BYTES`] el archivo (si no, `TooLarge`), [`MAX_ROW_BYTES`] y [`MAX_COLUMNS`] la fila y
//! [`MAX_FIELD_BYTES`] el campo (la fila que se pasa se deja fuera y cuenta en `skipped`).

use serde_json::{json, Map, Value};
use zeroize::Zeroizing;

use crate::backup::{self, BackupFormat, Contents};
use crate::error::CoreError;
use crate::totp;

/// Un CSV de 16 MiB son cientos de miles de credenciales.
pub const MAX_FILE_BYTES: usize = 16 * 1024 * 1024;
/// Una fila (todas sus columnas, con comillas).
pub const MAX_ROW_BYTES: usize = 256 * 1024;
/// Un campo (las notas largas caben).
pub const MAX_FIELD_BYTES: usize = 64 * 1024;
/// Columnas de una fila.
pub const MAX_COLUMNS: usize = 64;
/// Un enlace `otpauth://` (el limite del campo TOTP: la semilla mas larga con su etiqueta y parametros).
pub const MAX_LINK_BYTES: usize = totp::MAX_SECRET_CHARS * 2;

/// Titulo cuando el CSV no trae ninguno (el de la v1).
pub const NO_TITLE: &str = "Sin título";

const TITLE: &[&str] = &["name", "title", "title_name", "nombre"];
const USERNAME: &[&str] = &["login_username", "username", "usuario", "user"];
const PASSWORD: &[&str] = &[
    "login_password",
    "password",
    "contraseña",
    "pass",
    "api_key",
    "key",
];
const WEBSITE: &[&str] = &["login_uri", "website", "url", "uri", "sitio web"];
const NOTES: &[&str] = &["notes", "note", "notas", "desc"];
const TOTP: &[&str] = &["login_totp", "totp", "secret", "otp"];
/// Columnas solo de Bitwarden.
const BW_TYPE: &str = "type";
const BW_FAVORITE: &str = "favorite";
const BW_FIELDS: &str = "fields";

type Row = Vec<Zeroizing<String>>;

/// Un CSV de RFC 4180 (comillas dobles, `""` dentro, fin de linea `\n`, `\r\n` o `\r`) a filas. La fila que se pasa de
/// un limite sale como `None`. Las lineas vacias no salen.
fn rows(text: &str) -> Vec<Option<Row>> {
    let b = text.as_bytes();
    let mut out = Vec::new();
    let mut row: Row = Vec::new();
    let mut field = Zeroizing::new(String::new());
    let mut row_bytes = 0usize;
    let mut bad = false;
    let mut quoted = false;
    // Inicio del trozo literal pendiente de copiar al campo (los separadores son ASCII: cortar ahi respeta UTF-8).
    let mut start = 0usize;
    let mut i = 0usize;

    let flush = |field: &mut Zeroizing<String>, from: usize, to: usize, bad: &mut bool| {
        if *bad || from >= to {
            return;
        }
        if field.len() + (to - from) > MAX_FIELD_BYTES {
            *bad = true;
            field.clear();
            return;
        }
        field.push_str(&text[from..to]);
    };
    let end_field = |row: &mut Row, field: &mut Zeroizing<String>, bad: &mut bool| {
        if *bad {
            field.clear();
            return;
        }
        if row.len() == MAX_COLUMNS {
            *bad = true;
            row.clear();
            field.clear();
            return;
        }
        row.push(std::mem::take(field));
    };

    while i < b.len() {
        let c = b[i];
        row_bytes += 1;
        if row_bytes > MAX_ROW_BYTES && !bad {
            bad = true;
            row.clear();
            field.clear();
        }
        if quoted {
            if c == b'"' {
                flush(&mut field, start, i, &mut bad);
                if b.get(i + 1) == Some(&b'"') {
                    flush(&mut field, i, i + 1, &mut bad);
                    i += 1;
                } else {
                    quoted = false;
                }
                start = i + 1;
            }
        } else {
            match c {
                b'"' => {
                    flush(&mut field, start, i, &mut bad);
                    quoted = true;
                    start = i + 1;
                }
                b',' => {
                    flush(&mut field, start, i, &mut bad);
                    end_field(&mut row, &mut field, &mut bad);
                    start = i + 1;
                }
                b'\r' | b'\n' => {
                    flush(&mut field, start, i, &mut bad);
                    end_field(&mut row, &mut field, &mut bad);
                    if c == b'\r' && b.get(i + 1) == Some(&b'\n') {
                        i += 1;
                    }
                    push_row(&mut out, std::mem::take(&mut row), bad);
                    bad = false;
                    row_bytes = 0;
                    start = i + 1;
                }
                _ => {}
            }
        }
        i += 1;
    }
    flush(&mut field, start, b.len(), &mut bad);
    if !row.is_empty() || !field.is_empty() || bad {
        end_field(&mut row, &mut field, &mut bad);
        push_row(&mut out, row, bad);
    }
    out
}

fn push_row(out: &mut Vec<Option<Row>>, row: Row, bad: bool) {
    if bad {
        out.push(None);
    } else if !(row.is_empty() || row.len() == 1 && row[0].is_empty()) {
        out.push(Some(row));
    }
}

/// El texto UTF-8 del archivo, sin la marca de orden (BOM) que ponen Excel y algunos gestores.
fn text(bytes: &[u8]) -> Result<&str, CoreError> {
    if bytes.len() > MAX_FILE_BYTES {
        return Err(CoreError::TooLarge);
    }
    let bytes = bytes.strip_prefix(b"\xEF\xBB\xBF").unwrap_or(bytes);
    std::str::from_utf8(bytes).map_err(|_| CoreError::Format)
}

/// Lee un CSV. La primera fila son los nombres de columna (sin distinguir mayusculas). `Format` si no es UTF-8 o no
/// tiene cabecera.
pub fn csv(bytes: &[u8], now_ms: i64) -> Result<Contents, CoreError> {
    let text = text(bytes)?;
    let mut it = rows(text).into_iter();
    let header: Vec<String> = match it.next() {
        Some(Some(h)) => h.iter().map(|s| s.trim().to_lowercase()).collect(),
        _ => return Err(CoreError::Format),
    };
    let col = |names: &[&str]| -> Vec<usize> {
        names
            .iter()
            .filter_map(|n| header.iter().position(|h| h == n))
            .collect()
    };
    let cols = Columns {
        title: col(TITLE),
        username: col(USERNAME),
        password: col(PASSWORD),
        website: col(WEBSITE),
        notes: col(NOTES),
        totp: col(TOTP),
        bw_type: header.iter().position(|h| h == BW_TYPE),
        favorite: header.iter().position(|h| h == BW_FAVORITE),
        fields: header.iter().position(|h| h == BW_FIELDS),
        api_key: header.iter().any(|h| h == "api_key" || h == "key"),
    };
    let mut out = empty(BackupFormat::Csv);
    for r in it {
        match r.and_then(|r| csv_row(&cols, &r, now_ms)) {
            Some(c) => out.credentials.push(c),
            None => out.skipped += 1,
        }
    }
    Ok(out)
}

struct Columns {
    title: Vec<usize>,
    username: Vec<usize>,
    password: Vec<usize>,
    website: Vec<usize>,
    notes: Vec<usize>,
    totp: Vec<usize>,
    bw_type: Option<usize>,
    favorite: Option<usize>,
    fields: Option<usize>,
    api_key: bool,
}

/// El primer valor no vacio de esas columnas, recortado (como `_getField` de la v1).
fn get<'a>(row: &'a Row, cols: &[usize]) -> Option<&'a str> {
    cols.iter()
        .filter_map(|&i| row.get(i))
        .map(|s| s.trim())
        .find(|s| !s.is_empty())
}

fn csv_row(c: &Columns, row: &Row, now_ms: i64) -> Option<backup::CredentialItem> {
    let username = get(row, &c.username);
    let password = get(row, &c.password);
    let website = get(row, &c.website);
    let notes = get(row, &c.notes);
    let otp = get(row, &c.totp);
    let title = get(row, &c.title);
    let fields = c.fields.and_then(|i| row.get(i)).map(|s| s.as_str());
    if [title, username, password, website, notes, otp]
        .iter()
        .all(Option::is_none)
    {
        return None;
    }
    // Firefox no tiene columna de nombre: el del sitio.
    let title = title
        .map(str::to_owned)
        .or_else(|| website.and_then(host))
        .unwrap_or_else(|| NO_TITLE.to_owned());

    let lower = title.to_lowercase();
    let bw_note = c
        .bw_type
        .and_then(|i| row.get(i))
        .is_some_and(|t| t.trim().eq_ignore_ascii_case("note"));
    let kind = if otp.is_some() && password.is_none() {
        "totp"
    } else if c.api_key || lower.contains("api key") || lower.contains("apikey") {
        "apiKey"
    } else if bw_note && password.is_none() {
        "secureNote"
    } else {
        "password"
    };

    let mut custom = Vec::new();
    // Un login con 2FA (Bitwarden): la v1 perdia el TOTP; queda como campo secreto.
    if let (Some(_), Some(o)) = (password, otp) {
        custom.push(json!({"label": "TOTP", "value": o, "isSecret": true}));
    }
    // Bitwarden: `nombre: valor` por linea. Se guardan como secretos (el CSV no dice cuales estaban ocultos).
    for line in fields.unwrap_or("").lines() {
        if let Some((k, v)) = line.split_once(": ") {
            if !k.trim().is_empty() || !v.is_empty() {
                custom.push(json!({"label": k.trim(), "value": v, "isSecret": true}));
            }
        }
    }
    let favorite = c
        .favorite
        .and_then(|i| row.get(i))
        .is_some_and(|f| f.trim() == "1" || f.trim().eq_ignore_ascii_case("true"));

    let mut m = Map::new();
    m.insert("id".into(), Value::String(new_id()));
    m.insert("type".into(), kind.into());
    m.insert("title".into(), Value::String(title));
    m.insert("username".into(), opt(username));
    // El TOTP sin contrasena va en `password`, donde lo lee el codigo (y `totp::parse_field` entiende el enlace).
    m.insert("password".into(), opt(password.or(otp)));
    m.insert("website".into(), opt(website));
    m.insert("notes".into(), opt(notes));
    m.insert("customFields".into(), Value::Array(custom));
    m.insert("isFavorite".into(), Value::Bool(favorite));
    m.insert("createdAt".into(), now_ms.into());
    m.insert("updatedAt".into(), now_ms.into());
    item(m)
}

/// El host de un sitio (`https://user@www.ejemplo.com:8443/x` da `www.ejemplo.com`), para titular lo de Firefox.
fn host(url: &str) -> Option<String> {
    let rest = url.split_once("://").map_or(url, |(_, r)| r);
    let auth = rest.split(['/', '?', '#']).next()?;
    let auth = auth.rsplit_once('@').map_or(auth, |(_, h)| h);
    let h = if auth.starts_with('[') {
        auth.split_inclusive(']').next()?
    } else {
        auth.split(':').next()?
    };
    (!h.is_empty()).then(|| h.to_owned())
}

fn opt(v: Option<&str>) -> Value {
    v.map_or(Value::Null, |s| Value::String(s.to_owned()))
}

/// El registro pasa por el normalizador del respaldo (la misma forma y el mismo `dup_key`).
fn item(m: Map<String, Value>) -> Option<backup::CredentialItem> {
    backup::credential(&Value::Object(m), 0)
}

fn new_id() -> String {
    backup::new_uuid()
}

fn empty(format: BackupFormat) -> Contents {
    Contents {
        format,
        credentials: Vec::new(),
        folders: Vec::new(),
        skipped: 0,
    }
}

// ── otpauth ──────────────────────────────────────────────────────────────────────────────────────────────────────

/// Un enlace `otpauth://totp/...` leido.
pub struct Link {
    /// `issuer=`, o lo de antes de `:` en la etiqueta.
    pub issuer: Option<String>,
    /// Lo de despues de `:` en la etiqueta (o la etiqueta entera).
    pub account: Option<String>,
    /// Lo que se guarda en el campo del TOTP: la semilla tal cual si los parametros son los de siempre (SHA-1, 6,
    /// 30), o el enlace entero si no, para que el codigo salga con su algoritmo, digitos y periodo.
    pub field: Zeroizing<String>,
    /// SHA-1, 6 digitos y 30 s.
    pub standard: bool,
}

/// Lee un enlace `otpauth://totp/...` (sin distinguir mayusculas en esquema y tipo). `None` si no es TOTP, no tiene
/// semilla valida o sus parametros no se pueden generar: lo que [`totp::parse_field`] no acepte.
pub fn parse_link(raw: &str) -> Option<Link> {
    let t = raw.trim();
    if t.len() > MAX_LINK_BYTES {
        return None;
    }
    let (_, params) = totp::parse_field(t)?;
    // Lo que no se puede generar no entra (ni con 10 digitos ni con periodo 0).
    if !t.get(..10)?.eq_ignore_ascii_case("otpauth://")
        || !(6..=8).contains(&params.digits)
        || !(1..=300).contains(&params.period)
    {
        return None;
    }
    let (path, query) = t[15..].split_once('?')?;
    let query = query.split('#').next()?;
    let mut issuer = None;
    let mut secret = None;
    for pair in query.split('&') {
        let (k, v) = pair.split_once('=').unwrap_or((pair, ""));
        if k.eq_ignore_ascii_case("issuer") {
            issuer = decode_text(v, true);
        } else if k.eq_ignore_ascii_case("secret") {
            secret = totp::percent_decode(v)
                .and_then(|b| String::from_utf8(b.to_vec()).ok())
                .map(Zeroizing::new);
        }
    }
    let label = decode_text(path, false).unwrap_or_default();
    let (prefix, account) = match label.split_once(':') {
        Some((p, a)) => (Some(p.trim()), a.trim()),
        None => (None, label.trim()),
    };
    let issuer = issuer
        .map(|s| s.trim().to_owned())
        .filter(|s| !s.is_empty())
        .or_else(|| prefix.filter(|p| !p.is_empty()).map(str::to_owned));
    let account = (!account.is_empty()).then(|| account.to_owned());
    let standard = params == totp::DEFAULT;
    let field = if standard {
        Zeroizing::new(secret?.trim().to_owned())
    } else {
        Zeroizing::new(t.to_owned())
    };
    Some(Link {
        issuer,
        account,
        field,
        standard,
    })
}

/// Texto de un trozo de URI: `%XX` (y `+` como espacio en la consulta). `None` si no es UTF-8.
fn decode_text(s: &str, plus: bool) -> Option<String> {
    let s = if plus {
        std::borrow::Cow::Owned(s.replace('+', " "))
    } else {
        std::borrow::Cow::Borrowed(s)
    };
    let b = totp::percent_decode(&s)?;
    String::from_utf8(b.to_vec()).ok()
}

/// Marca del paquete de migracion de Google Authenticator (protobuf en base64), que no se lee.
const MIGRATION: &str = "otpauth-migration://";

/// Lee cada enlace `otpauth://` del texto (separados por espacios, lineas o dentro de otro texto, hasta un espacio,
/// comilla o `<>`). Los HOTP, los que no tienen semilla y los rotos cuentan en `skipped`. `Unsupported` si no hay
/// ninguno y trae un `otpauth-migration://`.
pub fn otpauth(bytes: &[u8], now_ms: i64) -> Result<Contents, CoreError> {
    if bytes.len() > MAX_FILE_BYTES {
        return Err(CoreError::TooLarge);
    }
    // Como la v1 (`allowMalformed`): lo que no es UTF-8 no puede ser parte de un enlace.
    let text = Zeroizing::new(String::from_utf8_lossy(bytes).into_owned());
    let lower = Zeroizing::new(text.to_ascii_lowercase());
    let mut out = empty(BackupFormat::Otpauth);
    let mut at = 0;
    while let Some(off) = lower[at..].find("otpauth://") {
        let s = at + off;
        let end = text[s..]
            .find(|c: char| c.is_whitespace() || matches!(c, '"' | '\'' | '<' | '>'))
            .map_or(text.len(), |e| s + e);
        at = end;
        match parse_link(&text[s..end]).and_then(|l| link_item(l, now_ms)) {
            Some(c) => out.credentials.push(c),
            None => out.skipped += 1,
        }
    }
    if out.credentials.is_empty() && lower.contains(MIGRATION) {
        return Err(CoreError::Unsupported);
    }
    Ok(out)
}

fn link_item(l: Link, now_ms: i64) -> Option<backup::CredentialItem> {
    let title = l
        .issuer
        .clone()
        .or_else(|| l.account.clone())
        .unwrap_or_else(|| "TOTP".to_owned());
    let mut m = Map::new();
    m.insert("id".into(), Value::String(new_id()));
    m.insert("type".into(), "totp".into());
    m.insert("title".into(), Value::String(title));
    m.insert("username".into(), opt(l.account.as_deref()));
    m.insert(
        "password".into(),
        Value::String(l.field.as_str().to_owned()),
    );
    m.insert("createdAt".into(), now_ms.into());
    m.insert("updatedAt".into(), now_ms.into());
    item(m)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::Value;

    fn data(c: &backup::CredentialItem) -> Value {
        serde_json::from_str(&c.data).unwrap()
    }

    #[test]
    fn el_csv_de_rfc_4180_con_comillas_saltos_y_bom() {
        let r = rows("a,\"b,c\",\"d \"\"e\"\"\"\r\n\"linea\nsegunda\",ñ,🔑\r\rx\n");
        let r: Vec<Vec<String>> = r
            .into_iter()
            .map(|r| r.unwrap().iter().map(|s| s.to_string()).collect())
            .collect();
        assert_eq!(
            r,
            vec![
                vec!["a", "b,c", "d \"e\""],
                vec!["linea\nsegunda", "ñ", "🔑"],
                vec!["x"],
            ]
        );
        // Sin salto final y con columnas vacias.
        let r = rows("a,,\n,b");
        assert_eq!(r.len(), 2);
        assert_eq!(r[1].as_ref().unwrap().len(), 2);
        let c = csv(b"\xEF\xBB\xBFname,password\nx,y\n", 1).unwrap();
        assert_eq!(c.credentials.len(), 1);
        assert_eq!(data(&c.credentials[0])["title"], "x");
    }

    #[test]
    fn chrome_bitwarden_firefox_y_el_generico() {
        let chrome = "name,url,username,password,note\n\
                      Correo,https://mail.ejemplo.com/,ana,s3creta,nota\n";
        let c = csv(chrome.as_bytes(), 7).unwrap();
        let d = data(&c.credentials[0]);
        assert_eq!(
            (
                d["type"].as_str(),
                d["title"].as_str(),
                d["username"].as_str()
            ),
            (Some("password"), Some("Correo"), Some("ana"))
        );
        assert_eq!(d["password"], "s3creta");
        assert_eq!(d["website"], "https://mail.ejemplo.com/");
        assert_eq!(d["notes"], "nota");
        assert_eq!(
            (d["createdAt"].as_i64(), d["updatedAt"].as_i64()),
            (Some(7), Some(7))
        );
        assert_eq!(c.format, BackupFormat::Csv);

        let bw = "folder,favorite,type,name,notes,fields,reprompt,login_uri,login_username,login_password,login_totp\n\
                  ,1,login,Banco,,\"PIN: 1234\nPregunta: perro\",0,https://banco.mx,ana,clave,JBSWY3DPEHPK3PXP\n\
                  ,,login,Solo 2FA,,,0,,ana,,otpauth://totp/X:ana?secret=JBSWY3DPEHPK3PXP&digits=8\n\
                  ,,note,Nota segura,texto largo,,0,,,,\n";
        let c = csv(bw.as_bytes(), 0).unwrap();
        assert_eq!(c.skipped, 0);
        let d = data(&c.credentials[0]);
        assert_eq!(d["type"], "password");
        assert_eq!(d["isFavorite"], true);
        assert_eq!(d["password"], "clave");
        let f = d["customFields"].as_array().unwrap();
        assert_eq!(f.len(), 3);
        assert_eq!(
            f[0],
            json!({"label": "TOTP", "value": "JBSWY3DPEHPK3PXP", "isSecret": true})
        );
        assert_eq!(
            f[1],
            json!({"label": "PIN", "value": "1234", "isSecret": true})
        );
        assert_eq!(f[2]["label"], "Pregunta");
        let d = data(&c.credentials[1]);
        assert_eq!(d["type"], "totp");
        assert_eq!(d["isFavorite"], false);
        // El enlace va entero: el nucleo lo lee con sus 8 digitos.
        let (_, p) = totp::parse_field(d["password"].as_str().unwrap()).unwrap();
        assert_eq!(p.digits, 8);
        let d = data(&c.credentials[2]);
        assert_eq!(d["type"], "secureNote");
        assert_eq!(d["notes"], "texto largo");

        let firefox = "\"url\",\"username\",\"password\",\"httpRealm\",\"formActionOrigin\",\"guid\",\"timeCreated\"\n\
                       \"https://user@www.ejemplo.com:8443/entrar\",\"ana\",\"x\",,\"\",\"{1}\",\"1\"\n\
                       \"\",\"solo\",\"y\",,,,\n";
        let c = csv(firefox.as_bytes(), 0).unwrap();
        assert_eq!(data(&c.credentials[0])["title"], "www.ejemplo.com");
        assert_eq!(data(&c.credentials[1])["title"], NO_TITLE);

        // El generico de la v1: alias en espanol, mayusculas y el tipo api key.
        let g = "Nombre,Usuario,Contraseña,Sitio web,Notas\n\
                 Mi API Key,,abc,,\n\
                 x,,,,\n";
        let c = csv(g.as_bytes(), 0).unwrap();
        assert_eq!(data(&c.credentials[0])["type"], "apiKey");
        assert_eq!(data(&c.credentials[0])["password"], "abc");
        assert_eq!(data(&c.credentials[1])["type"], "password");
        let c = csv(b"name,api_key\nServicio,k\n", 0).unwrap();
        assert_eq!(data(&c.credentials[0])["type"], "apiKey");
    }

    #[test]
    fn lo_que_no_sirve_se_cuenta_y_no_entra() {
        // Una fila sin nada, una con mas columnas que el limite y una con un campo demasiado largo.
        let ancho = vec!["x"; MAX_COLUMNS + 1].join(",");
        let largo = "a".repeat(MAX_FIELD_BYTES + 1);
        let s = format!("name,password\n,\n{ancho}\nok,1\n\"{largo}\",2\nbien,3\n");
        let c = csv(s.as_bytes(), 0).unwrap();
        let t: Vec<String> = c
            .credentials
            .iter()
            .map(|c| data(c)["title"].as_str().unwrap().to_owned())
            .collect();
        assert_eq!(t, ["ok", "bien"]);
        assert_eq!(c.skipped, 3);
        // Una comilla sin cerrar se come el resto: es una fila que se pasa del limite, no el archivo entero.
        let s = format!("name,password\nx,\"{}\n", "b".repeat(MAX_ROW_BYTES));
        let c = csv(s.as_bytes(), 0).unwrap();
        assert_eq!((c.credentials.len(), c.skipped), (0, 1));
        // Cada credencial tiene su id.
        let c = csv(b"name\na\nb\n", 0).unwrap();
        assert_ne!(c.credentials[0].id, c.credentials[1].id);

        assert!(matches!(csv(b"", 0), Err(CoreError::Format)));
        assert!(matches!(csv(b"name\n\xff\n", 0), Err(CoreError::Format)));
        let grande = vec![b'a'; MAX_FILE_BYTES + 1];
        assert!(matches!(csv(&grande, 0), Err(CoreError::TooLarge)));
        assert!(matches!(otpauth(&grande, 0), Err(CoreError::TooLarge)));
    }

    #[test]
    fn el_texto_con_enlaces_otpauth() {
        let t = "Exportado:\n\
                 otpauth://totp/GitHub:ana%40ejemplo.com?secret=JBSWY3DPEHPK3PXP&issuer=GitHub\n\
                 <a href=\"OTPAUTH://TOTP/Banco%20%C3%B1?secret=GEZDGNBVGY3TQOJQ&algorithm=SHA256\">x</a>\n\
                 otpauth://totp/?secret=JBSWY3DPEHPK3PXP\n\
                 otpauth://hotp/Viejo?secret=JBSWY3DPEHPK3PXP&counter=1\n\
                 otpauth://totp/SinSemilla?issuer=X otpauth://totp/Mala?secret=0189\n\
                 otpauth://totp/Ana?secret=JBSWY3DPEHPK3PXP&issuer=Mi+Banco&period=60";
        let c = otpauth(t.as_bytes(), 5).unwrap();
        assert_eq!(c.format, BackupFormat::Otpauth);
        assert_eq!(c.skipped, 3, "HOTP, sin semilla y semilla rota");
        let d: Vec<Value> = c.credentials.iter().map(data).collect();
        assert_eq!(d.len(), 4);
        assert!(d.iter().all(|d| d["type"] == "totp"));
        assert_eq!(
            (
                d[0]["title"].as_str(),
                d[0]["username"].as_str(),
                d[0]["password"].as_str()
            ),
            (
                Some("GitHub"),
                Some("ana@ejemplo.com"),
                Some("JBSWY3DPEHPK3PXP")
            )
        );
        // SHA-256: va el enlace entero.
        assert_eq!(d[1]["title"], "Banco ñ");
        assert_eq!(d[1]["username"], "Banco ñ");
        let (_, p) = totp::parse_field(d[1]["password"].as_str().unwrap()).unwrap();
        assert_eq!(p.algorithm, totp::Algorithm::Sha256);
        assert_eq!(d[2]["title"], "TOTP");
        assert_eq!(d[3]["title"], "Mi Banco");
        assert_eq!(d[3]["username"], "Ana");
        assert!(d[3]["password"].as_str().unwrap().starts_with("otpauth://"));

        assert!(matches!(
            otpauth(b"otpauth-migration://offline?data=CjEKCkhlbGxv", 0),
            Err(CoreError::Unsupported)
        ));
        let c = otpauth(b"nada aqui", 0).unwrap();
        assert_eq!((c.credentials.len(), c.skipped), (0, 0));
    }

    #[test]
    fn el_enlace_del_formulario() {
        let l =
            parse_link("  otpauth://totp/ACME%20Co:jo%C3%A9@x.com?secret=jbsw%20y3dp&issuer=  ")
                .unwrap();
        assert_eq!(l.issuer.as_deref(), Some("ACME Co"));
        assert_eq!(l.account.as_deref(), Some("joé@x.com"));
        assert_eq!(l.field.as_str(), "jbsw y3dp");
        assert!(l.standard);
        let l = parse_link("otpauth://totp/x?secret=JBSWY3DPEHPK3PXP&digits=7").unwrap();
        assert!(!l.standard);
        assert_eq!(
            l.field.as_str(),
            "otpauth://totp/x?secret=JBSWY3DPEHPK3PXP&digits=7"
        );
        for mal in [
            "",
            "https://ejemplo.com/?secret=JBSWY3DPEHPK3PXP",
            "otpauth://totp/x?issuer=X",
            "otpauth://hotp/x?secret=JBSWY3DPEHPK3PXP",
            "otpauth://totp/x?secret=JBSWY3DPEHPK3PXP&digits=9",
            "JBSWY3DPEHPK3PXP",
        ] {
            assert!(parse_link(mal).is_none(), "{mal}");
        }
        let largo = format!(
            "otpauth://totp/{}?secret=JBSWY3DPEHPK3PXP",
            "a".repeat(MAX_LINK_BYTES)
        );
        assert!(parse_link(&largo).is_none());
    }

    #[test]
    fn el_host_de_un_sitio() {
        assert_eq!(host("https://a.b/c").as_deref(), Some("a.b"));
        assert_eq!(host("a.b:80?x").as_deref(), Some("a.b"));
        assert_eq!(host("http://[::1]:8080/").as_deref(), Some("[::1]"));
        assert_eq!(host("https:///x"), None);
    }
}
