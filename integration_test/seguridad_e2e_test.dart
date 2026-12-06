import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solokey/features/credentials/application/credentials_provider.dart';
import 'package:solokey/features/credentials/domain/entities/credential.dart';
import 'package:solokey/features/credentials/presentation/vault/vault_list.dart';
import 'package:solokey/features/settings/domain/entities/app_security_settings.dart';
import 'package:solokey/features/settings/presentation/settings_screen.dart';
import 'package:solokey/features/vault_access/application/vault_state_provider.dart';
import 'package:solokey/features/vault_access/presentation/setup_screen.dart';
import 'package:solokey/features/vault_access/presentation/unlock_screen.dart';
import 'package:solokey/l10n/app_localizations.dart';
import 'package:solokey/main.dart' as app;

import 'support/e2e_helpers.dart';
import 'support/secretos_e2e.dart';

/// CAL-8: lo que protege sin que se vea. Lo copiado se borra al bloquear y a los N segundos, y el bloqueo por
/// inactividad bloquea de verdad (y borra lo copiado). Con los minimos que deja la app: 10 s y 1 minuto, en
/// tiempo real (la prueba tarda unos dos minutos). Lo copiado es el usuario de una fila: pasa por el mismo
/// `ClipboardService.copySecure` que la contrasena, sin pedir la huella. Zero-Print: nunca imprime lo leido.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'portapapeles que se borra y bloqueo por inactividad',
    (tester) async {
      await resetVault();
      final delTest = FlutterError.onError;
      app.main(const <String>[]); // sin await: en escritorio espera a la ventana
      await waitFor(tester, find.byType(SetupScreen));
      FlutterError.onError = delTest;
      final l = AppLocalizations.of(tester.element(find.byType(SetupScreen)));
      await _crearBoveda(tester, l);

      final c = ProviderScope.containerOf(tester.element(find.byType(VaultList)));
      final ahora = DateTime.now();
      await c.read(credentialsNotifierProvider.notifier).save(
            Credential(
              id: 'seg-banco',
              type: CredentialType.password,
              title: 'Banco',
              username: _usuario,
              password: claveAntigua,
              createdAt: ahora,
              updatedAt: ahora,
            ),
          );
      await waitFor(tester, find.text('Banco'));

      Future<void> ajustar({required int segundos, required int minutos}) async {
        final s = c.read(settingsNotifierProvider).value ?? const AppSecuritySettings();
        await c
            .read(settingsNotifierProvider.notifier)
            .save(s.copyWith(clearClipboardSeconds: segundos, autoLockMinutes: minutos));
        await tester.pump(const Duration(milliseconds: 300));
      }

      // 1) Al bloquear a mano se borra en el acto, aunque falten 120 s.
      await ajustar(segundos: 120, minutos: 60);
      await _copiarUsuario(tester, l);
      c.read(vaultNotifierProvider.notifier).lock();
      await waitFor(tester, find.byType(UnlockScreen));
      await _esperarVacio(tester, const Duration(seconds: 3), 'al bloquear a mano');
      await _desbloquear(tester, l);

      // 2) A los N segundos, y no antes.
      await ajustar(segundos: 10, minutos: 60);
      await _copiarUsuario(tester, l);
      final copiado = DateTime.now();
      await _esperarVacio(tester, const Duration(seconds: 20), 'a los 10 s');
      final tardo = DateTime.now().difference(copiado);
      expect(tardo, greaterThanOrEqualTo(const Duration(seconds: 8)),
          reason: 'se borro a los ${tardo.inSeconds} s con el ajuste en 10');

      // 3) Sin tocar nada, el bloqueo por inactividad bloquea al minuto y borra lo copiado (aun con 120 s).
      await ajustar(segundos: 120, minutos: 1);
      await _copiarUsuario(tester, l); // el toque reinicia la cuenta
      final quieto = DateTime.now();
      await waitFor(tester, find.byType(UnlockScreen), timeout: const Duration(seconds: 90));
      final bloqueo = DateTime.now().difference(quieto);
      expect(bloqueo, greaterThanOrEqualTo(const Duration(seconds: 50)),
          reason: 'bloqueo a los ${bloqueo.inSeconds} s con el ajuste en 1 minuto');
      await _esperarVacio(tester, const Duration(seconds: 3), 'al bloquear por inactividad');
    },
    timeout: const Timeout(Duration(minutes: 6)),
    skip: !e2eCanWipe,
  );
}

const _usuario = 'ana.seguridad@example.com';

/// Primer uso en tres pasos, como `vault_e2e`.
Future<void> _crearBoveda(WidgetTester tester, AppLocalizations l) async {
  await enterByLabel(tester, l.unlockMasterPasswordHint, maestraSeguridad);
  await enterByLabel(tester, l.setupConfirmLabel, maestraSeguridad);
  await _tocar(tester, l.setupCreateButton);
  await waitFor(tester, find.text(l.setupStepSaveCode), timeout: const Duration(seconds: 60));
  final grupos = tester.widget<SelectableText>(find.byType(SelectableText)).data!.split('-');
  final pedido = List.generate(grupos.length, (i) => i + 1).firstWhere(
        (n) => fieldByLabel(l.setupCodeConfirmLabel(n)).evaluate().isNotEmpty,
      );
  await enterByLabel(tester, l.setupCodeConfirmLabel(pedido), grupos[pedido - 1]);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await waitFor(tester, find.text(l.setupStepImport));
  await _tocar(tester, l.setupImportDone);
  await waitFor(tester, find.byType(VaultList).hitTestable());
}

Future<void> _desbloquear(WidgetTester tester, AppLocalizations l) async {
  await enterByLabel(tester, l.unlockMasterPasswordHint, maestraSeguridad);
  await _tocar(tester, l.unlockButton);
  await waitFor(tester, find.byType(VaultList).hitTestable(), timeout: const Duration(seconds: 60));
}

/// Copia el usuario de la fila y espera a que llegue al portapapeles del sistema.
Future<void> _copiarUsuario(WidgetTester tester, AppLocalizations l) async {
  await tapVisible(tester, find.byTooltip(l.vaultCopyUser).first);
  final fin = DateTime.now().add(const Duration(seconds: 10));
  while (DateTime.now().isBefore(fin)) {
    await tester.pump(const Duration(milliseconds: 200));
    if ((await Clipboard.getData(Clipboard.kTextPlain))?.text == _usuario) return;
  }
  fail('Lo copiado no llego al portapapeles');
}

/// Hasta [plazo] a que el portapapeles quede vacio (en Windows la app escribe un espacio si el vacio no prende).
Future<void> _esperarVacio(WidgetTester tester, Duration plazo, String cuando) async {
  final fin = DateTime.now().add(plazo);
  while (DateTime.now().isBefore(fin)) {
    final v = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (v == null || v.trim().isEmpty) return;
    await tester.pump(const Duration(milliseconds: 200));
  }
  fail('El portapapeles sigue con lo copiado $cuando (plazo ${plazo.inSeconds} s)');
}

/// Cierra el teclado (en Android puede tapar el boton) y toca el boton que dice [texto].
Future<void> _tocar(WidgetTester tester, String texto) async {
  FocusManager.instance.primaryFocus?.unfocus();
  final fin = DateTime.now().add(const Duration(seconds: 3));
  do {
    await tester.pump(const Duration(milliseconds: 100));
  } while (tester.view.viewInsets.bottom > 0 && DateTime.now().isBefore(fin));
  await tester.pump(const Duration(milliseconds: 300));
  await tapVisible(tester, find.text(texto).last);
}
