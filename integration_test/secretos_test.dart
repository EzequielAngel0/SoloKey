import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:solokey/app/di/injection.dart';
import 'package:solokey/core/infrastructure/rust/api/vault.dart' as core;
import 'package:solokey/core/infrastructure/security/session_manager.dart';
import 'package:solokey/core/infrastructure/vault/vault_store.dart';
import 'package:solokey/features/autofill/infrastructure/autofill_fetch_service.dart';
import 'package:solokey/features/credentials/domain/entities/credential.dart';
import 'package:solokey/features/credentials/domain/repositories/i_credential_repository.dart';
import 'package:solokey/features/credentials/infrastructure/credential_dto.dart';
import 'package:solokey/features/vault_access/application/setup_vault_use_case.dart';

import 'support/e2e_helpers.dart';
import 'support/secretos_e2e.dart';

/// Secretos fuera de la lista (SEC-007), con la DLL o el `.so` real: el nucleo entrega los registros sin secretos,
/// el secreto se pide al revelar, y escribir un registro redactado (ocultar, reordenar, mover) no los borra.
///
/// Borra la carpeta aislada: corre solo con `E2E_ALLOW_WIPE=1` y `SOLOKEY_DATA_DIR`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('secretos: lo redactado no los trae y escribirlo no los borra', (
    tester,
  ) async {
    if (!getIt.isRegistered<VaultStore>()) await configureDependencies();
    final session = getIt<SessionManager>();
    final store = getIt<VaultStore>();
    final repo = getIt<ICredentialRepository>();
    if (session.hasActiveKey) session.lock();
    await resetVault();
    await getIt<SetupVaultUseCase>().execute(maestraSecretos);

    final t = DateTime(2026, 12, 3);
    await repo.save(
      Credential(
        id: 'pw',
        type: CredentialType.password,
        title: 'Banco',
        username: 'ana',
        website: 'https://banco.example',
        password: claveSecretos,
        notes: 'nota visible',
        customFields: const [
          CustomField(label: 'PIN', value: pinSecretos, isSecret: true),
          CustomField(label: 'Sucursal', value: 'Centro'),
        ],
        createdAt: t,
        updatedAt: t,
      ),
    );
    await repo.save(
      Credential(
        id: 'ssh',
        type: CredentialType.sshKey,
        title: 'Servidor',
        sshKeyMetadata: const SshKeyMetadata(
          privateKey: llavePrivadaSecretos,
          publicKey: 'ssh-ed25519 AAAA e2e',
          passphrase: fraseSecretos,
        ),
        createdAt: t,
        updatedAt: t,
      ),
    );
    await repo.save(
      Credential(
        id: 'nota',
        type: CredentialType.secureNote,
        title: 'Caja',
        notes: notaSecretos,
        createdAt: t,
        updatedAt: t,
      ),
    );

    // La lista redactada no trae ningun secreto, pero sabe cuales hay.
    final crudo = await store.listRedacted(RecordKind.credential);
    final texto = jsonEncode(crudo);
    for (final s in [
      claveSecretos,
      pinSecretos,
      llavePrivadaSecretos,
      fraseSecretos,
      notaSecretos,
    ]) {
      expect(texto.contains(s), isFalse);
    }
    final r = {
      for (final m in crudo) m['id'] as String: CredentialDto.fromRecord(m),
    };
    expect(r['pw']!.password, isNull);
    expect(r['pw']!.hasPassword, isTrue);
    expect(r['pw']!.hasSecret(SecretPath.customField(0)), isTrue);
    expect(r['pw']!.hasSecret(SecretPath.customField(1)), isFalse);
    expect(r['pw']!.customFields[1].value, 'Centro');
    expect(r['pw']!.notes, 'nota visible');
    expect(r['ssh']!.hasSshPrivateKey && r['ssh']!.hasSshPassphrase, isTrue);
    expect(r['ssh']!.sshKeyMetadata!.publicKey, 'ssh-ed25519 AAAA e2e');
    expect(r['nota']!.hasSecret(SecretPath.notes), isTrue);
    expect(
      (await store.getRedacted(RecordKind.credential, 'pw'))!['password'],
      isNull,
    );

    // Revelar pide uno solo, en el momento.
    expect(await repo.revealSecret('pw', SecretPath.password), claveSecretos);
    expect(
      await repo.revealSecret('pw', SecretPath.customField(0)),
      pinSecretos,
    );
    expect(
      await repo.revealSecret('ssh', SecretPath.sshPrivateKey),
      llavePrivadaSecretos,
    );
    expect(await repo.revealSecret('nota', SecretPath.notes), notaSecretos);

    // Ocultar, mover y reordenar con lo redactado: los secretos siguen.
    await repo.update(
      r['pw']!.copyWith(isHidden: true, folderId: 'f2', sortOrder: 7),
    );
    await repo.update(r['ssh']!.copyWith(isFavorite: true));
    // Parte 2: el repositorio tambien lee redactado (lista, una, historial).
    final pw = (await repo.getById('pw'))!;
    expect((pw.password, pw.isHidden, pw.sortOrder), (null, true, 7));
    expect(pw.hasPassword && pw.isRedacted, isTrue);
    expect(
      (await repo.getAll()).every(
        (c) =>
            c.password == null &&
            c.sshKeyMetadata?.privateKey != llavePrivadaSecretos,
      ),
      isTrue,
    );
    final ssh = (await repo.getById('ssh'))!;
    expect(ssh.isFavorite, isTrue);

    // Los caminos de la app que escriben lo leido (mover, ocultar, reordenar, vaciar una carpeta) no pierden nada.
    await repo.moveToFolder('pw', 'carpeta-1');
    await repo.setHidden('ssh', false);
    await repo.reorder(['nota', 'ssh', 'pw']);
    await repo.reassignFolder('carpeta-1', null);
    Future<void> siguen() async {
      expect(await repo.revealSecret('pw', SecretPath.password), claveSecretos);
      expect(
        await repo.revealSecret('pw', SecretPath.customField(0)),
        pinSecretos,
      );
      expect(
        await repo.revealSecret('ssh', SecretPath.sshPrivateKey),
        llavePrivadaSecretos,
      );
      expect(
        await repo.revealSecret('ssh', SecretPath.sshPassphrase),
        fraseSecretos,
      );
      expect(await repo.revealSecret('nota', SecretPath.notes), notaSecretos);
    }

    await siguen();
    expect((await repo.getById('pw'))!.categoryId, isNull);

    // La version del historial guarda la contrasena, no el hueco, y tambien se lee redactada.
    final historial = (await repo.getPasswordHistory('pw')).first;
    expect(historial.password, isEmpty);
    expect(
      await repo.revealSecret(historial.id, SecretPath.password),
      claveSecretos,
    );

    // Autocompletar (Android) pide la contrasena al nucleo solo para lo que rellena.
    final relleno = await getIt<AutofillFetchService>().fetchMatches(
      package: '',
      domain: 'banco.example',
    );
    expect(relleno.single['password'], claveSecretos);

    // Cambiar un secreto sobre lo redactado cambia solo ese; borrar uno es quitarlo de la marca.
    await repo.update(r['pw']!.copyWith(password: claveSecretosNueva));
    expect(
      await repo.revealSecret('pw', SecretPath.password),
      claveSecretosNueva,
    );
    expect(
      await repo.revealSecret('pw', SecretPath.customField(0)),
      pinSecretos,
    );
    final s = r['ssh']!;
    await repo.update(
      s.copyWith(
        redactedSecrets: s.redactedSecrets.difference({
          SecretPath.sshPassphrase,
        }),
        sshKeyMetadata: s.sshKeyMetadata!.copyWith(passphrase: null),
      ),
    );
    expect(await repo.revealSecret('ssh', SecretPath.sshPassphrase), isNull);
    expect(
      await repo.revealSecret('ssh', SecretPath.sshPrivateKey),
      llavePrivadaSecretos,
    );

    // Salud y HIBP sin que la contrasena pase por Dart.
    final checks = {for (final c in await store.passwordChecks()) c.id: c};
    expect(checks['pw']!.strength, core.PasswordStrength.ok);
    expect(checks.containsKey('nota'), isFalse);
    expect((await store.hibpPrefix('pw'))!.length, 5);
    expect(await store.hibpCount('pw', ''), 0);
  }, skip: !e2eCanWipe);
}
