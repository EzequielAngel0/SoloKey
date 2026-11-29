import 'package:material_ui/material_ui.dart';

import '../../../theme/app_palette.dart';
import '../../../theme/app_tokens.dart';
import 'paper_sheet.dart';
import 'search_and_filters.dart';

/// Filas de Ajustes (DIS-11). **El valor de hoy siempre a la vista**: nada de
/// abrir algo para saber cómo está. Cuatro formas:
///
/// - [SettingToggle]: sí o no, con su interruptor; toda la fila lo cambia.
/// - [SettingOptions]: pocas opciones (2 a 4), a la vista como pastillas.
/// - [SettingChoice]: muchas opciones; muestra la vigente y abre una hoja.
/// - [SettingLink]: lleva a otra pantalla; puede mostrar un resumen.
///
/// Van dentro de un [SettingGroup]. Con la letra grande el texto baja de
/// renglón y el valor pasa debajo del nombre, en vez de apretarse.

/// Un grupo de ajustes: encabezado, filas en una hoja con separadores finos
/// y, si hace falta, una nota abajo.
class SettingGroup extends StatelessWidget {
  const SettingGroup({
    super.key,
    this.title,
    required this.children,
    this.footnote,
  });

  final String? title;
  final List<Widget> children;

  /// Explica algo del grupo entero ("Se aplica en este equipo").
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (title != null) SectionLabel(title!),
        DecoratedBox(
          decoration: BoxDecoration(
            color: p.sheet,
            borderRadius: AppRadius.cardAll,
            border: Border.all(color: p.rule, width: AppDepth.hairline),
          ),
          child: ClipRRect(
            borderRadius: AppRadius.cardAll,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0)
                    Divider(height: 1, thickness: 1, color: p.ruleSoft),
                  children[i],
                ],
              ],
            ),
          ),
        ),
        if (footnote != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.md,
              AppSpace.sm,
              AppSpace.md,
              0,
            ),
            child: Text(
              footnote!,
              style: Theme.of(
                context,
              ).textTheme.bodySmall!.copyWith(color: p.inkSoft),
            ),
          ),
      ],
    );
  }
}

/// Sí o no. Toda la fila cambia el interruptor (toque grande) y el lector de
/// pantalla la anuncia como un interruptor con su estado.
class SettingToggle extends StatelessWidget {
  const SettingToggle({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.detail,
    this.icon,
  });

  final String label;
  final bool value;

  /// `null` la deshabilita.
  final ValueChanged<bool>? onChanged;

  /// Qué pasa al activarlo, en una línea.
  final String? detail;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return MergeSemantics(
      child: _SettingTile(
        icon: icon,
        label: label,
        detail: detail,
        enabled: enabled,
        onTap: enabled ? () => onChanged!(!value) : null,
        trailing: Switch(value: value, onChanged: onChanged),
      ),
    );
  }
}

/// Una opción de [SettingOptions] o [SettingChoice].
class SettingOption<T> {
  const SettingOption(this.value, this.label, {this.icon, this.detail});

  final T value;
  final String label;
  final IconData? icon;

  /// Solo en la hoja de [SettingChoice].
  final String? detail;
}

/// Pocas opciones (2 a 4), todas a la vista como pastillas bajo el nombre:
/// tema, idioma, densidad. La elegida es tinta llena.
class SettingOptions<T> extends StatelessWidget {
  const SettingOptions({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
    this.detail,
    this.icon,
  });

  final String label;
  final List<SettingOption<T>> options;
  final T value;
  final ValueChanged<T> onChanged;
  final String? detail;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return _SettingTile(
      icon: icon,
      label: label,
      detail: detail,
      below: Wrap(
        spacing: AppSpace.sm,
        children: [
          for (final o in options)
            FilterPill(
              label: o.label,
              icon: o.icon,
              selected: o.value == value,
              onTap: () => onChanged(o.value),
            ),
        ],
      ),
    );
  }
}

/// Muchas opciones (tiempo de bloqueo, intentos antes de borrar): la vigente
/// a la vista y, al tocar, una hoja con todas y una palomita en la de hoy.
class SettingChoice<T> extends StatelessWidget {
  const SettingChoice({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
    this.detail,
    this.icon,
    this.sheetMessage,
  });

