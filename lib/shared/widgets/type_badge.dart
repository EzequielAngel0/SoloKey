import 'package:material_ui/material_ui.dart';

import '../../theme/app_palette.dart';
import '../../theme/app_tokens.dart';

/// Etiqueta discreta del tipo de credencial: un punto y el nombre corto, sin
/// fondo, para no competir con la pastilla de estado. En Tinta y papel el tipo
/// no lleva color propio (el `color` que llega de la v1 ya es tinta suave).
class TypeBadge extends StatelessWidget {
  const TypeBadge({super.key, required this.label, required this.color});

  /// Nombre corto y traducido ("Contraseña", "TOTP", "Llave SSH").
  final String label;

  /// Color del punto.
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: AppSpace.xs + 2),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium!.copyWith(
              color: p.inkSoft,
            ),
          ),
        ),
      ],
    );
  }
}
