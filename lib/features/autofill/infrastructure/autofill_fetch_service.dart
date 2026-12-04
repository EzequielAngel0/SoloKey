import 'package:injectable/injectable.dart';

import '../../../core/infrastructure/security/session_manager.dart';
import '../../../core/infrastructure/vault/vault_store.dart';
import '../../credentials/domain/entities/credential.dart';
import '../../credentials/domain/repositories/i_credential_repository.dart';
import '../application/autofill_matcher.dart';

/// Decrypts and matches credentials for an Android autofill request.
///
/// This runs inside the short-lived `autofillEntrypoint` isolate, where the
/// vault session starts empty. The core opens it with the biometric wrapping
/// (`VaultStore.openWithBiometrics`, SEC-010 y 013: the vault key never reaches
/// Dart), then this returns ONLY the plaintext fields the OS autofill framework
/// needs.
///
/// Security:
///  - Only reachable AFTER the native [AutofillAuthActivity] passed biometric
///    auth, so the master key never loads without user presence.
///  - Returns empty when no biometric key exists (autofill requires the user
///    to enable biometric unlock first) — never derives from a typed password.
@lazySingleton
class AutofillFetchService {
  AutofillFetchService(this._credRepo, this._session, this._vault);

  final ICredentialRepository _credRepo;
  final SessionManager _session;
  final VaultStore _vault;

  /// Returns `[{title, username, password}]` for credentials matching the
  /// caller [package] / [domain]. Empty if the vault cannot be unlocked.
  Future<List<Map<String, String>>> fetchMatches({
    required String package,
    required String domain,
  }) async {
    if (!await _ensureSessionKey()) return const [];

    final all = await _credRepo.getAll();
    final matches = AutofillMatcher.match(
      all,
      packageName: package,
      webDomain: domain,
    );

    // SEC-007: la lista llega sin secretos; la contrasena se pide al nucleo solo para lo que se va a rellenar.
    return [
      for (final c in matches)
        <String, String>{
          'title': c.title,
          'username': c.username ?? '',
          'password':
              await _credRepo.revealSecret(c.id, SecretPath.password) ?? '',
        },
    ];
  }

  /// Abre la boveda con la biometria si no esta abierta. Devuelve si quedo abierta.
  Future<bool> _ensureSessionKey() async {
    if (_session.hasActiveKey) return true;
    try {
      return await _vault.openWithBiometrics();
    } catch (_) {
      return false;
    }
  }
}
