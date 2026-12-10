#![no_main]
//! Llaves SSH que llegan de fuera: la privada OpenSSH se puede pegar a mano en el formulario y las de CXF llegan en un
//! archivo. Ningun texto ni byte puede tumbar el lector, y lo que se lee tiene que sobrevivir al ida y vuelta
//! OpenSSH -> PKCS#8 -> OpenSSH. El primer byte elige como se arma la entrada.

use base64::engine::general_purpose::STANDARD;
use base64::Engine;
use libfuzzer_sys::fuzz_target;
use rsa::pkcs8::EncodePrivateKey;
use rsa::PrivateKey as RsaKey;
use solokey_core::ssh;
use std::sync::LazyLock;

/// El texto de un archivo OpenSSH con estos bytes despues de la marca: asi el fuzz muta los campos y no el base64.
fn armar(body: &[u8]) -> String {
    let mut file = b"openssh-key-v1\0".to_vec();
    file.extend_from_slice(body);
    format!(
        "-----BEGIN OPENSSH PRIVATE KEY-----\n{}\n-----END OPENSSH PRIVATE KEY-----",
        STANDARD.encode(file)
    )
}

fn ida_y_vuelta(pem: &str) {
    let Some((tipo, der, comentario)) = ssh::pkcs8_from_openssh(pem) else {
        return;
    };
    let (par, _) =
        ssh::openssh_from_pkcs8(tipo, &der, &comentario).expect("lo que se exporta se importa");
    let (tipo2, der2, comentario2) =
        ssh::pkcs8_from_openssh(&par.private_openssh).expect("lo que se guarda se vuelve a leer");
    assert_eq!((tipo, &der[..]), (tipo2, &der2[..]), "la misma llave");
    assert!(
        comentario.starts_with(&comentario2) && comentario2.len() <= ssh::MAX_COMMENT_BYTES,
        "el comentario solo se acorta"
    );
}

/// Azar fijo: la llave de partida es la misma en cada corrida y las entradas que fallen se pueden repetir.
struct Contador(u64);

impl rsa::rand_core::TryRng for Contador {
    type Error = std::convert::Infallible;
    fn try_next_u32(&mut self) -> Result<u32, Self::Error> {
        Ok(self.try_next_u64()? as u32)
    }
    fn try_next_u64(&mut self) -> Result<u64, Self::Error> {
        self.0 = self.0.wrapping_add(0x9e37_79b9_7f4a_7c15);
        let z = (self.0 ^ (self.0 >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
        Ok(z ^ (z >> 31))
    }
    fn try_fill_bytes(&mut self, dst: &mut [u8]) -> Result<(), Self::Error> {
        for chunk in dst.chunks_mut(8) {
            let v = self.try_next_u64()?.to_le_bytes();
            chunk.copy_from_slice(&v[..chunk.len()]);
        }
        Ok(())
    }
}

impl rsa::rand_core::TryCryptoRng for Contador {}

/// Una RSA de 1024 bits en PKCS#8 y el binario de su archivo OpenSSH.
static RSA: LazyLock<(Vec<u8>, Vec<u8>)> = LazyLock::new(|| {
    let key = RsaKey::new(&mut Contador(7), 1024).expect("se genera");
    let der = key.to_pkcs8_der().expect("PKCS#8").as_bytes().to_vec();
    let (par, _) = ssh::openssh_from_pkcs8("ssh-rsa", &der, "fuzz").expect("se convierte");
    let b64: String = par
        .private_openssh
        .lines()
        .filter(|l| !l.starts_with("-----"))
        .collect();
    let file = STANDARD.decode(b64).expect("base64");
    (der, file[b"openssh-key-v1\0".len()..].to_vec())
});

fn alterar(base: &[u8], cambios: &[u8]) -> Vec<u8> {
    let mut out = base.to_vec();
    for c in cambios.chunks_exact(3).take(8) {
        let at = usize::from(u16::from_le_bytes([c[0], c[1]])) % out.len();
        out[at] ^= c[2];
    }
    out
}

fuzz_target!(|data: &[u8]| {
    let Some((&modo, resto)) = data.split_first() else {
        return;
    };
    match modo % 4 {
        // Texto cualquiera, como lo que se pega a mano.
        0 => {
            if let Ok(s) = std::str::from_utf8(resto) {
                let _ = ssh::parse_openssh_ed25519(s);
                ida_y_vuelta(s);
            }
        }
        // El binario de dentro.
        1 => {
            let pem = armar(resto);
            let _ = ssh::parse_openssh_ed25519(&pem);
            ida_y_vuelta(&pem);
        }
        // Un PKCS#8 cualquiera con cada tipo (el comentario sale del propio archivo).
        2 => {
            let _ = ssh::seed_from_pkcs8(resto);
            let comentario = String::from_utf8_lossy(resto);
            for tipo in ["ssh-ed25519", "ecdsa-sha2-nistp256", "ssh-rsa"] {
                if let Some((par, _)) = ssh::openssh_from_pkcs8(tipo, resto, &comentario) {
                    ida_y_vuelta(&par.private_openssh);
                }
            }
        }
        // Una RSA buena con bytes cambiados (posicion y mascara de tres en tres): sin una de partida, el fuzz no pasa
        // de la primera comprobacion. Cambios en el PKCS#8 y en el binario OpenSSH.
        _ => {
            let (der, body) = &*RSA;
            let der = alterar(der, resto);
            if let Some((par, _)) = ssh::openssh_from_pkcs8("ssh-rsa", &der, "fuzz") {
                ida_y_vuelta(&par.private_openssh);
            }
            ida_y_vuelta(&armar(&alterar(body, resto)));
        }
    }
});
