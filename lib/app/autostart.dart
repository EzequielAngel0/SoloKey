import 'dart:io';
import 'dart:typed_data';

import 'package:win32_registry/win32_registry.dart';
import 'develop_build.dart';

/// Arranque con Windows: el valor "SoloKey" en HKCU\...\Run, como lo dejaba launch_at_startup en la
/// v1 (mismo nombre, asi el toggle de Ajustes sigue apagando lo que ya estaba puesto). pla-10. "SoloKey develop" (PLA-19)
/// usa el suyo: no apaga ni reescribe el de la app publicada.
abstract final class Autostart {
  static const _name = kAppName;
  static const _run = r'Software\Microsoft\Windows\CurrentVersion\Run';
  // El Administrador de tareas guarda aqui si el usuario lo apago: 2 en el primer byte = activado.
  static const _approved = r'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run';

  static void enable() => _apply((key, path) => key.setValue(_name, path == _run
      ? RegistryValue.string('"${Platform.resolvedExecutable}" --minimized') : RegistryValue.binary(Uint8List(12)..[0] = 2)));

  static void disable() => _apply((key, _) { if (key.getType(_name) != null) key.removeValue(_name); });

  static void _apply(void Function(RegistryKey key, String path) change) {
    if (!Platform.isWindows) return;
    for (final path in const [_run, _approved]) {
      final key = CURRENT_USER.create(path);
      try { change(key, path); } finally { key.close(); }
    }
  }
}
