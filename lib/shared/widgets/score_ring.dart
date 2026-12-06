import 'package:material_ui/material_ui.dart';

import '../../theme/app_palette.dart';
import '../../theme/app_theme.dart';
import 'kit/safety_tone.dart';

/// Puntaje de 0 a 100 en un anillo (salud de la bóveda). El color es el del
/// estado: sana desde 80, débil desde 50, comprometida abajo; el número se lee
/// sin color.
class ScoreRing extends StatelessWidget {
  const ScoreRing({super.key, required this.score, this.size = 56});

  final int score;
  final double size;

  SafetyTone get tone => score >= 80
      ? SafetyTone.sound
      : score >= 50
      ? SafetyTone.weak
      : SafetyTone.breach;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.square(
            dimension: size,
            child: CircularProgressIndicator(
              value: score.clamp(0, 100) / 100.0,
              backgroundColor: p.rule,
              color: tone.ink(p),
              strokeWidth: size > 40 ? 5 : 3,
              strokeCap: StrokeCap.round,
            ),
          ),
          // El número va dentro del anillo: no crece con la letra del sistema
          // para no salirse; el lector de pantalla lo lee igual.
          MediaQuery.withNoTextScaling(
            child: Text(
              '$score',
              style: TextStyle(
                color: p.ink,
                fontSize: size * 0.3,
                fontWeight: FontWeight.w700,
                fontFamily: AppTheme.monoFamily,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
