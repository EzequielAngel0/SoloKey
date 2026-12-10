//! Llaves SSH Ed25519 (NUC-9) con `ed25519-dalek`: el par sale del nucleo ya en formato OpenSSH, la publica como
//! `ssh-ed25519 <base64>` y la privada como `-----BEGIN OPENSSH PRIVATE KEY-----` sin cifrar (`none`), lo mismo que
//! escribia la v1 con el paquete `cryptography` de Dart y lo que lee `ssh-keygen`. La semilla vive en `Zeroizing`.
//!
//! Las ECDSA P-256 (`ecdsa-sha2-nistp256`) y las RSA (`ssh-rsa`) no se generan: solo se convierten entre OpenSSH y el
//! PKCS#8 de CXF ([`openssh_from_pkcs8`] y [`pkcs8_from_openssh`]). Con una RSA no se firma ni se descifra nada.

use base64::engine::general_purpose::STANDARD;
use base64::Engine;
use ed25519_dalek::SigningKey;
use p256::ecdsa::SigningKey as P256Key;
use p256::pkcs8::{DecodePrivateKey, EncodePrivateKey};
use rsa::pkcs8::{DecodePrivateKey as _, EncodePrivateKey as _};
use rsa::traits::{PrivateKeyParts, PublicKeyParts};
use rsa::{BoxedUint, PrivateKey as RsaKey};
use zeroize::Zeroizing;

use crate::crypto::random_bytes;

/// Un par Ed25519 en texto OpenSSH.
pub struct KeyPair {
    pub public_openssh: String,
    pub private_openssh: Zeroizing<String>,
}

const KEY_TYPE: &[u8] = b"ssh-ed25519";
const P256_TYPE: &[u8] = b"ecdsa-sha2-nistp256";
const P256_CURVE: &[u8] = b"nistp256";
const RSA_TYPE: &[u8] = b"ssh-rsa";

/// Bits del modulo de una RSA que se convierte: con menos OpenSSH no la usa y con mas solo se tarda en comprobarla.
const RSA_BITS: std::ops::RangeInclusive<u32> = 1024..=8192;
/// El PKCS#8 de una RSA de 8192 bits ocupa unos 4700 bytes.
const MAX_RSA_DER: usize = 8 * 1024;

/// Un comentario mas largo no es un comentario (OpenSSH no pone limite; aqui se corta para no inflar el registro).
pub const MAX_COMMENT_BYTES: usize = 255;

/// Genera un par nuevo con el azar del sistema.
pub fn generate(comment: &str) -> KeyPair {
    let mut seed = Zeroizing::new([0u8; 32]);
    let r = Zeroizing::new(random_bytes(36));
    seed.copy_from_slice(&r[..32]);
    let check = u32::from_be_bytes([r[32], r[33], r[34], r[35]]);
    from_seed(&seed, comment, check)
}

/// El par de una semilla dada (`check`: el `checkint` del bloque privado, que OpenSSH pide repetido).
pub(crate) fn from_seed(seed: &[u8; 32], comment: &str, check: u32) -> KeyPair {
    let signing = SigningKey::from_bytes(seed);
    let public = signing.verifying_key().to_bytes();
    drop(signing); // `SigningKey` se pone a cero al soltarse (ZeroizeOnDrop).

    let mut pub_blob = Vec::with_capacity(51);
    put_string(&mut pub_blob, KEY_TYPE);
    put_string(&mut pub_blob, &public);

    let mut fields = Zeroizing::new(Vec::with_capacity(128));
    put_string(&mut fields, KEY_TYPE);
    put_string(&mut fields, &public);
    let mut full = Zeroizing::new([0u8; 64]);
    full[..32].copy_from_slice(seed);
    full[32..].copy_from_slice(&public);
    put_string(&mut fields, &full[..]);

    openssh("ssh-ed25519", &pub_blob, &fields, comment, check)
}

/// El par ECDSA P-256 de un escalar. `None` si es cero o no es menor que el orden de la curva.
fn from_p256(scalar: &[u8; 32], comment: &str, check: u32) -> Option<KeyPair> {
    let signing = P256Key::from_slice(scalar).ok()?; // se pone a cero al soltarse.
    let point = signing.verifying_key().to_encoded_point(false);

    let mut pub_blob = Vec::with_capacity(104);
    put_string(&mut pub_blob, P256_TYPE);
    put_string(&mut pub_blob, P256_CURVE);
    put_string(&mut pub_blob, point.as_bytes());

    let mut fields = Zeroizing::new(Vec::with_capacity(160));
    fields.extend_from_slice(&pub_blob);
    put_mpint(&mut fields, scalar);

    Some(openssh(
        "ecdsa-sha2-nistp256",
        &pub_blob,
        &fields,
        comment,
        check,
    ))
}

