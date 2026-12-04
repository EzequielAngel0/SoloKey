import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:solokey/app/capture_guard.dart';
import 'package:solokey/app/di/injection.dart';
import 'package:solokey/app/sensitive_clipboard.dart';
import 'package:solokey/core/infrastructure/rust/api/sync.dart' as core;
import 'package:solokey/core/infrastructure/vault/vault_store.dart';
import 'package:solokey/core/presentation/layouts/desktop_layout_state.dart';
import 'package:solokey/core/services/biometric_auth_service.dart';
import 'package:solokey/core/services/notification_navigation.dart';
import 'package:solokey/features/autofill/presentation/quick_fill_screen.dart';
import 'package:solokey/features/credentials/application/credential_health_provider.dart';
import 'package:solokey/features/credentials/application/credentials_provider.dart';
import 'package:solokey/features/credentials/application/vault_view_provider.dart';
import 'package:solokey/features/credentials/domain/entities/credential.dart';
import 'package:solokey/features/credentials/domain/repositories/i_credential_repository.dart';
import 'package:solokey/features/credentials/presentation/credential_detail_screen.dart';
import 'package:solokey/features/credentials/presentation/credential_form_screen.dart';
import 'package:solokey/features/credentials/presentation/security/security_view.dart';
import 'package:solokey/features/credentials/presentation/vault/vault_list.dart';
import 'package:solokey/features/folders/application/folders_provider.dart';
import 'package:solokey/features/folders/domain/entities/folder.dart';
import 'package:solokey/features/folders/presentation/widgets/sidebar_folders.dart';
import 'package:solokey/features/sync/application/pairing_notifier.dart';
import 'package:solokey/features/sync/domain/i_sync_service.dart';
import 'package:solokey/features/sync/domain/pairing_payload.dart';
import 'package:solokey/features/sync/infrastructure/sync_service.dart';
import 'package:solokey/features/sync/presentation/sync_screen.dart';
import 'package:solokey/features/settings/domain/entities/app_security_settings.dart';
import 'package:solokey/features/settings/presentation/settings_screen.dart';
import 'package:solokey/shared/widgets/kit/kit.dart';
import 'package:solokey/features/vault_access/application/recovery_practice.dart';
import 'package:solokey/features/vault_access/application/vault_state_provider.dart';
import 'package:solokey/features/vault_access/presentation/recovery_practice_screen.dart';
import 'package:solokey/features/vault_access/presentation/setup_screen.dart';
import 'package:solokey/features/vault_access/presentation/unlock_screen.dart';
import 'package:solokey/features/vault_transfer/presentation/transfer_flow.dart';
import 'package:solokey/l10n/app_localizations.dart';
import 'package:solokey/router/app_router.dart';

import 'package:solokey/main.dart' as app;

import 'support/e2e_helpers.dart';
import 'support/secretos_e2e.dart';
import 'support/fake_file_picker.dart';
import 'support/sync_peers.dart';

/// Happy-path E2E against the REAL stack (encrypted DB + Keystore/DPAPI).
/// PAN-1: first use in three steps (master password → confirm one group of the
/// recovery code → import, skipped), land in the vault, lock it, and unlock it
/// again with the master password field. PAN-2: the vault with real data
/// (search, type filter, folder path, hidden, the review notice, copy in one
/// tap and open the detail), on mobile and desktop alike. PAN-3 the detail,
/// PAN-4 the form and PAN-5 the folders (see each flow).
///
/// ⚠️ DESTRUCTIVE: it needs a CLEAN vault, so it wipes local storage via
/// [resetVault]. Both this test and `resetVault` are hard-gated behind
/// `--dart-define=E2E_ALLOW_WIPE=1` and it **must only run on a throwaway
/// device/emulator** or through `run_integration_tests.ps1` (backs up and
/// restores the real vault).
///
/// Texts come from the app's own [AppLocalizations], so it works in any UI
/// language. Before each tap the soft keyboard is closed: on Android it can
/// cover the button. Zero-Print: no secret logged.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // 12+ chars, upper, digit and symbol → passes the master password rules.
  const masterPassword = maestraVaultE2e;

  testWidgets(
    'first use in 3 steps → vault → lock → unlock with the field',
    (tester) async {
      await resetVault(); // clean state = brand-new vault (gated + backed up)

      // main() installs the app's own error handlers; give the test its handler
      // back once the app is up, or a failure only shows as an opaque
      // "_pendingExceptionDetails != null" and tearDownAll hangs.
      final testOnError = FlutterError.onError;
      app.main(
        const <String>[],
      ); // not awaited (desktop main awaits window setup)
      await waitFor(tester, find.byType(SetupScreen));
      FlutterError.onError = testOnError;
      final l = AppLocalizations.of(tester.element(find.byType(SetupScreen)));

      // Step 1: master password + confirmation.
      await enterByLabel(tester, l.unlockMasterPasswordHint, masterPassword);
      await enterByLabel(tester, l.setupConfirmLabel, masterPassword);
      await _tapButton(tester, l.setupCreateButton);

      // Step 2: the code is shown once; a wrong group is refused, the right one
      // moves on. The group asked for is random, so read it from the label.
      await waitFor(
        tester,
        find.text(l.setupStepSaveCode),
        timeout: const Duration(seconds: 60),
      ); // Argon2id on a slow emulator
      final code = tester
          .widget<SelectableText>(find.byType(SelectableText))
          .data!;
      final groups = code.split('-');
      final asked = List.generate(groups.length, (i) => i + 1).firstWhere(
        (n) => fieldByLabel(l.setupCodeConfirmLabel(n)).evaluate().isNotEmpty,
      );
      final groupField = l.setupCodeConfirmLabel(asked);

      await _typeAndSubmit(tester, groupField, 'NOPE');
      await waitFor(tester, find.text(l.setupCodeConfirmWrong(asked)));

      await _typeAndSubmit(tester, groupField, groups[asked - 1]);

      // Step 3: import is optional; go straight into the vault.
      await waitFor(tester, find.text(l.setupStepImport));
      await _tapButton(tester, l.setupImportDone);

      // Unlocked vault: the same VaultList on mobile and desktop (PAN-2).
      await waitFor(tester, find.byType(VaultList));
      // The setup page is still sliding out for a moment.
      await _waitGone(tester, find.byType(SetupScreen));

      // Lock it the way the app does (auto-lock, tray, shortcut), then unlock with
      // the master password field.
      ProviderScope.containerOf(
        tester.element(find.byType(VaultList)),
      ).read(vaultNotifierProvider.notifier).lock();
      await waitFor(tester, find.byType(UnlockScreen));
      await enterByLabel(tester, l.unlockMasterPasswordHint, masterPassword);
      await _tapButton(tester, l.unlockButton);

      // The list may still be mounted under the unlock route: wait for the
      // one you can touch, then for the unlock screen to really leave.
      await waitFor(
        tester,
        find.byType(VaultList).hitTestable(),
        timeout: const Duration(seconds: 60),
      );
      await _waitGone(tester, find.byType(UnlockScreen));

      await _practiceFlow(tester, l, masterPassword, code);
      await _vaultFlow(tester, l);
    },
    // Never runs by accident: only on a disposable device with the opt-in.
    skip: !e2eCanWipe,
  );
}

/// PAN-14. Every three months, after unlocking, the app asks for the recovery
/// code without showing it. The date is moved back instead of waiting: a wrong
/// code says so and offers a new one, the right one goes into the vault and
/// asks again in three months; "Not now" asks again in a week; and a new code
/// is shown once, confirmed like on first use, and the old one stops working.
Future<void> _practiceFlow(
  WidgetTester tester,
  AppLocalizations l,
  String masterPassword,
  String code,
) async {
  final practice = getIt<RecoveryPractice>();
  final storage = getIt<FlutterSecureStorage>();
  expect(practice.due, isFalse, reason: 'a new vault is not asked right away');

  Future<Duration> nextIn() async {
    final ms = int.parse((await storage.read(key: RecoveryPractice.kDueAt))!);
    return DateTime.fromMillisecondsSinceEpoch(ms).difference(DateTime.now());
  }

  Future<void> dueAndUnlock() async {
    await storage.write(key: RecoveryPractice.kDueAt, value: '0');
    ProviderScope.containerOf(
      tester.element(find.byType(VaultList)),
    ).read(vaultNotifierProvider.notifier).lock();
    await waitFor(tester, find.byType(UnlockScreen));
    await enterByLabel(tester, l.unlockMasterPasswordHint, masterPassword);
    await _tapButton(tester, l.unlockButton);
    await waitFor(
      tester,
      find.byType(RecoveryPracticeScreen),
      timeout: const Duration(seconds: 60),
    );
    await _waitGone(tester, find.byType(UnlockScreen));
    expect(find.text(code), findsNothing, reason: 'the code is never shown');
  }

  Future<void> backInVault() async {
    await waitFor(
      tester,
      find.byType(VaultList).hitTestable(),
      timeout: const Duration(seconds: 60),
    );
    await _waitGone(tester, find.byType(RecoveryPracticeScreen));
  }

  // A wrong code says so and offers a new one; the right one goes in.
  await dueAndUnlock();
  await _typeAndSubmit(tester, l.recoveryCodeTitle, codigoRecuperacionMal);
  await waitFor(
    tester,
    find.text(l.recoveryPracticeWrong),
    timeout: const Duration(seconds: 60),
  );
  expect(find.text(l.recoveryPracticeNewCode), findsOneWidget);
  await _typeAndSubmit(tester, l.recoveryCodeTitle, code);
  await backInVault();
  expect((await nextIn()).inDays, greaterThanOrEqualTo(89));

  // "Not now": again in a week.
  await dueAndUnlock();
  await _tapButton(tester, l.recoveryPracticeLater);
  await backInVault();
  expect((await nextIn()).inDays, inInclusiveRange(6, 7));

  // Lost it: a new one, shown once and confirmed; the old one stops working.
  await dueAndUnlock();
  await _typeAndSubmit(tester, l.recoveryCodeTitle, codigoRecuperacionMal);
  await waitFor(
    tester,
    find.text(l.recoveryPracticeNewCode),
    timeout: const Duration(seconds: 60),
  );
  await _tapButton(tester, l.recoveryPracticeNewCode);
  await waitFor(
    tester,
    find.text(l.recoveryPracticeNewTitle),
    timeout: const Duration(seconds: 60),
  );
  final fresh = tester
      .widget<SelectableText>(find.byType(SelectableText))
      .data!;
  expect(fresh, isNot(code));
  final groups = fresh.split('-');
  final asked = List.generate(groups.length, (i) => i + 1).firstWhere(
    (n) => fieldByLabel(l.setupCodeConfirmLabel(n)).evaluate().isNotEmpty,
  );
  await _typeAndSubmit(
    tester,
    l.setupCodeConfirmLabel(asked),
    groups[asked - 1],
  );
  await backInVault();
  expect((await nextIn()).inDays, greaterThanOrEqualTo(89));
  final vault = getIt<VaultStore>();
  expect(await vault.checkRecovery(fresh), isTrue);
  expect(await vault.checkRecovery(code), isFalse,
      reason: 'the old code stops working');
}

