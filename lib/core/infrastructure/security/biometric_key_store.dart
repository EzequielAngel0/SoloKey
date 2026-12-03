import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:injectable/injectable.dart';

import '../../../l10n/load_app_l10n.dart';
import '../vault/data_location.dart';
import 'system_biometric_key.dart';
import '../../../app/develop_build.dart';

/// Guarda la llave de 32 bytes que abre la envoltura biometrica de la boveda (SEC-010). La DEK no pasa por Dart
/// (SEC-013): el nucleo la envuelve con esta llave (`VaultStore.wrapKey`) y la envoltura va aparte, en
/// `bio_wrapped`.
///
/// La llave va sellada por la llave del sistema que exige la biometria ([SystemBiometricKey]: Keystore con
/// autenticacion en Android, Windows Hello en Windows); en el almacen seguro solo queda el sobre, que sin la huella
/// (o el PIN de Hello) no abre.
///
/// Contrato con A: [protect] al activar la biometria (pide la biometria; lanza [SystemKeyException] si se cancela o
/// el equipo no la tiene), [unprotect] al desbloquear (pide la biometria; null si se cancela, si no hay llave o si
/// el sistema la invalido: en ese caso se borra sola y el siguiente desbloqueo con la maestra la vuelve a sellar),
/// [hasKey] para no sellar de nuevo en cada desbloqueo y [clear] al apagarla o borrar la boveda. Quien llama pone a
/// cero la llave tras usarla.
///
/// Con datos aislados (E2E, nunca en release) va en el almacen seguro como antes, sin dedo, salvo
/// `--dart-define=SOLOKEY_SYSTEM_KEY=1` (`integration_test/llave_sistema_test.dart`).
@lazySingleton
class BiometricKeyStore {
  BiometricKeyStore(this._storage);

  final FlutterSecureStorage _storage;

  /// Sobre de la llave del sistema (base64).
  static const String _kSealed = 'bio_sealed_key';

  /// La llave en claro en el almacen seguro: solo con datos aislados, y para borrar la de builds anteriores.
  static const String _kPlain = 'bio_wrap_key';

  static const bool _forceSystem = String.fromEnvironment('SOLOKEY_SYSTEM_KEY') == '1';

  static bool get _useSystem =>
      SystemBiometricKey.supported && (!isIsolatedDataDir || _forceSystem);

  /// Nombre de la credencial de Windows Hello: las E2E y "SoloKey develop" (PLA-19) no tocan la de la app instalada
  /// (sellar la reemplaza).
  static String get _name => isIsolatedDataDir ? 'SoloKey e2e' : kAppName;

  Future<void> protect(Uint8List key) async {
    if (!_useSystem) {
      await _storage.write(key: _kPlain, value: base64Encode(key));
      return;
    }
    final l10n = await loadAppL10n();
    final sealed = await SystemBiometricKey.seal(
      key,
      name: _name,
      title: 'SoloKey',
      subtitle: l10n.settingsBiometricLabel,
    );
    await _storage.write(key: _kSealed, value: base64Encode(sealed));
    await _storage.delete(key: _kPlain);
  }

  Future<Uint8List?> unprotect() async {
    if (!_useSystem) {
      final b64 = await _storage.read(key: _kPlain);
      if (b64 == null || b64.isEmpty) return null;
      return base64Decode(b64);
    }
    final b64 = await _storage.read(key: _kSealed);
    if (b64 == null || b64.isEmpty) return null;
    final l10n = await loadAppL10n();
    try {
      return await SystemBiometricKey.open(
        base64Decode(b64),
        name: _name,
        title: 'SoloKey',
        subtitle: l10n.unlockBiometricReason,
      );
    } on SystemKeyException catch (e) {
      // Huella nueva, bloqueo quitado o Hello reiniciado: la llave ya no sirve; se vuelve a sellar con la maestra.
      if (e.error == SystemKeyError.invalidated) await clear();
      return null;
    }
  }

  Future<bool> hasKey() async {
    final b64 = await _storage.read(key: _useSystem ? _kSealed : _kPlain);
    return b64 != null && b64.isNotEmpty;
  }

  Future<void> clear() async {
    await _storage.delete(key: _kSealed);
    await _storage.delete(key: _kPlain);
    await SystemBiometricKey.delete(name: _name);
  }
}
