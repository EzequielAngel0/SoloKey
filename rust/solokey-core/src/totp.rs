//! TOTP (RFC 6238, HOTP de RFC 4226) con el HMAC de RustCrypto (NUC-8): el codigo sale del nucleo y la semilla se lee
//! del registro de la boveda, sin pasar por Dart. Semilla en base32 (RFC 4648) como la guarda la v1: sin `=` obligatorio,
//! mayusculas o minusculas, espacios y guiones ignorados, con SHA-1, 6 digitos y 30 s (los de la v1); o el enlace
//! `otpauth://` entero con sus parametros ([`parse_field`]).

use std::borrow::Cow;

use hmac::{Hmac, Mac};
use serde::Deserialize;
use sha1::Sha1;
use sha2::{Sha256, Sha512};
use zeroize::{Zeroize, Zeroizing};

use crate::vault::Vault;

/// HMAC del HOTP.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Algorithm {
    Sha1,
    Sha256,
    Sha512,
}

/// Parametros del codigo.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Params {
    pub algorithm: Algorithm,
    /// 6 a 8.
    pub digits: u32,
    /// Segundos, 1 a 300.
    pub period: u32,
}

/// Los de la v1 (y de casi todos los servicios).
pub const DEFAULT: Params = Params {
    algorithm: Algorithm::Sha1,
    digits: 6,
    period: 30,
};

/// Una semilla mas larga no es una semilla (las reales tienen 16 a 103 caracteres).
pub const MAX_SECRET_CHARS: usize = 1024;

/// Base32 de RFC 4648 a bytes, o `None` si no es base32 o queda vacia.
pub fn decode_secret(s: &str) -> Option<Zeroizing<Vec<u8>>> {
    if s.len() > MAX_SECRET_CHARS {
        return None;
    }
    let mut out = Zeroizing::new(Vec::with_capacity(s.len() * 5 / 8 + 1));
    let mut acc: u32 = 0;
    let mut bits = 0u32;
    let mut padding = false;
    for c in s.bytes() {
        let v = match c {
            b'A'..=b'Z' => c - b'A',
            b'a'..=b'z' => c - b'a',
            b'2'..=b'7' => c - b'2' + 26,
            b' ' | b'\t' | b'\r' | b'\n' | b'-' => continue,
            b'=' => {
                padding = true;
                continue;
            }
            _ => return None,
        };
        if padding {
            return None;
        }
        acc = (acc << 5) | u32::from(v);
        bits += 5;
        if bits >= 8 {
            bits -= 8;
            out.push((acc >> bits) as u8);
            acc &= (1 << bits) - 1;
        }
    }
    acc.zeroize();
    (!out.is_empty()).then_some(out)
}

fn mac(algorithm: Algorithm, key: &[u8], msg: &[u8]) -> Zeroizing<Vec<u8>> {
    macro_rules! run {
        ($h:ty) => {{
            let mut m = <Hmac<$h> as Mac>::new_from_slice(key)
                .expect("HMAC acepta llaves de cualquier largo");
            m.update(msg);
            Zeroizing::new(m.finalize().into_bytes().to_vec())
        }};
    }
    match algorithm {
        Algorithm::Sha1 => run!(Sha1),
        Algorithm::Sha256 => run!(Sha256),
        Algorithm::Sha512 => run!(Sha512),
    }
}

/// HOTP (RFC 4226 §5.3) del contador.
pub fn hotp(secret: &[u8], p: Params, counter: u64) -> Option<Zeroizing<String>> {
    if !(6..=8).contains(&p.digits) {
        return None;
    }
    let h = mac(p.algorithm, secret, &counter.to_be_bytes());
    let off = usize::from(h[h.len() - 1] & 0x0f);
    let bin = u32::from_be_bytes([h[off] & 0x7f, h[off + 1], h[off + 2], h[off + 3]]);
    let mut n = bin % 10u32.pow(p.digits);
    let code = Zeroizing::new(format!("{n:0w$}", w = p.digits as usize));
    n.zeroize();
    Some(code)
}

/// Un codigo TOTP y cuanto le queda.
#[derive(Debug, PartialEq, Eq)]
pub struct Code {
    pub code: Zeroizing<String>,
    pub period: u32,
    pub seconds_left: u32,
}

