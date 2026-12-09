//! Exportar e importar con CXF (NUC-5) para Flutter. El archivo va en **texto plano** (asi lo define el formato) y lo
//! escribe y lo lee el nucleo por ruta: el contenido no pasa por Dart. Quien llama avisa al usuario de que el archivo
//! lleva sus llaves a la vista y que hay que borrarlo al terminar.

use std::collections::HashSet;
use std::path::Path;

use serde_json::Value;
use zeroize::Zeroizing;

use crate::api::error::CoreFailure;
use crate::api::vault::VaultHandle;
use crate::cxf;
use crate::error::CoreError;

/// Lo que se escribio.
#[derive(Debug, Clone, Copy)]
pub struct CxfExportSummary {
    /// Elementos en el archivo.
    pub items: u32,
    /// De ellos, passkeys.
    pub passkeys: u32,
    /// Registros que no se pudieron exportar (llaves SSH, doble cifrado, passkeys de respaldo sin llave propia).
    pub skipped: u32,
}

/// Lo que entro a la boveda.
#[derive(Debug, Clone, Copy)]
pub struct CxfImportSummary {
    /// Registros nuevos.
    pub imported: u32,
    /// De ellos, passkeys (ya firmables).
    pub passkeys: u32,
    /// Elementos del archivo que no se importaron.
    pub skipped: u32,
}

/// Escribe en `path` un archivo CXF 1.0 con las credenciales vivas de la boveda. `account` es el nombre de la cuenta
/// que se anota en el archivo (cualquier texto). `now_ms`: la hora de ahora, en milisegundos.
pub fn cxf_export(
    vault: &VaultHandle,
    path: String,
    account: String,
    now_ms: i64,
) -> Result<CxfExportSummary, CoreFailure> {
    let e =
        vault.with_vault(|v| cxf::export(&v.list(Some("credential"), false), &account, now_ms))?;
    let json = Zeroizing::new(e.json);
    std::fs::write(Path::new(&path), json.as_bytes()).map_err(|e| CoreError::Io(e.to_string()))?;
    Ok(CxfExportSummary {
        items: e.items as u32,
        passkeys: e.passkeys as u32,
        skipped: e.skipped as u32,
    })
}

/// Lee el archivo CXF de `path` y agrega a la boveda lo que reconoce (registros nuevos, con id nuevo). Las passkeys que
/// ya estan (mismo identificador de credencial) no se duplican. `Unsupported` si el archivo no es CXF 1.x.
pub fn cxf_import(
    vault: &VaultHandle,
    path: String,
    now_ms: i64,
) -> Result<CxfImportSummary, CoreFailure> {
    let p = Path::new(&path);
    let len = std::fs::metadata(p)
        .map_err(|e| CoreError::Io(e.to_string()))?
        .len();
    if len > cxf::MAX_FILE_BYTES as u64 {
        return Err(CoreError::TooLarge.into());
    }
    let text =
        Zeroizing::new(std::fs::read_to_string(p).map_err(|e| CoreError::Io(e.to_string()))?);
    vault.with_vault(|v| {
        let existing: HashSet<String> = v
            .list(Some("credential"), false)
            .into_iter()
            .filter_map(|r| {
                let d: Value = serde_json::from_str(&r.data).ok()?;
                (d.get("type")?.as_str()? == "passkey")
                    .then(|| {
                        d.pointer("/passkeyMetadata/credentialId")?
                            .as_str()
                            .map(str::to_owned)
                    })
                    .flatten()
            })
            .collect();
        let r = cxf::import(&text, &existing, now_ms)?;
        v.put_many(&r.records)?;
        Ok(CxfImportSummary {
            imported: r.records.len() as u32,
            passkeys: r.passkeys as u32,
            skipped: r.skipped as u32,
        })
    })
}
