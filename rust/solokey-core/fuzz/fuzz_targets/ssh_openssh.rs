#![no_main]
//! Llaves SSH que llegan de fuera: la privada OpenSSH se puede pegar a mano en el formulario y las de CXF llegan en un
//! archivo. Ningun texto ni byte puede tumbar el lector, y lo que se lee tiene que sobrevivir al ida y vuelta
//! OpenSSH -> PKCS#8 -> OpenSSH. El primer byte elige como se arma la entrada.

use base64::engine::general_purpose::STANDARD;
use base64::Engine;
use libfuzzer_sys::fuzz_target;
use solokey_core::ssh;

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

fuzz_target!(|data: &[u8]| {
    let Some((&modo, resto)) = data.split_first() else {
        return;
    };
    match modo % 3 {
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
        _ => {
            let _ = ssh::seed_from_pkcs8(resto);
            let comentario = String::from_utf8_lossy(resto);
            for tipo in ["ssh-ed25519", "ecdsa-sha2-nistp256"] {
                if let Some((par, _)) = ssh::openssh_from_pkcs8(tipo, resto, &comentario) {
                    ida_y_vuelta(&par.private_openssh);
                }
            }
        }
    }
});
