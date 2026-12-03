import 'package:material_ui/material_ui.dart';

import '../../../theme/app_palette.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_tokens.dart';
import 'paper_sheet.dart';
import 'secret_field.dart';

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
/// de qué es ("Banco Nacional"); [message], por ejemplo, el largo.
Future<void> showSecretLarge(
  BuildContext context, {
  required String value,
  required SecretCharNames names,
  String? title,
  String? message,
}) {
  return showPaperSheet<void>(
    context,
    title: title,
    message: message,
    builder: (_) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
      child: SecretLarge(value: value, names: names),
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
  Widget build(BuildContext context) {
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
  const _Cell({required this.index, required this.char, required this.names});

  final int index;
  final int char;
  final SecretCharNames names;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final kind = SecretCharKind.of(char);
    final big = AppTheme.mono(
      t.headlineLarge,
    ).copyWith(fontWeight: kind.weight, color: p.ink, height: 1.2);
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
                    Text(' ', style: big),
                    Icon(
                      Icons.space_bar,
                      color: p.inkSoft,
                      size: MediaQuery.textScalerOf(
                        context,
                      ).scale(big.fontSize ?? 32),
                    ),
                  ],
                )
              else
                Text(glyph, style: big),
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