/// PAN-2. Seeds real (encrypted) data through the app's own notifiers, then
/// drives the vault the way a person does: search, a type filter, a folder with
/// its path, the hidden view, the "to review" notice, copy in one tap and open
/// the detail. Only no-auth copies (username, TOTP code): copying a password
/// asks for biometrics, which a runner does not have.
Future<void> _vaultFlow(WidgetTester tester, AppLocalizations l) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(VaultList)),
  );
  final creds = container.read(credentialsNotifierProvider.notifier);
  final now = DateTime.now();
  final work = await container
      .read(foldersNotifierProvider.notifier)
      .createFolder(name: 'Trabajo');
  await creds.save(
    Credential(
      id: 'e2e-banco',
      type: CredentialType.password,
      title: 'Banco',
      username: 'ana@example.com',
      password: 'abc', // weak on purpose: feeds the "1 to review" notice
      createdAt: now,
      updatedAt: now,
    ),
  );
  await creds.moveToFolder('e2e-banco', work.id);
  await creds.save(
    Credential(
      id: 'e2e-github',
      type: CredentialType.totp,
      title: 'GitHub',
      password: semillaTotp, // public RFC test seed
      isFavorite: true,
      createdAt: now,
      updatedAt: now,
    ),
  );
  await creds.save(
    Credential(
      id: 'e2e-viejo',
      type: CredentialType.secureNote,
      title: 'Viejo',
      notes: 'n',
      createdAt: now,
      updatedAt: now,
    ),
  );
  await creds.setHidden('e2e-viejo', true);

  await waitFor(tester, find.text('Banco'));
  expect(find.text('GitHub'), findsOneWidget);
  expect(find.text('Viejo'), findsNothing, reason: 'hidden stays out');
  expect(find.text(l.vaultReviewCount(1)), findsOneWidget);

  // Search (debounced ~250 ms), then clear it with its visible button.
  await escribir(
    tester,
    find.descendant(
      of: find.byType(SearchField),
      matching: find.byType(TextField),
    ),
    'git',
  );
  await _waitGone(tester, find.text('Banco'));
  expect(find.text('GitHub'), findsOneWidget);
  await _tapTarget(tester, find.byTooltip(l.commonClear));
  await waitFor(tester, find.text('Banco'));

  // A type filter, then back to everything.
  await _tapTarget(tester, find.text(l.vaultFilterTotp));
  await _waitGone(tester, find.text('Banco'));
  await _tapTarget(tester, find.text(l.filterAll));
  await waitFor(tester, find.text('Banco'));

  // Folder: pick it in the tree; the path stays in view; its root goes back.
  await _tapTarget(tester, find.text(l.vaultFilterFolder));
  await waitFor(tester, find.text('Trabajo'));
  await _tapTarget(tester, find.text('Trabajo').last);
  await waitFor(tester, find.text(l.vaultManageFolder));
  expect(find.text('Banco'), findsOneWidget);
  expect(find.text('GitHub'), findsNothing);
  await _tapTarget(tester, find.widgetWithText(TextButton, l.navVault));
  await waitFor(tester, find.text('GitHub'));
  expect(find.text(l.vaultManageFolder), findsNothing);

  // Hidden is one more filter.
  await _tapTarget(tester, find.text(l.vaultFilterHidden));
  await waitFor(tester, find.text('Viejo'));
  expect(find.text('Banco'), findsNothing);
  await _tapTarget(tester, find.text(l.vaultFilterHidden));
  await waitFor(tester, find.text('Banco'));

  // Sort: the pill opens the kit's sheet; picking A-Z closes it and sorts.
  final sortBefore = container.read(vaultSortProvider);
  await _tapTarget(tester, find.byIcon(Icons.swap_vert));
  await waitFor(tester, find.text(l.vaultSortSheetTitle));
  expect(find.byType(PaperSheet), findsOneWidget);
  await _tapTarget(tester, find.text(l.sortTitleAsc));
  await _waitGone(tester, find.byType(PaperSheet));
  expect(container.read(vaultSortProvider), VaultSort.titleAsc);
  container.read(vaultSortProvider.notifier).set(sortBefore);
  await tester.pump(const Duration(milliseconds: 300));

  // Copy in one tap, without opening anything.
  await _tapTarget(tester, find.byTooltip(l.vaultCopyUser));
  await _expectClipboard(tester, (v) => v == 'ana@example.com');
  await _tapTarget(tester, find.byTooltip(l.detailCopyCode));
  await _expectClipboard(tester, (v) => RegExp(r'^\d{6}$').hasMatch(v));

  // A row opens its detail (route on mobile, right pane on desktop).
  await _tapTarget(tester, find.text('Banco'));
  await waitFor(tester, find.byType(CredentialDetailScreen));

  await _detailFlow(tester, l, creds, now);
}

/// PAN-3. The detail of each type: the password stays hidden (ten dots, never
/// the real length) with its state pill, the username copies directly, the
/// favourite toggles in the bar; the TOTP code is the hero and copies without
/// biometrics; an SSH key copies its public key; "Hide" takes it off the list.
/// Revealing or copying a secret asks for biometrics, which a runner lacks.
Future<void> _detailFlow(
  WidgetTester tester,
  AppLocalizations l,
  CredentialsNotifier creds,
  DateTime now,
) async {
  Finder inDetail(Finder f) =>
      find.descendant(of: find.byType(CredentialDetailScreen), matching: f);
  Finder inList(Finder f) =>
      find.descendant(of: find.byType(VaultList), matching: f);

  // Password: user in clear, secret as ten dots, the weak pill.
  await waitFor(tester, inDetail(find.text('ana@example.com')));
  expect(inDetail(find.text('•' * 10)), findsOneWidget);
  expect(inDetail(find.text('abc')), findsNothing, reason: 'never in clear');
  expect(inDetail(find.text(l.strengthWeak)), findsOneWidget);
  await _tapTarget(
    tester,
    inDetail(find.byTooltip(l.detailCopyField(l.fieldUsername))),
  );
  await _expectClipboard(tester, (v) => v == 'ana@example.com');
  await _tapTarget(tester, inDetail(find.byTooltip(l.detailAddFavorite)));
  await waitFor(tester, inDetail(find.byTooltip(l.detailRemoveFavorite)));

  // SEC-018: while the password is revealed the Windows window leaves screen
  // captures; hiding it, or leaving the detail, lets them back.
  final revealAuth = _CountingAuth();
  getIt.unregister<BiometricAuthService>();
  getIt.registerSingleton<BiometricAuthService>(revealAuth);
  Future<void> expectShielded(bool on) async {
    await tester.pump(const Duration(milliseconds: 200));
    expect(CaptureGuard.holds, on ? 1 : 0);
    if (Platform.isWindows) expect(await CaptureGuard.isExcluded(), on);
  }

  await expectShielded(false);
  await _tapTarget(tester, inDetail(find.byTooltip(l.detailRevealSecret)));
  await waitFor(tester, inDetail(find.byTooltip(l.detailHideSecret)));
  expect(revealAuth.calls, 1);
  await expectShielded(true);
  await _tapTarget(tester, inDetail(find.byTooltip(l.detailHideSecret)));
  await waitFor(tester, inDetail(find.byTooltip(l.detailRevealSecret)));
  await expectShielded(false);
  // Revealed again and left open: going to another entry releases it.
  await _tapTarget(tester, inDetail(find.byTooltip(l.detailRevealSecret)));
  await waitFor(tester, inDetail(find.byTooltip(l.detailHideSecret)));
  await expectShielded(true);
  getIt.unregister<BiometricAuthService>();
  getIt.registerLazySingleton<BiometricAuthService>(BiometricAuthService.new);

  // TOTP: the live code with its ring; copying it needs no biometrics.
  await _backToVault(tester);
  await _tapTarget(tester, inList(find.text('GitHub')));
  await waitFor(tester, inDetail(find.byType(TotpCode)));
  await expectShielded(false);
  await _tapTarget(tester, inDetail(find.text(l.detailCopyCode)));
  await _expectClipboard(tester, (v) => RegExp(r'^\d{6}$').hasMatch(v));

  // Its QR to move it to another app: asks first, then the kit's sheet.
  final qrAuth = _CountingAuth();
  getIt.unregister<BiometricAuthService>();
  getIt.registerSingleton<BiometricAuthService>(qrAuth);
  await _tapTarget(tester, inDetail(find.text(l.detailTotpExportQr)));
  await waitFor(tester, find.text(l.detailTotpExportQrTitle));
  expect(
    find.descendant(
      of: find.byType(PaperSheet),
      matching: find.byType(QrImageView),
    ),
    findsOneWidget,
  );
  expect(qrAuth.calls, 1);
  await expectShielded(true); // the QR carries the TOTP seed (SEC-018)
  await tester.binding.handlePopRoute();
  await _waitGone(tester, find.byType(PaperSheet));
  await expectShielded(false);
  getIt.unregister<BiometricAuthService>();
  getIt.registerLazySingleton<BiometricAuthService>(BiometricAuthService.new);

  // SSH: the public key copies directly; the private one stays hidden.
  await creds.save(
    Credential(
      id: 'e2e-ssh',
      type: CredentialType.sshKey,
      title: 'Servidor',
      sshKeyMetadata: const SshKeyMetadata(
        privateKey: llavePrivadaVault,
        publicKey: 'ssh-ed25519 AAAAE2E e2e@solokey',
      ),
      createdAt: now,
      updatedAt: now,
    ),
  );
  await _backToVault(tester);
  await _tapTarget(tester, inList(find.text('Servidor')));
  await waitFor(tester, inDetail(find.text('ssh-ed25519 AAAAE2E e2e@solokey')));
  expect(inDetail(find.text(llavePrivadaVault)), findsNothing);
  await _tapTarget(
    tester,
    inDetail(find.byTooltip(l.detailCopyField(l.fieldPublicKey))),
  );
  await _expectClipboard(tester, (v) => v == 'ssh-ed25519 AAAAE2E e2e@solokey');

  // "Hide" is a visible button, not a menu: the row leaves the vault.
  await _tapTarget(tester, inDetail(find.text(l.detailHide)));
  await _backToVault(tester);
  await _waitGone(tester, inList(find.text('Servidor')));

  await _formFlow(tester, l, creds);
}

