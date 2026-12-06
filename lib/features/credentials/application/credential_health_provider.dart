import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/injection.dart';
import '../../../core/infrastructure/rust/api/vault.dart' as core;
import '../../../core/infrastructure/vault/vault_store.dart';
import 'credentials_provider.dart';

/// Lightweight, inline health flags for a credential, so the list/detail can
/// surface risk where the user actually sees the credential, not only in the
/// dedicated Audit screen. "Breached" is intentionally excluded here because it
/// needs the opt-in HIBP network check (stays in Audit).
enum CredentialHealth { weak, reused }

/// Debil y reusada desde el nucleo (SEC-007, NUC-13): la misma regla que la
/// auditoria y sin que las contrasenas pasen por Dart. Se vuelve a pedir cada
/// vez que cambia la boveda.
final _passwordChecksProvider =
    FutureProvider<List<core.PasswordCheck>>((ref) async {
  ref.watch(credentialsNotifierProvider);
  return getIt<VaultStore>().passwordChecks();
});

/// Map of credentialId → health flags. Empty while the core answers (or if the
/// vault is locked).
final credentialHealthProvider =
    Provider<Map<String, Set<CredentialHealth>>>((ref) {
  final checks = ref.watch(_passwordChecksProvider).value ?? const [];
  final result = <String, Set<CredentialHealth>>{};
  for (final c in checks) {
    final flags = <CredentialHealth>{
      if (c.strength != null && c.strength != core.PasswordStrength.ok)
        CredentialHealth.weak,
      if (c.reused) CredentialHealth.reused,
    };
    if (flags.isNotEmpty) result[c.id] = flags;
  }
  return result;
});

/// Lightweight 0–100 vault health score for the Vault header. Derived ONLY from
/// the cheap in-memory [credentialHealthProvider] (weak/reused) — NO decryption,
/// NO network — so it is safe to keep on an always-visible header. It omits the
/// breached/old checks that live in the full Security Audit, so it can read
/// higher than the authoritative score there; tapping the header ring opens that
/// screen. Starts at 100 and drops 8 per weak/reused flag (the audit's "warning"
/// weight), so both agree when there are no breached/old findings.
final vaultHealthScoreProvider = Provider<int>((ref) {
  final health = ref.watch(credentialHealthProvider);
  var flags = 0;
  for (final set in health.values) {
    flags += set.length;
  }
  return (100 - flags * 8).clamp(0, 100);
});
