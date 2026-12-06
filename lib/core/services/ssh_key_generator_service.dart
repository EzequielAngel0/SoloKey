import 'package:injectable/injectable.dart';

import '../infrastructure/rust/api/ssh.dart' as core;

/// Resultado de la generación de un par de llaves SSH.
class SshKeyPairResult {
  final String privateKey;
  final String publicKey;

  SshKeyPairResult({
    required this.privateKey,
    required this.publicKey,
  });
}

/// Pares de llaves SSH Ed25519: los genera el núcleo Rust (NUC-9, `ssh.rs` con `ed25519-dalek`) en formato OpenSSH
/// (`ssh-ed25519 ...` y `-----BEGIN OPENSSH PRIVATE KEY-----`, sin cifrar; lo cifra la bóveda al guardar).
@lazySingleton
class SshKeyGeneratorService {
  /// Genera un par Ed25519 nuevo con [comment] (el núcleo lo corta a 255 bytes).
  Future<SshKeyPairResult> generateEd25519KeyPair({String comment = 'solokey-key'}) async {
    final pair = await core.sshGenerateEd25519(comment: comment);
    return SshKeyPairResult(privateKey: pair.privateKey, publicKey: pair.publicKey);
  }
}
