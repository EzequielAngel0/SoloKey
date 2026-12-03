import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/app_palette.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_tokens.dart';
import 'paper_button.dart';
import 'paper_sheet.dart';
import 'secret_field.dart';
import '../capture_shield.dart';

/// Cómo se dice cada tipo de carácter al lector de pantalla ("número",
/// "mayúscula"...). Llegan del llamador ya traducidos.
class SecretCharNames {
  const SecretCharNames({
    required this.upper,
    required this.lower,
    required this.digit,
    required this.symbol,
    required this.space,
  });

  final String upper;
  final String lower;
  final String digit;
  final String symbol;
  final String space;

  String of(int c) => switch (SecretCharKind.of(c)) {
    SecretCharKind.digit => digit,
    SecretCharKind.symbol => symbol,
    SecretCharKind.space => space,
    SecretCharKind.letter => _isUpper(c) ? upper : lower,
  };

  static bool _isUpper(int c) {
    final s = String.fromCharCode(c);
    return s != s.toLowerCase();
  }
}

/// Contraseña en grande (DIS-17), en la hoja de DIS-10: para teclearla en otro
/// aparato (una tele, una consola, la computadora de alguien). [title] dice
/// de qué es ("Banco Nacional"); [message], por ejemplo, el largo. Con
/// [groups], arriba va el botón que la abre de a un grupo (DIS-22).
Future<void> showSecretLarge(
  BuildContext context, {
  required String value,
  required SecretCharNames names,
  String? title,
  String? message,
  SecretGroupLabels? groups,
}) {
  return showPaperSheet<void>(
    context,
    title: title,
    message: message,
    builder: (context) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (groups != null) ...[
            PaperButton.secondary(
              label: groups.open,
              icon: Icons.fullscreen,
              onPressed: () => showSecretGroups(
                context,
                value: value,
                names: names,
                labels: groups,
                title: title,
              ),
            ),
            const SizedBox(height: AppSpace.lg),
          ],
          SecretLarge(value: value, names: names),
        ],
      ),
    ),
  );
}

/// Cada carácter grande y numerado debajo, en grupos de cuatro como al
/// revelarla (DIS-18); un grupo no se parte al cambiar de renglón si cabe
/// entero. Letras, números y símbolos por **peso**, no por color
/// ([SecretCharKind]); el espacio se dibuja para que no se pierda. Todos los
/// caracteres comparten renglón base, así una minúscula se ve más baja que la
/// mayúscula de al lado; las mayúsculas que igual se confunden (C, O, S...)
/// llevan además la flecha de Mayús junto a su número (DIS-21).
///
/// Se puede poner tal cual en un panel de escritorio.
class SecretLarge extends StatelessWidget {
  const SecretLarge({super.key, required this.value, required this.names});

  final String value;
  final SecretCharNames names;

  @override
  Widget build(BuildContext context) =>
      CaptureShield(active: true, child: _build(context));

  Widget _build(BuildContext context) {
    final chars = value.runes.toList();
    return Wrap(
      spacing: AppSpace.lg,
      runSpacing: AppSpace.md,
      children: [
        for (var g = 0; g < chars.length; g += secretGroupSize)
          Wrap(
            spacing: AppSpace.xs,
            runSpacing: AppSpace.md,
            children: [
              for (var i = g; i < chars.length && i < g + secretGroupSize; i++)
                _Cell(index: i + 1, char: chars[i], names: names),
            ],
          ),
      ],
    );
  }
}

/// Mayúsculas que en grande se confunden con su minúscula: solo la altura las
/// distingue (DIS-21). Llevan la flecha de Mayús junto a su número.
const _lookAlikeUpper = 'COSUVWXZKP';

/// Si [c] lleva la marca de mayúscula en [SecretLarge].
bool marksUpper(int c) => _lookAlikeUpper.codeUnits.contains(c);

class _Cell extends StatelessWidget {
  const _Cell({
    required this.index,
    required this.char,
    required this.names,
    this.glyphSize,
  });

  final int index;
  final int char;
  final SecretCharNames names;

