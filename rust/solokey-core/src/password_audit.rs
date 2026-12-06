//! Salud de las contrasenas en el nucleo (SEC-007): debil, reusada y filtrada (HIBP) sin que las contrasenas
//! lleguen a Dart.
//!
//! Una sola regla para la auditoria y para el aviso de la lista (NUC-13, dueno 2026-12-03):
//! - Se califican `password` y `apiKey` (las notas, TOTP, passkeys y SSH guardan otra cosa en `password`).
//! - Debil: menos de 8; solo letras y menos de 12; o sin letras pero con digitos.
//! - Reusada: otra credencial de **cualquier** tipo tiene la misma (una semilla TOTP igual tambien cuenta).
//!
//! Las longitudes cuentan unidades UTF-16, como `String.length` de Dart.
//!
//! HIBP (k-anonimato): Dart pide al servicio el rango de [`hibp_prefix`] (5 hex) y devuelve el cuerpo a
//! [`hibp_count`]; el hash entero no sale del nucleo.

use serde_json::Value;
use sha1::{Digest, Sha1};
use zeroize::Zeroizing;

/// Por que una contrasena es debil, o `Ok`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Strength {
    Ok,
    /// Menos de 8.
    TooShort,
    /// Solo letras y menos de 12.
    LettersOnly,
    /// Sin letras pero con digitos (`12345678`, `1234!@#$`).
    NoLetters,
}

/// Lo que se sabe de la contrasena de una credencial, sin la contrasena.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PasswordCheck {
    pub id: String,
    /// `None` si el tipo no se califica (nota, TOTP, passkey, SSH).
    pub strength: Option<Strength>,
    /// Otra credencial de cualquier tipo tiene la misma. Siempre `false` si el tipo no se califica.
    pub reused: bool,
}

/// Revisa las credenciales `(id, data)`. Solo devuelve las que tienen contrasena.
pub fn check_all(credentials: &[(String, Value)]) -> Vec<PasswordCheck> {
    let with_pw: Vec<(&str, &str, &str)> = credentials
        .iter()
        .filter_map(|(id, d)| {
            let pw = d
                .get("password")
                .and_then(Value::as_str)
                .filter(|p| !p.is_empty())?;
            Some((
                id.as_str(),
                d.get("type").and_then(Value::as_str).unwrap_or(""),
                pw,
            ))
        })
        .collect();
    with_pw
        .iter()
        .map(|&(id, ty, pw)| PasswordCheck {
            id: id.to_owned(),
            strength: scored(ty).then(|| strength(pw)),
            reused: scored(ty) && with_pw.iter().filter(|(_, _, p)| *p == pw).count() > 1,
        })
        .collect()
}

/// Solo se califican contrasenas y claves API.
fn scored(ty: &str) -> bool {
    matches!(ty, "password" | "apiKey")
}

/// `String.length` de Dart.
fn dart_len(s: &str) -> usize {
    s.encode_utf16().count()
}

fn strength(pw: &str) -> Strength {
    if dart_len(pw) < 8 {
        return Strength::TooShort;
    }
    let letter = pw.chars().any(|c| c.is_ascii_alphabetic());
    let digit = pw.chars().any(|c| c.is_ascii_digit());
    let other = pw.chars().any(|c| !c.is_ascii_alphanumeric());
    if letter && !digit && !other && dart_len(pw) < 12 {
        Strength::LettersOnly
    } else if !letter && digit {
        Strength::NoLetters
    } else {
        Strength::Ok
    }
}

fn sha1_hex(password: &str) -> Zeroizing<String> {
    let digest = Sha1::digest(password.as_bytes());
    let mut s = Zeroizing::new(String::with_capacity(40));
    for b in digest {
        s.push_str(&format!("{b:02X}"));
    }
    s
}

/// Los 5 primeros hex (mayusculas) del SHA-1 de la contrasena: lo unico que va a HIBP.
pub fn hibp_prefix(password: &str) -> String {
    sha1_hex(password)[..5].to_owned()
}

