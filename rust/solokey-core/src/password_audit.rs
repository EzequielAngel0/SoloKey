//! Salud de las contrasenas en el nucleo (SEC-007): debil, reusada y filtrada (HIBP) sin que las contrasenas
//! lleguen a Dart.
//!
//! Hay dos juegos de reglas y se portan **tal cual** desde Dart (unificarlos es decision del dueno):
//! - Auditoria (`security_audit_service.dart`): menos de 8 → corta; solo letras ASCII → debil; solo digitos →
//!   debil; reusada si otra credencial de **cualquier** tipo tiene la misma. No mira notas, TOTP, passkeys ni SSH.
//! - Salud de la lista (`credential_health_provider.dart`): solo `password` y `apiKey`; debil si menos de 8, si
//!   solo letras y menos de 12, o si no tiene letras pero si digitos; reusada entre esas.
//!
//! Las longitudes cuentan unidades UTF-16, como `String.length` de Dart.
//!
//! HIBP (k-anonimato): Dart pide al servicio el rango de [`hibp_prefix`] (5 hex) y devuelve el cuerpo a
//! [`hibp_count`]; el hash entero no sale del nucleo.

use serde_json::Value;
use sha1::{Digest, Sha1};
use zeroize::Zeroizing;

/// Resultado de las reglas de la auditoria.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Strength {
    Ok,
    TooShort,
    LettersOnly,
    NumbersOnly,
}

/// Lo que se sabe de la contrasena de una credencial, sin la contrasena.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PasswordCheck {
    pub id: String,
    /// Reglas de la auditoria; `None` si el tipo no se audita (nota, TOTP, passkey, SSH).
    pub audit: Option<Strength>,
    /// Reusada segun la auditoria (contra todas las credenciales).
    pub audit_reused: bool,
    /// Debil segun la salud de la lista (solo `password` y `apiKey`).
    pub weak: bool,
    /// Reusada segun la salud de la lista (solo entre `password` y `apiKey`).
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
    let count = |only_scored: bool, pw: &str| {
        with_pw
            .iter()
            .filter(|(_, t, p)| *p == pw && (!only_scored || scored(t)))
            .count()
    };
    with_pw
        .iter()
        .map(|&(id, ty, pw)| PasswordCheck {
            id: id.to_owned(),
            audit: audited(ty).then(|| audit_strength(pw)),
            audit_reused: audited(ty) && count(false, pw) > 1,
            weak: scored(ty) && is_weak(pw),
            reused: scored(ty) && count(true, pw) > 1,
        })
        .collect()
}

/// La auditoria salta notas, TOTP, passkeys y SSH.
fn audited(ty: &str) -> bool {
    !matches!(ty, "secureNote" | "totp" | "passkey" | "sshKey")
}

/// La salud de la lista solo califica contrasenas y claves API.
fn scored(ty: &str) -> bool {
    matches!(ty, "password" | "apiKey")
}

/// `String.length` de Dart.
fn dart_len(s: &str) -> usize {
    s.encode_utf16().count()
}

fn audit_strength(pw: &str) -> Strength {
    if dart_len(pw) < 8 {
        Strength::TooShort
    } else if pw.chars().all(|c| c.is_ascii_alphabetic()) {
        Strength::LettersOnly
    } else if pw.chars().all(|c| c.is_ascii_digit()) {
        Strength::NumbersOnly
    } else {
        Strength::Ok
    }
}

