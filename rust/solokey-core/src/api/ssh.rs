//! Llaves SSH para Flutter (NUC-9): el par Ed25519 sale del nucleo en texto OpenSSH.

use crate::ssh;

/// Un par Ed25519: la publica `ssh-ed25519 ...` y la privada `-----BEGIN OPENSSH PRIVATE KEY-----`.
#[derive(Clone)]
pub struct SshKeyPair {
    pub public_key: String,
    pub private_key: String,
}

/// Sin la llave privada (SEC-014).
impl std::fmt::Debug for SshKeyPair {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("SshKeyPair")
            .field("public_key", &self.public_key)
            .field(
                "private_key",
                &crate::secrets::Hidden(self.private_key.len()),
            )
            .finish()
    }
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
