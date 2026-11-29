import 'package:material_ui/material_ui.dart';

import '../../../theme/app_palette.dart';
import '../../../theme/app_tokens.dart';
import 'safety_tone.dart';

/// Qué tan fuerte es una contraseña: cuatro marcas lisas y una palabra. Es
/// guía, no bloquea. Se entiende sin color (cuántas marcas y la palabra); el
/// color es el del estado: 1 y 2 en débil, 3 y 4 en sana. Nunca rojo: una
/// contraseña floja no es una filtración.
class StrengthMeter extends StatelessWidget {
  const StrengthMeter({super.key, required this.level, this.label});

  /// De 0 (vacía) a 4 (fuerte).
  final int level;

  /// La palabra, ya traducida ("Débil", "Fuerte"). Sin ella, solo las marcas.
  final String? label;

  static const int marks = 4;

  SafetyTone get tone => switch (level.clamp(0, marks)) {
    0 => SafetyTone.neutral,
    1 || 2 => SafetyTone.weak,
    _ => SafetyTone.sound,
  };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final n = level.clamp(0, marks);
    final c = tone.ink(p);

    return Semantics(
      container: true,
      label: label,
      value: '$n/$marks',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                for (var i = 0; i < marks; i++) ...[
                  Expanded(
                    child: Container(
                      height: 6,
                      decoration: BoxDecoration(
                        color: i < n ? c : p.rule,
                        borderRadius: AppRadius.pillAll,
                      ),
                    ),
                  ),
                  if (i < marks - 1) const SizedBox(width: AppSpace.xs),
                ],
              ],
            ),
            if (label != null && n > 0) ...[
              const SizedBox(height: AppSpace.xs),
              Text(
                label!,
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                  color: c,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