/// PAN-4. The form: create a password with "Generate" (fills a strong one at
/// once, options in view), edit it (the type is fixed), add an authenticator by
/// pasting its link, and leaving with unsaved changes asks first. Passkeys are
/// not offered: each site creates them.
Future<void> _formFlow(
  WidgetTester tester,
  AppLocalizations l,
  CredentialsNotifier creds,
) async {
  Finder inForm(Finder f) =>
      find.descendant(of: find.byType(CredentialFormScreen), matching: f);
  Finder inList(Finder f) =>
      find.descendant(of: find.byType(VaultList), matching: f);
  Credential stored(String title) =>
      creds.state.value!.firstWhere((c) => c.title == title);
  // SEC-007: the list comes without secrets; the core gives one on request.
  Future<String?> secret(String title) => getIt<ICredentialRepository>()
      .revealSecret(stored(title).id, SecretPath.password);

  // Create: starts on Password; "Generate" fills the field right away.
  await _openNewForm(tester, l);
  // In English the "Password" pill and field share a word: look for pills.
  Finder pill(String label) => inForm(find.widgetWithText(FilterPill, label));
  expect(pill(l.typePassword), findsOneWidget);
  expect(pill(l.typePasskey), findsNothing);
  await enterByLabel(tester, l.formTitleLabel, 'Correo');
  await enterByLabel(tester, l.formUserEmailLabel, 'yo@example.com');
  // PAN-17: "Generate" inside the field, what is not everyday folded below.
  expect(inForm(find.text(l.formGenerate)), findsNothing);
  expect(inForm(find.text(l.formCustomFieldsTitle)), findsNothing);
  expect(inForm(find.text(l.formMoreOptions)), findsOneWidget);
  String password() =>
      tester.widget<TextField>(fieldByLabel(l.fieldPassword)).controller!.text;
  await _tapTarget(tester, inForm(find.byTooltip(l.formGenerateTooltip)));
  expect(password().length, 16, reason: 'default length, filled at once');
  // The exact length is typed, up to 256; while the field holds what was
  // generated, it generates again with it.
  final length = inForm(
    find.descendant(
      of: find.byType(LengthField),
      matching: find.byType(TextField),
    ),
  );
  await tester.ensureVisible(length);
  await tester.enterText(length, '200');
  await tester.pump();
  expect(password().length, 200, reason: 'typed length, past the slider');
  await tester.enterText(length, '16');
  await tester.pump();
  final generated = password();
  expect(generated.length, 16);
  expect(inForm(find.text(l.strengthStrong)), findsOneWidget);
  expect(
    tester
        .widget<EditableText>(
          find.descendant(
            of: fieldByLabel(l.fieldPassword),
            matching: find.byType(EditableText),
          ),
        )
        .obscureText,
    isTrue,
    reason: 'generated, but still shown as dots',
  );
  await _tapTarget(tester, inForm(find.text(l.formCreateCredential)));
  await waitFor(tester, inList(find.text('Correo')));
  expect(await secret('Correo'), generated);
  expect(stored('Correo').username, 'yo@example.com');

  // Edit: the type is fixed (no pills), the change is saved.
  await _backToVault(tester);
  await _tapTarget(tester, inList(find.text('Correo')));
  await waitFor(tester, find.byType(CredentialDetailScreen));
  await _tapTarget(
    tester,
    find.descendant(
      of: find.byType(CredentialDetailScreen),
      matching: find.byTooltip(l.commonEdit),
    ),
  );
  await waitFor(tester, find.byType(CredentialFormScreen));
  expect(inForm(find.text(l.formTypeLabel)), findsNothing);
  await _typeAndSubmit(tester, l.formTitleLabel, 'Correo personal');
  await _tapTarget(tester, inForm(find.text(l.formSaveChanges)));
  // Saving an edit returns to the detail (a pushed route on the phone, the
  // right pane on desktop), then the list has the new name.
  // On a small phone the detail keeps its scroll, so its title can be off
  // screen: wait for the screen and the saved data, not for the title.
  await waitFor(tester, find.byType(CredentialDetailScreen));
  await _eventually(
    tester,
    () => creds.state.value?.any((c) => c.title == 'Correo personal') ?? false,
    'edit saved',
  );
  await _backToVault(tester);
  await _waitInList(tester, 'Correo personal');
  expect(await secret('Correo personal'), generated, reason: 'untouched');

  // Authenticator: pasting its link fills the key and the title.
  await _backToVault(tester);
  await _openNewForm(tester, l);
  await _tapTarget(tester, pill(l.typeTotp));
  await Clipboard.setData(
    const ClipboardData(
      text: 'otpauth://totp/Ejemplo:ana?secret=$semillaTotp&issuer=Ejemplo',
    ),
  );
  await _tapTarget(tester, inForm(find.text(l.formPasteTotp)));
  await waitFor(tester, find.text(l.formPasteApplied));
  expect(
    tester.widget<TextField>(fieldByLabel(l.formTitleLabel)).controller!.text,
    'ana',
  );
  await _tapTarget(tester, inForm(find.text(l.formCreateCredential)));
  await _waitInList(tester, 'ana');
  expect(stored('ana').type, CredentialType.totp);
  expect(await secret('ana'), semillaTotp);

  // Leaving with unsaved changes asks first; "Discard" leaves.
  await _backToVault(tester);
  await _openNewForm(tester, l);
  await enterByLabel(tester, l.formTitleLabel, 'Borrador');
  final close = inForm(find.byTooltip(l.commonClose));
  if (close.evaluate().isNotEmpty) {
    await _tapTarget(tester, close); // desktop: the pane closes
  } else {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pageBack(); // mobile: the route's back
  }
  await waitFor(tester, find.text(l.formDiscardTitle));
  await _tapButton(tester, l.formDiscardLeave);
  await _waitGone(tester, find.byType(CredentialFormScreen));
  expect(inList(find.text('Borrador')), findsNothing);

  await _folderFlow(tester, l, creds);
}

