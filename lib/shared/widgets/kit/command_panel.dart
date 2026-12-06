import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../theme/app_palette.dart';
import '../../../theme/app_tokens.dart';
import 'search_and_filters.dart';

/// Abre la paleta de comandos (Ctrl+K, DIS-13) arriba y al centro, sobre el
/// velo, sin animación si el sistema pide reducir movimiento. [builder] arma
/// el [CommandPanel] con los grupos; Esc o tocar fuera la cierran.
Future<T?> showCommandPanel<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  return showDialog<T>(
    context: context,
    animationStyle: AppMotion.style(context),
    builder: (context) => Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpace.lg,
          AppSpace.xxxl + AppSpace.xl,
          AppSpace.lg,
          AppSpace.lg,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: CommandPanel.maxWidth),
          child: builder(context),
        ),
      ),
    ),
  );
}

/// Algo que la paleta puede hacer: abrir una credencial, ir a una sección,
/// bloquear.
class CommandItem {
  const CommandItem({
    required this.label,
    required this.icon,
    required this.onRun,
    this.detail,
    this.shortcut,
    this.keywords = '',
    this.actions = const [],
  });

  final String label;
  final IconData icon;

  /// Corre al elegirla. La paleta no se cierra sola: quien la abrió decide
  /// (`Navigator.pop` antes o después).
  final VoidCallback onRun;

  /// Una línea más (el usuario de una credencial, la carpeta).
  final String? detail;

  /// El atajo de teclado que hace lo mismo ("Ctrl N"), a la vista para
  /// aprenderlo.
  final String? shortcut;

  /// Palabras que también la encuentran (sin mostrar), en los dos idiomas.
  final String keywords;

  /// Lo que se hace con ella sin abrirla ("Copiar usuario"): a la vista en la
  /// fila resaltada, cada una con su atajo.
  final List<CommandAction> actions;
}

/// Una acción de la fila resaltada, con su atajo: el ratón la toca, el teclado
/// la dispara con [activator] (salvo con texto marcado en el campo, para que
/// Ctrl+C siga copiando ese texto).
class CommandAction {
  const CommandAction({
    required this.label,
    required this.icon,
    required this.activator,
    required this.keys,
    required this.onRun,
  });

  final String label;
  final IconData icon;
  final SingleActivator activator;

  /// El atajo como se lee: "Ctrl B".
  final String keys;
  final VoidCallback onRun;
}

/// Un grupo con nombre ("Acciones", "Credenciales").
class CommandGroup {
  const CommandGroup({required this.title, required this.items, this.limit});

  final String title;
  final List<CommandItem> items;

  /// Cuántas mostrar como mucho con la búsqueda actual.
  final int? limit;
}

/// La paleta de comandos de escritorio: el campo arriba, los grupos debajo y
/// los atajos al pie. **Todo con el teclado**: flechas para moverse, Enter
/// para abrir, Esc para cerrar; el ratón también resalta y abre.
///
/// Filtra sola por nombre, detalle y [CommandItem.keywords], sin importar
/// mayúsculas ni acentos, y marca lo que coincide **con peso, no con color**.
/// Con [filter] en `false`, quien la usa filtra (por ejemplo, con una búsqueda
/// difusa) escuchando [onQueryChanged].
class CommandPanel extends StatefulWidget {
  const CommandPanel({
    super.key,
    required this.hint,
    required this.clearTooltip,
    required this.groups,
    required this.emptyTitle,
    required this.moveLabel,
    required this.runLabel,
    required this.closeLabel,
    this.emptyMessage,
    this.onQueryChanged,
    this.filter = true,
    this.autofocus = true,
  });

  /// Ancho máximo.
  static const double maxWidth = 640;

  /// "Busca una credencial o una acción".
  final String hint;
  final String clearTooltip;
  final List<CommandGroup> groups;

  /// Sin resultados: "Nada con «banco»".
  final String emptyTitle;
  final String? emptyMessage;

  /// Al pie, junto a cada tecla: "Moverse", "Abrir", "Cerrar".
  final String moveLabel;
  final String runLabel;
  final String closeLabel;

  final ValueChanged<String>? onQueryChanged;
  final bool filter;

  /// El campo toma el foco al abrir (lo normal); `false` si va dentro de otra
  /// pantalla.
  final bool autofocus;

  @override
  State<CommandPanel> createState() => _CommandPanelState();
}