/// El par RSA de una llave ya validada. `None` si no es de dos primos o su tamano se sale de [`RSA_BITS`].
fn from_rsa(key: &RsaKey, comment: &str, check: u32) -> Option<KeyPair> {
    let [p, q] = key.primes() else {
        return None;
    };
    if !RSA_BITS.contains(&key.n().bit_width_vartime()) {
        return None;
    }
    let e = key.e().to_be_bytes();
    let n = key.n().to_be_bytes();

    let mut pub_blob = Vec::with_capacity(n.len() + 32);
    put_string(&mut pub_blob, RSA_TYPE);
    put_mpint(&mut pub_blob, &e);
    put_mpint(&mut pub_blob, &n);

    let d = Zeroizing::new(key.d().to_be_bytes());
    let iqmp = Zeroizing::new(key.crt_coefficient()?);
    let iqmp = Zeroizing::new(iqmp.to_be_bytes());
    let (p, q) = (
        Zeroizing::new(p.to_be_bytes()),
        Zeroizing::new(q.to_be_bytes()),
    );
    // Con el sitio de sobra de entrada: si el vector creciera, quedaria una copia sin borrar.
    let mut fields = Zeroizing::new(Vec::with_capacity(5 * n.len() + 64));
    put_string(&mut fields, RSA_TYPE);
    for part in [&n, &e, &d, &iqmp, &p, &q] {
        put_mpint(&mut fields, part);
    }

    Some(openssh("ssh-rsa", &pub_blob, &fields, comment, check))
}

/// El archivo OpenSSH sin cifrar de una llave: `fields` es lo del bloque privado entre los `checkint` y el comentario.
fn openssh(key_type: &str, pub_blob: &[u8], fields: &[u8], comment: &str, check: u32) -> KeyPair {
    let comment = truncate(comment, MAX_COMMENT_BYTES);
    // Bloque privado: checkint x2, la llave, comentario y relleno 1, 2, 3... hasta multiplo de 8.
    let mut private = Zeroizing::new(Vec::with_capacity(32 + fields.len() + comment.len()));
    private.extend_from_slice(&check.to_be_bytes());
    private.extend_from_slice(&check.to_be_bytes());
    private.extend_from_slice(fields);
    put_string(&mut private, comment.as_bytes());
    let mut pad = 1u8;
    while private.len() % 8 != 0 {
        private.push(pad);
        pad += 1;
    }

    let mut file = Zeroizing::new(Vec::with_capacity(private.len() + pub_blob.len() + 64));
    file.extend_from_slice(b"openssh-key-v1\0");
    put_string(&mut file, b"none"); // cifrado
    put_string(&mut file, b"none"); // kdf
    put_string(&mut file, b""); // opciones del kdf
    file.extend_from_slice(&1u32.to_be_bytes()); // una llave
    put_string(&mut file, pub_blob);
    put_string(&mut file, &private);

    let b64 = Zeroizing::new(STANDARD.encode(&file[..]));
    let mut pem = Zeroizing::new(String::with_capacity(b64.len() + b64.len() / 70 + 80));
    pem.push_str("-----BEGIN OPENSSH PRIVATE KEY-----\n");
    for line in b64.as_bytes().chunks(70) {
        // base64 es ASCII: cada trozo es texto valido.
        pem.push_str(std::str::from_utf8(line).expect("base64 es ASCII"));
        pem.push('\n');
    }
    pem.push_str("-----END OPENSSH PRIVATE KEY-----");

    KeyPair {
        public_openssh: format!("{key_type} {}", STANDARD.encode(pub_blob)),
        private_openssh: pem,
    }
}

/// Cabecera DER de un PKCS#8 de Ed25519 sin atributos ni publica (RFC 8410 §7): `SEQUENCE { INTEGER 0,
/// SEQUENCE { OID 1.3.101.112 }, OCTET STRING { OCTET STRING (32) } }`. Sigue la semilla de 32 bytes.
const PKCS8_ED25519_PREFIX: [u8; 16] = [
    0x30, 0x2e, 0x02, 0x01, 0x00, 0x30, 0x05, 0x06, 0x03, 0x2b, 0x65, 0x70, 0x04, 0x22, 0x04, 0x20,
];

/// La semilla en PKCS#8 DER (48 bytes): lo que CXF pide para una llave SSH.
pub fn pkcs8_from_seed(seed: &[u8; 32]) -> Zeroizing<Vec<u8>> {
    let mut der = Zeroizing::new(Vec::with_capacity(48));
    der.extend_from_slice(&PKCS8_ED25519_PREFIX);
    der.extend_from_slice(seed);
    der
}

/// La semilla de un PKCS#8 DER de Ed25519. Solo la forma de 48 bytes de RFC 8410 (la que escribe OpenSSL y todo
/// gestor): cualquier otra cosa es `None`.
pub fn seed_from_pkcs8(der: &[u8]) -> Option<Zeroizing<[u8; 32]>> {
    let seed: &[u8; 32] = der
        .strip_prefix(&PKCS8_ED25519_PREFIX[..])?
        .try_into()
        .ok()?;
    Some(Zeroizing::new(*seed))
}

/// Un lector de los campos `string` de OpenSSH (largo de 4 bytes y contenido), sin pasarse del final.
struct Reader<'a>(&'a [u8]);

impl<'a> Reader<'a> {
    fn u32(&mut self) -> Option<u32> {
        let (n, rest) = self.0.split_first_chunk::<4>()?;
        self.0 = rest;
        Some(u32::from_be_bytes(*n))
    }

    fn string(&mut self) -> Option<&'a [u8]> {
        let n = self.u32()? as usize;
        if n > self.0.len() {
            return None;
        }
        let (s, rest) = self.0.split_at(n);
        self.0 = rest;
        Some(s)
    }
}