/// PAN-5. Folders are a filter of the vault: create one from the folder
/// picker (it comes back selected), manage it from its sheet (rename, a
/// subfolder, favourite), pick several rows and move them together, on desktop
/// filter and drag from the sidebar tree, and delete the folder without losing
/// what was inside.
Future<void> _folderFlow(
  WidgetTester tester,
  AppLocalizations l,
  CredentialsNotifier creds,
) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(VaultList)),
  );
  Finder inList(Finder f) =>
      find.descendant(of: find.byType(VaultList), matching: f);
  Finder inSheet(Finder f) =>
      find.descendant(of: find.byType(PaperSheet), matching: f);
  Credential stored(String title) =>
      creds.state.value!.firstWhere((c) => c.title == title);
  List<Folder> folders() =>
      container.read(foldersNotifierProvider).value ?? const [];
  Folder folder(String name) => folders().firstWhere((f) => f.name == name);

  await _backToVault(tester);

  // Create from the picker: the new folder is the filter at once.
  await _tapTarget(tester, inList(find.text(l.vaultFilterFolder)));
  await waitFor(tester, inSheet(find.text(l.vaultPickFolderAll)));
  await _tapTarget(tester, inSheet(find.text(l.folderNew)));
  // Done in the field saves the dialog.
  await _typeAndSubmit(tester, l.folderNameLabel, 'Viajes');
  await waitFor(tester, inList(find.text(l.vaultFolderEmpty)));
  expect(inList(find.text(l.vaultManageFolder)), findsOneWidget);

  // Manage: rename, a subfolder (a pill under the path), favourite.
  await _tapTarget(tester, inList(find.text(l.vaultManageFolder)));
  await _tapTarget(tester, inSheet(find.text(l.folderRename)));
  await _typeAndSubmit(tester, l.folderNameLabel, 'Viajes 2026');
  await waitFor(tester, inList(find.text('Viajes 2026')));

  await _tapTarget(tester, inList(find.text(l.vaultManageFolder)));
  await _tapTarget(tester, inSheet(find.text(l.folderNewSubfolder)));
  await _typeAndSubmit(tester, l.folderNameLabel, 'Vuelos');
  await waitFor(tester, inList(find.widgetWithText(FilterPill, 'Vuelos')));
  expect(folder('Vuelos').parentId, folder('Viajes 2026').id);

  await _tapTarget(tester, inList(find.text(l.vaultManageFolder)));
  await _tapTarget(tester, inSheet(find.text(l.detailAddFavorite)));
  await _eventually(
    tester,
    () => folder('Viajes 2026').isFavorite,
    'favourite',
  );

  // Back to the whole vault; pick two rows and move them together.
  await _tapTarget(tester, inList(find.widgetWithText(TextButton, l.navVault)));
  await _waitInList(tester, 'GitHub');
  await _tapTarget(tester, inList(find.text(l.vaultSelect)));
  await waitFor(tester, inList(find.text(l.vaultSelectedCount(0))));
  await _waitInList(tester, 'GitHub');
  await _tapTarget(tester, inList(find.text('GitHub')));
  await _waitInList(tester, 'ana');
  await _tapTarget(tester, inList(find.text('ana')));
  await waitFor(tester, inList(find.text(l.vaultSelectedCount(2))));
  await _tapTarget(tester, inList(find.text(l.cardMoveToFolder)));
  await waitFor(tester, inSheet(find.text(l.cardNoFolder)));
  await _tapTarget(tester, inSheet(find.text('Viajes 2026')));
  await waitFor(tester, inList(find.text(l.vaultSelect)));
  final trips = folder('Viajes 2026').id;
  await _eventually(
    tester,
    () =>
        stored('GitHub').categoryId == trips &&
        stored('ana').categoryId == trips,
    'both moved',
  );
  expect(stored('Correo personal').categoryId, isNull, reason: 'not picked');

  // Desktop: the tree is in the sidebar; a click filters, a row dropped on a
  // folder moves there.
  final sidebar = find.byType(SidebarFolders);
  if (sidebar.evaluate().isNotEmpty) {
    Finder inSidebar(Finder f) => find.descendant(of: sidebar, matching: f);
    await _tapTarget(tester, inSidebar(find.text('Viajes 2026')));
    await waitFor(tester, inList(find.text(l.vaultManageFolder)));
    expect(inList(find.text('GitHub')), findsOneWidget);
    expect(inList(find.text('Correo personal')), findsNothing);

    await _tapTarget(
      tester,
      inList(find.widgetWithText(TextButton, l.navVault)),
    );
    await waitFor(tester, inList(find.text('Correo personal')));
    final drag = await tester.startGesture(
      tester.getCenter(inList(find.text('Correo personal'))),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(milliseconds: 100));
    await drag.moveBy(const Offset(-20, 0));
    await tester.pump(const Duration(milliseconds: 100));
    await drag.moveTo(tester.getCenter(inSidebar(find.text('Vuelos'))));
    await tester.pump(const Duration(milliseconds: 100));
    await drag.up();
    await tester.pump(const Duration(milliseconds: 300));
    await _eventually(
      tester,
      () => stored('Correo personal').categoryId == folder('Vuelos').id,
      'dropped on Vuelos',
    );
  }

  // Delete it keeping what was inside: everything goes to the vault and the
  // subfolder moves up to the root.
  await _tapTarget(tester, inList(find.text(l.vaultFilterFolder)));
  await _tapTarget(tester, inSheet(find.text('Viajes 2026')));
  await waitFor(tester, inList(find.text(l.vaultManageFolder)));
  await _tapTarget(tester, inList(find.text(l.vaultManageFolder)));
  await _tapTarget(tester, inSheet(find.text(l.folderDeleteTitle)));
  await waitFor(tester, inSheet(find.text(l.folderDeleteMoveToVault)));
  await _tapTarget(tester, inSheet(find.text(l.folderDeleteMoveToVault)));
  await _eventually(
    tester,
    () => folders().every((f) => f.name != 'Viajes 2026'),
    'folder deleted',
  );
  await _waitInList(tester, 'Correo personal');
  expect(inList(find.text(l.vaultManageFolder)), findsNothing);
  expect(stored('GitHub').categoryId, isNull);
  expect(stored('ana').categoryId, isNull);
  expect(folder('Vuelos').parentId, isNull, reason: 'kept, now at the root');

  await _securityFlow(tester, l, creds);
}

