//! Los secretos de un registro solo salen del nucleo al revelar o copiar (SEC-007).
//!
//! La lista y el detalle reciben el registro **redactado**: cada secreto presente va como `null` y su ruta se anota
//! en `_secrets`, para que la pantalla sepa que hay algo sin tenerlo. El valor se pide con [`secret_at`] en el
//! momento. Escribir un registro redactado (ocultar, reordenar, mover de carpeta) conserva los secretos guardados:
//! [`merge`] copia los que llegan `null` y siguen anotados. Para borrar uno, se quita de `_secrets` y va `null`. La
//! marca nunca se guarda.
//!
//! Secretos por tipo de registro:
//! - `credential`: `password` (tambien la semilla TOTP y la llave de la passkey), `notes` si es `secureNote` (el
//!   cuerpo de la nota, decision del dueno 2026-12-03), `sshKeyMetadata.privateKey`, `sshKeyMetadata.passphrase` y
//!   `customFields.N` (el `value`) si `isSecret`.
//! - `history`: lo mismo, y `notes` siempre (el historial no guarda el tipo).

use serde_json::Value;

use crate::error::CoreError;

/// Lo que muestra `{:?}` en lugar de un secreto (SEC-014): solo cuanto mide.
pub struct Hidden(pub usize);

impl std::fmt::Debug for Hidden {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "<oculto, {} bytes>", self.0)
    }
}

/// Lista de rutas de los secretos presentes en un registro redactado.
pub const MARKER: &str = "_secrets";

const SSH: &str = "sshKeyMetadata";
const CUSTOM: &str = "customFields";

/// Si `kind` tiene secretos.
pub fn has_secrets(kind: &str) -> bool {
    matches!(kind, "credential" | "history")
}

/// Rutas de los secretos presentes (cadena no vacia) en `data`, en orden estable.
pub fn secret_paths(kind: &str, data: &Value) -> Vec<String> {
    candidates(kind, data)
        .into_iter()
        .filter(|p| matches!(get(data, p), Some(Value::String(v)) if !v.is_empty()))
        .collect()
}

/// Copia de `data` con cada secreto presente en `null` y sus rutas en [`MARKER`]. Los tipos sin secretos salen
/// iguales y sin marca.
pub fn redact(kind: &str, data: &Value) -> Value {
    if !has_secrets(kind) {
        return data.clone();
    }
    let paths = secret_paths(kind, data);
    let mut out = data.clone();
    for p in &paths {
        if let Some(slot) = get_mut(&mut out, p) {
            *slot = Value::Null;
        }
    }
    if let Value::Object(m) = &mut out {
        m.insert(
            MARKER.to_owned(),
            Value::Array(paths.into_iter().map(Value::String).collect()),
        );
    }
    out
}

/// El secreto de `path` en `data`, o `None` si esta vacio o no existe. `Format` si `path` no es un secreto de
/// este registro (no se puede leer cualquier campo por aqui).
pub fn secret_at(kind: &str, data: &Value, path: &str) -> Result<Option<String>, CoreError> {
    if !candidates(kind, data).iter().any(|p| p == path) {
        return Err(CoreError::Format);
    }
    Ok(match get(data, path) {
        Some(Value::String(v)) if !v.is_empty() => Some(v.clone()),
        _ => None,
    })
}

/// El JSON `data` lleva la marca arriba (un valor con el texto "_secrets" no cuenta).
pub fn has_marker(data: &str) -> bool {
    serde_json::from_str::<Value>(data)
        .ok()
        .and_then(|v| v.as_object().map(|m| m.contains_key(MARKER)))
        .unwrap_or(false)
}

/// Prepara para guardar un registro que llega de Dart. Sin [`MARKER`], tal cual. Con marca, cada ruta anotada que
/// llega `null` toma el valor de `stored` (el guardado); la marca se quita. `NotFound` si hace falta el guardado y
/// no hay; `Format` si la marca no es una lista de rutas de secretos validas para este registro, o si un campo
/// propio cambio de nombre (el indice ya no seria el mismo campo).
pub fn merge(kind: &str, mut incoming: Value, stored: Option<&Value>) -> Result<Value, CoreError> {
    let marker = match incoming.as_object_mut() {
        Some(m) => m.remove(MARKER),
        None => None,
    };
    let Some(marker) = marker else {
        return Ok(incoming);
    };
    if !has_secrets(kind) {
        return Err(CoreError::Format);
    }
    let Value::Array(paths) = marker else {
        return Err(CoreError::Format);
    };
    let allowed = candidates(kind, &incoming);
    for p in paths {
        let Value::String(p) = p else {
            return Err(CoreError::Format);
        };
        if !allowed.contains(&p) {
            return Err(CoreError::Format);
        }
        if !matches!(get(&incoming, &p), None | Some(Value::Null)) {
            continue; // llego un valor nuevo
        }
        let stored = stored.ok_or(CoreError::NotFound)?;
        if !candidates(kind, stored).contains(&p) || !same_field(&incoming, stored, &p) {
            return Err(CoreError::Format);
        }
        let value = get(stored, &p).cloned().unwrap_or(Value::Null);
        *get_mut(&mut incoming, &p).ok_or(CoreError::Format)? = value;
    }
    Ok(incoming)
}