/// El bloque privado de un archivo OpenSSH **sin cifrar** con una sola llave. `None` si esta cifrado, trae varias
/// llaves o esta mal formado.
fn private_block(pem: &str) -> Option<Zeroizing<Vec<u8>>> {
    const BEGIN: &str = "-----BEGIN OPENSSH PRIVATE KEY-----";
    const END: &str = "-----END OPENSSH PRIVATE KEY-----";
    let body = pem.trim().strip_prefix(BEGIN)?.strip_suffix(END)?;
    let b64: Zeroizing<String> =
        Zeroizing::new(body.chars().filter(|c| !c.is_whitespace()).collect());
    let file = Zeroizing::new(STANDARD.decode(b64.as_bytes()).ok()?);
    let mut r = Reader(file.strip_prefix(b"openssh-key-v1\0")?);
    if r.string()? != b"none" || r.string()? != b"none" || !r.string()?.is_empty() || r.u32()? != 1
    {
        return None;
    }
    let _public_blob = r.string()?;
    let block = Zeroizing::new(r.string()?.to_vec());
    r.0.is_empty().then_some(block)
}

/// Pasa los dos `checkint` (tienen que coincidir) y el tipo de llave del bloque privado.
fn key_fields<'a>(block: &'a [u8], key_type: &[u8]) -> Option<Reader<'a>> {
    let mut p = Reader(block);
    let (check1, check2) = (p.u32()?, p.u32()?);
    (check1 == check2 && p.string()? == key_type).then_some(p)
}

/// La semilla y el comentario de una llave privada OpenSSH Ed25519 **sin cifrar** (la que escribe [`generate`] y
/// `ssh-keygen -t ed25519 -N ""`). `None` si esta cifrada, trae varias llaves, es de otro tipo o esta mal formada.
pub fn parse_openssh_ed25519(pem: &str) -> Option<(Zeroizing<[u8; 32]>, String)> {
    let block = private_block(pem)?;
    let mut p = key_fields(&block, KEY_TYPE)?;
    let public = p.string()?;
    let full = p.string()?;
    let comment = std::str::from_utf8(p.string()?).ok()?.to_owned();
    if public.len() != 32 || full.len() != 64 || full[32..] != *public {
        return None;
    }
    let mut seed = Zeroizing::new([0u8; 32]);
    seed.copy_from_slice(&full[..32]);
    // La publica tiene que ser la de la semilla: si no, la llave esta alterada.
    let derived = SigningKey::from_bytes(&seed).verifying_key().to_bytes();
    (derived[..] == *public).then_some((seed, comment))
}

/// El escalar y el comentario de una llave privada OpenSSH ECDSA P-256 sin cifrar (`ssh-keygen -t ecdsa -N ""`).
fn parse_openssh_p256(pem: &str) -> Option<(Zeroizing<[u8; 32]>, String)> {
    let block = private_block(pem)?;
    let mut p = key_fields(&block, P256_TYPE)?;
    if p.string()? != P256_CURVE {
        return None;
    }
    let public = p.string()?;
    let scalar = scalar_of_mpint(p.string()?)?;
    let comment = std::str::from_utf8(p.string()?).ok()?.to_owned();
    // La publica tiene que ser la del escalar: si no, la llave esta alterada.
    let derived = P256Key::from_slice(&scalar[..])
        .ok()?
        .verifying_key()
        .to_encoded_point(false);
    (derived.as_bytes() == public).then_some((scalar, comment))
}

/// La llave y el comentario de una privada OpenSSH RSA sin cifrar (`ssh-keygen -t rsa -N ""`).
fn parse_openssh_rsa(pem: &str) -> Option<(RsaKey, String)> {
    let block = private_block(pem)?;
    let mut p = key_fields(&block, RSA_TYPE)?;
    let n = uint_of_mpint(p.string()?)?;
    let e = uint_of_mpint(p.string()?)?;
    let d = uint_of_mpint(p.string()?)?;
    let iqmp = Zeroizing::new(uint_of_mpint(p.string()?)?);
    let primes = vec![uint_of_mpint(p.string()?)?, uint_of_mpint(p.string()?)?];
    let comment = std::str::from_utf8(p.string()?).ok()?.to_owned();
    if !RSA_BITS.contains(&n.bit_width_vartime()) {
        return None;
    }
    // Comprueba que n = p*q y que d es la inversa de e: una llave alterada no pasa.
    let key = RsaKey::from_components(n, e, d, primes).ok()?;
    // Y el coeficiente que trae el archivo tiene que ser el de sus primos.
    (*Zeroizing::new(key.crt_coefficient()?) == *iqmp).then_some((key, comment))
}

/// Un `mpint` positivo que no pasa del modulo mas grande que se admite.
fn uint_of_mpint(n: &[u8]) -> Option<BoxedUint> {
    let n = match n {
        [0, rest @ ..] => rest,
        [first, ..] if first & 0x80 != 0 => return None, // negativo
        _ => n,
    };
    (n.len() <= (*RSA_BITS.end() / 8) as usize).then(|| BoxedUint::from_be_slice_vartime(n))
}

/// Un `mpint` positivo de hasta 32 bytes (con su cero de signo si hace falta), relleno a 32.
fn scalar_of_mpint(n: &[u8]) -> Option<Zeroizing<[u8; 32]>> {
    let n = match n {
        [0, rest @ ..] => rest,
        [first, ..] if first & 0x80 != 0 => return None, // negativo
        _ => n,
    };
    let mut out = Zeroizing::new([0u8; 32]);
    out[32usize.checked_sub(n.len())?..].copy_from_slice(n);
    Some(out)
}

