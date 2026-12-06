import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:solokey/app/di/injection.dart';
import 'package:solokey/core/infrastructure/rust/api/backup.dart'
    show ImportSource;
import 'package:solokey/core/infrastructure/rust/api/totp.dart' as core_totp;
import 'package:solokey/core/infrastructure/vault/data_location.dart';
import 'package:solokey/core/infrastructure/vault/vault_store.dart';
import 'package:solokey/core/services/ssh_key_generator_service.dart';
import 'package:solokey/core/services/vault_export_service.dart';
import 'package:solokey/features/credentials/domain/entities/credential.dart';
import 'package:solokey/features/credentials/domain/repositories/i_credential_repository.dart';
import 'package:solokey/features/credentials/presentation/vault/vault_list.dart';
import 'package:solokey/features/secure_files/domain/repositories/i_secure_file_repository.dart';
import 'package:solokey/features/vault_access/application/v1_copy.dart';
import 'package:solokey/features/vault_access/application/vault_state_provider.dart';
import 'package:solokey/features/vault_access/presentation/recovery_update_screen.dart';
import 'package:solokey/features/vault_access/presentation/setup_screen.dart';
import 'package:solokey/features/vault_access/presentation/unlock_screen.dart';
import 'package:solokey/l10n/app_localizations.dart';
import 'package:solokey/main.dart' as app;
import 'package:solokey/router/app_router.dart';

import 'support/e2e_helpers.dart';

