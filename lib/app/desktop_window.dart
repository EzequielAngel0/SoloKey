import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:window_manager/window_manager.dart';

/// La ventana de escritorio sobre la API nativa de window_manager 0.7 (pla-10): un solo punto para
/// traerla al frente, esconderla y salir. Todo es best-effort: sin ventana nativa (pruebas, movil)
/// no hace nada.
abstract final class DesktopWindow {
  static bool get isDesktop =>
      !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

  static bool _quitting = false;

  static Window? _main;

  /// La ventana de Flutter, tomada la primera vez (al arrancar es la unica) y guardada:
  /// getCurrent() devuelve la ventana ACTIVA del proceso, y tras el menu de la bandeja esa es
  /// la de nativeapi, no la nuestra.
  static Window? get current {
    if (!isDesktop) return null;
    try {
      return _main ??= WindowManager.instance.getCurrent();
    } catch (_) {
      return null;
    }
  }

  static void _run(void Function(Window w) action) {
    final w = current;
    if (w == null) return;
    try {
      action(w);
    } catch (_) {
      // best-effort
    }
  }

  static void bringToFront() => _run((w) {
        if (w.isMinimized) w.restore();
        w.show();
        w.focus();
      });

  static void hide() => _run((w) => w.hide());
  static void minimize() => _run((w) => w.minimize());

  /// Cerrar con la X esconde la ventana en la bandeja (llama a [onHidden]); solo [quit] sale.
  static void preventClose(void Function() onHidden) => _run((w) {
        w.addListener((event) {
          if (event is WindowCloseRequestedEvent && !_quitting) {
            event.request.cancel();
            w.hide();
            onHidden();
          }
        });
      });

  /// Sale de verdad (el menu de la bandeja): la X ya no se intercepta y la ventana se cierra.
  static void quit() {
    _quitting = true;
    _run((w) => w.close());
  }
}
