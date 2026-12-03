import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// SEC-018: la ventana de Windows sale de las capturas mientras haya un secreto a la vista.
///
/// Cada pantalla que revela un secreto llama a [hold] al mostrarlo y a [release] al ocultarlo o al
/// cerrarse (`dispose`). Mientras quede al menos uno, `SetWindowDisplayAffinity` con
/// `WDA_EXCLUDEFROMCAPTURE`: la captura de pantalla, la grabación y compartir pantalla ven la ventana
/// vacía. Canal `com.solokey/security` de `windows/runner/secure_window.cpp`.
///
/// En Android no hace nada: `FLAG_SECURE` ya cubre toda la app (`AppLifecycleObserver`).
abstract final class CaptureGuard {
  static const _channel = MethodChannel('com.solokey/security');

  static int _holds = 0;

  static bool get _windows => !kIsWeb && Platform.isWindows;

  /// Cuántos secretos hay a la vista ahora.
  static int get holds => _holds;

  /// Un secreto más a la vista.
  static void hold() {
    _holds++;
    if (_holds == 1) _apply(true);
  }

  /// Un secreto menos a la vista. Llamarlo de más no deja el contador en negativo.
  static void release() {
    if (_holds == 0) return;
    _holds--;
    if (_holds == 0) _apply(false);
  }

  /// true si la ventana está fuera de las capturas ahora (para las E2E).
  static Future<bool> isExcluded() async {
    if (!_windows) return false;
    try {
      return await _channel.invokeMethod<bool>('isExcludedFromCapture') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _apply(bool enable) async {
    if (!_windows) return;
    try {
      await _channel.invokeMethod<void>('setExcludeFromCapture', {'enable': enable});
    } catch (_) {
      // Sin canal (pruebas en el host): nada que hacer, la app sigue.
    }
  }
}
