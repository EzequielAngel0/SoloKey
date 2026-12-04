import 'package:flutter_test/flutter_test.dart';
import 'package:solokey/core/infrastructure/rust/api/vault.dart' as core;
import 'package:solokey/core/infrastructure/vault/vault_store.dart';
import 'package:solokey/core/services/security_audit_service.dart';
import 'package:solokey/features/credentials/domain/entities/credential.dart';
import 'package:solokey/features/credentials/domain/entities/password_history.dart';
import 'package:solokey/features/credentials/domain/repositories/i_credential_repository.dart';

class FakeCredentialRepository implements ICredentialRepository {
  FakeCredentialRepository(this.credentials);
  final List<Credential> credentials;

  @override
  Future<List<Credential>> getAll() async => credentials;

  @override
  Future<Credential?> getById(String id) async => credentials.firstWhere((c) => c.id == id);

  @override
  Future<void> save(Credential credential) async {}

  @override
  Future<void> update(Credential credential) async {}

  @override
  Future<void> delete(String id) async {}

  @override
  Future<List<Credential>> getByCategory(String categoryId) async => [];

  @override
  Future<List<Credential>> getFavorites() async => [];

  @override
  Future<List<Credential>> search(String query) async => [];

  @override
  Future<List<PasswordHistory>> getPasswordHistory(String credentialId) async => [];

  @override
  Future<String?> revealSecret(String id, String path) async => null;

  @override
  Future<void> setHidden(String id, bool hidden) async {}

  @override
  Future<void> reorder(List<String> orderedIds) async {}

  @override
  Future<void> moveToFolder(String id, String? folderId) async {}

  @override
  Future<void> reassignFolder(String fromFolderId, String? toFolderId) async {}
}

/// Debil y reusada vienen del nucleo (NUC-13; sus casos estan en
/// `password_audit.rs`). Aqui solo quedan rotacion, antigua, sin contrasena y
/// HIBP, que aun se deciden en Dart.
class _NoChecksStore implements VaultStore {
  @override
  Future<List<core.PasswordCheck>> passwordChecks() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class TestSecurityAuditService extends SecurityAuditService {
  TestSecurityAuditService(super.credRepo, super.vault);

  @override
  Future<int> checkBreachCount(String password) async {
    if (password == 'breached123') {
      return 15;
    }
    return 0;
  }
}

void main() {
  group('SecurityAuditService Tests', () {
    test('Identifies old passwords', () async {
      // "Contraseña antigua" fires when a non-rotating credential has not been
      // updated in more than 6 months (180 days), per docs/arquitectura/ROTACION.md.
      final oldDate = DateTime.now().subtract(const Duration(days: 200));
      final credentials = [
        Credential(
          id: '1',
          type: CredentialType.password,
          title: 'Old',
          password: 'StrongPassword123!',
          createdAt: oldDate,
          updatedAt: oldDate,
        ),
      ];

      final repo = FakeCredentialRepository(credentials);
      final service = SecurityAuditService(repo, _NoChecksStore());
      final issues = await service.runAudit();

      final oldIssues = issues.where((i) => i.type == AuditIssueType.stale);
      expect(oldIssues.length, 1);
      expect(oldIssues.first.credential.id, '1');
    });

    test('Identifies missing passwords for password credentials', () async {
      final now = DateTime.now();
      final credentials = [
        Credential(
          id: '1',
          type: CredentialType.password,
          title: 'No password',
          password: '',
          createdAt: now,
          updatedAt: now,
        ),
      ];

      final repo = FakeCredentialRepository(credentials);
      final service = SecurityAuditService(repo, _NoChecksStore());
      final issues = await service.runAudit();

      final missingIssues = issues.where((i) => i.type == AuditIssueType.noPassword);
      expect(missingIssues.length, 1);
    });

    test('Identifies breached passwords when checkBreaches is true', () async {
      final now = DateTime.now();
      final credentials = [
        Credential(
          id: '1',
          type: CredentialType.password,
          title: 'Breached',
          password: 'breached123',
          createdAt: now,
          updatedAt: now,
        ),
        Credential(
          id: '2',
          type: CredentialType.password,
          title: 'Safe',
          password: 'safePassword123!',
          createdAt: now,
          updatedAt: now,
        ),
      ];

      final repo = FakeCredentialRepository(credentials);
      final service = TestSecurityAuditService(repo, _NoChecksStore());

      // checkBreaches = false
      final issuesNormal = await service.runAudit(checkBreaches: false);
      expect(issuesNormal.any((i) => i.type == AuditIssueType.breached), isFalse);

      // checkBreaches = true
      final issuesWithBreach = await service.runAudit(checkBreaches: true);
      final breachedIssues = issuesWithBreach.where((i) => i.type == AuditIssueType.breached);
      expect(breachedIssues.length, 1);
      expect(breachedIssues.first.credential.id, '1');
      expect(breachedIssues.first.breachCount, 15);
    });
  });
}
