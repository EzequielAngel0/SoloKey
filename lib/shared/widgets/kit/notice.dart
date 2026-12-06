import 'package:material_ui/material_ui.dart';

import '../../../theme/app_palette.dart';
import '../../../theme/app_tokens.dart';
import 'safety_tone.dart';

/// Aviso en línea, sin caja (DIS-15, ADR-0014): una raya fina del color del
/// estado al margen, el icono y el texto. El color solo dice el estado; el
/// texto va en tinta para que se lea igual en los dos temas.
class Notice extends StatelessWidget {
  const Notice({
    super.key,
    required this.title,
    this.message,
    this.tone = SafetyTone.neutral,
    this.icon,
    this.action,
    this.announce,
  });

  final String title;
  final String? message;
  final SafetyTone tone;

  /// Si es `null`, el icono del estado.
  final IconData? icon;

  /// Un [PaperButton] discreto, por ejemplo "Cambiar contraseña".
  final Widget? action;

  /// Si el lector de pantalla lo anuncia al aparecer. Si es `null`, solo una
  /// brecha ([SafetyTone.breach]); [ErrorNote] lo pide siempre.
  final bool? announce;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final c = tone.ink(p);

    return Semantics(
      container: true,
      liveRegion: announce ?? tone == SafetyTone.breach,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 3,
              decoration: BoxDecoration(
                color: c,
                borderRadius: AppRadius.pillAll,
              ),
            ),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon ?? tone.icon, color: c, size: 22),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title, style: text.titleSmall),
                        if (message != null) ...[
                          const SizedBox(height: AppSpace.xs),
                          Text(message!, style: text.bodyMedium),
                        ],
                        if (action != null) ...[
                          const SizedBox(height: AppSpace.sm),
                          action!,
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
