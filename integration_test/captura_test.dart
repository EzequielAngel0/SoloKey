import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:solokey/app/capture_guard.dart';

/// SEC-018: en Windows la ventana sale de las capturas mientras haya un secreto a la vista.
///
/// Prueba el canal nativo (`windows/runner/secure_window.cpp`) en la ventana real del runner: con un
/// [CaptureGuard.hold] la afinidad de la ventana deja de ser `WDA_NONE`, y vuelve a serlo solo cuando
/// se suelta el último. No toca la bóveda. En Android no hay nada que probar (`FLAG_SECURE`).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('la ventana sale de las capturas mientras haya un secreto a la vista',
      (tester) async {
    await tester.pumpWidget(const Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: Text('SEC-018')),
    ));

    Future<bool> excluded() async {
      // El canal es asíncrono: se da un respiro a la llamada de hold y release.
      await tester.pump(const Duration(milliseconds: 100));
      return CaptureGuard.isExcluded();
    }

    expect(await excluded(), isFalse, reason: 'al arrancar la ventana se puede capturar');

    CaptureGuard.hold();
    CaptureGuard.hold(); // dos secretos a la vista
    expect(await excluded(), isTrue, reason: 'con un secreto a la vista sale de las capturas');

    CaptureGuard.release();
    expect(await excluded(), isTrue, reason: 'aún queda un secreto a la vista');

    CaptureGuard.release();
    expect(await excluded(), isFalse, reason: 'sin secretos a la vista se vuelve a capturar');

    CaptureGuard.release(); // de más: no deja el contador en negativo
    expect(CaptureGuard.holds, 0);
  }, skip: !Platform.isWindows);
}