/// La privada OpenSSH sin cifrar pasada a lo que pide CXF: el `keyType` de SSH, el PKCS#8 DER y el comentario. `None`
/// si esta cifrada, no es Ed25519, ECDSA P-256 ni RSA, o esta mal formada.
pub fn pkcs8_from_openssh(pem: &str) -> Option<(&'static str, Zeroizing<Vec<u8>>, String)> {
    if let Some((seed, comment)) = parse_openssh_ed25519(pem) {
        return Some(("ssh-ed25519", pkcs8_from_seed(&seed), comment));
    }
    if let Some((scalar, comment)) = parse_openssh_p256(pem) {
        let der = P256Key::from_slice(&scalar[..]).ok()?.to_pkcs8_der().ok()?;
        let der = Zeroizing::new(der.as_bytes().to_vec());
        return Some(("ecdsa-sha2-nistp256", der, comment));
    }
    let (key, comment) = parse_openssh_rsa(pem)?;
    let der = key.to_pkcs8_der().ok()?;
    let der = Zeroizing::new(der.as_bytes().to_vec());
    Some(("ssh-rsa", der, comment))
}

/// El par OpenSSH de una llave de CXF (`keyType` de SSH y PKCS#8 DER), con el nombre del tipo que guarda el registro.
/// `None` si el tipo no es Ed25519, ECDSA P-256 ni RSA, o la llave no es de ese tipo.
pub fn openssh_from_pkcs8(
    key_type: &str,
    der: &[u8],
    comment: &str,
) -> Option<(KeyPair, &'static str)> {
    let r = random_bytes(4);
    let check = u32::from_be_bytes([r[0], r[1], r[2], r[3]]);
    if key_type.eq_ignore_ascii_case("ssh-ed25519") {
        let seed = seed_from_pkcs8(der)?;
        Some((from_seed(&seed, comment, check), "Ed25519"))
    } else if key_type.eq_ignore_ascii_case("ecdsa-sha2-nistp256") {
        // `p256` comprueba la curva del DER y, si trae la publica, que sea la de la privada.
        let key = P256Key::from_pkcs8_der(der).ok()?;
        let scalar: Zeroizing<[u8; 32]> = Zeroizing::new(key.to_bytes().into());
        Some((from_p256(&scalar, comment, check)?, "ECDSA"))
    } else if key_type.eq_ignore_ascii_case("ssh-rsa") && der.len() <= MAX_RSA_DER {
        let key = RsaKey::from_pkcs8_der(der).ok()?;
        Some((from_rsa(&key, comment, check)?, "RSA"))
    } else {
        None
    }
}

fn put_mpint(out: &mut Vec<u8>, n: &[u8]) {
    let start = n.iter().position(|b| *b != 0).unwrap_or(n.len());
    let n = &n[start..];
    let pad = usize::from(n.first().is_some_and(|b| b & 0x80 != 0));
    out.extend_from_slice(&((n.len() + pad) as u32).to_be_bytes());
    out.extend_from_slice(&[0][..pad]);
    out.extend_from_slice(n);
}

fn put_string(out: &mut Vec<u8>, bytes: &[u8]) {
    out.extend_from_slice(&(bytes.len() as u32).to_be_bytes());
    out.extend_from_slice(bytes);
}

fn truncate(s: &str, max: usize) -> &str {
    if s.len() <= max {
        return s;
    }
    let mut end = max;
    while !s.is_char_boundary(end) {
        end -= 1;
    }
    &s[..end]
}

#[cfg(test)]
mod tests {
    use super::*;
    use ed25519_dalek::Signer;

    fn hex(s: &str) -> Vec<u8> {
        (0..s.len())
            .step_by(2)
            .map(|i| u8::from_str_radix(&s[i..i + 2], 16).unwrap())
            .collect()
    }

    /// RFC 8032 §7.1, TEST 1 y TEST 2: la semilla da la publica y la firma del RFC.
    #[test]
    fn rfc8032_seccion_7_1() {
        let casos = [
            (
                "9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60",
                "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a",
                "",
                "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b",
            ),
            (
                "4ccd089b28ff96da9db6c346ec114e0f5b8a319f35aba624da8cf6ed4fb8a6fb",
                "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c",
                "72",
                "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00",
            ),
        ];
        for (sk, pk, msg, sig) in casos {
            let seed: [u8; 32] = hex(sk).try_into().unwrap();
            let k = SigningKey::from_bytes(&seed);
            assert_eq!(k.verifying_key().to_bytes().to_vec(), hex(pk));
            assert_eq!(k.sign(&hex(msg)).to_bytes().to_vec(), hex(sig));
            // Y la publica de OpenSSH lleva esos 32 bytes.
            let par = from_seed(&seed, "c", 1);
            let blob = STANDARD
                .decode(par.public_openssh.strip_prefix("ssh-ed25519 ").unwrap())
                .unwrap();
            assert_eq!(&blob[blob.len() - 32..], &hex(pk)[..]);
        }
    }

    fn par_del_vector() -> KeyPair {
        let seed: [u8; 32] =
            hex("9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60")
                .try_into()
                .unwrap();
        from_seed(&seed, "rfc8032-test1", 0x0102_0304)
    }

    /// SHA-256 de la privada OpenSSH del TEST 1 (comentario `rfc8032-test1`, checkint 0x01020304) que `ssh-keygen -y`
    /// de OpenSSH 9.2 leyo y con la que firmo el 2026-11-29. La llave no va al repo (ninguna privada,
    /// ni de prueba); su publica, en `test/vectores/v2/ssh/rfc8032_test1.pub`.
    const SHA256_PRIVADA_TEST1: &str =
        "7b38ad5f7af63eebe347502c25b46128ed5e3513b3b7f6a8a28e163b9ebff9a8";