  final String label;
  final List<SettingOption<T>> options;
  final T value;
  final ValueChanged<T>? onChanged;
  final String? detail;
  final IconData? icon;

  /// Debajo del título de la hoja.
  final String? sheetMessage;

  @override
  Widget build(BuildContext context) {
    final current = options.where((o) => o.value == value).firstOrNull;
    final enabled = onChanged != null;
    return _SettingTile(
      icon: icon,
      label: label,
      detail: detail,
      value: current?.label,
      enabled: enabled,
      chevron: true,
      onTap: !enabled
          ? null
          : () => showPaperActions(
              context,
              title: label,
              message: sheetMessage,
              actions: [
                for (final o in options)
                  SheetAction(
                    label: o.label,
                    icon: o.icon ?? icon ?? Icons.radio_button_unchecked,
                    detail: o.detail,
                    selected: o.value == value,
                    onSelected: () => onChanged!(o.value),
                  ),
              ],
            ),
    );
  }
}

/// Lleva a otra pantalla (sincronizar, importar, autocompletar). [value]
/// resume cómo está ("2 equipos", "Activado"). Con [destructive], en rojo:
/// solo para lo que no se deshace.
class SettingLink extends StatelessWidget {
  const SettingLink({
    super.key,
    required this.label,
    required this.onTap,
    this.detail,
    this.value,
    this.icon,
    this.destructive = false,
  });

  final String label;
  final VoidCallback? onTap;
  final String? detail;
  final String? value;
  final IconData? icon;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    return _SettingTile(
      icon: icon,
      label: label,
      detail: detail,
      value: value,
      enabled: onTap != null,
      chevron: !destructive,
      destructive: destructive,
      onTap: onTap,
    );
  }
}

/// La forma común: icono, nombre, ayuda y lo de la derecha. Toque de 56 o más.
class _SettingTile extends StatelessWidget {
  const _SettingTile({
    required this.icon,
    required this.label,
    this.detail,
    this.value,
    this.trailing,
    this.below,
    this.onTap,
    this.enabled = true,
    this.chevron = false,
    this.destructive = false,
  });

  final IconData? icon;
  final String label;
  final String? detail;

  /// El valor de hoy, a la derecha (o debajo con la letra grande).
  final String? value;
  final Widget? trailing;

  /// Contenido a todo el ancho bajo el nombre (las pastillas).
  final Widget? below;
  final VoidCallback? onTap;
  final bool enabled;
  final bool chevron;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final big = MediaQuery.textScalerOf(context).scale(1) >= 1.5;
    final fg = !enabled
        ? p.inkGhost
        : destructive
        ? p.breach
        : p.ink;
    final soft = enabled ? p.inkSoft : p.inkGhost;

    final valueText = value == null
        ? null
        : Text(
            value!,
            style: t.bodyMedium!.copyWith(
              color: soft,
              fontWeight: FontWeight.w600,
            ),
          );

    final texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: t.bodyLarge!.copyWith(color: fg, fontWeight: FontWeight.w600),
        ),
        if (detail != null)
          Text(detail!, style: t.bodyMedium!.copyWith(color: soft)),
        if (big && valueText != null) ...[
          const SizedBox(height: AppSpace.xs),
          valueText,
        ],
      ],
    );

    final row = Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 22, color: destructive && enabled ? p.breach : soft),
          const SizedBox(width: AppSpace.lg),
        ],
        Expanded(flex: 3, child: texts),
        if (!big && valueText != null) ...[
          const SizedBox(width: AppSpace.md),
          Flexible(flex: 2, child: valueText),
        ],
        if (trailing != null) ...[
          const SizedBox(width: AppSpace.md),
          trailing!,
        ],
        if (chevron) ...[
          const SizedBox(width: AppSpace.sm),
          Icon(Icons.chevron_right, size: 22, color: soft),
        ],
      ],
    );

    final body = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpace.touch + 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.lg,
          vertical: AppSpace.md,
        ),
        child: below == null
            ? row
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  row,
                  const SizedBox(height: AppSpace.sm),
                  below!,
                ],
              ),
      ),
    );

    if (onTap == null) return body;
    return Semantics(
      // El interruptor ya se anuncia solo; lo demás es un botón.
      button: trailing == null,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(onTap: onTap, child: body),
      ),
    );
  }
}
