import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Qué pasó al pedir la llave del sistema.
enum SystemKeyError {
  /// La persona canceló el aviso.
  cancelled,

  /// La llave ya no existe o no sirve (huella nueva, bloqueo quitado, Hello reiniciado): hay que volver a
  /// activar la biometría con la maestra.
  invalidated,

  /// El equipo no tiene biometría (ni Windows Hello) configurada.
  unavailable,

  /// Cualquier otro fallo del sistema o un sobre que no abre.
  failed,
}

class SystemKeyException implements Exception {
  const SystemKeyException(this.error);
  final SystemKeyError error;
  @override
  String toString() => 'SystemKeyException($error)';
}

/// SEC-010: la llave del sistema que exige la biometría.
///
/// - Android: llave AES-256 del Keystore que solo se usa dentro del aviso de biometría
///   (`BiometricKeyHandler.kt`); se invalida con una huella nueva.
/// - Windows: Windows Hello firma un reto y de la firma sale la llave (`windows/runner/biometric_key.cpp`).
///
/// [seal] cifra unos bytes (los 32 con los que el núcleo envuelve la clave de la bóveda) y devuelve un sobre
/// que no es secreto por sí solo; [open] lo abre tras la biometría. Lo nativo no guarda nada: el sobre lo
/// guarda quien llama (`BiometricKeyStore`, al lado). Quien recibe los bytes los pone a cero al terminar.
abstract final class SystemBiometricKey {
  static const _channel = MethodChannel('com.solokey/biometric_key');

  static bool get supported => !kIsWeb && (Platform.isAndroid || Platform.isWindows);

  /// Sella [data] con una llave nueva (reemplaza la anterior). [name] separa la credencial de Windows Hello
  /// de cada app instalada (la publicada y "SoloKey develop"). Lanza [SystemKeyException].
  static Future<Uint8List> seal(
    Uint8List data, {
    String name = 'SoloKey',
    String title = 'SoloKey',
    String subtitle = '',
  }) async {
    final blob = await _call<Uint8List>('seal', {
      'data': data,
      'name': name,
      'title': title,
      'subtitle': subtitle,
    });
    if (blob == null) throw const SystemKeyException(SystemKeyError.cancelled);
    return blob;
  }

  /// Abre [blob] tras la biometría. Lanza [SystemKeyException] (también si la persona cancela).
  static Future<Uint8List> open(
    Uint8List blob, {
    String name = 'SoloKey',
    String title = 'SoloKey',
    String subtitle = '',
  }) async {
    final data = await _call<Uint8List>('open', {
      'blob': blob,
      'name': name,
      'title': title,
      'subtitle': subtitle,
    });
    if (data == null) throw const SystemKeyException(SystemKeyError.cancelled);
    // El canal entrega una vista que no se puede modificar: quien la recibe la pone a cero al terminar y con la
    // vista lanzaba UnsupportedError DESPUES de abrir la boveda (el desbloqueo se veia como fallido).
    return Uint8List.fromList(data);
  }

  /// Borra la llave (apagar la biometría o borrar la bóveda). Nunca lanza.
  static Future<void> delete({String name = 'SoloKey'}) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('delete', {'name': name});
    } catch (_) {
      // Sin llave que borrar.
    }
  }

  static Future<T?> _call<T>(String method, Map<String, Object> args) async {
    if (!supported) throw const SystemKeyException(SystemKeyError.unavailable);
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw SystemKeyException(switch (e.code) {
        'INVALIDATED' => SystemKeyError.invalidated,
        'UNAVAILABLE' => SystemKeyError.unavailable,
        _ => SystemKeyError.failed,
      });
    } on MissingPluginException {
      throw const SystemKeyException(SystemKeyError.unavailable);
    }
  }
}
