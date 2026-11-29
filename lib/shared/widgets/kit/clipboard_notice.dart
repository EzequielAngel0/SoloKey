import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../theme/app_palette.dart';
import '../../../theme/app_tokens.dart';

/// El aviso al copiar algo secreto, listo para `ScaffoldMessenger.showSnackBar`:
/// dura lo mismo que el portapapeles tarda en borrarse. Tinta con letra de
/// papel (del tema), sin vibración ni sonido (DEC-5).
SnackBar clipboardSnackBar({
  required String Function(int secondsLeft) message,
  required int seconds,
}) {
  return SnackBar(
    content: ClipboardNotice(message: message, seconds: seconds),
    duration: Duration(seconds: seconds),
  );
}

/// Qué se copió y en cuántos segundos se borra, con un anillo que se vacía.
/// Va sobre tinta (el fondo del SnackBar del tema): todo en [AppPalette.onInk].
class ClipboardNotice extends StatefulWidget {
  const ClipboardNotice({
    super.key,
    required this.message,
    required this.seconds,
  });

  /// El texto con los segundos que faltan, ya traducido
  /// ("Contraseña copiada · se borra en 12 s").
  final String Function(int secondsLeft) message;

  /// Cuánto tarda el portapapeles en borrarse.
  final int seconds;

  @override
  State<ClipboardNotice> createState() => _ClipboardNoticeState();
}

class _ClipboardNoticeState extends State<ClipboardNotice> {
  late int _left = widget.seconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _left <= 1) {
        t.cancel();
        return;
      }
      setState(() => _left--);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final total = widget.seconds <= 0 ? 1 : widget.seconds;
    return Row(
      children: [
        Icon(Icons.content_copy_outlined, color: p.onInk, size: 20),
        const SizedBox(width: AppSpace.md),
        Expanded(
          child: Text(
            widget.message(_left),
            style: Theme.of(context).textTheme.bodyMedium!.copyWith(
              color: p.onInk,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: AppSpace.md),
        ExcludeSemantics(
          child: SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(
              value: _left / total,
              strokeWidth: 2.5,
              color: p.onInk,
              backgroundColor: p.onInk.withValues(alpha: 0.25),
            ),
          ),
        ),
      ],
    );
  }
}
