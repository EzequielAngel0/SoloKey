import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';

/// v1: pastilla de estado con un color que da la pantalla. Lleva icono además
/// del color. Al rehacer cada pantalla, C usa `StatePill` del kit con su
/// `SafetyTone`.
class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.dense = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? AppSpace.sm - 2 : AppSpace.sm,
        vertical: dense ? 2 : AppSpace.xs,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: AppRadius.pillAll,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, color: color, size: dense ? 12 : 14),
            const SizedBox(width: AppSpace.xs),
          ],
          Flexible(
            child: Text(
              label,
              style: (dense ? t.labelSmall : t.labelMedium)!.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
