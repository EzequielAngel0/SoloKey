import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:solokey/features/credentials/application/credentials_provider.dart';
import 'package:solokey/features/credentials/domain/entities/credential.dart';
import 'package:solokey/features/credentials/presentation/credential_detail_screen.dart';
import 'package:solokey/features/credentials/presentation/credential_form_screen.dart';
import 'package:solokey/features/credentials/presentation/vault/vault_list.dart';
import 'package:solokey/features/folders/application/folders_provider.dart';
import 'package:solokey/shared/widgets/kit/kit.dart';
import 'package:solokey/features/vault_access/application/vault_state_provider.dart';
import 'package:solokey/features/vault_access/presentation/setup_screen.dart';
import 'package:solokey/features/vault_access/presentation/unlock_screen.dart';
import 'package:solokey/l10n/app_localizations.dart';

import 'package:solokey/main.dart' as app;

import 'support/e2e_helpers.dart';

/// Happy-path E2E against the REAL stack (encrypted DB + Keystore/DPAPI).
/// PAN-1: first use in three steps (master password → confirm one group of the
/// recovery code → import, skipped), land in the vault, lock it, and unlock it
/// again with the master password field. PAN-2: the vault with real data
/// (search, type filter, folder path, hidden, the review notice, copy in one
/// tap and open the detail), on mobile and desktop alike.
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
  const masterPassword = 'TestVault#2026';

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
      expect(find.byType(SetupScreen), findsNothing);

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

      await _vaultFlow(tester, l);
    },
    // Never runs by accident: only on a disposable device with the opt-in.
    skip: !e2eCanWipe,
  );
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
      password: 'JBSWY3DPEHPK3PXP', // public RFC test seed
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
  await tester.enterText(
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

  // TOTP: the live code with its ring; copying it needs no biometrics.
  await _backToVault(tester);
  await _tapTarget(tester, inList(find.text('GitHub')));
  await waitFor(tester, inDetail(find.byType(TotpCode)));
  await _tapTarget(tester, inDetail(find.text(l.detailCopyCode)));
  await _expectClipboard(tester, (v) => RegExp(r'^\d{6}$').hasMatch(v));

  // SSH: the public key copies directly; the private one stays hidden.
  await creds.save(
    Credential(
      id: 'e2e-ssh',
      type: CredentialType.sshKey,
      title: 'Servidor',
      sshKeyMetadata: const SshKeyMetadata(
        privateKey: 'e2e-private-key',
        publicKey: 'ssh-ed25519 AAAAE2E e2e@solokey',
      ),
      createdAt: now,
      updatedAt: now,
    ),
  );
  await _backToVault(tester);
  await _tapTarget(tester, inList(find.text('Servidor')));
  await waitFor(tester, inDetail(find.text('ssh-ed25519 AAAAE2E e2e@solokey')));
  expect(inDetail(find.text('e2e-private-key')), findsNothing);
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

  // Create: starts on Password; "Generate" fills the field right away.
  await _openNewForm(tester, l);
  // In English the "Password" pill and field share a word: look for pills.
  Finder pill(String label) => inForm(find.widgetWithText(FilterPill, label));
  expect(pill(l.typePassword), findsOneWidget);
  expect(pill(l.typePasskey), findsNothing);
  await enterByLabel(tester, l.formTitleLabel, 'Correo');
  await enterByLabel(tester, l.formUserEmailLabel, 'yo@example.com');
  await _tapTarget(tester, inForm(find.text(l.formGenerate)));
  final generated = tester
      .widget<TextField>(fieldByLabel(l.fieldPassword))
      .controller!
      .text;
  expect(generated.length, 16, reason: 'default length, filled at once');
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
  expect(stored('Correo').password, generated);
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
  await enterByLabel(tester, l.formTitleLabel, 'Correo personal');
  await _tapTarget(tester, inForm(find.text(l.formSaveChanges)));
  // Saving an edit returns to the detail (a pushed route on the phone, the
  // right pane on desktop), then the list has the new name.
  await waitFor(
    tester,
    find.descendant(
      of: find.byType(CredentialDetailScreen),
      matching: find.text('Correo personal'),
    ),
  );
  await _backToVault(tester);
  await waitFor(tester, inList(find.text('Correo personal')));
  expect(stored('Correo personal').password, generated, reason: 'untouched');

  // Authenticator: pasting its link fills the key and the title.
  await _backToVault(tester);
  await _openNewForm(tester, l);
  await _tapTarget(tester, pill(l.typeTotp));
  await Clipboard.setData(
    const ClipboardData(
      text: 'otpauth://totp/Ejemplo:ana?secret=JBSWY3DPEHPK3PXP&issuer=Ejemplo',
    ),
  );
  await _tapTarget(tester, inForm(find.text(l.formPasteTotp)));
  await waitFor(tester, find.text(l.formPasteApplied));
  expect(
    tester.widget<TextField>(fieldByLabel(l.formTitleLabel)).controller!.text,
    'ana',
  );
  await _tapTarget(tester, inForm(find.text(l.formCreateCredential)));
  await waitFor(tester, inList(find.text('ana')));
  expect(stored('ana').type, CredentialType.totp);
  expect(stored('ana').password, 'JBSWY3DPEHPK3PXP');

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
  bool Function(String) ok,
) async {
  final end = DateTime.now().add(const Duration(seconds: 10));
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 200));
    final v = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (v != null && ok(v)) return;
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
  await enterByLabel(tester, label, text);
  expect(
    tester.widget<TextField>(fieldByLabel(label)).controller?.text,
    text,
    reason: 'the field "$label" does not hold what was typed',
  );
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pump(const Duration(milliseconds: 200));
}

/// Closes the soft keyboard (it can cover the button on Android) and taps the
/// button that shows [label].
Future<void> _tapButton(WidgetTester tester, String label) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump(const Duration(milliseconds: 400));
  await tapVisible(tester, find.text(label).last);
}