    #[test]
    fn formato_openssh_de_los_vectores() {
        use sha2::{Digest, Sha256};
        let par = par_del_vector();
        let hash = Sha256::digest(par.private_openssh.as_bytes());
        let hash: String = hash.iter().map(|b| format!("{b:02x}")).collect();
        assert_eq!(hash, SHA256_PRIVADA_TEST1);
        let dir = concat!(env!("CARGO_MANIFEST_DIR"), "/../../test/vectores/v2/ssh");
        let publica = std::fs::read_to_string(format!("{dir}/rfc8032_test1.pub")).unwrap();
        // ssh-keygen -y anade el comentario al final; la v1 no lo ponia.
        assert_eq!(
            format!("{} rfc8032-test1", par.public_openssh),
            publica.trim_end()
        );
    }

    /// Escribe la privada del TEST 1 en `build/vectores_ssh/` (fuera de git) para comprobarla con `ssh-keygen -y`
    /// (test/vectores/v2/LEEME.md).
    #[test]
    #[ignore]
    fn generar_vector_ssh() {
        let dir = concat!(env!("CARGO_MANIFEST_DIR"), "/../../build/vectores_ssh");
        std::fs::create_dir_all(dir).unwrap();
        std::fs::write(
            format!("{dir}/rfc8032_test1"),
            format!("{}\n", par_del_vector().private_openssh.as_str()),
        )
        .unwrap();
    }

    #[test]
    fn el_bloque_privado_se_alinea_a_8_con_cualquier_comentario() {
        let seed = [7u8; 32];
        for n in 0..20 {
            let c = "x".repeat(n);
            let par = from_seed(&seed, &c, 42);
            let b64: String = par
                .private_openssh
                .lines()
                .filter(|l| !l.starts_with("-----"))
                .collect();
            assert!(par.private_openssh.lines().all(|l| l.len() <= 70));
            let f = STANDARD.decode(b64).unwrap();
            assert!(f.starts_with(b"openssh-key-v1\0"));
            // magia(15) + "none"(8) + "none"(8) + ""(4) + 1(4) + publica(4+51) + largo del privado(4).
            let at = 15 + 8 + 8 + 4 + 4 + 4 + 51;
            let largo = u32::from_be_bytes(f[at..at + 4].try_into().unwrap()) as usize;
            let privado = &f[at + 4..];
            assert_eq!(privado.len(), largo, "comentario de {n}");
            assert_eq!(largo % 8, 0, "comentario de {n}");
            assert_eq!(privado[..4], privado[4..8], "checkint repetido");
            let relleno = privado.len() - (8 + 15 + 36 + 68 + 4 + n);
            assert_eq!(
                &privado[privado.len() - relleno..],
                &(1..=relleno as u8).collect::<Vec<_>>()[..]
            );
        }
    }

    #[test]
    fn cada_par_es_nuevo_y_el_comentario_se_acota() {
        let a = generate("a");
        let b = generate("a");
        assert_ne!(a.public_openssh, b.public_openssh);
        assert_ne!(a.private_openssh, b.private_openssh);
        assert_eq!(truncate("ñandú", 2), "ñ");
        assert_eq!(truncate("ñandú", 1), "");
        let largo = generate(&"é".repeat(300));
        assert!(largo.private_openssh.len() < 1000);
    }

    /// RFC 8410 §10.3: la llave privada de ejemplo, en PKCS#8 (base64 estandar del PEM del RFC).
    const RFC8410_PKCS8: &str = "MC4CAQAwBQYDK2VwBCIEINTuctv5E1hK1bbY8fdp+K06/nwoy/HU++CXqI9EdVhC";

    #[test]
    fn pkcs8_igual_al_ejemplo_del_rfc_8410() {
        let der = STANDARD.decode(RFC8410_PKCS8).unwrap();
        let seed = seed_from_pkcs8(&der).expect("el ejemplo del RFC se lee");
        assert_eq!(
            seed[..],
            hex("d4ee72dbf913584ad5b6d8f1f769f8ad3afe7c28cbf1d4fbe097a88f44755842")[..]
        );
        // Y escribir la misma semilla da los mismos 48 bytes.
        assert_eq!(pkcs8_from_seed(&seed).as_slice(), der.as_slice());
    }

    #[test]
    fn pkcs8_que_no_es_ed25519_de_48_bytes_no_se_lee() {
        let der = STANDARD.decode(RFC8410_PKCS8).unwrap();
        assert!(seed_from_pkcs8(&der[..47]).is_none());
        let mut largo = der.clone();
        largo.push(0);
        assert!(seed_from_pkcs8(&largo).is_none());
        let mut otro_oid = der.clone();
        otro_oid[11] = 0x71; // 1.3.101.113 (Ed448)
        assert!(seed_from_pkcs8(&otro_oid).is_none());
        assert!(seed_from_pkcs8(&[]).is_none());
    }

    #[test]
    fn la_privada_openssh_vuelve_a_dar_semilla_y_comentario() {
        let seed = [9u8; 32];
        let par = from_seed(&seed, "ana@equipo", 77);
        let (s, c) = parse_openssh_ed25519(&par.private_openssh).expect("se lee");
        assert_eq!((s[..] == seed[..], c.as_str()), (true, "ana@equipo"));
        // Con salto de linea final y espacios, como la deja un archivo.
        let con_fin = format!("  {}\r\n", par.private_openssh.replace('\n', "\r\n"));
        assert!(parse_openssh_ed25519(&con_fin).is_some());
        let (_, vacio) = parse_openssh_ed25519(&from_seed(&seed, "", 1).private_openssh).unwrap();
        assert_eq!(vacio, "");
    }

