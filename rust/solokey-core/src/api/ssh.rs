//! Llaves SSH para Flutter (NUC-9): el par Ed25519 sale del nucleo en texto OpenSSH.

use crate::ssh;

/// Un par Ed25519: la publica `ssh-ed25519 ...` y la privada `-----BEGIN OPENSSH PRIVATE KEY-----`.
#[derive(Debug, Clone)]
pub struct SshKeyPair {
    pub public_key: String,
    pub private_key: String,
}

/// Genera un par Ed25519 nuevo con `comment` (se corta a 255 bytes).
pub fn ssh_generate_ed25519(comment: String) -> SshKeyPair {
    let par = ssh::generate(&comment);
    SshKeyPair {
        public_key: par.public_openssh,
        // Para el formulario, que la muestra y la guarda en el registro.
        private_key: par.private_openssh.as_str().to_owned(),
    }
}
