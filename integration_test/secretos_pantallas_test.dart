import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:solokey/app/di/injection.dart';
import 'package:solokey/app/di/provider_overrides.dart';
import 'package:solokey/core/infrastructure/security/session_manager.dart';
import 'package:solokey/core/infrastructure/vault/vault_store.dart';
import 'package:solokey/core/services/biometric_auth_service.dart';
import 'package:solokey/features/credentials/application/credentials_provider.dart';
import 'package:solokey/features/credentials/application/password_history_provider.dart';
import 'package:solokey/features/credentials/domain/entities/credential.dart';
import 'package:solokey/features/credentials/domain/entities/password_history.dart';
import 'package:solokey/features/credentials/domain/repositories/i_credential_repository.dart';
import 'package:solokey/features/credentials/infrastructure/credential_dto.dart';
import 'package:solokey/features/credentials/presentation/credential_detail_screen.dart';
import 'package:solokey/features/credentials/presentation/credential_form_screen.dart';
import 'package:solokey/features/credentials/presentation/password_history_screen.dart';
import 'package:solokey/features/credentials/presentation/vault/vault_list.dart';
import 'package:solokey/features/vault_access/application/setup_vault_use_case.dart';
import 'package:solokey/l10n/app_delegates.dart';
import 'package:solokey/l10n/app_localizations.dart';
import 'package:solokey/theme/app_theme.dart';

import 'support/e2e_helpers.dart';
import 'support/secretos_e2e.dart';