/// PAN-6. Security opens on the health summary; its counts filter the list
/// grouped by state, each row says why, a tap opens the detail, and the
/// grouped rotation notice lands here already filtered on "to change".
Future<void> _securityFlow(
  WidgetTester tester,
  AppLocalizations l,
  CredentialsNotifier creds,
) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(VaultList)),
  );
  Finder inView(Finder f) =>
      find.descendant(of: find.byType(SecurityView), matching: f);
  Finder row(String title) => inView(find.widgetWithText(CredentialRow, title));
  final bottomBar = find.byType(PaperBottomBar);
  final now = DateTime.now();
  const shared = 'Lago-Verde-Tinta-42!'; // strong, but used twice
  for (final t in ['Foro', 'Tienda']) {
    await creds.save(
      Credential(
        id: 'e2e-${t.toLowerCase()}',
        type: CredentialType.password,
        title: t,
        password: shared,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }
  final old = now.subtract(const Duration(days: 60));
  await creds.save(
    Credential(
      id: 'e2e-antigua',
      type: CredentialType.password,
      title: 'Antigua',
      password: claveAntigua,
      rotationInterval: 'monthly',
      createdAt: old,
      updatedAt: old,
    ),
  );
  await _eventually(
    tester,
    () => creds.state.value?.any((c) => c.title == 'Antigua') ?? false,
    'seeded',
  );

  await _backToVault(tester);
  await _tapTarget(tester, find.text(l.navSecurity));
  await waitFor(tester, inView(find.text(l.auditScoreTitle)));
  await waitFor(tester, inView(find.text(l.securityGroupReused)));

  // A count filters the list; "see all" lifts it.
  await _tapTarget(tester, inView(find.text(l.securityGroupReused)));
  await waitFor(tester, inView(find.text('${l.securityGroupReused} · 2')));
  expect(container.read(securityFilterProvider), AuditGroup.reused);
  expect(inView(find.text('${l.securityGroupWeak} · 1')), findsNothing);
  await _scrollInView(tester, row('Tienda'));
  expect(row('Foro'), findsOneWidget);
  await _scrollInView(tester, inView(find.text(l.securityShowAll)), up: true);
  await _tapTarget(tester, inView(find.text(l.securityShowAll)));
  await _eventually(
    tester,
    () => container.read(securityFilterProvider) == null,
    'filter lifted',
  );

  // Each row says why, most severe group first.
  await _scrollInView(tester, row('Banco'));
  expect(inView(find.text('${l.securityGroupWeak} · 1')), findsOneWidget);
  expect(
    find.descendant(
      of: row('Banco'),
      matching: find.text(l.securityReasonShort),
    ),
    findsOneWidget,
  );
  expect(row('Correo personal'), findsNothing, reason: 'sound stays out');

  // The online check is opt-in: off by default, below the list.
  await _scrollInView(tester, inView(find.text(l.securityOnlineToggle)));
  expect(
    tester
        .widget<SettingToggle>(
          inView(find.widgetWithText(SettingToggle, l.securityOnlineToggle)),
        )
        .value,
    isFalse,
  );

  // A row opens its detail (mobile: a route; desktop: the vault's pane).
  await _scrollInView(tester, row('Banco'), up: true);
  final mobile = bottomBar.evaluate().isNotEmpty; // the detail covers it
  await _tapTarget(tester, row('Banco'));
  await waitFor(
    tester,
    find.descendant(
      of: find.byType(CredentialDetailScreen),
      matching: find.text('Banco'),
    ),
  );
  if (mobile) {
    await tester.pageBack();
    await waitFor(tester, find.byType(SecurityView).hitTestable());
    await _tapTarget(
      tester,
      find.descendant(of: bottomBar, matching: find.text(l.navVault)),
    );
  }
  await waitFor(tester, find.byType(VaultList).hitTestable());

  // The grouped rotation notice: Security, filtered on "to change".
  NotificationNavigation.openRotation();
  await waitFor(tester, inView(find.text('${l.securityGroupRotation} · 1')));
  expect(container.read(securityFilterProvider), AuditGroup.rotation);
  await _scrollInView(tester, row('Antigua'));
  expect(row('Banco'), findsNothing);

  await _settingsFlow(tester, l, mobile: mobile);
}

/// PAN-8. Settings, one list by intent: each row says its value and a sheet
/// picks it (the current one marked); erasing after failed attempts asks
/// first. Passkeys live in the vault (one line here). Ends in sync, opened
/// from its row.
Future<void> _settingsFlow(
  WidgetTester tester,
  AppLocalizations l, {
  required bool mobile,
}) async {
  Finder inView(Finder f) =>
      find.descendant(of: find.byType(SettingsView), matching: f);
  Finder inSheet(String text) =>
      find.descendant(of: find.byType(PaperSheet), matching: find.text(text));

  if (mobile) {
    await _tapTarget(
      tester,
      find.descendant(
        of: find.byType(PaperBottomBar),
        matching: find.text(l.navSettings),
      ),
    );
  } else {
    await _tapTarget(tester, find.text(l.navSettings));
  }
  await waitFor(tester, inView(find.text(l.settingsGroupAccess)));
  final container = ProviderScope.containerOf(
    tester.element(find.byType(SettingsView)),
  );
  AppSecuritySettings now() => container.read(settingsNotifierProvider).value!;
  final lockBefore = now().autoLockMinutes;
  expect(
    inView(find.text(l.settingsAutoLockValue(lockBefore))),
    findsOneWidget,
  );

  // A value from its sheet: the row says the new one.
  await _tapTarget(tester, inView(find.text(l.settingsAutoLockLabel)));
  await waitFor(tester, inSheet(l.settingsAutoLockValue(lockBefore)));
  final other = lockBefore == 10 ? 15 : 10;
  await _tapTarget(tester, inSheet(l.settingsAutoLockValue(other)));
  await _waitGone(tester, find.byType(PaperSheet));
  await waitFor(tester, inView(find.text(l.settingsAutoLockValue(other))));
  expect(now().autoLockMinutes, other);

  // Erase after failed attempts: off, and turning it on asks first.
  final wipe = inView(find.text(l.settingsWipeTitle));
  await _scrollSettings(tester, wipe);
  expect(inView(find.text(l.commonDisabled)), findsWidgets);
  await _tapTarget(tester, wipe);
  await waitFor(tester, inSheet(l.settingsWipeValue(5)));
  await _tapTarget(tester, inSheet(l.settingsWipeValue(5)));
  await waitFor(tester, find.text(l.settingsWipeConfirmTitle(5)));
  await _tapTarget(tester, find.text(l.commonCancel));
  await _waitGone(tester, find.text(l.settingsWipeConfirmTitle(5)));
  expect(now().wipeAfterFailedAttempts, 0);
  await _tapTarget(tester, wipe);
  await waitFor(tester, inSheet(l.settingsWipeValue(5)));
  await _tapTarget(tester, inSheet(l.settingsWipeValue(5)));
  await waitFor(tester, find.text(l.settingsWipeConfirmTitle(5)));
  await _tapTarget(tester, find.text(l.settingsWipeConfirm));
  await waitFor(tester, inView(find.text(l.settingsWipeValue(5))));
  expect(now().wipeAfterFailedAttempts, 5);
  // Back to off: no question for that.
  await _tapTarget(tester, wipe);
  await waitFor(tester, inSheet(l.commonDisabled));
  await _tapTarget(tester, inSheet(l.commonDisabled));
  await _waitGone(tester, find.byType(PaperSheet));
  expect(now().wipeAfterFailedAttempts, 0);

  // The lock time as it was, then sync from its row.
  await _scrollSettings(
    tester,
    inView(find.text(l.settingsAutoLockLabel)),
    up: true,
  );
  await _tapTarget(tester, inView(find.text(l.settingsAutoLockLabel)));
  await waitFor(tester, inSheet(l.settingsAutoLockValue(lockBefore)));
  await _tapTarget(tester, inSheet(l.settingsAutoLockValue(lockBefore)));
  await _waitGone(tester, find.byType(PaperSheet));
  expect(now().autoLockMinutes, lockBefore);

  await _dataFlow(tester, l, mobile: mobile);

  final syncRow = inView(find.text(l.settingsSyncComputerTitle));
  await _scrollSettings(tester, syncRow);
  await _tapTarget(tester, syncRow);
  await _syncFlow(tester, l, mobile: mobile);
}

/// PAN-8, "Tus datos": create a backup by steps and import it back, import a
/// CSV with a row it can't read (it says so), and secure files with Open, Save
/// and Delete in view. The OS dialogs are fakes: the open and save pickers, the
/// phone's share sheet and the identity check (counted).
Future<void> _dataFlow(
  WidgetTester tester,
  AppLocalizations l, {
  required bool mobile,
}) async {
  Finder inSettings(Finder f) =>
      find.descendant(of: find.byType(SettingsView), matching: f);
  final container = ProviderScope.containerOf(
    tester.element(find.byType(SettingsView)),
  );
  List<Credential> creds() =>
      container.read(credentialsNotifierProvider).value ?? const [];
  final total = creds().length;
  // Settings doesn't watch the folders: keep them alive while this runs.
  final foldersSub = container.listen(foldersNotifierProvider, (_, _) {});
  addTearDown(foldersSub.close);
  final folders = (await container.read(foldersNotifierProvider.future)).length;

  final tmp = Directory.systemTemp.createTempSync('solokey-e2e-datos-');
  addTearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });
  String inTmp(String name) => '${tmp.path}${Platform.pathSeparator}$name';
  final backupPath = inTmp('e2e.skvault');
  final picker = FakeFilePicker(savePath: backupPath);
  FilePickerPlatform.instance = picker;
  // The phone shares the backup: the fake keeps a copy (the app deletes its own).
  const share = MethodChannel('dev.fluttercommunity.plus/share');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(share, (call) async {
    final paths = (call.arguments as Map)['paths'] as List;
    File(paths.first as String).copySync(backupPath);
    return 'e2e';
  });
  addTearDown(() => messenger.setMockMethodCallHandler(share, null));

  // ── Create a backup ─────────────────────────────────────────────────────
  final create = inSettings(find.text(l.settingsBackupCreateTitle));
  await _scrollSettings(tester, create);
  await _tapTarget(tester, create);
  await waitFor(tester, find.text(l.backupWhatTitle));
  expect(find.text(l.transferSummary(total, folders)), findsOneWidget);
  // Some folders, none picked: it says so and stays.
  await _tapTarget(tester, find.text(l.backupSomeFolders));
  await _tapFlowButton(tester, l.flowNext);
  await waitFor(tester, find.text(l.backupNothingPicked));
  await _tapTarget(tester, find.text(l.backupAll));
  await _tapFlowButton(tester, l.flowNext);
  await waitFor(tester, find.text(l.backupPasswordTitle));
  // The password twice: a typo would leave a backup nobody opens.
  await _type(tester, l.settingsBackupPassword, claveRespaldo);
  await _type(tester, l.backupPasswordRepeat, claveRespaldoMal);
  await _tapFlowButton(tester, l.backupCreate);
  await waitFor(tester, find.text(l.backupPasswordMismatch));
  await _type(tester, l.backupPasswordRepeat, claveRespaldo);
  await _tapFlowButton(tester, l.backupCreate);
  await waitFor(tester, find.text(l.backupDoneTitle));
  expect(find.text(l.transferSummary(total, folders)), findsOneWidget);
  expect(
    utf8.decode(File(backupPath).readAsBytesSync().sublist(0, 5)),
    'SKVE3',
  );
  if (mobile) {
    expect(find.text(l.backupDoneShared), findsOneWidget);
  } else {
    expect(picker.saveCalls, 1);
    expect(find.text(l.transferSavedTo(backupPath)), findsOneWidget);
  }
  await _tapFlowButton(tester, l.flowDone);
  await waitFor(tester, create);

  // ── Import it back: a wrong password says so; nothing doubles ───────────
  picker.pickResult = pickedFile(
    'e2e.skvault',
    File(backupPath).readAsBytesSync(),
  );
  final import = inSettings(find.text(l.settingsImportTitle));
  await _tapTarget(tester, import);
  await waitFor(tester, find.text(l.importFromTitle));
  await _tapTarget(tester, find.text(l.importFromBackup));
  await _type(tester, l.transferBackupPasswordLabel, 'no es');
  await _tapFlowButton(tester, l.importChooseFile);
  await waitFor(tester, find.text(l.transferErrWrongPassword));
  await _type(tester, l.transferBackupPasswordLabel, claveRespaldo);
  await _tapFlowButton(tester, l.importChooseFile);
  await waitFor(tester, find.text(l.importWhatTitle));
  expect(find.text(l.importWhatSubtitle(total)), findsOneWidget);
  expect(find.text(l.transferDuplicatesWarning(total)), findsOneWidget);
  await _tapFlowButton(tester, l.transferImportConfirm);
  await waitFor(tester, find.text(l.importDoneTitle));
  await _tapFlowButton(tester, l.flowDone);
  await waitFor(tester, import);
  expect(creds().length, total);

  // ── A CSV from another app, with a row it can't read ────────────────────
  const csv =
      'folder,favorite,type,name,notes,fields,reprompt,login_uri,login_username,login_password,login_totp\n'
      ',,login,De otra app,,,0,https://otra.mx,ana,$claveCsv,\n'
      ',,login,,,,0,,,,\n';
  picker.pickResult = pickedFile('otra.csv', utf8.encode(csv));
  await _tapTarget(tester, import);
  await waitFor(tester, find.text(l.importFromTitle));
  await _tapTarget(tester, find.text(l.importFromCsv));
  await waitFor(tester, find.text(l.importWhatTitle));
  expect(find.text(l.importSkipped(1)), findsOneWidget);
  await _tapFlowButton(tester, l.transferImportConfirm);
  await waitFor(tester, find.text(l.importDoneTitle));
  expect(find.text(l.transferSummary(1, 0)), findsOneWidget);
  await _tapFlowButton(tester, l.flowDone);
  await waitFor(tester, import);
  await _eventually(
    tester,
    () => creds().any((c) => c.title == 'De otra app'),
    'csv imported',
  );

  // ── Secure files: Open, Save copy and Delete in view, each verified ─────
  final auth = _CountingAuth();
  getIt.unregister<BiometricAuthService>();
  getIt.registerSingleton<BiometricAuthService>(auth);
  addTearDown(() {
    if (getIt<BiometricAuthService>() == auth) {
      getIt.unregister<BiometricAuthService>();
      getIt.registerLazySingleton<BiometricAuthService>(
        BiometricAuthService.new,
      );
    }
  });
  final filesRow = inSettings(find.text(l.navSecureFiles));
  await _scrollSettings(tester, filesRow);
  await _tapTarget(tester, filesRow);
  await waitFor(tester, find.text(l.secureFilesEmptyTitle));
  final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  );
  picker.pickResult = pickedFile('foto.png', png);
  await _tapTarget(tester, _paperButton(l.secureFilesAdd));
  await waitFor(tester, find.text('foto.png'));

  await _tapTarget(tester, _paperButton(l.secureFilesOpen));
  await waitFor(tester, find.byType(InteractiveViewer));
  expect(auth.calls, 1);
  await _tapTarget(tester, find.byTooltip(l.commonClose));
  await _waitGone(tester, find.byType(InteractiveViewer));

  picker.savePath = inTmp('copia.png');
  await _tapTarget(tester, _paperButton(l.secureFilesExport));
  await waitFor(tester, find.text(l.secureFilesSaved));
  expect(auth.calls, 2);
  expect(File(inTmp('copia.png')).readAsBytesSync(), png);

  await _tapTarget(tester, _paperButton(l.commonEdit));
  await waitFor(tester, find.text(l.secureFilesRename));
  await _tapTarget(tester, find.text(l.secureFilesRename));
  await waitFor(tester, fieldByLabel(l.folderNewNameLabel));
  await _type(tester, l.folderNewNameLabel, 'recibo.png');
  await _tapTarget(tester, _paperButton(l.commonSave));
  await waitFor(tester, find.text('recibo.png'));

  await _tapTarget(tester, _paperButton(l.secureFilesDelete));
  await waitFor(tester, find.text(l.secureFilesDeleteConfirmTitle));
  await _tapTarget(
    tester,
    find.descendant(
      of: find.byType(PaperConfirm),
      matching: find.text(l.secureFilesDelete),
    ),
  );
  await waitFor(tester, find.text(l.secureFilesEmptyTitle));
  expect(auth.calls, 3);
  getIt.unregister<BiometricAuthService>();
  getIt.registerLazySingleton<BiometricAuthService>(BiometricAuthService.new);
  await tester.pageBack();
  await waitFor(tester, filesRow);
  // Passkeys have no screen of their own: one line under "Your data" says where.
  await _scrollSettings(tester, inSettings(find.text(l.settingsPasskeysNote)));
  expect(inSettings(find.text(l.settingsPasskeysNote)), findsOneWidget);
}

