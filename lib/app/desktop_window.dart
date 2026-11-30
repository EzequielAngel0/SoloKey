import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:window_manager/window_manager.dart';

/// La ventana de escritorio sobre la API nativa de window_manager 0.7 (pla-10): un solo punto para
/// traerla al frente, minimizarla y salir. Todo es best-effort: sin ventana nativa (pruebas, movil)
/// no hace nada.
abstract final class DesktopWindow {
  static bool _quitting = false;
  static Window? _main;

  /// La ventana de Flutter, tomada la primera vez (al arrancar es la unica) y guardada:
  /// getCurrent() devuelve la ventana ACTIVA del proceso, y tras el menu de la bandeja esa es
  /// la de nativeapi, no la nuestra.
  static Window? get current {
    if (kIsWeb || !(Platform.isWindows || Platform.isMacOS || Platform.isLinux)) return null;
    try { return _main ??= WindowManager.instance.getCurrent(); } catch (_) { return null; }
  }

  static void _run(void Function(Window w) action) {
    try { final w = current; if (w != null) action(w); } catch (_) {}
  }

  static void bringToFront() => _run((w) { if (w.isMinimized) w.restore(); w..show()..focus(); });

  static void minimize() => _run((w) => w.minimize());

  /// Cerrar con la X esconde la ventana en la bandeja (llama a [onHidden]); solo [quit] sale.
  static void preventClose(void Function() onHidden) => _run((w) => w.addListener((e) {
        if (e is WindowCloseRequestedEvent && !_quitting) { e.request.cancel(); w.hide(); onHidden(); }
      }));

  /// Sale de verdad (el menu de la bandeja): la X ya no se intercepta y la ventana se cierra.
  static void quit() { _quitting = true; _run((w) => w.close()); }
}