  /// Tamaño fijo del carácter, ya medido para que quepa (de a un grupo); sin
  /// él, el de un título grande, que crece con la letra del sistema.
  final double? glyphSize;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final kind = SecretCharKind.of(char);
    final big = AppTheme.mono(t.headlineLarge).copyWith(
      fontWeight: kind.weight,
      color: p.ink,
      height: 1.2,
      fontSize: glyphSize,
    );
    final glyphScaler = glyphSize == null
        ? MediaQuery.textScalerOf(context)
        : TextScaler.noScaling;
    final glyph = String.fromCharCode(char);
    final name = names.of(char);

    return Semantics(
      label: kind == SecretCharKind.space
          ? '$index, $name'
          : '$index, $name $glyph',
      child: ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minWidth: AppSpace.touch),
          padding: const EdgeInsets.only(bottom: AppSpace.xs),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: p.rule)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (kind == SecretCharKind.space)
                // Mismo alto que una letra, con el signo de espacio.
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Text(' ', style: big, textScaler: glyphScaler),
                    Icon(
                      Icons.space_bar,
                      color: p.inkSoft,
                      size: glyphScaler.scale(big.fontSize ?? 32),
                    ),
                  ],
                )
              else
                Text(glyph, style: big, textScaler: glyphScaler),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (marksUpper(char)) ...[
                    _ShiftMark(
                      size: MediaQuery.textScalerOf(
                        context,
                      ).scale(t.labelMedium?.fontSize ?? 12),
                      color: p.inkSoft,
                    ),
                    const SizedBox(width: 2),
                  ],
                  Text(
                    '$index',
                    style: AppTheme.mono(
                      t.labelMedium,
                    ).copyWith(color: p.inkFaint),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// La flecha hueca de la tecla Mayús, dibujada para que tenga el trazo de la
/// letra a cualquier tamaño (la fuente mono no trae el carácter).
class _ShiftMark extends StatelessWidget {
  const _ShiftMark({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(size * 0.8, size), painter: _ShiftPainter(color));
}

class _ShiftPainter extends CustomPainter {
  const _ShiftPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.height * 0.11;
    final w = size.width - stroke;
    final h = size.height * 0.78 - stroke;
    final o = Offset(stroke / 2, size.height * 0.11 + stroke / 2);
    const pts = [
      (.5, 0.0),
      (1.0, .5),
      (.74, .5),
      (.74, 1.0),
      (.26, 1.0),
      (.26, .5),
      (0.0, .5),
    ];
    final path = Path()
      ..addPolygon([for (final (x, y) in pts) o + Offset(w * x, h * y)], true);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_ShiftPainter old) => old.color != color;
}

/// Los textos de "de a un grupo" (DIS-22), ya traducidos.
class SecretGroupLabels {
  const SecretGroupLabels({
    required this.open,
    required this.previous,
    required this.next,
    required this.done,
    required this.close,
    required this.position,
  });

  /// El botón que la abre desde la hoja ("De a un grupo").
  final String open;
  final String previous;
  final String next;

  /// En el último grupo, "Siguiente" cambia a esto ("Listo") y cierra.
  final String done;

  /// La X de arriba ("Cerrar").
  final String close;

  /// "Grupo 3 de 16".
  final String Function(int group, int total) position;
}

/// La contraseña de a un grupo de cuatro, a pantalla completa (DIS-22): para
/// teclearla en la tele o la consola desde el sillón. "Anterior" y
/// "Siguiente" grandes abajo; en escritorio, también las flechas del teclado
/// (y Esc cierra).
Future<void> showSecretGroups(
  BuildContext context, {
  required String value,
  required SecretCharNames names,
  required SecretGroupLabels labels,
  String? title,
}) {
  final d = AppMotion.of(context);
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      fullscreenDialog: true,
      transitionDuration: d,
      reverseTransitionDuration: d,
      pageBuilder: (_, _, _) => SecretGroups(
        value: value,
        names: names,
        labels: labels,
        title: title,
      ),
      transitionsBuilder: (_, a, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: AppMotion.curve),
        child: child,
      ),
    ),
  );
}

/// La pantalla de [showSecretGroups]: un grupo de [secretGroupSize]
/// caracteres tan grandes como quepan, cada uno con su número de posición.
class SecretGroups extends StatefulWidget {
  const SecretGroups({
    super.key,
    required this.value,
    required this.names,
    required this.labels,
    this.title,
  });