/// TOTP (RFC 6238) en `unix_ms`.
pub fn totp(secret: &[u8], p: Params, unix_ms: i64) -> Option<Code> {
    if !(1..=300).contains(&p.period) || unix_ms < 0 {
        return None;
    }
    let secs = (unix_ms / 1000) as u64;
    let period = u64::from(p.period);
    let code = hotp(secret, p, secs / period)?;
    Some(Code {
        code,
        period: p.period,
        seconds_left: (period - secs % period) as u32,
    })
}

#[derive(Deserialize)]
struct TotpRecord<'a> {
    #[serde(rename = "type", borrow, default)]
    credential_type: Option<Cow<'a, str>>,
    #[serde(borrow, default)]
    password: Option<Cow<'a, str>>,
    #[serde(rename = "isDoubleEncrypted", default)]
    double_encrypted: bool,
}

/// El codigo de la credencial `id` de la boveda: `None` si no es un TOTP vivo, si su semilla va con doble cifrado
/// (la abre el PIN en Dart) o si no es base32.
pub fn for_record(vault: &Vault, id: &str, unix_ms: i64) -> Option<Code> {
    let data = vault.live_data(id, "credential")?;
    let r: TotpRecord = serde_json::from_str(data).ok()?;
    if r.credential_type.as_deref() != Some("totp") || r.double_encrypted {
        return None;
    }
    // Si el JSON traia escapes, serde hizo una copia: se pone a cero al salir.
    let field: Zeroizing<String> = Zeroizing::new(r.password?.into_owned());
    let (secret, p) = parse_field(&field)?;
    totp(&secret, p, unix_ms)
}

/// Lo que guarda el campo de un TOTP: la semilla en base32 (SHA-1, 6, 30) o el enlace `otpauth://totp/...?secret=...`
/// entero, con su algoritmo, digitos y periodo (la importacion CSV de la v1 lo guardaba asi cuando el archivo lo traia).
pub fn parse_field(field: &str) -> Option<(Zeroizing<Vec<u8>>, Params)> {
    let t = field.trim();
    if t.len() > MAX_SECRET_CHARS * 2 {
        return None;
    }
    let is_uri = t
        .get(..10)
        .is_some_and(|s| s.eq_ignore_ascii_case("otpauth://"));
    if !is_uri {
        return Some((decode_secret(t)?, DEFAULT));
    }
    // Solo TOTP: un HOTP (contador) no se puede mostrar sin guardar el contador.
    if !t.get(10..15)?.eq_ignore_ascii_case("totp/") {
        return None;
    }
    let query = t.split_once('?')?.1.split('#').next()?;
    let mut p = DEFAULT;
    let mut secret = None;
    for pair in query.split('&') {
        let (k, v) = pair.split_once('=').unwrap_or((pair, ""));
        if k.eq_ignore_ascii_case("secret") {
            let plain = percent_decode(v)?;
            secret = Some(decode_secret(std::str::from_utf8(&plain).ok()?)?);
        } else if k.eq_ignore_ascii_case("algorithm") {
            p.algorithm = match v {
                _ if v.eq_ignore_ascii_case("sha1") => Algorithm::Sha1,
                _ if v.eq_ignore_ascii_case("sha256") => Algorithm::Sha256,
                _ if v.eq_ignore_ascii_case("sha512") => Algorithm::Sha512,
                _ => return None,
            };
        } else if k.eq_ignore_ascii_case("digits") {
            p.digits = v.parse().ok()?;
        } else if k.eq_ignore_ascii_case("period") {
            p.period = v.parse().ok()?;
        }
    }
    Some((secret?, p))
}

