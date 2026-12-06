//! Llaves SSH Ed25519 (NUC-9) con `ed25519-dalek`: el par sale del nucleo ya en formato OpenSSH, la publica como
//! `ssh-ed25519 <base64>` y la privada como `-----BEGIN OPENSSH PRIVATE KEY-----` sin cifrar (`none`), lo mismo que
//! escribia la v1 con el paquete `cryptography` de Dart y lo que lee `ssh-keygen`. La semilla vive en `Zeroizing`.

use base64::engine::general_purpose::STANDARD;
use base64::Engine;
use ed25519_dalek::SigningKey;
use zeroize::Zeroizing;

use crate::crypto::random_bytes;

/// Un par Ed25519 en texto OpenSSH.
pub struct KeyPair {
    pub public_openssh: String,
    pub private_openssh: Zeroizing<String>,
}

const KEY_TYPE: &[u8] = b"ssh-ed25519";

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

    let comment = truncate(comment, MAX_COMMENT_BYTES);
    // Bloque privado: checkint x2, tipo, publica, semilla||publica, comentario y relleno 1, 2, 3... hasta multiplo de 8.
    let mut private = Zeroizing::new(Vec::with_capacity(160 + comment.len()));
    private.extend_from_slice(&check.to_be_bytes());
    private.extend_from_slice(&check.to_be_bytes());
    put_string(&mut private, KEY_TYPE);
    put_string(&mut private, &public);
    let mut full = Zeroizing::new([0u8; 64]);
    full[..32].copy_from_slice(seed);
    full[32..].copy_from_slice(&public);
    put_string(&mut private, &full[..]);
    put_string(&mut private, comment.as_bytes());
    let mut pad = 1u8;
    while private.len() % 8 != 0 {
        private.push(pad);
        pad += 1;
    }

    let mut file = Zeroizing::new(Vec::with_capacity(private.len() + 128));
    file.extend_from_slice(b"openssh-key-v1\0");
    put_string(&mut file, b"none"); // cifrado
    put_string(&mut file, b"none"); // kdf
    put_string(&mut file, b""); // opciones del kdf
    file.extend_from_slice(&1u32.to_be_bytes()); // una llave
    put_string(&mut file, &pub_blob);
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
        public_openssh: format!("ssh-ed25519 {}", STANDARD.encode(&pub_blob)),
        private_openssh: pem,
    }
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
    /// de OpenSSH 9.2 leyo y con la que firmo el 2026-11-29. La llave no va al repo (dueno 2026-11-29: ninguna privada,
    /// ni de prueba); su publica, en `vectores/v2/ssh/rfc8032_test1.pub`.
    const SHA256_PRIVADA_TEST1: &str =
        "7b38ad5f7af63eebe347502c25b46128ed5e3513b3b7f6a8a28e163b9ebff9a8";

    #[test]
    fn formato_openssh_de_los_vectores() {
        use sha2::{Digest, Sha256};
        let par = par_del_vector();
        let hash = Sha256::digest(par.private_openssh.as_bytes());
        let hash: String = hash.iter().map(|b| format!("{b:02x}")).collect();
        assert_eq!(hash, SHA256_PRIVADA_TEST1);
        let dir = concat!(env!("CARGO_MANIFEST_DIR"), "/../../vectores/v2/ssh");
        let publica = std::fs::read_to_string(format!("{dir}/rfc8032_test1.pub")).unwrap();
        // ssh-keygen -y anade el comentario al final; la v1 no lo ponia.
        assert_eq!(
            format!("{} rfc8032-test1", par.public_openssh),
            publica.trim_end()
        );
    }

    /// Escribe la privada del TEST 1 en `build/vectores_ssh/` (fuera de git) para comprobarla con `ssh-keygen -y`
    /// (vectores/v2/LEEME.md).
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
}
