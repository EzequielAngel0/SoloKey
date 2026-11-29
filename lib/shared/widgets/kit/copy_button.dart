import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../theme/app_palette.dart';
import '../../../theme/app_tokens.dart';

/// Lo que hace un botón de copiar. Si devuelve `false`, no se copió (por
/// ejemplo, se canceló la huella) y no sale la palomita; cualquier otra cosa
/// (también `void`) cuenta como copiado.
typedef CopyAction = Future<Object?> Function();

/// Botón de copiar a la vista (nada escondido en menús). Al copiar, el icono
/// cambia a una palomita 1.5 s; sin vibración ni sonido (DEC-5).
class CopyButton extends StatefulWidget {
  const CopyButton({
    super.key,
    required this.tooltip,
    required this.onCopy,
    this.icon = Icons.content_copy_outlined,
  });

  /// Qué copia, dicho para el lector de pantalla ("Copiar contraseña").
  final String tooltip;
  final CopyAction onCopy;
  final IconData icon;

  @override
  State<CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<CopyButton> {
  bool _copied = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    final copied = await widget.onCopy();
    if (!mounted || copied == false) return;
    setState(() => _copied = true);
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return IconButton(
      tooltip: widget.tooltip,
      onPressed: _copy,
      icon: AnimatedSwitcher(
        duration: AppMotion.of(context, AppMotion.quick),
        child: _copied
            ? Icon(Icons.check, key: const ValueKey(true), color: p.sound)
            : Icon(widget.icon, key: const ValueKey(false), color: p.ink),
      ),
    );
  }
}