fn is_weak(pw: &str) -> bool {
    if dart_len(pw) < 8 {
        return true;
    }
    let letter = pw.chars().any(|c| c.is_ascii_alphabetic());
    let digit = pw.chars().any(|c| c.is_ascii_digit());
    let other = pw.chars().any(|c| !c.is_ascii_alphanumeric());
    if letter && !digit && !other {
        return dart_len(pw) < 12;
    }
    !letter && digit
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

    fn de<'a>(r: &'a [PasswordCheck], id: &str) -> Option<&'a PasswordCheck> {
        r.iter().find(|x| x.id == id)
    }

    // --- Salud de la lista (casos de credential_health_provider_test.dart) ---

    #[test]
    fn salud_debil() {
        let r = check_all(&[
            c("corta", "password", Some("abc1")),
            c("digitos", "password", Some("12345678")),
            c("letras", "password", Some("abcdefghij")),
            c("letras_largas", "password", Some("abcdefghijklmnop")),
            c("fuerte", "password", Some("Abcdef1!ghij")),
            c("simbolos_y_digitos", "password", Some("1234!@#$")),
        ]);
        for id in ["corta", "digitos", "letras", "simbolos_y_digitos"] {
            assert!(de(&r, id).unwrap().weak, "{id}");
        }
        for id in ["letras_largas", "fuerte"] {
            assert!(!de(&r, id).unwrap().weak, "{id}");
        }
    }

    #[test]
    fn salud_reusada_solo_entre_contrasenas_y_claves_api() {
        let r = check_all(&[
            c("pw1", "password", Some("Repeated123")),
            c("pw2", "password", Some("Repeated123")),
            c("ssh", "sshKey", Some("Repeated123")),
            c("u1", "password", Some("UniqueOne99")),
            c("u2", "apiKey", Some("UniqueTwo99")),
        ]);
        assert!(de(&r, "pw1").unwrap().reused && de(&r, "pw2").unwrap().reused);
        assert!(!de(&r, "u1").unwrap().reused && !de(&r, "u2").unwrap().reused);
        let ssh = de(&r, "ssh").unwrap();
        assert!(!ssh.weak && !ssh.reused && ssh.audit.is_none());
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
            let x = de(&r, id).unwrap();
            assert!(!x.weak && !x.reused && x.audit.is_none(), "{id}");
        }
        assert!(de(&r, "k").unwrap().weak);
        assert_eq!(de(&r, "k").unwrap().audit, Some(Strength::TooShort));
        assert!(de(&r, "vacia").is_none() && de(&r, "nula").is_none());
    }

    // --- Auditoria (casos de security_audit_service_test.dart) ---

    #[test]
    fn auditoria_corta_y_debil() {
        let r = check_all(&[
            c("1", "password", Some("123")),
            c("2", "password", Some("abcdefgh")),
            c("3", "password", Some("123456789")),
            c("4", "password", Some("StrongPassword123!")),
            c("5", "password", Some("ñandúesñandú")), // no es ASCII: no cuenta como "solo letras"
        ]);
        assert_eq!(de(&r, "1").unwrap().audit, Some(Strength::TooShort));
        assert_eq!(de(&r, "2").unwrap().audit, Some(Strength::LettersOnly));
        assert_eq!(de(&r, "3").unwrap().audit, Some(Strength::NumbersOnly));
        assert_eq!(de(&r, "4").unwrap().audit, Some(Strength::Ok));
        assert_eq!(de(&r, "5").unwrap().audit, Some(Strength::Ok));
    }

    /// La auditoria cuenta la reusada contra cualquier tipo (una semilla TOTP igual tambien cuenta).
    #[test]
    fn auditoria_reusada_contra_todo() {
        let r = check_all(&[
            c("1", "password", Some("SamePassword123!")),
            c("2", "password", Some("SamePassword123!")),
            c("3", "password", Some("UniquePassword123!")),
            c("4", "password", Some("ConTotp123!")),
            c("t", "totp", Some("ConTotp123!")),
        ]);
        assert!(de(&r, "1").unwrap().audit_reused && de(&r, "2").unwrap().audit_reused);
        assert!(!de(&r, "3").unwrap().audit_reused);
        assert!(de(&r, "4").unwrap().audit_reused);
        assert!(
            !de(&r, "4").unwrap().reused,
            "la salud de la lista no mira la TOTP"
        );
    }

    /// Longitud en unidades UTF-16, como Dart: un emoji cuenta 2.
    #[test]
    fn longitud_como_dart() {
        let r = check_all(&[c("e", "password", Some("ab1😀😀😀"))]); // 3 + 6 = 9 unidades, 6 caracteres
        assert_eq!(de(&r, "e").unwrap().audit, Some(Strength::Ok));
        assert!(!de(&r, "e").unwrap().weak);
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