    #[test]
    fn la_privada_openssh_alterada_o_ajena_no_se_lee() {
        let par = from_seed(&[9u8; 32], "c", 77);
        let pem = par.private_openssh.as_str();
        let archivo = |f: &dyn Fn(&mut Vec<u8>)| {
            let b64: String = pem.lines().filter(|l| !l.starts_with("-----")).collect();
            let mut b = STANDARD.decode(b64).unwrap();
            f(&mut b);
            format!(
                "-----BEGIN OPENSSH PRIVATE KEY-----\n{}\n-----END OPENSSH PRIVATE KEY-----",
                STANDARD.encode(b)
            )
        };
        assert!(parse_openssh_ed25519(&archivo(&|_| {})).is_some());
        // Cifrada: el nombre del cifrado ya no es "none" (aes256-ctr: mismo largo no, se reescribe el campo).
        assert!(parse_openssh_ed25519(&archivo(&|b| b[19..23].copy_from_slice(b"aes2"))).is_none());
        // La publica del bloque privado no es la de la semilla: cambiada sola, y cambiada tambien en la cola de
        // `semilla || publica` (asi las dos coinciden entre si y solo la semilla las desmiente).
        let n = 15 + 8 + 8 + 4 + 4 + 4 + 51 + 4 + 8 + 4 + 11 + 4;
        assert!(parse_openssh_ed25519(&archivo(&|b| b[n] ^= 1)).is_none());
        assert!(parse_openssh_ed25519(&archivo(&|b| {
            b[n] ^= 1;
            b[n + 32 + 4 + 32] ^= 1;
        }))
        .is_none());
        // Checkint distinto.
        let c = 15 + 8 + 8 + 4 + 4 + 4 + 51 + 4;
        assert!(parse_openssh_ed25519(&archivo(&|b| b[c + 7] ^= 1)).is_none());
        // Cortado, sin marcas, de otro tipo.
        assert!(parse_openssh_ed25519(&archivo(&|b| b.truncate(60))).is_none());
        assert!(parse_openssh_ed25519(&archivo(&|b| b.truncate(b.len() - 8))).is_none());
        assert!(parse_openssh_ed25519("").is_none());
        assert!(parse_openssh_ed25519("no es una llave").is_none());
        assert!(parse_openssh_ed25519(&pem.replace("OPENSSH", "RSA")).is_none());
    }

    /// La llave de prueba de RFC 6979 A.2.5 (publica) en el PKCS#8 que escribe OpenSSL (`cryptography` 51.0.1) y su
    /// publica en OpenSSH segun la misma libreria.
    const P256_PKCS8_OPENSSL: &str = "MIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQgya+p2EW6dRZrXCFXZ7HWk05Qw9s26JsSe4piKxIPZyGhRANCAARg/tS6JVqdMclh63TGNW1owEm4kjth+mzmaWIuYPKftnkD/hAIuLyZpBrp6VYovGTy8bIMLX6fUXejwpTURiKZ";
    const P256_PUBLICA_OPENSSL: &str = "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBGD+1LolWp0xyWHrdMY1bWjASbiSO2H6bOZpYi5g8p+2eQP+EAi4vJmkGunpVii8ZPLxsgwtfp9Rd6PClNRGIpk=";

    #[test]
    fn la_llave_p256_de_openssl_va_a_openssh_y_vuelve() {
        let der = STANDARD.decode(P256_PKCS8_OPENSSL).unwrap();
        let (par, tipo) =
            openssh_from_pkcs8("ecdsa-sha2-nistp256", &der, "ana@equipo").expect("se lee");
        assert_eq!(tipo, "ECDSA");
        assert_eq!(par.public_openssh, P256_PUBLICA_OPENSSL);
        let (tipo, vuelta, comment) = pkcs8_from_openssh(&par.private_openssh).expect("se lee");
        assert_eq!(
            (tipo, comment.as_str()),
            ("ecdsa-sha2-nistp256", "ana@equipo")
        );
        // La misma llave: la publica sale igual al volver a pasar.
        let (otra, _) = openssh_from_pkcs8(tipo, &vuelta, "").unwrap();
        assert_eq!(otra.public_openssh, P256_PUBLICA_OPENSSL);
    }

    /// SHA-256 de la privada OpenSSH de la llave de RFC 6979 (comentario `rfc6979-p256`, checkint 0x01020304) que
    /// `ssh-keygen -y` de OpenSSH leyo y con la que firmo (test/vectores/v2/LEEME.md); la publica, en el `.pub`.
    const SHA256_PRIVADA_P256: &str =
        "05d45eae8cc48f7ce82aa70652ebcab576b9ca6cd3b60135659e97b0e0264674";

    fn par_p256_del_vector() -> KeyPair {
        let seed: [u8; 32] =
            hex("c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721")
                .try_into()
                .unwrap();
        from_p256(&seed, "rfc6979-p256", 0x0102_0304).unwrap()
    }

