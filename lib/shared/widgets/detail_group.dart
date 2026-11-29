import 'package:material_ui/material_ui.dart';

import '../../theme/app_palette.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_tokens.dart';
import 'kit/search_and_filters.dart';

/// Filas agrupadas en una hoja con separadores finos: borde fino, esquinas de
/// 12, sin sombra (va dentro de pantallas que ya tienen tarjetas).
class DetailGroup extends StatelessWidget {
  const DetailGroup({super.key, required this.children, this.margin});

  final List<Widget> children;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (children.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: margin ?? const EdgeInsets.only(bottom: AppSpace.xs),
      decoration: BoxDecoration(
        color: p.sheet,
        borderRadius: AppRadius.cardAll,
        border: Border.all(color: p.rule, width: AppDepth.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(height: 1, thickness: 1, color: p.ruleSoft),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// v1: el encabezado de sección del kit ([SectionLabel]).
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.text, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
    child: SectionLabel(text, trailing: trailing),
  );
}

/// Fila de etiqueta y valor (no secreto) dentro de un [DetailGroup]. Con la
/// letra grande la etiqueta va arriba del valor en vez de apretarse a un lado.
class KvRow extends StatelessWidget {
  const KvRow({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.mono = false,
    this.multiline = false,
    this.valueColor,
    this.trailing,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData? icon;
  final bool mono;
  final bool multiline;
  final Color? valueColor;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final stacked =
        multiline || MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final labelWidget = Text(
      label,
      style: t.labelMedium!.copyWith(color: p.inkSoft),
      maxLines: stacked ? null : 1,
      overflow: stacked ? null : TextOverflow.ellipsis,
    );
    final valueStyle = t.bodyMedium!.copyWith(
      color: valueColor ?? p.ink,
      fontFamily: mono ? AppTheme.monoFamily : null,
    );
    final iconWidget = icon == null
        ? null
        : Padding(
            padding: const EdgeInsetsDirectional.only(end: AppSpace.sm),
            child: Icon(icon, color: p.inkSoft, size: 18),
          );

    final Widget content = stacked
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ?iconWidget,
                  Expanded(child: labelWidget),
                  ?trailing,
                ],
              ),
              const SizedBox(height: AppSpace.xs),
              Text(value, style: valueStyle),
            ],
          )
        : Row(
            children: [
              ?iconWidget,
              SizedBox(width: 96, child: labelWidget),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Text(
                  value,
                  style: valueStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ?trailing,
            ],
          );

    final padded = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpace.lg,
        AppSpace.md,
        AppSpace.sm,
        AppSpace.md,
      ),
      child: content,
    );
    if (onTap == null) return padded;
    return InkWell(onTap: onTap, child: padded);
  }
}