/// Cuantas veces aparece la contrasena en el cuerpo de `range/<prefijo>` de HIBP (`SUFIJO:CUENTA` por linea).
pub fn hibp_count(password: &str, range_body: &str) -> u32 {
    let hash = sha1_hex(password);
    let suffix = &hash[5..];
    range_body
        .lines()
        .filter_map(|l| l.trim().split_once(':'))
        .find(|(s, _)| s.eq_ignore_ascii_case(suffix))
        .and_then(|(_, n)| n.trim().parse().ok())
        .unwrap_or(0)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn c(id: &str, ty: &str, pw: Option<&str>) -> (String, Value) {
        (id.to_owned(), json!({"id": id, "type": ty, "password": pw}))
    }

    fn de<'a>(r: &'a [PasswordCheck], id: &str) -> &'a PasswordCheck {
        r.iter().find(|x| x.id == id).unwrap()
    }

    #[test]
    fn debil_con_la_regla_de_la_lista() {
        let r = check_all(&[
            c("corta", "password", Some("abc1")),
            c("digitos", "password", Some("12345678")),
            c("simbolos_y_digitos", "apiKey", Some("1234!@#$")),
            c("letras", "password", Some("abcdefghij")),
            c("letras_largas", "password", Some("abcdefghijklmnop")),
            c("fuerte", "password", Some("Abcdef1!ghij")),
            c("no_ascii", "password", Some("ñandúesñandú")),
        ]);
        let s = |id| de(&r, id).strength;
        assert_eq!(s("corta"), Some(Strength::TooShort));
        assert_eq!(s("digitos"), Some(Strength::NoLetters));
        assert_eq!(s("simbolos_y_digitos"), Some(Strength::NoLetters));
        assert_eq!(s("letras"), Some(Strength::LettersOnly));
        // NUC-13: la auditoria vieja la daba por debil; la regla de la lista no.
        assert_eq!(s("letras_largas"), Some(Strength::Ok));
        assert_eq!(s("fuerte"), Some(Strength::Ok));
        assert_eq!(s("no_ascii"), Some(Strength::Ok));
    }

    /// NUC-13: la reusada cuenta contra cualquier tipo, pero solo se marca en contrasenas y claves API.
    #[test]
    fn reusada_contra_todos_los_tipos() {
        let r = check_all(&[
            c("pw1", "password", Some("Repeated123")),
            c("api", "apiKey", Some("Repeated123")),
            c("pw_totp", "password", Some("ConTotp123!")),
            c("t", "totp", Some("ConTotp123!")),
            c("pw_ssh", "password", Some("ConSsh123!")),
            c("ssh", "sshKey", Some("ConSsh123!")),
            c("unica", "password", Some("UniqueOne99")),
        ]);
        for id in ["pw1", "api", "pw_totp", "pw_ssh"] {
            assert!(de(&r, id).reused, "{id}");
        }
        assert!(!de(&r, "unica").reused);
        for id in ["t", "ssh"] {
            assert_eq!(de(&r, id).strength, None, "{id}");
            assert!(!de(&r, id).reused, "{id}");
        }
    }

    #[test]
    fn otros_tipos_no_se_califican_y_sin_contrasena_no_sale() {
        let r = check_all(&[
            c("s", "sshKey", Some("abc")),
            c("p", "passkey", Some("abc")),
            c("t", "totp", Some("abc")),
            c("n", "secureNote", Some("123")),
            c("k", "apiKey", Some("abc")),
            c("vacia", "password", Some("")),
            c("nula", "password", None),
        ]);
        for id in ["s", "p", "t", "n"] {
            assert_eq!(de(&r, id).strength, None, "{id}");
            assert!(!de(&r, id).reused, "{id}");
        }
        assert_eq!(de(&r, "k").strength, Some(Strength::TooShort));
        assert!(!r.iter().any(|x| x.id == "vacia" || x.id == "nula"));
    }

    /// Longitud en unidades UTF-16, como Dart: un emoji cuenta 2.
    #[test]
    fn longitud_como_dart() {
        let r = check_all(&[c("e", "password", Some("ab1😀😀😀"))]); // 3 + 6 = 9 unidades, 6 caracteres
        assert_eq!(de(&r, "e").strength, Some(Strength::Ok));
    }

    #[test]
    fn hibp_por_prefijo() {
        // SHA-1("password") = 5BAA61E4C9B93F3F0682250B6CF8331B7EE68FD8
        assert_eq!(hibp_prefix("password"), "5BAA6");
        let cuerpo = "0018A45C4D1DEF81644B54AB7F969B88D65:1\r\n1E4C9B93F3F0682250B6CF8331B7EE68FD8:3861493\r\nFFFF:2";
        assert_eq!(hibp_count("password", cuerpo), 3_861_493);
        assert_eq!(hibp_count("otra cosa", cuerpo), 0);
        assert_eq!(hibp_count("password", "basura sin dos puntos\n"), 0);
        // HIBP manda los sufijos en mayusculas; se compara sin distinguir.
        assert_eq!(
            hibp_count("password", "1e4c9b93f3f0682250b6cf8331b7ee68fd8:7"),
            7
        );
    }
}
