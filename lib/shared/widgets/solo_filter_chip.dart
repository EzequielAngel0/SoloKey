import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import 'kit/search_and_filters.dart';

/// v1: el filtro del kit ([FilterPill]). Al rehacer cada pantalla, C usa
/// [FilterPill] directo.
class SoloFilterChip extends StatelessWidget {
  const SoloFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.accent,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  /// v1: se ignora; los tipos se distinguen por icono, no por color.
  final Color? accent;

  @override
  Widget build(BuildContext context) => FilterPill(
    label: label,
    selected: selected,
    onTap: onTap,
    icon: icon,
  );
}

/// Fila de filtros que se desliza de lado. Sin alto fijo: con la letra al
/// 200 % los filtros crecen en vez de cortarse.
class SoloFilterChipBar extends StatelessWidget {
  const SoloFilterChipBar({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.symmetric(horizontal: AppSpace.lg),
  });

  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpace.sm),
            children[i],
          ],
        ],
      ),
    );
  }
}
