import 'package:material_ui/material_ui.dart';

import '../../../theme/app_palette.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_tokens.dart';
import 'copy_button.dart';

/// Un grupo sin caja (DIS-15, ADR-0014, forma "Título y línea"): el título,
/// una línea fina debajo y el contenido directo sobre el papel. Las secciones
/// se separan con espacio ([AppSpace.xl]); nada de fondo, borde ni sombra.
class PaperSection extends StatelessWidget {
  const PaperSection({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.indent = 0,
  });

  final String title;
  final Widget child;

  /// Junto al título (un botón discreto, una pastilla). Si no cabe en la
  /// misma línea (letra grande), baja.
  final Widget? trailing;

  /// Sangría del título, para alinearlo con filas que traen su propio margen
  /// (las de ajustes, [AppSpace.lg]). La línea va siempre a todo el ancho.
  final double indent;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SectionHead(title: title, trailing: trailing, indent: indent),
        const SizedBox(height: AppSpace.lg),
        child,
      ],
    );
  }
}

/// La cabecera de una [PaperSection] sola: título, acción y la línea fina.
/// Para listas que se arman por partes (un `ListView` con secciones).
class SectionHead extends StatelessWidget {
  const SectionHead({
    super.key,
    required this.title,
    this.trailing,
    this.indent = 0,
  });

  final String title;
  final Widget? trailing;
  final double indent;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Semantics(
      header: true,
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsetsDirectional.only(start: indent, end: indent),
          child: trailing == null
              ? text
              : Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpace.md,
                  runSpacing: AppSpace.xs,
                  children: [text, trailing!],
                ),
        ),
        const SizedBox(height: AppSpace.sm),
        Divider(height: 1, thickness: AppDepth.hairline, color: p.rule),
      ],
    );
  }
}

/// Un secreto para anotar o copiar (el código de recuperación): grande, en
/// Atkinson Hyperlegible Mono, **entre dos líneas finas** y sin caja (DIS-15).
/// Se puede seleccionar; con [onCopy], el botón de copiar va a la vista.
class SecretBlock extends StatelessWidget {
  const SecretBlock({
    super.key,
    required this.value,
    this.onCopy,
    this.copyTooltip,
    this.semanticLabel,
  }) : assert(onCopy == null || copyTooltip != null);

  final String value;
  final CopyAction? onCopy;
  final String? copyTooltip;

  /// Cómo lo lee el lector de pantalla (por ejemplo, de cuatro en cuatro).
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = AppTheme.mono(
      Theme.of(context).textTheme.titleLarge,
    ).copyWith(fontWeight: FontWeight.w500, letterSpacing: 1);
    final line = Divider(
      height: 1,
      thickness: AppDepth.hairline,
      color: p.rule,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        line,
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  label: semanticLabel,
                  child: SelectableText(value, style: style),
                ),
              ),
              if (onCopy != null)
                CopyButton(tooltip: copyTooltip!, onCopy: onCopy!),
            ],
          ),
        ),
        line,
      ],
    );
  }
}
