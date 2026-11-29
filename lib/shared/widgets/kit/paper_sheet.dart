import 'package:material_ui/material_ui.dart';

import '../../../theme/app_palette.dart';
import '../../../theme/app_tokens.dart';

/// Hoja inferior de Tinta y papel (DIS-10): flota sobre la pantalla, borde
/// fino arriba, esquinas de 12, el asa a la vista. Sin animación si el sistema
/// pide reducir movimiento. Con la letra grande se desplaza en vez de cortarse.
/// En una ventana ancha no pasa de [PaperSheet.maxWidth].
///
/// Para una lista de acciones, [showPaperActions]; para otra cosa (mover a una
/// carpeta, elegir un valor), esta con su [builder].
Future<T?> showPaperSheet<T>(
  BuildContext context, {
  String? title,
  String? message,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: AppMotion.style(context),
    constraints: const BoxConstraints(maxWidth: PaperSheet.maxWidth),
    builder: (context) =>
        PaperSheet(title: title, message: message, child: builder(context)),
  );
}

/// Una acción de [showPaperActions].
class SheetAction {
  const SheetAction({
    required this.label,
    required this.icon,
    required this.onSelected,
    this.detail,
    this.destructive = false,
    this.selected = false,
  });

  final String label;
  final IconData icon;

  /// Corre **después** de cerrar la hoja, con el contexto de quien la abrió.
  final VoidCallback onSelected;

  /// Una línea de ayuda o el valor de hoy ("Se borra también en tus equipos").
  final String? detail;

  /// Lo que no se deshace: icono y texto en rojo (ADR-0013). Va al final.
  final bool destructive;

  /// La opción vigente, con una palomita (elegir un valor).
  final bool selected;
}

/// Hoja con una lista de acciones: icono, nombre y, si hace falta, una línea
/// de ayuda. Tocar una cierra la hoja y luego corre su [SheetAction.onSelected].
/// Cerrar o tocar fuera no corre nada.
Future<void> showPaperActions(
  BuildContext context, {
  String? title,
  String? message,
  required List<SheetAction> actions,
}) async {
  final picked = await showPaperSheet<int>(
    context,
    title: title,
    message: message,
    builder: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < actions.length; i++)
          SheetActionTile(
            action: actions[i],
            onTap: () => Navigator.of(context).pop(i),
          ),
      ],
    ),
  );
  if (picked != null) actions[picked].onSelected();
}

/// El cuerpo de una hoja: título, mensaje y contenido, con el margen de la
/// pantalla. Se puede usar dentro de un panel de escritorio tal cual.
class PaperSheet extends StatelessWidget {
  const PaperSheet({super.key, this.title, this.message, required this.child});

  /// Ancho máximo en una ventana ancha (escritorio, tableta).
  static const double maxWidth = 560;

  final String? title;
  final String? message;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.sm,
        0,
        AppSpace.sm,
        AppSpace.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
              child: Semantics(
                header: true,
                child: Text(title!, style: t.titleLarge),
              ),
            ),
          if (message != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.md,
                AppSpace.xs,
                AppSpace.md,
                0,
              ),
              child: Text(
                message!,
                style: t.bodyMedium!.copyWith(color: p.inkSoft),
              ),
            ),
          if (title != null || message != null)
            const SizedBox(height: AppSpace.md),
          child,
        ],
      ),
    );
  }
}

/// Una fila de acción de la hoja: toque de 48 o más, el texto baja de renglón
/// con la letra grande en vez de cortarse.
class SheetActionTile extends StatelessWidget {
  const SheetActionTile({super.key, required this.action, required this.onTap});

  final SheetAction action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final fg = action.destructive ? p.breach : p.ink;
    return Semantics(
      button: true,
      selected: action.selected,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.controlAll,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSpace.touch + 8),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.md,
                vertical: AppSpace.sm,
              ),
              child: Row(
                children: [
                  Icon(action.icon, size: 24, color: fg),
                  const SizedBox(width: AppSpace.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          action.label,
                          style: t.bodyLarge!.copyWith(
                            color: fg,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (action.detail != null)
                          Text(
                            action.detail!,
                            style: t.bodyMedium!.copyWith(color: p.inkSoft),
                          ),
                      ],
                    ),
                  ),
                  if (action.selected) ...[
                    const SizedBox(width: AppSpace.md),
                    Icon(Icons.check, size: 22, color: p.ink),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
