import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:injectable/injectable.dart';

import '../../features/credentials/domain/entities/credential.dart';
import '../../features/credentials/domain/repositories/i_credential_repository.dart';
import '../infrastructure/rust/api/vault.dart' as core;
import '../infrastructure/vault/vault_store.dart';

enum AuditSeverity { critical, warning, info }

/// Categorised audit finding. Carries a [type] + numeric params instead of
/// display text, so the presentation layer (which has a BuildContext) localizes
/// it. Keeps the service free of UI strings.
enum AuditIssueType {
  tooShort,
  weakLettersOnly,
  weakNumbersOnly,
  reused,
  breached,
  noPassword,
  rotationDue,
  stale,
}

class AuditIssue {
  const AuditIssue({
    required this.credential,
    required this.severity,
    required this.type,
    this.breachCount = 0,
    this.daysOverdue = 0,
    this.intervalDays = 0,
    this.daysSinceUpdate = 0,
  });
  final Credential credential;
  final AuditSeverity severity;
  final AuditIssueType type;

  /// Number of breaches ([AuditIssueType.breached]).
  final int breachCount;

  /// Days past the rotation window ([AuditIssueType.rotationDue]).
  final int daysOverdue;

  /// Configured rotation interval in days ([AuditIssueType.rotationDue]).
  final int intervalDays;

  /// Days since last update ([AuditIssueType.stale]).
  final int daysSinceUpdate;
}

@lazySingleton
class SecurityAuditService {
  SecurityAuditService(this._credRepo, this._vault);

  final ICredentialRepository _credRepo;
  final VaultStore _vault;

  Future<List<AuditIssue>> runAudit({bool checkBreaches = false}) async {
    final credentials = await _credRepo.getAll();
    final issues = <AuditIssue>[];

    // NUC-13: debil y reusada los decide el nucleo, con la misma regla que el
    // aviso de la lista.
    final checks = {for (final k in await _vault.passwordChecks()) k.id: k};

    final breachChecks = <Future<void>>[];

    for (final c in credentials) {
      if (c.type == CredentialType.secureNote ||
          c.type == CredentialType.totp ||
          c.type == CredentialType.passkey ||
          c.type == CredentialType.sshKey) {
        continue;
      }

      final pwd = c.password;

      // Weak password check
      if (pwd != null && pwd.isNotEmpty) {
        final check = checks[c.id];
        final weak = switch (check?.strength) {
          core.PasswordStrength.tooShort =>
            (AuditSeverity.critical, AuditIssueType.tooShort),
          core.PasswordStrength.lettersOnly =>
            (AuditSeverity.warning, AuditIssueType.weakLettersOnly),
          // Sin letras pero con digitos (`12345678`, `1234!@#$`).
          core.PasswordStrength.noLetters =>
            (AuditSeverity.warning, AuditIssueType.weakNumbersOnly),
          core.PasswordStrength.ok || null => null,
        };
        if (weak != null) {
          issues.add(AuditIssue(
            credential: c,
            severity: weak.$1,
            type: weak.$2,
          ));
        }

        // Reuse check
        if (check?.reused ?? false) {
          issues.add(AuditIssue(
            credential: c,
            severity: AuditSeverity.warning,
            type: AuditIssueType.reused,
          ));
        }

        // HaveIBeenPwned check
        if (checkBreaches) {
          breachChecks.add(() async {
            final count = await checkBreachCount(pwd);
            if (count > 0) {
              issues.add(AuditIssue(
                credential: c,
                severity: AuditSeverity.critical,
                type: AuditIssueType.breached,
                breachCount: count,
              ));
            }
          }());
        }
      } else if (c.type == CredentialType.password) {
        // Without password
        issues.add(AuditIssue(
          credential: c,
          severity: AuditSeverity.critical,
          type: AuditIssueType.noPassword,
        ));
      }

      // Staleness check / Rotation Reminder check
      if (c.rotationInterval != 'none') {
        final days = switch (c.rotationInterval) {
          'monthly' => 30,
          'quarterly' => 90,
          'semiAnnually' => 180,
          'custom' => c.customRotationDays ?? 30,
          _ => 0,
        };

        if (days > 0) {
          final daysSinceUpdate = DateTime.now().difference(c.updatedAt).inDays;
          if (daysSinceUpdate >= days) {
            issues.add(AuditIssue(
              credential: c,
              severity: AuditSeverity.warning,
              type: AuditIssueType.rotationDue,
              daysOverdue: daysSinceUpdate - days,
              intervalDays: days,
            ));
          }
        }
      } else {
        final daysSinceUpdate = DateTime.now().difference(c.updatedAt).inDays;
        if (daysSinceUpdate >= 180) {
          issues.add(AuditIssue(
            credential: c,
            severity: AuditSeverity.info,
            type: AuditIssueType.stale,
            daysSinceUpdate: daysSinceUpdate,
          ));
        }
      }
    }

    if (breachChecks.isNotEmpty) {
      await Future.wait(breachChecks);
    }

    // Sort: critical → warning → info
    issues.sort((a, b) => a.severity.index.compareTo(b.severity.index));
    return issues;
  }

  Future<int> checkBreachCount(String password) async {
    try {
      final bytes = utf8.encode(password);
      final digest = sha1.convert(bytes).toString().toUpperCase();
      final prefix = digest.substring(0, 5);
      final suffix = digest.substring(5);

      final client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 5);
      final request = await client.getUrl(Uri.parse('https://api.pwnedpasswords.com/range/$prefix'));
      final response = await request.close();
      if (response.statusCode != 200) {
        return 0;
      }
      final responseBody = await response.transform(utf8.decoder).join();
      final lines = LineSplitter.split(responseBody);
      for (final line in lines) {
        final parts = line.split(':');
        if (parts.length == 2 && parts[0] == suffix) {
          return int.tryParse(parts[1]) ?? 0;
        }
      }
    } catch (_) {
      // Return 0 if network is offline or fails
    }
    return 0;
  }
}