/// Taps the kit button [label] of a step-by-step screen, scrolling to it
/// first (on a phone the main action can sit below the fold).
Future<void> _tapFlowButton(WidgetTester tester, String label) async {
  final button = _paperButtons(label);
  if (button.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      button,
      200,
      scrollable: find
          .descendant(
            of: find.byType(TransferFlowScaffold),
            matching: find.byType(Scrollable),
          )
          .first,
    );
  }
  await _tapTarget(tester, button.first);
}

/// The kit button whose label is [label] (a screen title can repeat it).
Finder _paperButton(String label) => _paperButtons(label).first;

Finder _paperButtons(String label) => find.ancestor(
  of: find.text(label),
  matching: find.byWidgetPredicate((w) => w is PaperButton),
);

/// Stands in for fingerprint or Windows Hello: says yes and counts the asks.
class _CountingAuth extends BiometricAuthService {
  int calls = 0;

  @override
  Future<bool> authenticate({required String reason}) async {
    calls++;
    return true;
  }
}

/// Scrolls Settings until [finder] is built (a phone shows its top).
Future<void> _scrollSettings(
  WidgetTester tester,
  Finder finder, {
  bool up = false,
}) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      up ? -200 : 200,
      scrollable: find
          .descendant(
            of: find.byType(SettingsView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
  }
  await tester.ensureVisible(finder.first);
  await tester.pump(const Duration(milliseconds: 100));
}