    #[test]
    fn formato_openssh_p256_de_los_vectores() {
        use sha2::{Digest, Sha256};
        let par = par_p256_del_vector();
        let hash = Sha256::digest(par.private_openssh.as_bytes());
        let hash: String = hash.iter().map(|b| format!("{b:02x}")).collect();
        assert_eq!(hash, SHA256_PRIVADA_P256);
        let dir = concat!(env!("CARGO_MANIFEST_DIR"), "/../../test/vectores/v2/ssh");
        let publica = std::fs::read_to_string(format!("{dir}/rfc6979_p256.pub")).unwrap();
        assert_eq!(
            format!("{} rfc6979-p256", par.public_openssh),
            publica.trim_end()
        );
    }

    #[test]
    #[ignore]
    fn generar_vector_p256() {
        let dir = concat!(env!("CARGO_MANIFEST_DIR"), "/../../build/vectores_ssh");
        std::fs::create_dir_all(dir).unwrap();
        std::fs::write(
            format!("{dir}/rfc6979_p256"),
            format!("{}\n", par_p256_del_vector().private_openssh.as_str()),
        )
        .unwrap();
    }

    /// Un escalar con ceros a la izquierda (mpint corto) y uno con el bit alto (mpint con cero de signo) vuelven igual.
    #[test]
    fn el_mpint_del_escalar_se_acorta_y_se_rellena() {
        let mut uno = [0u8; 32];
        uno[31] = 1;
        let mut alto = [0u8; 32];
        alto[0] = 0xc0;
        let mut corto = [0u8; 32];
        corto[2] = 0x80;
        for escalar in [uno, alto, corto] {
            let par = from_p256(&escalar, "c", 9).unwrap();
            let (leido, _) = parse_openssh_p256(&par.private_openssh).expect("se lee");
            assert_eq!(leido[..], escalar[..]);
        }
        assert!(from_p256(&[0; 32], "c", 9).is_none(), "cero no es llave");
        assert!(
            from_p256(&[0xff; 32], "c", 9).is_none(),
            "mayor que el orden"
        );
        assert!(scalar_of_mpint(&[0x80; 32]).is_none(), "negativo");
        assert!(scalar_of_mpint(&[1; 33]).is_none(), "no cabe");
    }

    #[test]
    fn la_llave_p256_alterada_o_de_otro_tipo_no_se_lee() {
        let par = par_p256_del_vector();
        let archivo = |f: &dyn Fn(&mut Vec<u8>)| {
            let b64: String = par
                .private_openssh
                .lines()
                .filter(|l| !l.starts_with("-----"))
                .collect();
            let mut b = STANDARD.decode(b64).unwrap();
            f(&mut b);
            format!(
                "-----BEGIN OPENSSH PRIVATE KEY-----\n{}\n-----END OPENSSH PRIVATE KEY-----",
                STANDARD.encode(b)
            )
        };
        assert!(parse_openssh_p256(&archivo(&|_| {})).is_some());
        // Magia(15) + none, none, "", 1 (24) + publica (4 + 104) + largo del privado (4) + checkint (8) + tipo (23) +
        // curva (12) + largo de Q (4): la publica del bloque privado deja de ser la del escalar.
        let q = 15 + 24 + 108 + 4 + 8 + 23 + 12 + 4;
        assert!(parse_openssh_p256(&archivo(&|b| b[q + 64] ^= 1)).is_none());
        // Y el escalar cambiado tampoco casa con la publica.
        assert!(parse_openssh_p256(&archivo(&|b| b[q + 65 + 4 + 32] ^= 1)).is_none());
        // Un lector no acepta la llave del otro tipo, y los tipos de CXF se respetan.
        assert!(parse_openssh_ed25519(&par.private_openssh).is_none());
        assert!(parse_openssh_p256(&par_del_vector().private_openssh).is_none());
        let der = STANDARD.decode(P256_PKCS8_OPENSSL).unwrap();
        assert!(openssh_from_pkcs8("ssh-ed25519", &der, "").is_none());
        assert!(openssh_from_pkcs8("ssh-rsa", &der, "").is_none());
        assert!(openssh_from_pkcs8("ecdsa-sha2-nistp384", &der, "").is_none());
        let ed = pkcs8_from_seed(&[3; 32]);
        assert!(openssh_from_pkcs8("ecdsa-sha2-nistp256", &ed, "").is_none());
        assert!(openssh_from_pkcs8("ecdsa-sha2-nistp256", &der[..der.len() - 1], "").is_none());
        // Un PKCS#8 con una publica que no es la de su privada se rechaza.
        let mut otra = der.clone();
        *otra.last_mut().unwrap() ^= 1;
        assert!(openssh_from_pkcs8("ecdsa-sha2-nistp256", &otra, "").is_none());
    }

    /// Azar del sistema con la forma que pide `rsa` para generar llaves de prueba (el nucleo no genera RSA).
    struct Azar;

    impl rsa::rand_core::TryRng for Azar {
        type Error = std::convert::Infallible;
        fn try_next_u32(&mut self) -> Result<u32, Self::Error> {
            let mut b = [0u8; 4];
            self.try_fill_bytes(&mut b)?;
            Ok(u32::from_le_bytes(b))
        }
        fn try_next_u64(&mut self) -> Result<u64, Self::Error> {
            let mut b = [0u8; 8];
            self.try_fill_bytes(&mut b)?;
            Ok(u64::from_le_bytes(b))
        }
        fn try_fill_bytes(&mut self, dst: &mut [u8]) -> Result<(), Self::Error> {
            dst.copy_from_slice(&random_bytes(dst.len()));
            Ok(())
        }
    }

