import 'dart:io';
import 'dart:typed_data';

import 'package:win32_registry/win32_registry.dart';

/// Arranque con Windows: el valor "SoloKey" en HKCU\...\Run, como lo dejaba launch_at_startup en la
/// v1 (mismo nombre, asi el toggle de Ajustes sigue apagando lo que ya estaba puesto). pla-10.
abstract final class Autostart {
  static const _name = 'SoloKey';
  static const _run = r'Software\Microsoft\Windows\CurrentVersion\Run';
  // El Administrador de tareas guarda aqui si el usuario lo apago: 2 en el primer byte = activado.
  static const _approved = r'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run';

  static bool get _supported => Platform.isWindows;

  static void enable() {
    if (!_supported) return;
    final exe = Platform.resolvedExecutable;
    _write(_run, RegistryValue.string('"$exe" --minimized'));
    _write(_approved, RegistryValue.binary(Uint8List(12)..[0] = 2));
  }

  static void disable() {
    if (!_supported) return;
    _remove(_run);
    _remove(_approved);
  }

  static void _write(String path, RegistryValue value) {
    final key = CURRENT_USER.create(path);
    try {
      key.setValue(_name, value);
    } finally {
      key.close();
    }
  }

  static void _remove(String path) {
    final key = CURRENT_USER.create(path);
    try {
      if (key.getType(_name) != null) key.removeValue(_name);
    } finally {
      key.close();
    }
  }
}