class _CommandPanelState extends State<CommandPanel> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  final _keys = <GlobalKey>[];
  int _active = 0;

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Los grupos con la búsqueda aplicada, sin los vacíos.
  List<CommandGroup> _shown() {
    final q = foldForSearch(_query.text.trim());
    return [
      for (final g in widget.groups)
        if (_filtered(g, q) case final items when items.isNotEmpty)
          CommandGroup(title: g.title, items: items),
    ];
  }

  List<CommandItem> _filtered(CommandGroup g, String q) {
    final hits = !widget.filter || q.isEmpty
        ? g.items
        : g.items.where(
            (i) => foldForSearch(
              '${i.label} ${i.detail ?? ''} ${i.keywords}',
            ).contains(q),
          );
    final list = hits.toList();
    final limit = g.limit;
    return limit == null || list.length <= limit
        ? list
        : list.sublist(0, limit);
  }

  void _move(int by, int count) {
    if (count == 0) return;
    setState(() => _active = (_active + by).clamp(0, count - 1));
    final ctx = _keys[_active].currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: AppMotion.of(context, AppMotion.quick),
        alignmentPolicy: by > 0
            ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
            : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    }
  }

  KeyEventResult _onKey(KeyEvent event, List<CommandItem> flat) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      _move(1, flat.length);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _move(-1, flat.length);
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent &&
        flat.isNotEmpty &&
        _query.selection.isCollapsed) {
      for (final a in flat[_active].actions) {
        if (a.activator.accepts(event, HardwareKeyboard.instance)) {
          a.onRun();
          return KeyEventResult.handled;
        }
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final groups = _shown();
    final flat = [for (final g in groups) ...g.items];
    while (_keys.length < flat.length) {
      _keys.add(GlobalKey());
    }
    if (_active >= flat.length) _active = flat.isEmpty ? 0 : flat.length - 1;
    final query = _query.text.trim();

    var index = 0;
    final rows = <Widget>[];
    for (final g in groups) {
      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
          child: SectionLabel(g.title),
        ),
      );
      for (final item in g.items) {
        final i = index++;
        rows.add(
          _CommandRow(
            key: _keys[i],
            item: item,
            query: query,
            active: i == _active,
            onHover: () => setState(() => _active = i),
          ),
        );
      }
    }

    // La sombra va fuera del recorte; si no, no se ve.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: AppRadius.cardAll,
        boxShadow: AppDepth.floating(p),
      ),
      child: Material(
        color: p.raised,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.cardAll,
          side: BorderSide(color: p.rule, width: AppDepth.hairline),
        ),
        clipBehavior: Clip.antiAlias,
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: (_, event) => _onKey(event, flat),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpace.md),
                child: _QueryField(
                  controller: _query,
                  autofocus: widget.autofocus,
                  hint: widget.hint,
                  clearTooltip: widget.clearTooltip,
                  onChanged: (v) {
                    setState(() => _active = 0);
                    widget.onQueryChanged?.call(v);
                  },
                  onSubmitted: () {
                    if (flat.isNotEmpty) flat[_active].onRun();
                  },
                ),
              ),
              Divider(height: 1, thickness: 1, color: p.rule),
              Flexible(
                child: flat.isEmpty
                    ? SingleChildScrollView(
                        child: EmptyNote(
                          icon: Icons.search_off,
                          title: widget.emptyTitle,
                          message: widget.emptyMessage,
                        ),
                      )
                    : ListView(
                        controller: _scroll,
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(
                          AppSpace.sm,
                          0,
                          AppSpace.sm,
                          AppSpace.sm,
                        ),
                        children: rows,
                      ),
              ),
              Divider(height: 1, thickness: 1, color: p.rule),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.lg,
                  vertical: AppSpace.sm,
                ),
                child: Wrap(
                  spacing: AppSpace.lg,
                  runSpacing: AppSpace.xs,
                  children: [
                    _KeyLegend(keys: '↑ ↓', label: widget.moveLabel, t: t),
                    _KeyLegend(keys: 'Enter', label: widget.runLabel, t: t),
                    _KeyLegend(keys: 'Esc', label: widget.closeLabel, t: t),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// El campo de la paleta: como [SearchField] pero con Enter para abrir.
class _QueryField extends StatelessWidget {
  const _QueryField({
    required this.controller,
    required this.hint,
    required this.clearTooltip,
    required this.onChanged,
    required this.onSubmitted,
    required this.autofocus,
  });

  final TextEditingController controller;
  final bool autofocus;
  final String hint;
  final String clearTooltip;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) => TextField(
        controller: controller,
        autofocus: autofocus,
        onChanged: onChanged,
        onSubmitted: (_) => onSubmitted(),
        textInputAction: TextInputAction.go,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: Icon(Icons.search, color: p.inkSoft),
          suffixIcon: value.text.isEmpty
              ? null
              : IconButton(
                  tooltip: clearTooltip,
                  icon: Icon(Icons.close, color: p.ink),
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                ),
        ),
      ),
    );
  }
}