/// PAN-7. Sync with a real peer over loopback (the core's raw API): the
/// computer shows a one-use QR that a phone uses, the phone links with a
/// computer (the scan is skipped: no camera), one round each way, the last
/// round and its history sheet, and "remove link". The status sits on top and
/// linking at the bottom; with no link, the screen is the linking.
Future<void> _syncFlow(
  WidgetTester tester,
  AppLocalizations l, {
  required bool mobile,
}) async {
  Finder inView(Finder f) =>
      find.descendant(of: find.byType(SyncScreen), matching: f);
  final sync = getIt<ISyncService>();

  // Opened from its row in Settings (the route, on both).
  await waitFor(tester, inView(find.text(l.syncTitle)));
  final container = ProviderScope.containerOf(
    tester.element(find.byType(SyncScreen)),
  );
  expect(inView(find.text(l.syncLinkedTitle)), findsNothing);

  if (!mobile) {
    // The computer: QR with its countdown, a phone uses it, the QR goes out.
    await waitFor(tester, inView(find.byType(QrImageView)));
    expect(inView(find.text(l.syncLinkPhoneTitle)), findsOneWidget);
    final qr = container.read(pairingNotifierProvider).payload!;
    final left = container
        .read(pairingNotifierProvider)
        .expiresAt!
        .difference(DateTime.now());
    expect(left, greaterThan(const Duration(minutes: 9)));
    expect(inView(find.textContaining(l.syncQrExpiresIn(''))), findsOneWidget);

    final phoneVault = await peerVault('e2e-cel', 'Del celular');
    final phoneId = await core.syncGenerateIdentity();
    final phone = await SyncPeer.connect(qr.port);
    addTearDown(phone.close);
    final session = await phone.handshake(
      phoneId,
      qr.desktopPublicKey,
      token: qr.pairingToken,
    );
    expect(session, isNotNull);
    await waitFor(tester, inView(find.text(l.syncQrUsed)));
    expect(inView(find.byType(QrImageView)), findsNothing);
    await waitFor(tester, inView(find.text(l.syncLinkedTitle)));
    await waitFor(tester, inView(find.text('Celular E2E')));
    expect(inView(find.text(l.syncNeverSynced)), findsOneWidget);
    expect((await phone.control(session!))['op'], 'remote_unlock_token');

    // A round started by the phone: the last round, then its sheet.
    await phone.round(session, phoneVault);
    await waitFor(tester, inView(find.text(l.syncCountAdded(1))));
    await _openHistory(tester, l, 'Del celular');

    // "Sync now" asks the phone.
    await _tapTarget(tester, inView(find.text(l.syncNow)));
    await waitFor(tester, inView(find.text(l.syncNowRequested(1))));
    expect((await phone.control(session))['op'], 'sync_request');

    // A new QR on request (nothing renews on its own).
    await _tapTarget(tester, inView(find.text(l.syncQrNew)));
    await waitFor(tester, inView(find.byType(QrImageView)));
    phone.close();
  } else {
    // The phone: a QR that is not SoloKey's says so.
    final pairing = container.read(pairingNotifierProvider.notifier);
    await pairing.pairWithPc('no-es-un-qr');
    await waitFor(tester, inView(find.text(l.syncBadQr)));
    expect(inView(find.text(l.syncScanQr)), findsOneWidget);

    // The scanned QR of a computer (the core's raw API on loopback).
    final deskVault = await peerVault('e2e-pc', 'Del escritorio');
    final desk = await RawDesktop.start(
      deskVault,
      token: 'token-e2e',
      unlockToken: tokenDesbloqueoWifi,
    );
    addTearDown(desk.close);
    await pairing.pairWithPc(
      PairingPayload(
        ip: '127.0.0.1',
        port: desk.port,
        pairingToken: 'token-e2e',
        desktopPublicKey: base64Encode(desk.identity.publicKey),
      ).toQrString(),
    );
    await waitFor(tester, inView(find.text(l.syncLinkedTitle)));
    expect(inView(find.text(l.syncBadQr)), findsNothing);
    // The host by its name, and unlocking it (it is a computer: no `kind` = before PAN-19).
    expect(inView(find.text('PC cruda')), findsOneWidget);
    expect(inView(find.text(l.syncUnlockDetail)), findsOneWidget);
    expect(inView(find.text(l.syncDeviceConnected)), findsOneWidget);

    // A computer linked before SEC-013 no longer knows this phone for the
    // WiFi unlock: the phone says to link again (A's request in C.md).
    final unlockAuth = _CountingAuth();
    getIt.unregister<BiometricAuthService>();
    getIt.registerSingleton<BiometricAuthService>(unlockAuth);
    // The row (its title repeats as the section label).
    await _tapTarget(tester, inView(find.text(l.syncUnlockDetail)));
    await waitFor(tester, inView(find.text(l.syncUnlockRelink)));
    expect(unlockAuth.calls, 1);
    getIt.unregister<BiometricAuthService>();
    getIt.registerLazySingleton<BiometricAuthService>(BiometricAuthService.new);

    // "Sync now": one round, the last round, then its sheet. The unlock row
    // scrolled the list down: back up to the status at the top.
    await tester.scrollUntilVisible(
      inView(find.text(l.syncNow)),
      -200,
      scrollable: find
          .descendant(
            of: find.byType(SyncScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await _tapTarget(tester, inView(find.text(l.syncNow)));
    await desk.roundDone.future.timeout(const Duration(seconds: 30));
    await waitFor(tester, inView(find.text(l.syncDone)));
    await waitFor(tester, inView(find.text(l.syncCountAdded(1))));
    await _openHistory(tester, l, 'Del escritorio');
    await _scrollSync(tester, inView(find.text(l.syncShowMyQr)));
  }

  // Remove the link: confirmed, and back to linking.
  await _scrollSync(tester, inView(find.text(l.syncRemoveLink)));
  await _tapTarget(tester, inView(find.text(l.syncRemoveLink)));
  await waitFor(tester, find.text(l.syncRemoveConfirmTitle));
  await _tapTarget(tester, find.text(l.syncRemove));
  await _waitGone(tester, inView(find.text(l.syncLinkedTitle)));
  expect(await sync.hasPairingKey(), isFalse);
  await waitFor(
    tester,
    inView(find.text(mobile ? l.syncScanQr : l.syncLinkPhoneTitle)),
  );
  if (mobile) {
    (sync as SyncService).stopAutoReconnect();
    await _phoneHostFlow(tester, l, container);
  } else {
    await waitFor(tester, inView(find.byType(QrImageView)));
    await sync.stopServer();
    await _desktopFlow(tester, l);
  }
}

/// PAN-19. A phone hosts another phone (no computer): "Show my QR" opens the
/// host and its one-use QR, another phone (the core's raw API on loopback) joins
/// with it and syncs a round; no WiFi unlock between phones; leaving the screen
/// closes the host.
Future<void> _phoneHostFlow(
  WidgetTester tester,
  AppLocalizations l,
  ProviderContainer container,
) async {
  Finder inView(Finder f) =>
      find.descendant(of: find.byType(SyncScreen), matching: f);
  final sync = getIt<ISyncService>();
  expect(sync.isServerRunning, isFalse, reason: 'a phone only hosts on request');

  final show = inView(find.text(l.syncShowMyQr));
  await _scrollSync(tester, show);
  await _tapTarget(tester, show);
  await waitFor(tester, inView(find.byType(QrImageView)));
  expect(sync.isServerRunning, isTrue);
  expect(inView(find.text(l.syncQrHelpPhone)), findsOneWidget);
  final qr = container.read(pairingNotifierProvider).payload!;

  final otherVault = await peerVault('e2e-cel2', 'Del otro celular');
  final other = await SyncPeer.connect(qr.port);
  addTearDown(other.close);
  final session = await other.handshake(
    await core.syncGenerateIdentity(),
    qr.desktopPublicKey,
    token: qr.pairingToken,
  );
  expect(session, isNotNull);
  await waitFor(tester, inView(find.text(l.syncQrUsed)));
  await waitFor(tester, inView(find.text(l.syncLinkedTitle)));
  await waitFor(tester, inView(find.text('Celular E2E')));
  expect(inView(find.text(l.syncUnlockDetail)), findsNothing,
      reason: 'unlocking by WiFi is only for a computer');
  expect(await sync.joinedHost(), isNull);
  expect(await sync.hasHostedPeers(), isTrue);

  // A round started by the other phone lands here.
  await other.round(session!, otherVault);
  // The last round, from that phone (not the computer's round from before).
  final row = inView(find.byWidgetPredicate((w) =>
      w is CredentialRow &&
      w.subtitle == l.syncCountAdded(1) &&
      w.title.contains('Celular E2E')));
  await waitFor(tester, row);
  await _scrollSync(tester, row);
  await _tapTarget(tester, row);
  final sheet = find.byType(PaperSheet);
  await waitFor(
    tester,
    find.descendant(of: sheet, matching: find.text('Del otro celular')),
  );
  Navigator.of(tester.element(sheet)).pop();
  await _waitGone(tester, sheet);
  other.close();

  // Leaving Sync closes the host (no open port, the CPU can sleep).
  await tester.binding.handlePopRoute();
  await _waitGone(tester, find.byType(SyncScreen));
  for (var i = 0; i < 50 && sync.isServerRunning; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(sync.isServerRunning, isFalse);
  await sync.removePairingKey();
}

/// PAN-9. The desktop: the sidebar like the phone's (secure files live in
/// Settings, Security with its count, it folds and remembers it) and the
/// keyboard: Ctrl+F, the arrows from the search, Esc, Ctrl+B, Ctrl+C left to
/// the field when it has text selected, Ctrl+/, Ctrl+K (copy without opening,
/// Enter opens) and Quick-Fill. Ends locking from the sidebar.
Future<void> _desktopFlow(WidgetTester tester, AppLocalizations l) async {
  await tester.binding.handlePopRoute(); // the sync route, back to Settings
  await waitFor(tester, find.byType(SettingsView).hitTestable());
  final container = ProviderScope.containerOf(
    tester.element(find.byType(SettingsView)),
  );
  Finder nav(String label) => find.widgetWithText(NavItem, label);
  Finder searchField() => find.descendant(
    of: find.byType(SearchField),
    matching: find.byType(TextField),
  );
  String? selected() => container.read(desktopSelectedCredentialIdProvider);
  String? userOf(String? id) => container
      .read(credentialsNotifierProvider)
      .value!
      .firstWhere((c) => c.id == id)
      .username;

  // The sidebar: what the phone has; secure files are a row of Settings.
  expect(nav(l.navSecureFiles), findsNothing);
  final issues = container.read(credentialHealthProvider).length;
  expect(issues, greaterThan(0));
  expect(
    find.descendant(of: nav(l.navSecurity), matching: find.text('$issues')),
    findsOneWidget,
  );
  await _tapTarget(tester, nav(l.navVault));
  await waitFor(tester, find.byType(VaultList).hitTestable());
  await waitFor(tester, find.text(l.desktopPickCredential));

  // Ctrl+F goes to the search; the arrows walk the list from there.
  await _press(tester, LogicalKeyboardKey.keyF, ctrl: true);
  final search = tester.state<EditableTextState>(
    find.descendant(
      of: find.byType(SearchField),
      matching: find.byType(EditableText),
    ),
  );
  expect(search.widget.focusNode.hasPrimaryFocus, isTrue);
  final shown = container.read(vaultShownProvider);
  await _press(tester, LogicalKeyboardKey.arrowDown);
  expect(selected(), shown[0].id);
  await waitFor(tester, find.byType(CredentialDetailScreen));
  await _press(tester, LogicalKeyboardKey.arrowDown);
  expect(selected(), shown[1].id);
  await _press(tester, LogicalKeyboardKey.arrowUp);
  expect(selected(), shown[0].id);

  // Esc closes the detail.
  await _press(tester, LogicalKeyboardKey.escape);
  await waitFor(tester, find.text(l.desktopPickCredential));
  expect(selected(), isNull);

  // Ctrl+B copies the username of the one open, even from the search.
  await escribir(tester, searchField(), 'Banco');
  await _eventually(
    tester,
    () => container.read(vaultShownProvider).length == 1,
    'search narrowed to Banco',
  );
  await _press(tester, LogicalKeyboardKey.arrowDown);
  final banco = selected();
  expect(userOf(banco), isNotEmpty);
  await Clipboard.setData(const ClipboardData(text: '-'));
  await _press(tester, LogicalKeyboardKey.keyB, ctrl: true);
  await _expectClipboard(tester, (v) => v == userOf(banco));

  // With text selected in the field, Ctrl+C copies that text, not the secret.
  await _press(tester, LogicalKeyboardKey.keyF, ctrl: true);
  final query = search.widget.controller;
  query.selection = TextSelection(
    baseOffset: 0,
    extentOffset: query.text.length,
  );
  await tester.pump();
  await _press(tester, LogicalKeyboardKey.keyC, ctrl: true);
  await _expectClipboard(tester, (v) => v == 'Banco', sensitive: false);
  await _tapTarget(tester, find.byTooltip(l.commonClear));

  // Ctrl+/: every shortcut with its keys.
  await _press(tester, LogicalKeyboardKey.slash, ctrl: true);
  final sheet = find.byType(PaperSheet);
  await waitFor(tester, find.text(l.shortcutsSheetTitle));
  expect(
    find.descendant(of: sheet, matching: find.text(l.shortcutCopyPassword)),
    findsOneWidget,
  );
  expect(
    find.descendant(of: sheet, matching: find.text('Ctrl + C')),
    findsOneWidget,
  );
  await tester.binding.handlePopRoute();
  await _waitGone(tester, sheet);

  // Ctrl+K: Ctrl+B copies from the highlighted one without opening it...
  final panel = find.byType(CommandPanel);
  Finder panelField() =>
      find.descendant(of: panel, matching: find.byType(TextField));
  await _press(tester, LogicalKeyboardKey.keyK, ctrl: true);
  await waitFor(tester, panel);
  await escribir(tester, panelField(), 'Banco');
  await waitFor(
    tester,
    find.descendant(of: panel, matching: find.text(l.shortcutCopyUsername)),
  );
  await Clipboard.setData(const ClipboardData(text: '-'));
  await _press(tester, LogicalKeyboardKey.keyB, ctrl: true);
  await _waitGone(tester, panel);
  await _expectClipboard(tester, (v) => v == userOf(banco));
  expect(selected(), banco, reason: 'copying does not open another');

  // ... and Enter opens it.
  await _press(tester, LogicalKeyboardKey.keyK, ctrl: true);
  await waitFor(tester, panel);
  await escribir(tester, panelField(), 'GitHub');
  await tester.pump(const Duration(milliseconds: 300));
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await _waitGone(tester, panel);
  expect(selected(), 'e2e-github');
  await waitFor(
    tester,
    find.descendant(
      of: find.byType(CredentialDetailScreen),
      matching: find.text('GitHub'),
    ),
  );

  // Quick-Fill (Ctrl+Shift+L from any app): the same palette, already typing.
  GoRouter.of(tester.element(find.byType(VaultList))).go(AppRoutes.quickFill);
  await waitFor(tester, find.byType(QuickFillScreen));
  await escribir(tester, panelField(), 'Banco');
  await waitFor(
    tester,
    find.descendant(of: panel, matching: find.text(l.shortcutCopyUsername)),
  );
  await Clipboard.setData(const ClipboardData(text: '-'));
  await _press(tester, LogicalKeyboardKey.keyB, ctrl: true);
  await _expectClipboard(tester, (v) => v == userOf(banco));
  await _press(tester, LogicalKeyboardKey.escape);
  await waitFor(tester, find.byType(VaultList).hitTestable());
  await _waitGone(tester, find.byType(QuickFillScreen));

  // Folded: only icons; it is remembered, and it still takes you places.
  await _tapTarget(tester, find.byTooltip(l.desktopSidebarFold));
  await waitFor(tester, find.byTooltip(l.desktopSidebarUnfold));
  expect(nav(l.navSecurity), findsNothing);
  await _eventually(
    tester,
    () =>
        container.read(settingsNotifierProvider).value!.desktopSidebarCollapsed,
    'folded is saved',
  );
  await _tapTarget(
    tester,
    find.byWidgetPredicate(
      (w) => w is Tooltip && (w.message ?? '').startsWith(l.navSecurity),
    ),
  );
  await waitFor(tester, find.byType(SecurityView));
  await _tapTarget(tester, find.byTooltip(l.desktopSidebarUnfold));
  await waitFor(tester, nav(l.navSecurity));
  await _eventually(
    tester,
    () => !container
        .read(settingsNotifierProvider)
        .value!
        .desktopSidebarCollapsed,
    'unfolded is saved',
  );

  // Lock sits at the bottom, plain (nothing is lost).
  await _tapTarget(tester, nav(l.homeLockTooltip));
  await waitFor(tester, find.byType(UnlockScreen));
}

/// A key as a person presses it, with Ctrl when asked.
Future<void> _press(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool ctrl = false,
}) async {
  await reanudarSiFuera(tester);
  if (ctrl) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(key);
  if (ctrl) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump(const Duration(milliseconds: 300));
}

/// Taps the last round and checks its sheet lists [name]; then closes it.
Future<void> _openHistory(
  WidgetTester tester,
  AppLocalizations l,
  String name,
) async {
  final row = find.descendant(
    of: find.byType(SyncScreen),
    matching: find.widgetWithText(CredentialRow, l.syncCountAdded(1)),
  );
  await _scrollSync(tester, row);
  await _tapTarget(tester, row);
  await waitFor(tester, find.text(l.syncHistoryTitle));
  final sheet = find.byType(PaperSheet);
  expect(find.descendant(of: sheet, matching: find.text(name)), findsOneWidget);
  expect(
    find.descendant(of: sheet, matching: find.text(l.syncActionAdded)),
    findsOneWidget,
  );
  Navigator.of(tester.element(sheet)).pop();
  await _waitGone(tester, sheet);
}

/// Scrolls the sync screen until [finder] is built (a phone shows its top).
Future<void> _scrollSync(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find
          .descendant(
            of: find.byType(SyncScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
  }
  await tester.ensureVisible(finder.first);
  await tester.pump(const Duration(milliseconds: 100));
}

/// Scrolls the Security list until [finder] is built (the list is lazy and a
/// phone screen shows only its top).
Future<void> _scrollInView(
  WidgetTester tester,
  Finder finder, {
  bool up = false,
}) async {
  final list = find
      .descendant(
        of: find.byType(SecurityView),
        matching: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      )
      .first;
  await tester.scrollUntilVisible(
    finder,
    up ? -200 : 200,
    scrollable: list,
    duration: const Duration(milliseconds: 100),
  );
}

/// Waits for the row [title] in the vault list, scrolling it down when it is
/// not built yet: the manual order puts a new row last, and on a small phone
/// screen it is below the fold, so the lazy list has not built it.
Future<void> _waitInList(WidgetTester tester, String title) async {
  final row = find.descendant(
    of: find.byType(VaultList),
    matching: find.text(title),
  );
  final list = find.descendant(
    of: find.byType(VaultList),
    matching: find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    ),
  );
  final end = DateTime.now().add(const Duration(seconds: 25));
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (row.evaluate().isNotEmpty) {
      await tester.ensureVisible(row.first);
      await tester.pump(const Duration(milliseconds: 100));
      return;
    }
    if (list.evaluate().isEmpty) continue;
    // The last one: the header above it also scrolls when it does not fit (PAN-12).
    final position = tester.state<ScrollableState>(list.last).position;
    // Down a step; from the bottom, back to the top (the row may be loading).
    position.jumpTo(
      position.pixels >= position.maxScrollExtent
          ? position.minScrollExtent
          : (position.pixels + 300).clamp(
              position.minScrollExtent,
              position.maxScrollExtent,
            ),
    );
  }
  await waitFor(tester, row, timeout: const Duration(seconds: 1));
}

/// Pumps until [ok] holds (a save lands asynchronously).
Future<void> _eventually(
  WidgetTester tester,
  bool Function() ok,
  String what,
) async {
  final end = DateTime.now().add(const Duration(seconds: 10));
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (ok()) return;
  }
  fail('Never happened: $what');
}

/// "New" is the floating button on mobile and the "+" of the list on desktop.
Future<void> _openNewForm(WidgetTester tester, AppLocalizations l) async {
  final fab = find.text(l.homeFabNew);
  await _tapTarget(
    tester,
    fab.evaluate().isNotEmpty
        ? fab
        : find.byTooltip(l.desktopNewCredentialTooltip),
  );
  await waitFor(tester, find.byType(CredentialFormScreen));
}

/// On mobile the detail is a pushed route: go back to the list. On desktop the
/// list never leaves the screen.
Future<void> _backToVault(WidgetTester tester) async {
  if (find.byType(VaultList).hitTestable().evaluate().isEmpty) {
    await tester.pageBack();
  }
  await waitFor(tester, find.byType(VaultList).hitTestable());
}

/// Closes the soft keyboard and any snackbar (a copy leaves one at the bottom
/// that can cover a button on a phone), then taps the first match (scrolled
/// into view).
Future<void> _tapTarget(WidgetTester tester, Finder finder) async {
  FocusManager.instance.primaryFocus?.unfocus();
  for (final m in tester.stateList<ScaffoldMessengerState>(
    find.byType(ScaffoldMessenger),
  )) {
    // clearSnackBars lets the current one slide out (it can still cover the
    // save bar); remove it at once.
    m
      ..clearSnackBars()
      ..removeCurrentSnackBar();
  }
  await tester.pump(const Duration(milliseconds: 300));
  await tapVisible(tester, finder.first);
  await tester.pump(const Duration(milliseconds: 300));
}

/// Pumps until [finder] matches nothing (the list refilters asynchronously).
Future<void> _waitGone(WidgetTester tester, Finder finder) async {
  final end = DateTime.now().add(const Duration(seconds: 10));
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isEmpty) return;
  }
  fail('Still visible after 10 s: $finder');
}

