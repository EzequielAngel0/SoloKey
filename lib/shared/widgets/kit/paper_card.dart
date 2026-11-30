import 'package:material_ui/material_ui.dart';

import '../../../theme/app_tokens.dart';
import 'paper_section.dart';

/// **Ya no es una tarjeta** (DIS-15, ADR-0014): pinta una [PaperSection] (con
/// título) o el contenido solo, sin fondo, borde ni sombra, para que las
/// pantallas que todavía la usan dejen de verse en caja. Código nuevo: usar
/// [PaperSection]. C la reemplaza en PAN-16 a 18 y entonces B la borra.
/// [padding] ya no se aplica (sin caja no hay margen interior).
class PaperCard extends StatelessWidget {
  const PaperCard({
    super.key,
    required this.child,
    this.title,
    this.trailing,
    this.onTap,
    this.padding = EdgeInsets.zero,
    this.semanticLabel,
  });

  final Widget child;
  final String? title;
  final Widget? trailing;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (title != null) {
      body = PaperSection(title: title!, trailing: trailing, child: child);
    } else if (trailing != null) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(alignment: AlignmentDirectional.centerEnd, child: trailing),
          const SizedBox(height: AppSpace.sm),
          child,
        ],
      );
    } else {
      body = child;
    }

    if (onTap != null) {
      body = Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.controlAll,
          child: body,
        ),
      );
    }

    return Semantics(
      container: true,
      label: semanticLabel,
      button: onTap != null,
      child: body,
    );
  }
}
