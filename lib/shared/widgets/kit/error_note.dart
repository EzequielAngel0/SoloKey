import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'notice.dart';
import 'paper_button.dart';
import 'safety_tone.dart';

/// Algo falló y se puede volver a intentar (DIS-20): fallos de la
/// sincronización, de una importación o de la consulta de filtraciones.
///
/// [title] dice **qué pasó en palabras simples** ("No se pudo sincronizar con
/// tu computadora"), sin códigos ni nombres técnicos; [message], qué puede
/// hacer la persona ("Revisa que los dos equipos estén en la misma wifi").
/// Con [onRetry], un botón "Volver a intentar" ([retryLabel]) que se queda
/// ocupado mientras corre el intento; si es `null`, no hay botón.
///
/// Es un [Notice] con la raya al margen, sin caja (ADR-0014). Por defecto en
/// **atención** (ámbar): un intento fallido no es grave ni irreversible, así
/// que no va en rojo (ADR-0013); [SafetyTone.breach] solo si lo es. El lector
/// de pantalla lo anuncia al aparecer.
class ErrorNote extends StatefulWidget {
  const ErrorNote({
    super.key,
    required this.title,
    this.message,
    this.onRetry,
    this.retryLabel,
    this.tone = SafetyTone.weak,
    this.icon,
  }) : assert(onRetry == null || retryLabel != null);

  final String title;
  final String? message;

  /// El intento. Si devuelve un `Future`, el botón espera a que termine.
  final FutureOr<void> Function()? onRetry;
  final String? retryLabel;
  final SafetyTone tone;

  /// Si es `null`, el del estado. Por ejemplo `Icons.wifi_off` o
  /// `Icons.sync_problem` para la sincronización.
  final IconData? icon;

  @override
  State<ErrorNote> createState() => _ErrorNoteState();
}

class _ErrorNoteState extends State<ErrorNote> {
  bool _busy = false;

  Future<void> _retry() async {
    setState(() => _busy = true);
    try {
      await widget.onRetry!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Notice(
      title: widget.title,
      message: widget.message,
      tone: widget.tone,
      icon: widget.icon,
      announce: true,
      action: widget.onRetry == null
          ? null
          : PaperButton.secondary(
              label: widget.retryLabel!,
              icon: Icons.refresh,
              busy: _busy,
              onPressed: _retry,
            ),
    );
  }
}
