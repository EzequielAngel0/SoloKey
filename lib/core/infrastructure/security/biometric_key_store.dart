import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:injectable/injectable.dart';

/// Guarda la llave de 32 bytes que abre la envoltura biometrica de la boveda (SEC-010). La DEK no pasa por Dart
/// (SEC-013): el nucleo la envuelve con esta llave (`VaultStore.wrapKey`) y la envoltura va aparte, en
/// `bio_wrapped`.
///
/// Contrato con el carril D: [protect] al activar la biometria, [unprotect] al desbloquear (muestra el aviso del
/// sistema; null si se cancela o no hay llave) y [clear] al apagarla o borrar la boveda. Quien llama pone a cero
/// la llave tras usarla.
///
/// PROVISIONAL hasta que D la cambie por la llave del sistema que exige la biometria (Keystore en Android, Windows
/// Hello): hoy va en el almacen seguro, como iba la DEK en la v1.
@lazySingleton
class BiometricKeyStore {
  BiometricKeyStore(this._storage);

  final FlutterSecureStorage _storage;

  static const String _kKey = 'bio_wrap_key';

  Future<void> protect(Uint8List key) =>
      _storage.write(key: _kKey, value: base64Encode(key));

  Future<Uint8List?> unprotect() async {
    final b64 = await _storage.read(key: _kKey);
    if (b64 == null || b64.isEmpty) return null;
    return base64Decode(b64);
  }

  Future<void> clear() => _storage.delete(key: _kKey);
}