/// Polls the system clipboard: the copy runs async (and on Android through the
/// platform channel). Zero-Print: never prints what it read.
Future<void> _expectClipboard(
  WidgetTester tester,
  bool Function(String) ok, {
  bool sensitive = true,
}) async {
  final end = DateTime.now().add(const Duration(seconds: 10));
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 200));
    final v = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (v != null && ok(v)) {
      // SEC-011: lo que copia la app va marcado como sensible (Android 13+ sin vista previa,
      // Windows fuera del historial de Win+V y de su nube); el texto de un campo, no.
      expect(await SensitiveClipboard.isSensitive(), sensitive,
          reason: sensitive
              ? 'lo copiado no va marcado como sensible'
              : 'el texto de un campo no es un secreto');
      return;
    }
  }
  fail('The clipboard never got the expected value');
}

/// Types [text] in the field labelled [label] and presses the keyboard's Done
/// key while it still has focus, as a person does. Submitting from the field
/// avoids the real Android IME pushing its stale text back when the field
/// loses focus.
Future<void> _typeAndSubmit(
  WidgetTester tester,
  String label,
  String text,
) async {
  await _type(tester, label, text);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pump(const Duration(milliseconds: 200));
}

/// Types [text] into the field [label] and checks it landed (CAL-6: waits for
/// its screen, forces the keyboard and retries; see `escribir`).
Future<void> _type(WidgetTester tester, String label, String text) =>
    enterByLabel(tester, label, text);

/// Closes the soft keyboard (it can cover the button on Android) and taps the
/// button that shows [label].
Future<void> _tapButton(WidgetTester tester, String label) async {
  FocusManager.instance.primaryFocus?.unfocus();
  // The keyboard closing moves the layout: tap once it is gone (a slow emulator takes more than 400 ms).
  final end = DateTime.now().add(const Duration(seconds: 3));
  do {
    await tester.pump(const Duration(milliseconds: 100));
  } while (tester.view.viewInsets.bottom > 0 && DateTime.now().isBefore(end));
  await tester.pump(const Duration(milliseconds: 300));
  await tapVisible(tester, find.text(label).last);
}