/// `%XX` a bytes (el `=` del relleno puede venir como `%3D`).
pub(crate) fn percent_decode(s: &str) -> Option<Zeroizing<Vec<u8>>> {
    let b = s.as_bytes();
    let mut out = Zeroizing::new(Vec::with_capacity(b.len()));
    let mut i = 0;
    while i < b.len() {
        if b[i] == b'%' {
            let hex = std::str::from_utf8(b.get(i + 1..i + 3)?).ok()?;
            out.push(u8::from_str_radix(hex, 16).ok()?);
            i += 3;
        } else {
            out.push(b[i]);
            i += 1;
        }
    }
    Some(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    const SEED_SHA1: &[u8] = b"12345678901234567890";
    const SEED_SHA256: &[u8] = b"12345678901234567890123456789012";
    const SEED_SHA512: &[u8] = b"1234567890123456789012345678901234567890123456789012345678901234";

    fn p(algorithm: Algorithm, digits: u32) -> Params {
        Params {
            algorithm,
            digits,
            period: 30,
        }
    }

    #[test]
    fn rfc4226_apendice_d() {
        let want = [
            "755224", "287082", "359152", "969429", "338314", "254676", "287922", "162583",
            "399871", "520489",
        ];
        for (i, w) in want.iter().enumerate() {
            assert_eq!(
                hotp(SEED_SHA1, p(Algorithm::Sha1, 6), i as u64)
                    .unwrap()
                    .as_str(),
                *w
            );
        }
    }

    #[test]
    fn rfc6238_apendice_b() {
        // (segundos, SHA-1, SHA-256, SHA-512), 8 digitos.
        let want = [
            (59i64, "94287082", "46119246", "90693936"),
            (1_111_111_109, "07081804", "68084774", "25091201"),
            (1_111_111_111, "14050471", "67062674", "99943326"),
            (1_234_567_890, "89005924", "91819424", "93441116"),
            (2_000_000_000, "69279037", "90698825", "38618901"),
            (20_000_000_000, "65353130", "77737706", "47863826"),
        ];
        for (t, s1, s256, s512) in want {
            let ms = t * 1000;
            let c = |seed: &[u8], a| totp(seed, p(a, 8), ms).unwrap().code;
            assert_eq!(c(SEED_SHA1, Algorithm::Sha1).as_str(), s1, "t={t}");
            assert_eq!(c(SEED_SHA256, Algorithm::Sha256).as_str(), s256, "t={t}");
            assert_eq!(c(SEED_SHA512, Algorithm::Sha512).as_str(), s512, "t={t}");
        }
    }

    #[test]
    fn segundos_que_quedan() {
        let c = totp(SEED_SHA1, DEFAULT, 59_000).unwrap();
        assert_eq!((c.period, c.seconds_left), (30, 1));
        assert_eq!(totp(SEED_SHA1, DEFAULT, 60_999).unwrap().seconds_left, 30);
        assert!(totp(SEED_SHA1, DEFAULT, -1).is_none());
        assert!(totp(
            SEED_SHA1,
            Params {
                period: 0,
                ..DEFAULT
            },
            1
        )
        .is_none());
        assert!(hotp(
            SEED_SHA1,
            Params {
                digits: 9,
                ..DEFAULT
            },
            1
        )
        .is_none());
    }

    #[test]
    fn base32_de_rfc4648_y_de_la_v1() {
        let d = |s| decode_secret(s).map(|v| v.to_vec());
        // RFC 4648 §10.
        assert_eq!(d("MY======").unwrap(), b"f");
        assert_eq!(d("MZXW6YTBOI======").unwrap(), b"foobar");
        // Como la v1: minusculas, espacios y guiones; sin `=`.
        assert_eq!(d("mzxw 6ytb-oi").unwrap(), b"foobar");
        assert_eq!(d("GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ").unwrap(), SEED_SHA1);
        // No es base32.
        assert!(d("not-valid-base32!!!").is_none());
        assert!(d("MZ=XW").is_none());
        assert!(d("").is_none());
        assert!(d("A").is_none());
        assert!(d(&"A".repeat(MAX_SECRET_CHARS + 1)).is_none());
    }

    #[test]
    fn el_codigo_sale_del_registro_y_solo_de_un_totp_vivo() {
        use crate::crypto::KdfParams;
        use crate::vault::{vault_path, Record};
        let d = tempfile::tempdir().unwrap();
        let fast = KdfParams {
            memory_kib: 64,
            iterations: 1,
            parallelism: 1,
        };
        let (mut v, _) = Vault::create(&vault_path(d.path()), b"pw", fast).unwrap();
        let rec = |id: &str, kind: &str, data: &str| Record {
            id: id.into(),
            kind: kind.into(),
            updated_at: 1,
            deleted: false,
            data: data.into(),
        };
        v.put_many(&[
            rec("t", "credential", r#"{"id":"t","type":"totp","password":"jbsw y3dp-ehpk3pxp"}"#),
            // Con un escape en el JSON (serde copia la semilla).
            rec("e", "credential", r#"{"id":"e","type":"totp","password":"JBSWY3DP\u0045HPK3PXP"}"#),
            rec("x", "credential", r#"{"id":"x","type":"totp","password":"JBSWY3DPEHPK3PXP","isDoubleEncrypted":true}"#),
            rec("p", "credential", r#"{"id":"p","type":"password","password":"JBSWY3DPEHPK3PXP"}"#),
            rec("m", "credential", r#"{"id":"m","type":"totp","password":"0189 no vale"}"#),
            rec("h", "history", r#"{"type":"totp","password":"JBSWY3DPEHPK3PXP"}"#),
            rec("b", "credential", r#"{"id":"b","type":"totp","password":"JBSWY3DPEHPK3PXP"}"#),
        ])
        .unwrap();
        v.remove("b", 2).unwrap();
        let c = for_record(&v, "t", 59_000).unwrap();
        assert_eq!((c.code.as_str(), c.seconds_left), ("996554", 1));
        assert_eq!(for_record(&v, "e", 0).unwrap().code.as_str(), "282760");
        for id in ["x", "p", "m", "h", "b", "no-existe"] {
            assert!(for_record(&v, id, 0).is_none(), "{id}");
        }
    }

    #[test]
    fn el_enlace_otpauth_trae_sus_parametros() {
        let code = |f: &str, ms| {
            let (s, p) = parse_field(f).unwrap();
            totp(&s, p, ms).unwrap().code.as_str().to_owned()
        };
        // El de test/vectores/v1 (lo que guardaba la importacion CSV): SHA-1, 6, 30.
        let v1 = "otpauth://totp/Ejemplo:persona?secret=JBSWY3DPEHPK3PXP&issuer=Ejemplo&algorithm=SHA1&digits=6&period=30";
        assert_eq!(code(v1, 0), "282760");
        assert_eq!(
            code("  OTPAUTH://TOTP/x?Secret=jbswy3dpehpk3pxp  ", 0),
            "282760"
        );
        // Los vectores del RFC 6238 con SHA-256 y SHA-512 (8 digitos, t=59), relleno como %3D y minusculas.
        let s256 = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZA%3D%3D%3D%3D";
        let u = format!("otpauth://totp/a?algorithm=sha256&digits=8&secret={s256}");
        assert_eq!(code(&u, 59_000), "46119246");
        let s512 = "GEZDGNBVGY3TQOJQ".repeat(6) + "GEZDGNA";
        let u = format!("otpauth://totp/a?secret={s512}&algorithm=SHA512&digits=8#x");
        assert_eq!(code(&u, 59_000), "90693936");
        let (_, p) = parse_field("otpauth://totp/a?secret=JBSWY3DP&period=60").unwrap();
        assert_eq!(p.period, 60);
        for bad in [
            "otpauth://hotp/a?secret=JBSWY3DP&counter=1",
            "otpauth://totp/a?secret=JBSWY3DP&algorithm=MD5",
            "otpauth://totp/a?secret=JBSWY3DP&digits=x",
            "otpauth://totp/a?issuer=sin-semilla",
            "otpauth://totp/a",
            "otpauth://totp/a?secret=JBSW%3",
            "otpauth://totp/a?secret=%FF%FE",
            "otpauth:/ñtotp/a?secret=JBSWY3DP",
        ] {
            assert!(parse_field(bad).is_none(), "{bad}");
        }
        assert!(parse_field(&"A".repeat(MAX_SECRET_CHARS * 2 + 1)).is_none());
        // Fuera de rango: lo rechaza el calculo.
        let (s, p) = parse_field("otpauth://totp/a?secret=JBSWY3DP&digits=10").unwrap();
        assert!(totp(&s, p, 0).is_none());
    }

    #[test]
    fn da_lo_mismo_que_el_paquete_otp_de_la_v1() {
        // Salida de `OTP.generateTOTPCodeString(semilla, ms, algorithm: SHA1, isGoogle: true)` del paquete `otp` 3.2.0
        // de Dart (el que usaba la v1 y se quita), sacada el 2026-11-29. `MZXW6YTBOI` no es multiplo de 8 caracteres.
        assert_eq!(
            decode_secret("JBSWY3DPEHPK3PXP").unwrap().as_slice(),
            b"Hello!\xde\xad\xbe\xef"
        );
        let want = [
            (0i64, ["282760", "734211", "755224"]),
            (59_000, ["996554", "449542", "287082"]),
            (1_700_000_000_000, ["324550", "227623", "921300"]),
            (1_794_752_903_340, ["484263", "554865", "517237"]),
        ];
        let seeds = [
            "JBSWY3DPEHPK3PXP",
            "MZXW6YTBOI",
            "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ",
        ];
        for (ms, codes) in want {
            for (s, w) in seeds.iter().zip(codes) {
                let c = totp(&decode_secret(s).unwrap(), DEFAULT, ms).unwrap();
                assert_eq!(c.code.as_str(), w, "{s} en {ms}");
            }
        }
    }
}
