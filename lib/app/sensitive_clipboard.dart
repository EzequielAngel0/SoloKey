import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// SEC-011: copiar un secreto marcándolo como sensible.
///
/// - Android 13+: `EXTRA_IS_SENSITIVE` (sin vista previa del texto al copiar).
/// - Windows: fuera del historial del portapapeles (Win+V) y de su sync en la nube.
///
/// Canal nativo `com.solokey/clipboard` (`SensitiveClipboardHandler.kt`, `windows/runner/secure_window.cpp`).
/// En otra plataforma, o si el canal falla, copia normal: copiar nunca deja de funcionar.
abstract final class SensitiveClipboard {
  static const _channel = MethodChannel('com.solokey/clipboard');

  static bool get _native => !kIsWeb && (Platform.isAndroid || Platform.isWindows);

  /// Copia [text]. Devuelve true si quedó marcado como sensible.
  static Future<bool> copy(String text) async {
    if (_native) {
      try {
        return await _channel.invokeMethod<bool>('copySensitive', {'text': text}) ?? false;
      } catch (_) {
        // Sin canal (pruebas en el host) o el sistema no dejó abrir el portapapeles: copia normal.
      }
    }
    await Clipboard.setData(ClipboardData(text: text));
    return false;
  }

  /// true si lo que hay ahora en el portapapeles lleva la marca de sensible (para las E2E; no lee el texto).
  static Future<bool> isSensitive() async {
    if (!_native) return false;
    try {
      return await _channel.invokeMethod<bool>('isSensitive') ?? false;
    } catch (_) {
      return false;
    }
  }
}