/// Rutas que pueden ser secreto en este registro, esten llenas o no.
fn candidates(kind: &str, data: &Value) -> Vec<String> {
    if !has_secrets(kind) {
        return Vec::new();
    }
    let mut out = vec!["password".to_owned()];
    if kind == "history" || data.get("type").and_then(Value::as_str) == Some("secureNote") {
        out.push("notes".to_owned());
    }
    if data.get(SSH).is_some_and(Value::is_object) {
        out.push(format!("{SSH}.privateKey"));
        out.push(format!("{SSH}.passphrase"));
    }
    if let Some(fields) = data.get(CUSTOM).and_then(Value::as_array) {
        for (i, f) in fields.iter().enumerate() {
            if f.get("isSecret").and_then(Value::as_bool) == Some(true) {
                out.push(format!("{CUSTOM}.{i}"));
            }
        }
    }
    out
}

/// Un campo propio es el mismo si conserva la etiqueta (las demas rutas son fijas).
fn same_field(a: &Value, b: &Value, path: &str) -> bool {
    match path
        .strip_prefix("customFields.")
        .and_then(|i| i.parse::<usize>().ok())
    {
        Some(i) => {
            let label = |v: &Value| v.get(CUSTOM)?.get(i)?.get("label").cloned();
            label(a).is_some() && label(a) == label(b)
        }
        None => true,
    }
}

/// `password`, `notes`, `sshKeyMetadata.x` o `customFields.N` (el `value` del campo N).
fn get<'a>(data: &'a Value, path: &str) -> Option<&'a Value> {
    match path.split_once('.') {
        None => data.get(path),
        Some((CUSTOM, i)) => data
            .get(CUSTOM)?
            .get(i.parse::<usize>().ok()?)?
            .get("value"),
        Some((obj, key)) => data.get(obj)?.get(key),
    }
}

