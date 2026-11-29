import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:solokey/features/vault_access/application/vault_state_provider.dart';
import 'package:solokey/features/vault_access/presentation/recovery_screen.dart';
import 'package:solokey/features/vault_access/presentation/setup_screen.dart';
import 'package:solokey/features/vault_access/presentation/unlock_screen.dart';
import 'package:solokey/l10n/app_localizations.dart';
import 'package:solokey/shared/widgets/kit/notice.dart';

import 'package:solokey/main.dart' as app;

import 'support/e2e_helpers.dart';

/// CAL-1: las pantallas de la v2 con la letra del sistema al 200 %, en claro y oscuro y en español e inglés,
/// con lo largo que pueden mostrar (errores, avisos, el codigo de recuperacion), sin desbordes.
///
/// Hoy cubre el acceso (PAN-1): primer uso en sus tres pasos, desbloqueo y recuperacion en sus dos pasos.
/// Cada PAN nueva suma aqui su recorrido con [RevisionLetraYTemas.revisar] (o en su propia E2E con el mismo
/// ayudante). Las pantallas de la v1 por las que pasa (la boveda) se saltan con `descartar()` hasta su PAN.
///
/// Borra la carpeta de datos AISLADA (NUC-6): solo corre con `E2E_ALLOW_WIPE=1` y `SOLOKEY_DATA_DIR`.
/// Zero-Print: no se registra ningun secreto.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Larga a proposito (dato largo en el campo) y cumple las reglas de la maestra.
  const maestra = 'Una-contrasena-maestra-larga#2026-para-letra-grande';

  testWidgets('acceso al 200 % en claro y oscuro, es y en, sin desbordes', (tester) async {
    await resetVault();
    RevisionLetraYTemas.prepararAntesDeArrancar(tester);

    final delTest = FlutterError.onError;
    app.main(const <String>[]); // sin await (en escritorio main espera a la ventana)
    final rev = RevisionLetraYTemas.instalar(delTest);

    // --- Primer uso, paso 1: maestra (con el error de confirmacion a la vista) ---
    await waitFor(tester, find.byType(SetupScreen));
    var l = AppLocalizations.of(tester.element(find.byType(SetupScreen)));
    await rev.revisar(tester, 'Primer uso, paso 1');

    await enterByLabel(tester, l.unlockMasterPasswordHint, maestra);
    await enterByLabel(tester, l.setupConfirmLabel, '${maestra}x');
    await _tocar(tester, l.setupCreateButton);
    await waitFor(tester, find.text(l.setupPasswordsMismatch));
    await rev.revisar(tester, 'Primer uso, paso 1 con error');

    await enterByLabel(tester, l.setupConfirmLabel, maestra);
    await _tocar(tester, l.setupCreateButton);

    // --- Paso 2: el codigo de recuperacion y el grupo mal escrito ---
    await waitFor(tester, find.text(l.setupStepSaveCode),
        timeout: const Duration(seconds: 60)); // Argon2id en un emulador lento
    final codigo = tester.widget<SelectableText>(find.byType(SelectableText)).data!;
    final grupos = codigo.split('-');
    await rev.revisar(tester, 'Primer uso, paso 2');

    final pedido = List.generate(grupos.length, (i) => i + 1).firstWhere(
          (n) => fieldByLabel(l.setupCodeConfirmLabel(n)).evaluate().isNotEmpty,
        );
    final campoGrupo = l.setupCodeConfirmLabel(pedido);
    await _escribirYEnviar(tester, campoGrupo, 'NOPE');
    await waitFor(tester, find.text(l.setupCodeConfirmWrong(pedido)));
    await rev.revisar(tester, 'Primer uso, paso 2 con error');
    await _escribirYEnviar(tester, campoGrupo, grupos[pedido - 1]);

    // --- Paso 3: importar (opcional) ---
    await waitFor(tester, find.text(l.setupStepImport));
    await rev.revisar(tester, 'Primer uso, paso 3');
    await _tocar(tester, l.setupImportDone);

    // La boveda es de la v1 hasta PAN-2: lo que desborde ahi no cuenta todavia.
    await waitFor(tester, find.byIcon(Icons.add_rounded));
    rev.descartar();

    // --- Desbloqueo, con la maestra mal escrita ---
    ProviderScope.containerOf(tester.element(find.byIcon(Icons.add_rounded).first))
        .read(vaultNotifierProvider.notifier)
        .lock();
    await waitFor(tester, find.byType(UnlockScreen));
    l = AppLocalizations.of(tester.element(find.byType(UnlockScreen)));
    await rev.revisar(tester, 'Desbloqueo');

    await enterByLabel(tester, l.unlockMasterPasswordHint, '${maestra}x');
    await _tocar(tester, l.unlockButton);
    await waitFor(tester, find.byType(Notice), timeout: const Duration(seconds: 60));
    await rev.revisar(tester, 'Desbloqueo con error');

    // --- Recuperacion: codigo mal, codigo bien, paso 2 con la confirmacion distinta ---
    await _tocar(tester, l.unlockForgotPassword);
    await waitFor(tester, find.byType(RecoveryScreen));
    await rev.revisar(tester, 'Recuperacion, paso 1');

    await enterByLabel(tester, l.recoveryCodeTitle, 'AAAA-BBBB-CCCC');
    await _tocar(tester, l.recoveryVerifyButton);
    await waitForAny(tester, [find.text(l.recoveryWrongCode), find.text(l.recoveryEnterCode)]);
    await rev.revisar(tester, 'Recuperacion, paso 1 con error');

    await enterByLabel(tester, l.recoveryCodeTitle, codigo);
    await _tocar(tester, l.recoveryVerifyButton);
    await waitFor(tester, find.text(l.recoveryCodeVerified), timeout: const Duration(seconds: 60));
    await rev.revisar(tester, 'Recuperacion, paso 2');

    await enterByLabel(tester, l.recoveryNewPasswordLabel, maestra);
    await enterByLabel(tester, l.setupConfirmLabel, '${maestra}x');
    await _tocar(tester, l.recoveryResetButton);
    await waitFor(tester, find.text(l.setupPasswordsMismatch));
    await rev.revisar(tester, 'Recuperacion, paso 2 con error');

    // Sin cambiar la maestra: de vuelta al desbloqueo, y se entra con la de siempre.
    GoRouter.of(tester.element(find.byType(RecoveryScreen))).pop();
    await waitFor(tester, find.byType(UnlockScreen));
    await enterByLabel(tester, l.unlockMasterPasswordHint, maestra);
    await _tocar(tester, l.unlockButton);
    await waitFor(tester, find.byIcon(Icons.add_rounded), timeout: const Duration(seconds: 60));
  },
      // Solo con datos aislados y el permiso explicito de borrar.
      skip: !e2eCanWipe);
}

/// Escribe en el campo y pulsa "Listo" del teclado con el foco puesto, como una persona (en Android el IME
/// real devuelve su texto viejo si el campo pierde el foco antes).
Future<void> _escribirYEnviar(WidgetTester tester, String label, String texto) async {
  await enterByLabel(tester, label, texto);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pump(const Duration(milliseconds: 200));
}

/// Cierra el teclado (en Android tapa el boton) y toca el boton con ese texto.
Future<void> _tocar(WidgetTester tester, String texto) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump(const Duration(milliseconds: 400));
  await tapVisible(tester, find.text(texto).last);
}