/// Migracion de la v1 a la v2 en el equipo (NUC-2), con la boveda de prueba de los vectores de CAL-2
/// (`test/vectores/v1/`), nunca con una real: copia la BD drift, `secure_files/` y el almacen seguro a la carpeta AISLADA
/// (NUC-6) y desbloquea por la pantalla de la app (nucleo Rust, DLL o `.so`, almacen y rutas reales).
///
/// Comprueba: una v1 ilegible avisa que no se actualizo y la deja; la maestra incorrecta no toca la v1; la correcta
/// (con `ñ` y emoji: la doble codificacion UTF-8 de la v1) dice "Actualizando tu boveda", migra todo, deja la copia
/// previa, borra los originales y las claves viejas; antes de entrar pide guardar el codigo de recuperacion nuevo
/// (el de la v1 ya no sirve) y no deja saltarlo; la v2 se reabre sin migrar ni volver a pedirlo; la boveda avisa
/// donde quedo la copia de la v1 y Ajustes la borra (SEC-016).
///
/// Corre solo con las banderas de borrado aislado y la ruta de los vectores (no hay forma de verlos en Android):
/// `run_integration_tests.ps1` y el job de Windows de la CI le pasan `E2E_ALLOW_WIPE=1`, `SOLOKEY_DATA_DIR` (una
/// carpeta temporal) y `SOLOKEY_V1_VECTORS` (`test/vectores/v1` del repo).
const String _vectorsDir = String.fromEnvironment('SOLOKEY_V1_VECTORS');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('migra la boveda v1 de los vectores al desbloquear', (
    tester,
  ) async {
    final v =
        jsonDecode(
              File(p.join(_vectorsDir, 'vectores.json')).readAsStringSync(),
            )
            as Map<String, dynamic>;
    final boveda = v['boveda'] as Map<String, dynamic>;
    final titles = {
      for (final c in v['credenciales'] as List) (c as Map)['title'] as String,
    };
    final fileCount = (v['secureFiles'] as List).length;

    await resetVault();

    // La app arranca sin boveda (primer uso); luego aparece la v1 en el equipo y se va a desbloquear.
    // Con la letra al 200 % (CAL-1): las pantallas nuevas se revisan en los dos temas y los dos idiomas.
    RevisionLetraYTemas.prepararAntesDeArrancar(tester);
    final delTest = FlutterError.onError;
    app.main(const <String>[]); // sin await: en escritorio espera a la ventana
    final rev = RevisionLetraYTemas.instalar(delTest);
    await waitFor(tester, find.byType(SetupScreen));
    final l = AppLocalizations.of(tester.element(find.byType(SetupScreen)));
    final router = GoRouter.of(tester.element(find.byType(SetupScreen)));

    final loc = await resolveDataLocation();
    Directory(loc.v1SecureFiles).createSync(recursive: true);
    for (final f in Directory(
      p.join(_vectorsDir, 'boveda', 'secure_files'),
    ).listSync().whereType<File>()) {
      f.copySync(p.join(loc.v1SecureFiles, p.basename(f.path)));
    }
    final storage = getIt<FlutterSecureStorage>();
    for (final e in (boveda['secureStorage'] as Map<String, dynamic>).entries) {
      await storage.write(key: e.key, value: e.value as String);
    }
    final master = boveda['masterPassword'] as String;

    // `enterByLabel` toca el campo, fuerza el teclado y comprueba lo escrito sin imprimirlo (CAL-6).
    Future<void> desbloquear(String clave) async {
      await enterByLabel(tester, l.unlockMasterPasswordHint, clave);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump(const Duration(milliseconds: 300));
      await tapVisible(tester, find.text(l.unlockButton).last);
    }

    // Una v1 que no se puede leer: con la maestra correcta avisa que no se actualizo y la v1 sigue ahi.
    File(loc.v1Db).writeAsBytesSync(List.filled(8192, 7));
    expect(await getIt<VaultStore>().exists(), isTrue);
    router.go(AppRoutes.unlock);
    await waitFor(tester, find.byType(UnlockScreen));
    await tester.pump(const Duration(milliseconds: 500));
    await desbloquear(master);
    await waitFor(
      tester,
      find.text(l.unlockMigrationFailed),
      timeout: const Duration(seconds: 60),
    );
    expect(File(loc.v1Db).existsSync(), isTrue);
    expect(await getIt<VaultStore>().needsMigration(), isTrue);
    await rev.revisar(tester, 'Desbloqueo: no se pudo actualizar');

    // La v1 de verdad. Maestra incorrecta: falla como siempre y la v1 sigue ahi.
    File(
      p.join(_vectorsDir, 'boveda', 'vault_guard_db.sqlite'),
    ).copySync(loc.v1Db);
    await desbloquear(boveda['wrongPassword'] as String);
    await waitFor(
      tester,
      find.text(l.unlockWrongPassword),
      timeout: const Duration(seconds: 60),
    );
    expect(File(loc.v1Db).existsSync(), isTrue);
    expect(await storage.read(key: 'master_key_config'), isNotNull);

    // Maestra correcta: el boton dice que actualiza y, al entrar, pide el codigo nuevo.
    await desbloquear(master);
    expect(find.text(l.unlockMigrating), findsOneWidget);
    await waitFor(
      tester,
      find.byType(RecoveryUpdateScreen),
      timeout: const Duration(seconds: 60),
    );
    expect(await storage.read(key: kRecoveryResetNeeded), '1');
    await waitFor(tester, find.byType(SelectableText));
    expect(find.text(l.singleCopyTitle), findsOneWidget);
    await rev.revisar(tester, 'Codigo nuevo tras migrar');

    // No se llega a la boveda sin guardarlo.
    router.go(AppRoutes.home);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(RecoveryUpdateScreen), findsOneWidget);
    expect(find.byType(VaultList), findsNothing);

    final code = tester
        .widget<SelectableText>(find.byType(SelectableText))
        .data!;
    final groups = code.split('-');
    final asked = List.generate(groups.length, (i) => i + 1).firstWhere(
      (n) => fieldByLabel(l.setupCodeConfirmLabel(n)).evaluate().isNotEmpty,
    );
    final groupField = fieldByLabel(l.setupCodeConfirmLabel(asked));
    Future<void> grupo(String texto) async {
      await escribir(tester, groupField, texto);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump(const Duration(milliseconds: 200));
    }

    await grupo('NOPE');
    await waitFor(tester, find.text(l.setupCodeConfirmWrong(asked)));
    await grupo(groups[asked - 1]);
    await waitFor(tester, find.byType(VaultList).hitTestable());
    expect(await storage.read(key: kRecoveryResetNeeded), isNull);
    expect(getIt<VaultStore>().recoveryUpdatePending, isFalse);
    expect(await getIt<VaultStore>().checkRecovery(code), isTrue);

    final migrated = await getIt<ICredentialRepository>().getAll();
    expect(migrated.map((c) => c.title).toSet(), titles);
    expect((await getIt<ISecureFileRepository>().getAll()).length, fileCount);

    expect(File(loc.v1Db).existsSync(), isFalse);
    expect(
      Directory(loc.dataDir).listSync().whereType<Directory>().any(
        (d) => p.basename(d.path).startsWith('respaldo-v1-'),
      ),
      isTrue,
    );
    expect(await storage.read(key: 'master_key_config'), isNull);

    // La v2 se reabre con la misma maestra, sin migrar de nuevo ni volver a pedir el codigo.
    final vaultState = ProviderScope.containerOf(
      tester.element(find.byType(VaultList)),
    ).read(vaultNotifierProvider.notifier);
    vaultState.lock();
    await waitFor(tester, find.byType(UnlockScreen));
    await tester.pump(const Duration(milliseconds: 500));
    await desbloquear(master);
    expect(find.text(l.unlockMigrating), findsNothing);
    await waitFor(
      tester,
      find.byType(VaultList).hitTestable(),
      timeout: const Duration(seconds: 60),
    );
    expect(find.byType(RecoveryUpdateScreen), findsNothing);
    expect(
      (await getIt<ICredentialRepository>().getAll()).length,
      migrated.length,
    );

    // SEC-016: la boveda avisa donde quedo la copia de la v1 hasta que se va a Ajustes; ahi esta la ruta (la mas
    // nueva: el intento con la v1 ilegible tambien dejo la suya) y se borran todas.
    final copias = await getIt<VaultStore>().v1Copies();
    expect(copias, hasLength(2));
    await waitFor(tester, find.text(l.v1CopySee));
    expect(find.text(l.v1CopyTitle), findsOneWidget);
    await rev.revisar(tester, 'Boveda: aviso de la copia de la v1');
    await tapVisible(tester, find.text(l.v1CopySee));
    await waitFor(tester, find.text(l.v1CopyDelete));
    await rev.revisar(tester, 'Ajustes: la copia de la v1');
    expect(await storage.read(key: kV1CopyNoticeSeen), '1');
    expect(find.textContaining(copias.first), findsOneWidget);
    await tapVisible(tester, find.text(l.v1CopyDelete));
    await waitFor(tester, find.text(l.v1CopyDeleteConfirmTitle));
    await tapVisible(tester, find.text(l.v1CopyDelete).last);
    await waitFor(tester, find.text(l.v1CopyDeleted));
    expect(await getIt<VaultStore>().v1Copies(), isEmpty);
    expect(copias.where((c) => Directory(c).existsSync()), isEmpty);
    expect(find.text(l.v1CopyTitle), findsNothing);
    expect(await storage.read(key: kV1CopyNoticeSeen), isNull);
    expect(
      (await getIt<ICredentialRepository>().getAll()).length,
      migrated.length,
      reason: 'borrar la copia no toca la boveda de ahora',
    );
    rev.terminar();

    // TOTP (NUC-8): el codigo lo da el nucleo desde el registro migrado. El de los vectores guarda el enlace
    // otpauth entero (la v1 lo mostraba como invalido); los que no son TOTP y el de doble cifrado no dan codigo.
    final vault = getIt<VaultStore>();
    for (final c in migrated) {
      final now = await vault.totpNow(c.id);
      if (c.type == CredentialType.totp && !c.isDoubleEncrypted) {
        expect(now?.code, matches(RegExp(r'^\d{6}$')), reason: c.title);
        expect(now!.period, 30);
        expect(now.secondsLeft, inInclusiveRange(1, 30));
      } else {
        expect(now, isNull, reason: c.title);
      }
    }
    expect(migrated.where((c) => c.type == CredentialType.totp), isNotEmpty);

    // SSH (NUC-9): el par Ed25519 sale del nucleo en OpenSSH; la privada lleva la misma publica y cada par es nuevo.
    final ssh = getIt<SshKeyGeneratorService>();
    final par = await ssh.generateEd25519KeyPair(comment: 'e2e-ñ');
    expect(par.publicKey, startsWith('ssh-ed25519 '));
    final pubBlob = base64Decode(
      par.publicKey.substring('ssh-ed25519 '.length),
    );
    expect(pubBlob.length, 51);
    final pem = par.privateKey.split('\n');
    expect(pem.first, '-----BEGIN OPENSSH PRIVATE KEY-----');
    expect(pem.last, '-----END OPENSSH PRIVATE KEY-----');
    final privFile = base64Decode(pem.sublist(1, pem.length - 1).join());
    expect(utf8.decode(privFile.sublist(0, 14)), 'openssh-key-v1');
    final pub = pubBlob.sublist(pubBlob.length - 32);
    bool hasPub(int at) =>
        List.generate(32, (i) => privFile[at + i] == pub[i]).every((x) => x);
    // La publica va en el bloque publico y dos veces en el privado (sola y tras la semilla).
    expect(
      Iterable<int>.generate(privFile.length - 31).where(hasPub).length,
      3,
    );
    expect(
      (await ssh.generateEd25519KeyPair()).publicKey,
      isNot(par.publicKey),
    );

    // Respaldos (NUC-7) por el servicio de la app y el nucleo: los de la v1 se abren (SKVE1 y VGVAULT1 con la clave
    // que guardo la migracion) y todo ya esta en la boveda; el SKVE3 nuevo va, vuelve y se importa sin duplicar.
    final export = getIt<VaultExportService>();
    final viejos = {
      'boveda/export.skvault': (v['export'] as Map)['password'] as String,
      'respaldos/skve1.skvault': '',
      'respaldos/vgvault1.skvault': '',
    };
    for (final e in viejos.entries) {
      final b = await export.decryptBackup(
        fileBytes: File(p.join(_vectorsDir, e.key)).readAsBytesSync(),
        exportPassword: e.value,
      );
      final items = b.items;
      expect(items.length, migrated.length, reason: e.key);
      expect(items.every((i) => i.duplicate), isTrue, reason: e.key);
      expect(b.skipped, 0, reason: e.key);
      await b.close();
    }
    await expectLater(
      export.decryptBackup(
        fileBytes: File(
          p.join(_vectorsDir, 'boveda/export.skvault'),
        ).readAsBytesSync(),
        exportPassword: 'no es la contrasena',
      ),
      throwsA(
        isA<TransferFailure>().having(
          (e) => e.error,
          'error',
          TransferError.wrongPassword,
        ),
      ),
    );

    final tmp = Directory.systemTemp.createTempSync('solokey-respaldo-');
    try {
      final path = await export.exportVaultToDirectory(
        exportPassword: 'respaldo ñ 🔑',
        directoryPath: tmp.path,
      );
      final bytes = File(path).readAsBytesSync();
      expect(utf8.decode(bytes.sublist(0, 5)), 'SKVE3');
      final b = await export.decryptBackup(
        fileBytes: bytes,
        exportPassword: 'respaldo ñ 🔑',
      );
      final r = await export.performSelectiveImport(
        backup: b,
        mode: ImportMode.merge,
        typeFilter: CredentialType.values.toSet(),
        folderFilter: {...b.folderNames.keys, kNoFolderFilterId},
      );
      await b.close();
      expect(r.credentialsImported, migrated.length);
      final despues = await getIt<ICredentialRepository>().getAll();
      expect(despues.map((c) => c.title).toSet(), titles);
      expect(despues.length, migrated.length);
    } finally {
      tmp.deleteSync(recursive: true);
    }

    // Importar de otro gestor (NUC-10): el nucleo lee el CSV y los enlaces otpauth y los deja como un respaldo.
    final antes = (await getIt<ICredentialRepository>().getAll()).length;
    const csv =
        'folder,favorite,type,name,notes,fields,reprompt,login_uri,login_username,login_password,login_totp\n'
        ',1,login,Banco e2e,,,0,https://banco.mx,ana,clave ñ,JBSWY3DPEHPK3PXP\n'
        ',,login,Solo 2FA e2e,,,0,,ana,,otpauth://totp/X:ana?secret=JBSWY3DPEHPK3PXP&digits=8\n'
        ',,login,,,,0,,,,\n';
    final deCsv = await export.openImport(
      fileBytes: utf8.encode(csv),
      source: ImportSource.csv,
    );
    expect(deCsv.items.map((i) => i.type), [
      CredentialType.password,
      CredentialType.totp,
    ]);
    expect(deCsv.items.any((i) => i.duplicate), isFalse);
    expect(deCsv.skipped, 1);
    final rc = await export.performSelectiveImport(
      backup: deCsv,
      mode: ImportMode.merge,
      typeFilter: CredentialType.values.toSet(),
      folderFilter: {kNoFolderFilterId},
    );
    await deCsv.close();
    expect(rc.credentialsImported, 2);
    var todas = await getIt<ICredentialRepository>().getAll();
    final banco = todas.singleWhere((c) => c.title == 'Banco e2e');
    // SEC-007: la lista llega sin secretos; la contrasena se pide al nucleo.
    expect(banco.isFavorite, isTrue);
    expect(
      await getIt<ICredentialRepository>()
          .revealSecret(banco.id, SecretPath.password),
      'clave ñ',
    );
    // El TOTP del login con 2FA ya no se pierde: queda como campo secreto.
    expect(banco.customFields.single.isSecret, isTrue);
    final dosFa = todas.singleWhere((c) => c.title == 'Solo 2FA e2e');
    expect((await vault.totpNow(dosFa.id))?.code, matches(RegExp(r'^\d{8}$')));

    const enlaces =
        'otpauth://totp/GitHubE2E:ana%40e2e.mx?secret=JBSWY3DPEHPK3PXP&issuer=GitHubE2E\n'
        'otpauth://hotp/Viejo?secret=JBSWY3DPEHPK3PXP&counter=1\n';
    final deOtp = await export.openImport(
      fileBytes: utf8.encode(enlaces),
      source: ImportSource.otpauth,
    );
    expect((deOtp.items.length, deOtp.skipped), (1, 1));
    await export.performSelectiveImport(
      backup: deOtp,
      mode: ImportMode.merge,
      typeFilter: {CredentialType.totp},
      folderFilter: {kNoFolderFilterId},
    );
    await deOtp.close();
    todas = await getIt<ICredentialRepository>().getAll();
    expect(todas.length, antes + 3);
    final gh = todas.singleWhere((c) => c.title == 'GitHubE2E');
    expect((gh.username, gh.type), ('ana@e2e.mx', CredentialType.totp));
    expect((await vault.totpNow(gh.id))?.code, matches(RegExp(r'^\d{6}$')));
    // El mismo archivo otra vez: ya esta.
    final otraVez = await export.openImport(
      fileBytes: utf8.encode(enlaces),
      source: ImportSource.otpauth,
    );
    expect(otraVez.items.single.duplicate, isTrue);
    await otraVez.close();
    await expectLater(
      export.openImport(
        fileBytes: utf8.encode('otpauth-migration://offline?data=CjEK'),
        source: ImportSource.otpauth,
      ),
      throwsA(
        isA<TransferFailure>().having(
          (e) => e.error,
          'error',
          TransferError.unsupported,
        ),
      ),
    );
    await expectLater(
      export.openImport(
        fileBytes: Uint8List.fromList([0xff, 0xfe, 0x00]),
        source: ImportSource.csv,
      ),
      throwsA(
        isA<TransferFailure>().having(
          (e) => e.error,
          'error',
          TransferError.unreadable,
        ),
      ),
    );

    // El enlace del formulario (QR): fuera de lo comun, el campo guarda el enlace entero.
    final link = core_totp.otpauthParse(
      text: 'otpauth://totp/Banco:ana?secret=JBSWY3DPEHPK3PXP&algorithm=SHA256',
    );
    expect(
      (link?.issuer, link?.account, link?.standard),
      ('Banco', 'ana', false),
    );
    expect(link!.field, startsWith('otpauth://'));
    expect(
      core_totp.otpauthParse(text: 'https://x.mx/?secret=JBSWY3DPEHPK3PXP'),
      isNull,
    );
    vaultState.lock();
    await waitFor(tester, find.byType(UnlockScreen));
  }, skip: !e2eCanWipe || _vectorsDir.isEmpty);
}