  final String value;
  final SecretCharNames names;
  final SecretGroupLabels labels;
  final String? title;

  @override
  State<SecretGroups> createState() => _SecretGroupsState();
}

class _SecretGroupsState extends State<SecretGroups> {
  late final List<int> _chars = widget.value.runes.toList();
  int _group = 0;

  int get _total => (_chars.length / secretGroupSize).ceil();
  bool get _last => _group >= _total - 1;

  void _go(int delta) {
    final g = (_group + delta).clamp(0, _total - 1);
    if (g != _group) setState(() => _group = g);
  }

  @override
  Widget build(BuildContext context) =>
      CaptureShield(active: true, child: _build(context));

  Widget _build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final l = widget.labels;
    final first = _group * secretGroupSize;
    final close = Navigator.of(context).maybePop;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _go(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _go(1),
        const SingleActivator(LogicalKeyboardKey.escape): close,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: p.paper,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(widget.title ?? '', style: t.titleLarge),
                        ),
                      ),
                      IconButton(
                        onPressed: close,
                        tooltip: l.close,
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      l.position(_group + 1, _total),
                      textAlign: TextAlign.center,
                      style: t.titleMedium!.copyWith(color: p.inkSoft),
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final cell =
                            (box.maxWidth - AppSpace.md * 3) / secretGroupSize;
                        // El número de abajo crece con la letra; el carácter
                        // toma lo que quede: a lo ancho (la mono avanza unos
                        // 0,6 em, con aire) y a lo alto (renglón de 1,2).
                        final under =
                            MediaQuery.textScalerOf(
                                  context,
                                ).scale(t.labelMedium?.fontSize ?? 12) *
                                1.6 +
                            AppSpace.xs * 2;
                        final size = [
                          cell / 0.7,
                          (box.maxHeight - under) / 1.25,
                          240.0,
                        ].reduce((a, b) => a < b ? a : b).clamp(12.0, 240.0);
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            for (var k = 0; k < secretGroupSize; k++) ...[
                              if (k > 0) const SizedBox(width: AppSpace.md),
                              Expanded(
                                child: first + k < _chars.length
                                    ? _Cell(
                                        index: first + k + 1,
                                        char: _chars[first + k],
                                        names: widget.names,
                                        glyphSize: size,
                                      )
                                    : const SizedBox.shrink(),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                  _StepButtons(
                    back: PaperButton.secondary(
                      label: l.previous,
                      icon: Icons.arrow_back,
                      expand: true,
                      onPressed: _group == 0 ? null : () => _go(-1),
                    ),
                    forward: _last
                        ? PaperButton(
                            label: l.done,
                            icon: Icons.check,
                            expand: true,
                            onPressed: close,
                          )
                        : PaperButton(
                            label: l.next,
                            icon: Icons.arrow_forward,
                            expand: true,
                            onPressed: () => _go(1),
                          ),
                    labels: [l.previous, l.next, l.done],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Anterior" y "Siguiente" lado a lado; si con la letra grande alguno no
/// cabe entero en su mitad, uno sobre otro (sin partir palabras), con el que
/// avanza abajo, a la mano.
class _StepButtons extends StatelessWidget {
  const _StepButtons({
    required this.back,
    required this.forward,
    required this.labels,
  });

  final Widget back;
  final Widget forward;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge;
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final widest = [
          for (final label in labels)
            (TextPainter(
              text: TextSpan(text: label, style: style),
              textScaler: scaler,
              textDirection: Directionality.of(context),
              maxLines: 1,
            )..layout()).width,
        ].reduce((a, b) => a > b ? a : b);
        // Icono, su hueco y el relleno del botón.
        const chrome = 20 + AppSpace.sm + AppSpace.xl * 2 + AppSpace.sm;
        final half = (box.maxWidth - AppSpace.md) / 2;
        if (widest + chrome <= half) {
          return Row(
            children: [
              Expanded(child: back),
              const SizedBox(width: AppSpace.md),
              Expanded(child: forward),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            back,
            const SizedBox(height: AppSpace.sm),
            forward,
          ],
        );
      },
    );
  }
}