fn get_mut<'a>(data: &'a mut Value, path: &str) -> Option<&'a mut Value> {
    let (obj, slot) = match path.split_once('.') {
        None => (data, path),
        Some((CUSTOM, i)) => (
            data.get_mut(CUSTOM)?.get_mut(i.parse::<usize>().ok()?)?,
            "value",
        ),
        Some((obj, key)) => (data.get_mut(obj)?, key),
    };
    let m = obj.as_object_mut()?;
    Some(m.entry(slot.to_owned()).or_insert(Value::Null))
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    /// Una credencial con todos los secretos posibles llenos.
    fn llena() -> Value {
        json!({
            "id": "c1", "type": "password", "title": "Banco", "username": "ana",
            "password": "S3cr3to-pass", "website": "https://banco.example", "notes": "nota visible",
            "customFields": [
                {"label": "PIN", "value": "4321-pin", "isSecret": true},
                {"label": "Sucursal", "value": "Centro", "isSecret": false},
                {"label": "Vacio", "value": "", "isSecret": true}
            ],
            "sshKeyMetadata": {"privateKey": "-----BEGIN llave-----", "publicKey": "ssh-ed25519 AAA",
                               "passphrase": "frase-ssh", "keyType": "Ed25519"},
            "updatedAt": 1
        })
    }

    const SECRETOS: [&str; 4] = [
        "S3cr3to-pass",
        "4321-pin",
        "-----BEGIN llave-----",
        "frase-ssh",
    ];

    #[test]
    fn redactar_quita_todos_los_secretos_y_anota_cuales_hay() {
        let r = redact("credential", &llena());
        let texto = r.to_string();
        for s in SECRETOS {
            assert!(!texto.contains(s), "{s}");
        }
        assert_eq!(
            r[MARKER],
            json!([
                "password",
                "sshKeyMetadata.privateKey",
                "sshKeyMetadata.passphrase",
                "customFields.0"
            ])
        );
        // Lo que se ve sigue: titulo, usuario, notas de una contrasena, campo no secreto, llave publica.
        assert_eq!(r["title"], "Banco");
        assert_eq!(r["username"], "ana");
        assert_eq!(r["notes"], "nota visible");
        assert_eq!(r["customFields"][1]["value"], "Centro");
        assert_eq!(r["customFields"][0]["label"], "PIN");
        assert_eq!(r["sshKeyMetadata"]["publicKey"], "ssh-ed25519 AAA");
        assert_eq!(r["password"], Value::Null);
    }

    #[test]
    fn el_cuerpo_de_la_nota_segura_es_secreto() {
        let nota =
            json!({"id": "n", "type": "secureNote", "title": "Caja", "notes": "combinacion 12-34"});
        let r = redact("credential", &nota);
        assert_eq!(r["notes"], Value::Null);
        assert_eq!(r[MARKER], json!(["notes"]));
        assert_eq!(
            secret_at("credential", &nota, "notes").unwrap().as_deref(),
            Some("combinacion 12-34")
        );
        // En el historial no hay tipo: las notas siempre son secretas.
        let h = json!({"id": "h", "password": "vieja-1", "notes": "algo"});
        assert_eq!(redact("history", &h)[MARKER], json!(["password", "notes"]));
    }

    #[test]
    fn otros_tipos_salen_iguales() {
        let carpeta = json!({"id": "f", "name": "Trabajo", "password": "no es secreto aqui"});
        assert_eq!(redact("folder", &carpeta), carpeta);
    }

    #[test]
    fn revelar_da_el_valor_solo_de_un_secreto() {
        let c = llena();
        let s = |p| secret_at("credential", &c, p).unwrap();
        assert_eq!(s("password").as_deref(), Some("S3cr3to-pass"));
        assert_eq!(s("customFields.0").as_deref(), Some("4321-pin"));
        assert_eq!(s("sshKeyMetadata.passphrase").as_deref(), Some("frase-ssh"));
        assert_eq!(s("customFields.2"), None); // secreto vacio
                                               // Lo que no es secreto no se lee por aqui.
        for p in [
            "title",
            "username",
            "notes",
            "customFields.1",
            "sshKeyMetadata.publicKey",
            "customFields.9",
            "x.y",
        ] {
            assert_eq!(
                secret_at("credential", &c, p),
                Err(CoreError::Format),
                "{p}"
            );
        }
    }

    /// Ocultar, reordenar o mover de carpeta escriben el registro redactado: los secretos siguen.
    #[test]
    fn escribir_redactado_conserva_los_secretos() {
        let guardada = llena();
        let mut r = redact("credential", &guardada);
        r["isHidden"] = json!(true);
        r["folderId"] = json!("f2");
        let m = merge("credential", r, Some(&guardada)).unwrap();
        assert!(m.get(MARKER).is_none(), "la marca no se guarda");
        for p in [
            "password",
            "customFields.0",
            "sshKeyMetadata.privateKey",
            "sshKeyMetadata.passphrase",
        ] {
            assert_eq!(
                secret_at("credential", &m, p).unwrap(),
                secret_at("credential", &guardada, p).unwrap()
            );
        }
        assert_eq!(m["isHidden"], true);
        assert_eq!(m["folderId"], "f2");
    }

    #[test]
    fn cambiar_o_borrar_un_secreto_redactado() {
        let guardada = llena();
        let mut r = redact("credential", &guardada);
        r["password"] = json!("nueva-pass");
        // Borrar la frase: fuera de la marca y en null.
        let lista: Vec<Value> = r[MARKER]
            .as_array()
            .unwrap()
            .iter()
            .filter(|p| *p != "sshKeyMetadata.passphrase")
            .cloned()
            .collect();
        r[MARKER] = Value::Array(lista);
        let m = merge("credential", r, Some(&guardada)).unwrap();
        assert_eq!(m["password"], "nueva-pass");
        assert_eq!(m["sshKeyMetadata"]["passphrase"], Value::Null);
        assert_eq!(m["sshKeyMetadata"]["privateKey"], "-----BEGIN llave-----");
    }

    #[test]
    fn sin_marca_se_guarda_tal_cual() {
        let c = llena();
        assert_eq!(merge("credential", c.clone(), None).unwrap(), c);
    }

    #[test]
    fn una_marca_que_no_cuadra_no_se_guarda() {
        let guardada = llena();
        let r = redact("credential", &guardada);
        // Redactado sin el registro guardado: no hay de donde copiar.
        assert_eq!(
            merge("credential", r.clone(), None),
            Err(CoreError::NotFound)
        );
        // Marca que no es lista, o con una ruta que no es secreto.
        let mut x = r.clone();
        x[MARKER] = json!("password");
        assert_eq!(
            merge("credential", x, Some(&guardada)),
            Err(CoreError::Format)
        );
        let mut x = r.clone();
        x[MARKER] = json!(["title"]);
        assert_eq!(
            merge("credential", x, Some(&guardada)),
            Err(CoreError::Format)
        );
        // Un campo propio que cambio de nombre: el indice ya no es el mismo campo.
        let mut x = r.clone();
        x["customFields"][0]["label"] = json!("Otro");
        assert_eq!(
            merge("credential", x, Some(&guardada)),
            Err(CoreError::Format)
        );
        // Marca en un tipo sin secretos.
        let f = json!({"id": "f", "name": "x", MARKER: []});
        assert_eq!(merge("folder", f, None), Err(CoreError::Format));
    }
}