/// SEC-007, lo de C: las pantallas piden cada secreto al nucleo al revelar, copiar, exportar o editar, con las
/// credenciales redactadas que dara `getAll` (aqui, `VaultStore.listRedacted` en el estado de la lista). Detalle
/// (revelar y copiar la contraseña, un campo propio secreto y la llave SSH; el cuerpo de una nota; el QR del
/// autenticador), copiar rapido de la lista, historial (una version redactada) y formulario (llena todo antes de
/// editar y guardar no borra nada).
///
/// Borra la carpeta aislada: corre solo con `E2E_ALLOW_WIPE=1` y `SOLOKEY_DATA_DIR`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('secretos en pantalla: redactadas, se piden al nucleo', (tester) async {
    if (!getIt.isRegistered<VaultStore>()) await configureDependencies();
    final session = getIt<SessionManager>();
    final store = getIt<VaultStore>();
    final repo = getIt<ICredentialRepository>();
    if (session.hasActiveKey) session.lock();
    await resetVault();
    await getIt<SetupVaultUseCase>().execute(maestraSecretos);

    final t = DateTime(2026, 12, 3);
    final banco = Credential(
      id: 'pw',
      type: CredentialType.password,
      title: 'Banco',
      username: 'ana',
      password: claveSecretos,
      customFields: const [CustomField(label: 'PIN', value: pinSecretos, isSecret: true)],
      createdAt: t,
      updatedAt: t,
    );
    await repo.save(banco);
    await repo.save(banco.copyWith(password: claveSecretosNueva));
    await repo.save(Credential(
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
    ));
    await repo.save(Credential(
      id: 'nota',
      type: CredentialType.secureNote,
      title: 'Caja',
      notes: notaSecretos,
      createdAt: t,
      updatedAt: t,
    ));
    await repo.save(Credential(
      id: 'totp',
      type: CredentialType.totp,
      title: 'GitHub',
      username: 'ana',
      password: semillaSecretos,
      createdAt: t,
      updatedAt: t,
    ));

    final redactadas = [
      for (final r in await store.listRedacted(RecordKind.credential)) CredentialDto.fromRecord(r),
    ];
    final bancoR = redactadas.firstWhere((c) => c.id == 'pw');
    expect(bancoR.password ?? '', isEmpty, reason: 'la lista no trae la contraseña');
    expect(bancoR.hasPassword, isTrue);

    final auth = _Auth();
    getIt.unregister<BiometricAuthService>();
    getIt.registerSingleton<BiometricAuthService>(auth);
    final l = await AppLocalizations.delegate.load(const Locale('es'));

    Future<void> pump(Widget home, {List<Override> extra = const []}) async {
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: [
          ...buildProviderOverrides(),
          credentialsNotifierProvider.overrideWith(() => _Redactadas(store)),
          ...extra,
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('es'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: home,
        ),
      ));
    }

    // Detalle: revelar y copiar piden el secreto al nucleo.
    await pump(const CredentialDetailScreen(credentialId: 'pw'));
    final reveal = find.byTooltip(l.detailRevealSecret);
    await waitFor(tester, reveal);
    expect(reveal, findsNWidgets(2), reason: 'la contraseña y el PIN, aunque vinieron vacios');
    await tapVisible(tester, reveal.first);
    await waitFor(tester, find.byTooltip(l.detailHideSecret));
    await tapVisible(tester, find.byTooltip(l.detailHideSecret));
    await waitFor(tester, find.byTooltip(l.detailRevealSecret).first);
    await tapVisible(tester, find.byTooltip(l.detailCopyField(l.fieldPassword)));
    await _expectClipboard(tester, claveSecretosNueva);
    await tapVisible(tester, find.byTooltip(l.detailCopyField('PIN')));
    await _expectClipboard(tester, pinSecretos);

    // Copiar rapido de la lista, con la credencial redactada.
    final copias = vaultQuickCopies(tester.element(find.byType(CredentialDetailScreen)), bancoR, l);
    copias.firstWhere((q) => q.tooltip == l.vaultCopyPassword).onCopy();
    await _expectClipboard(tester, claveSecretosNueva);

    // La llave SSH.
    await pump(const CredentialDetailScreen(credentialId: 'ssh'));
    await waitFor(tester, find.byTooltip(l.detailCopyField(l.fieldPrivateKey)));
    await tapVisible(tester, find.byTooltip(l.detailCopyField(l.fieldPrivateKey)));
    await _expectClipboard(tester, llavePrivadaSecretos);

    // El cuerpo de una nota segura, lo que se abrio para leer.
    await pump(const CredentialDetailScreen(credentialId: 'nota'));
    await waitFor(tester, find.text(notaSecretos));

    // El QR del autenticador pide la semilla al abrirlo.
    await pump(const CredentialDetailScreen(credentialId: 'totp'));
    await waitFor(tester, find.text(l.detailTotpExportQr));
    await tapVisible(tester, find.text(l.detailTotpExportQr));
    await waitFor(tester, find.byType(QrImageView));

    // Historial: llega redactado (SEC-007 parte 2); cada version se pide al nucleo al copiarla.
    final historia = await repo.getPasswordHistory('pw');
    expect(historia.every((h) => h.password.isEmpty), isTrue);
    final claves = [
      for (final h in historia)
        await repo.revealSecret(h.id, SecretPath.password),
    ];
    final vieja = claves.indexOf(claveSecretos);
    expect(vieja, isNonNegative);
    await pump(
      const PasswordHistoryScreen(credentialId: 'pw'),
      extra: [
        passwordHistoryProvider('pw').overrideWith((ref) async => [
              for (final h in historia)
                PasswordHistory(id: h.id, password: '', createdAt: h.createdAt),
            ]),
      ],
    );
    await waitFor(tester, find.byTooltip(l.historyCopyTooltip).first);
    await tapVisible(tester, find.byTooltip(l.historyCopyTooltip).at(vieja));
    await _expectClipboard(tester, claveSecretos);

    // Formulario: llena todo antes de editar; guardar no borra nada.
    // Como en la app, la lista ya esta cargada al abrir el formulario.
    await pump(const _ConLista(child: CredentialFormScreen(existingId: 'pw')));
    await waitFor(tester, find.text(l.formSaveChanges));
    final end = DateTime.now().add(const Duration(seconds: 10));
    bool lleno() => tester
        .widgetList<EditableText>(find.byType(EditableText))
        .any((e) => e.controller.text == claveSecretosNueva);
    while (!lleno() && DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(lleno(), isTrue, reason: 'el formulario trae la contraseña del nucleo');
    await enterByLabel(tester, l.formTitleLabel, 'Banco 2');
    await tapVisible(tester, find.text(l.formSaveChanges));
    final fin = DateTime.now().add(const Duration(seconds: 10));
    Credential? guardada;
    while (DateTime.now().isBefore(fin)) {
      await tester.pump(const Duration(milliseconds: 200));
      guardada = await repo.getById('pw');
      if (guardada?.title == 'Banco 2') break;
    }
    expect(guardada?.title, 'Banco 2');
    expect(
      await repo.revealSecret('pw', SecretPath.password),
      claveSecretosNueva,
    );
    expect(
      await repo.revealSecret('pw', SecretPath.customField(0)),
      pinSecretos,
    );

    await tester.pumpWidget(const SizedBox());
    getIt.unregister<BiometricAuthService>();
    getIt.registerLazySingleton<BiometricAuthService>(BiometricAuthService.new);
    await Clipboard.setData(const ClipboardData(text: ''));
    session.lock();
  });
}

/// La lista como la dara `getAll` con SEC-007: sin secretos.
class _Redactadas extends CredentialsNotifier {
  _Redactadas(this._store);
  final VaultStore _store;

  @override
  Future<List<Credential>> build() async => [
        for (final r in await _store.listRedacted(RecordKind.credential)) CredentialDto.fromRecord(r),
      ];
}

class _ConLista extends ConsumerWidget {
  const _ConLista({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(credentialsNotifierProvider).hasValue ? child : const SizedBox();
}

class _Auth extends BiometricAuthService {
  @override
  Future<bool> authenticate({required String reason}) async => true;
}

Future<void> _expectClipboard(WidgetTester tester, String expected) async {
  final end = DateTime.now().add(const Duration(seconds: 10));
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 200));
    if ((await Clipboard.getData(Clipboard.kTextPlain))?.text == expected) return;
  }
  fail('el portapapeles no tiene lo esperado');
}
