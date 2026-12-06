import 'package:material_ui/material_ui.dart';

import 'kit/copy_button.dart';

/// v1: el botón de copiar del kit ([CopyButton]) con el texto de ayuda de
/// Material. Al rehacer cada pantalla, C usa [CopyButton] con su propio texto.
class CopyFeedbackButton extends StatelessWidget {
  const CopyFeedbackButton({
    super.key,
    required this.onCopy,
    this.size = 18.0,
    this.color,
  });

  final CopyAction onCopy;

  /// v1: se ignora; el kit usa su tamaño de icono.
  final double size;

  /// v1: se ignora; el kit pinta en tinta (el color solo es estado).
  final Color? color;

  @override
  Widget build(BuildContext context) => CopyButton(
    tooltip: MaterialLocalizations.of(context).copyButtonLabel,
    onCopy: onCopy,
  );
}