class _CommandRow extends StatelessWidget {
  const _CommandRow({
    super.key,
    required this.item,
    required this.query,
    required this.active,
    required this.onHover,
  });

  final CommandItem item;
  final String query;
  final bool active;
  final VoidCallback onHover;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final name = t.bodyLarge!.copyWith(color: p.ink);
    final sub = t.bodyMedium!.copyWith(color: p.inkSoft);

    return Semantics(
      button: true,
      selected: active,
      child: MouseRegion(
        onEnter: (_) => onHover(),
        child: Material(
          color: active ? p.inset : Colors.transparent,
          borderRadius: AppRadius.controlAll,
          child: InkWell(
            onTap: item.onRun,
            borderRadius: AppRadius.controlAll,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppSpace.touch),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.sm,
                  vertical: AppSpace.xs + 2,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: active ? p.sheet : p.inset,
                        borderRadius: AppRadius.controlAll,
                      ),
                      child: Icon(item.icon, size: 20, color: p.ink),
                    ),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text.rich(
                            matchSpan(item.label, query, name),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (item.detail != null)
                            Text.rich(
                              matchSpan(item.detail!, query, sub),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          if (active && item.actions.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: AppSpace.xs),
                              child: Wrap(
                                spacing: AppSpace.sm,
                                runSpacing: AppSpace.xs,
                                children: [
                                  for (final a in item.actions)
                                    _ActionChip(action: a),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (item.shortcut != null) ...[
                      const SizedBox(width: AppSpace.md),
                      KeyHint(item.shortcut!),
                    ],
                    if (active) ...[
                      const SizedBox(width: AppSpace.sm),
                      Icon(Icons.keyboard_return, size: 18, color: p.inkSoft),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Una acción de la fila resaltada: su nombre y su tecla, con borde fino.
class _ActionChip extends StatelessWidget {
  const _ActionChip({required this.action});

  final CommandAction action;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    return Material(
      color: p.sheet,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.controlAll,
        side: BorderSide(color: p.rule, width: AppDepth.hairline),
      ),
      child: InkWell(
        onTap: action.onRun,
        borderRadius: AppRadius.controlAll,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.sm,
            vertical: AppSpace.xs,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(action.icon, size: 16, color: p.ink),
              const SizedBox(width: AppSpace.xs + 2),
              Flexible(
                child: Text(
                  action.label,
                  style: t.labelMedium!.copyWith(color: p.ink),
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              KeyHint(action.keys),
            ],
          ),
        ),
      ),
    );
  }
}

class _KeyLegend extends StatelessWidget {
  const _KeyLegend({required this.keys, required this.label, required this.t});

  final String keys;
  final String label;
  final TextTheme t;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      KeyHint(keys),
      const SizedBox(width: AppSpace.xs + 2),
      // Con la letra grande el nombre baja de renglón en vez de salirse.
      Flexible(
        child: Text(
          label,
          style: t.labelMedium!.copyWith(color: context.palette.inkSoft),
        ),
      ),
    ],
  );
}

/// Minúsculas y sin acentos, **letra por letra** (mismo largo), para buscar
/// "contrasena" y encontrar "Contraseña" y poder marcar la coincidencia.
String foldForSearch(String s) {
  const from = 'áàäâãéèëêíìïîóòöôõúùüûñç';
  const to = 'aaaaaeeeeiiiiooooouuuunc';
  final lower = s.toLowerCase();
  final out = StringBuffer();
  for (final r in lower.runes) {
    final c = String.fromCharCode(r);
    final i = from.indexOf(c);
    out.write(i < 0 ? c : to[i]);
  }
  return out.toString();
}

/// [text] con la primera coincidencia de [query] en negrita (peso, no color).
TextSpan matchSpan(String text, String query, TextStyle base) {
  final q = foldForSearch(query);
  final at = q.isEmpty ? -1 : foldForSearch(text).indexOf(q);
  if (at < 0 || foldForSearch(text).length != text.length) {
    return TextSpan(text: text, style: base);
  }
  return TextSpan(
    style: base,
    children: [
      TextSpan(text: text.substring(0, at)),
      TextSpan(
        text: text.substring(at, at + q.length),
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      TextSpan(text: text.substring(at + q.length)),
    ],
  );
}
