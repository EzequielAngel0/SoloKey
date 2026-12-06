import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:solokey/core/infrastructure/security/system_biometric_key.dart';

/// SEC-010: la llave del sistema que exige la biometria, con el canal nativo real (Keystore con autenticacion en
/// Android, Windows Hello en Windows). Sella 32 bytes, los abre tras la biometria y, ya borrada la llave, el sobre
/// no abre.
///
/// Necesita un dedo: solo corre con `--dart-define=SOLOKEY_SYSTEM_KEY=1`. En Android, el emulador con una huella
/// registrada y `adb emu finger touch 1` mientras corre; en Windows, alguien que confirme Windows Hello dos veces.
/// No toca la boveda (credencial "SoloKey e2e").
const _withFinger = String.fromEnvironment('SOLOKEY_SYSTEM_KEY') == '1';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('la llave del sistema sella y abre con la biometria', (tester) async {
    await tester.pumpWidget(const Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: Text('SEC-010')),
    ));
    const name = 'SoloKey e2e';
    final data = Uint8List.fromList(List.generate(32, (i) => i * 7 + 1));

    final blob = await SystemBiometricKey.seal(data, name: name, subtitle: 'SEC-010: sellar');
    expect(blob.length, greaterThan(data.length), reason: 'el sobre lleva iv y tag');
    expect(_contains(blob, data), isFalse, reason: 'el sobre no lleva los datos en claro');

    final opened = await SystemBiometricKey.open(blob, name: name, subtitle: 'SEC-010: abrir');
    expect(opened, data, reason: 'tras la biometria salen los mismos 32 bytes');
    expect(() => opened.fillRange(0, opened.length, 0), returnsNormally,
        reason: 'quien la recibe la pone a cero: no puede ser una vista sin permiso de escritura');

    await SystemBiometricKey.delete(name: name);
    await expectLater(
      SystemBiometricKey.open(blob, name: name, subtitle: 'SEC-010: ya borrada'),
      throwsA(isA<SystemKeyException>()
          .having((e) => e.error, 'error', SystemKeyError.invalidated)),
      reason: 'sin la llave del sistema el sobre no abre',
    );
  }, skip: !_withFinger || !SystemBiometricKey.supported);
}

bool _contains(Uint8List hay, Uint8List needle) {
  for (var i = 0; i + needle.length <= hay.length; i++) {
    var ok = true;
    for (var j = 0; j < needle.length && ok; j++) {
      ok = hay[i + j] == needle[j];
    }
    if (ok) return true;
  }
  return false;
}