    impl rsa::rand_core::TryCryptoRng for Azar {}

    /// Una privada OpenSSH RSA armada con los campos `n, e, d, iqmp, p, q` tal cual.
    fn armar_rsa(partes: &[Vec<u8>; 6]) -> String {
        let mut fields = Vec::new();
        put_string(&mut fields, RSA_TYPE);
        for parte in partes {
            put_mpint(&mut fields, parte);
        }
        openssh("ssh-rsa", b"", &fields, "c", 5)
            .private_openssh
            .as_str()
            .to_owned()
    }

    /// Ida y vuelta con una llave nueva cada vez (ninguna privada va al repo); contra OpenSSL y `ssh-keygen`,
    /// `cruzar_rsa_con_openssl_y_ssh_keygen`.
    #[test]
    fn la_llave_rsa_va_a_openssh_y_vuelve() {
        let key = RsaKey::new(&mut Azar, 1024).unwrap();
        let der = key.to_pkcs8_der().unwrap();
        let (par, tipo) =
            openssh_from_pkcs8("SSH-RSA", der.as_bytes(), "ana@equipo").expect("se lee");
        assert_eq!(tipo, "RSA");
        let mut publica = Vec::new();
        put_string(&mut publica, b"ssh-rsa");
        put_string(&mut publica, &[1, 0, 1]); // e = 65537
        put_mpint(&mut publica, &key.n().to_be_bytes());
        assert_eq!(
            par.public_openssh,
            format!("ssh-rsa {}", STANDARD.encode(publica))
        );
        let (tipo, vuelta, comment) = pkcs8_from_openssh(&par.private_openssh).expect("se lee");
        assert_eq!((tipo, comment.as_str()), ("ssh-rsa", "ana@equipo"));
        assert_eq!(&vuelta[..], der.as_bytes());

        // Cualquier campo alterado, o los primos cambiados de sitio, y ya no se lee.
        let bytes = |u: &BoxedUint| u.to_be_bytes().to_vec();
        let partes: [Vec<u8>; 6] = [
            bytes(key.n()),
            bytes(key.e()),
            bytes(key.d()),
            bytes(&key.crt_coefficient().unwrap()),
            bytes(&key.primes()[0]),
            bytes(&key.primes()[1]),
        ];
        assert!(parse_openssh_rsa(&armar_rsa(&partes)).is_some());
        for i in 0..partes.len() {
            let mut otra = partes.clone();
            *otra[i].last_mut().unwrap() ^= 2;
            assert!(parse_openssh_rsa(&armar_rsa(&otra)).is_none(), "campo {i}");
        }
        let mut cruzados = partes.clone();
        cruzados.swap(4, 5);
        assert!(parse_openssh_rsa(&armar_rsa(&cruzados)).is_none());

        assert!(openssh_from_pkcs8("ssh-ed25519", der.as_bytes(), "").is_none());
        assert!(openssh_from_pkcs8("ecdsa-sha2-nistp256", der.as_bytes(), "").is_none());
        assert!(openssh_from_pkcs8("ssh-rsa", &der.as_bytes()[..100], "").is_none());
        assert!(openssh_from_pkcs8("ssh-rsa", &vec![0x30; MAX_RSA_DER + 1], "").is_none());
    }

    /// La de libro (p=61, q=53): las cuentas salen, pero es demasiado corta.
    #[test]
    fn la_llave_rsa_demasiado_corta_no_se_convierte() {
        let n = |v: u16| v.to_be_bytes().to_vec();
        let pem = armar_rsa(&[n(3233), n(17), n(2753), n(38), n(61), n(53)]);
        assert!(parse_openssh_rsa(&pem).is_none());
        assert!(pkcs8_from_openssh(&pem).is_none());
        let key = RsaKey::from_components(
            BoxedUint::from(3233u32),
            BoxedUint::from(17u32),
            BoxedUint::from(2753u32),
            vec![BoxedUint::from(61u32), BoxedUint::from(53u32)],
        )
        .expect("matematicamente vale");
        assert!(from_rsa(&key, "", 1).is_none());
    }

    /// Cruce con otras implementaciones (test/vectores/v2/LEEME.md): lee de `build/vectores_ssh/` un PKCS#8 DER de
    /// OpenSSL (`openssl.der`) y una privada de `ssh-keygen -t rsa` (`sshkeygen`) y deja cada una en el otro formato.
    #[test]
    #[ignore]
    fn cruzar_rsa_con_openssl_y_ssh_keygen() {
        let dir = concat!(env!("CARGO_MANIFEST_DIR"), "/../../build/vectores_ssh");
        let der = std::fs::read(format!("{dir}/openssl.der")).unwrap();
        let (par, _) = openssh_from_pkcs8("ssh-rsa", &der, "de-openssl").expect("se lee");
        std::fs::write(
            format!("{dir}/de_openssl"),
            format!("{}\n", par.private_openssh.as_str()),
        )
        .unwrap();
        std::fs::write(format!("{dir}/de_openssl.pub"), &par.public_openssh).unwrap();
        let pem = std::fs::read_to_string(format!("{dir}/sshkeygen")).unwrap();
        let (tipo, der, _) = pkcs8_from_openssh(&pem).expect("se lee");
        assert_eq!(tipo, "ssh-rsa");
        std::fs::write(format!("{dir}/de_sshkeygen.der"), &der[..]).unwrap();
    }
}
