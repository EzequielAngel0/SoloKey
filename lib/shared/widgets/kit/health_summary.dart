import 'package:material_ui/material_ui.dart';

import '../../../theme/app_palette.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_tokens.dart';
import '../score_ring.dart';
import 'safety_tone.dart';

/// Un conteo del [HealthSummary]: cuántas credenciales hay en un estado.
class HealthCount {
  const HealthCount({
    required this.label,
    required this.count,
    required this.tone,
    this.icon,
    this.onTap,
    this.selected = false,
  });

  /// "Comprometidas", "Débiles", "Repetidas", "Sanas".
  final String label;
  final int count;
  final SafetyTone tone;

  /// Si es `null`, el del estado.
  final IconData? icon;

  /// Filtra la lista de abajo por este estado.
  final VoidCallback? onTap;

  /// El filtro vigente.
  final bool selected;
}

/// Resumen de la salud de la bóveda (DIS-12): el puntaje en su anillo, una
/// frase que dice qué hacer y un conteo por estado que se toca para filtrar.
///
/// **El color es el del estado y solo si hay algo que decir**: un conteo en
/// cero va en tinta suave. Los números van en tinta (se leen sin distinguir
/// colores); el icono dice el estado. Liso: sin degradados.
class HealthSummary extends StatelessWidget {
  const HealthSummary({
    super.key,
    required this.title,
    required this.score,
    required this.scoreLabel,
    required this.counts,
    this.verdict,
    this.footnote,
  });

  /// "Salud de la bóveda".
  final String title;

  /// De 0 a 100.
  final int score;

  /// Para el lector de pantalla: "Puntaje 72 de 100".
  final String scoreLabel;

  /// Lo más urgente primero (comprometidas, débiles, repetidas, sanas).
  final List<HealthCount> counts;

  /// Qué hacer, en una frase ("Cambia primero las 3 comprometidas").
  final String? verdict;

  /// Cuándo se revisó ("Revisado hace un momento · sin conexión").
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final big = MediaQuery.textScalerOf(context).scale(1) >= 1.5;

    final ring = Semantics(
      label: scoreLabel,
      excludeSemantics: true,
      child: ScoreRing(score: score, size: 72),
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(header: true, child: Text(title, style: t.titleMedium)),
        if (verdict != null) ...[
          const SizedBox(height: AppSpace.xs),
          Text(verdict!, style: t.bodyMedium!.copyWith(color: p.inkSoft)),
        ],
      ],
    );

    return DecoratedBox(
      decoration: AppDepth.card(p),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Con la letra grande la frase va bajo el anillo, a todo el ancho.
            if (big) ...[
              Align(alignment: AlignmentDirectional.centerStart, child: ring),
              const SizedBox(height: AppSpace.md),
              words,
            ] else
              Row(
                children: [
                  ring,
                  const SizedBox(width: AppSpace.lg),
                  Expanded(child: words),
                ],
              ),
            const SizedBox(height: AppSpace.lg),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [for (final c in counts) _CountTile(c)],
            ),
            if (footnote != null) ...[
              const SizedBox(height: AppSpace.md),
              Text(footnote!, style: t.bodySmall!.copyWith(color: p.inkSoft)),
            ],
          ],
        ),
      ),
    );
  }
}

class _CountTile extends StatelessWidget {
  const _CountTile(this.c);

  final HealthCount c;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final quiet = c.count == 0;
    final mark = quiet ? p.inkSoft : c.tone.ink(p);
    final edge = c.selected
        ? BorderSide(color: p.ink, width: AppDepth.focusRing)
        : BorderSide(color: p.rule, width: AppDepth.hairline);

    return Semantics(
      button: c.onTap != null,
      selected: c.selected,
      label: '${c.count} ${c.label}',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: scaler.scale(112),
          minHeight: AppSpace.touch,
        ),
        child: Material(
          color: quiet ? p.sheet : c.tone.wash(p),
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.controlAll,
            side: edge,
          ),
          child: InkWell(
            onTap: c.onTap,
            borderRadius: AppRadius.controlAll,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.md,
                vertical: AppSpace.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(c.icon ?? c.tone.icon, size: 18, color: mark),
                      const SizedBox(width: AppSpace.xs + 2),
                      Text(
                        '${c.count}',
                        style: AppTheme.mono(
                          t.titleLarge,
                        ).copyWith(color: p.ink, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  Text(c.label, style: t.labelMedium!.copyWith(color: p.ink)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
