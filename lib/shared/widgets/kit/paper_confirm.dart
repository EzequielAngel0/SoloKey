import 'package:material_ui/material_ui.dart';

import '../../../theme/app_palette.dart';
import '../../../theme/app_tokens.dart';
import 'paper_button.dart';

/// Pregunta antes de algo que importa y devuelve `true` solo si se confirma
/// (cerrar, tocar fuera o Esc cuentan como "no"). Con [destructive] el botón y
/// el icono van en rojo: solo para lo que no se deshace (ADR-0013).
Future<bool> showPaperConfirm(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  required String cancelLabel,
  bool destructive = false,
  IconData? icon,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    animationStyle: AppMotion.style(context),
    builder: (_) => PaperConfirm(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      destructive: destructive,
      icon: icon,
    ),
  );
  return ok ?? false;
}

/// El diálogo de [showPaperConfirm]: una hoja que flota, borde fino, esquinas
/// de 12. Con la letra grande o poco ancho, los botones se apilan a todo el
/// ancho (confirmar arriba) en vez de cortarse.
class PaperConfirm extends StatelessWidget {
  const PaperConfirm({
    super.key,
    required this.title,
    this.message,
    required this.confirmLabel,
    required this.cancelLabel,
    this.destructive = false,
    this.icon,
  });

  final String title;
  final String? message;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;

  /// Si es `null` y es [destructive], un bote de basura.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final shownIcon = icon ?? (destructive ? Icons.delete_outline : null);

    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpace.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (shownIcon != null) ...[
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Icon(
                    shownIcon,
                    size: 28,
                    color: destructive ? p.breach : p.ink,
                  ),
                ),
                const SizedBox(height: AppSpace.md),
              ],
              Semantics(
                header: true,
                child: Text(title, style: t.titleLarge),
              ),
              if (message != null) ...[
                const SizedBox(height: AppSpace.sm),
                Text(message!, style: t.bodyMedium!.copyWith(color: p.inkSoft)),
              ],
              const SizedBox(height: AppSpace.xl),
              _Actions(
                cancel: (expand) => PaperButton.quiet(
                  label: cancelLabel,
                  expand: expand,
                  onPressed: () => Navigator.of(context).pop(false),
                ),
                confirm: (expand) => PaperButton(
                  label: confirmLabel,
                  kind: destructive
                      ? PaperButtonKind.destructive
                      : PaperButtonKind.primary,
                  expand: expand,
                  onPressed: () => Navigator.of(context).pop(true),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// En fila a la derecha si caben; si no, apilados a todo el ancho.
class _Actions extends StatelessWidget {
  const _Actions({required this.cancel, required this.confirm});

  final Widget Function(bool expand) cancel;
  final Widget Function(bool expand) confirm;

  @override
  Widget build(BuildContext context) {
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return LayoutBuilder(
      builder: (context, c) {
        if (big || c.maxWidth < 320) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              confirm(true),
              const SizedBox(height: AppSpace.sm),
              cancel(true),
            ],
          );
        }
        return Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Flexible(child: cancel(false)),
            const SizedBox(width: AppSpace.sm),
            Flexible(child: confirm(false)),
          ],
        );
      },
    );
  }
}
