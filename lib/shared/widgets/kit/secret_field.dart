import 'package:material_ui/material_ui.dart';

import '../../../theme/app_palette.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_tokens.dart';
import 'copy_button.dart';
import '../capture_shield.dart';

/// Qué es un carácter de un secreto: decide su peso al revelarlo (DIS-17 lo
/// usa también para decirlo en voz alta).
enum SecretCharKind {
  letter,
  digit,
  symbol,
  space;

  static SecretCharKind of(int c) {
    if (c >= 0x30 && c <= 0x39) return SecretCharKind.digit; // 0-9
    if (c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D || c == 0xA0) {
      return SecretCharKind.space;
    }
    final isLetter = (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);
    if (isLetter || c > 0x7F) return SecretCharKind.letter;
    return SecretCharKind.symbol;
  }

  /// Letras normales, números más gruesos y símbolos en medio.
  FontWeight get weight => switch (this) {
    SecretCharKind.digit => FontWeight.w700,
    SecretCharKind.letter => FontWeight.w400,
    SecretCharKind.symbol || SecretCharKind.space => FontWeight.w500,
  };
}

/// Cuántos caracteres van juntos al revelar un secreto (DIS-18).
const int secretGroupSize = 4;

/// Si [value] se muestra en grupos: una frase con espacios ya trae los suyos.
bool secretGroupable(String value) =>
    !value.runes.any((c) => SecretCharKind.of(c) == SecretCharKind.space);

/// El hueco entre grupos. Un espacio fino tipográfico es ~1/5 de eme; en mono,
/// junto a un carácter de 0,6 eme, se pierde: 0,35 eme se ve sin partir la
/// palabra. Crece con la letra del sistema.
double secretGroupGap(TextStyle base, TextScaler textScaler) =>
    textScaler.scale(base.fontSize ?? 14) * 0.35;

/// Pesos de un secreto revelado: las letras normales, los números más
/// gruesos y los símbolos en medio. **Otro peso, no otro color** (REDISENO_V2
/// §3), en Atkinson Hyperlegible Mono para que l, I y 1, y 0 y O no se
/// confundan.
///
/// Con [grouped] (DIS-18) se lee en grupos de [secretGroupSize] con un espacio
/// fino entre ellos, para leerla y transcribirla. El espacio es **dibujado**
/// (`letterSpacing` del último carácter de cada grupo), no un carácter: lo que
/// se copia, se selecciona o lee el lector de pantalla es el secreto tal cual.
/// Una frase con espacios no se agrupa: ya trae los suyos. En un párrafo el
/// renglón puede cortar un grupo; [SecretText] lo evita con un grupo por pieza.
///
/// [textScaler] es el de la pantalla (`MediaQuery.textScalerOf`): el
/// `letterSpacing` no crece con la letra del sistema y el hueco sí debe.
List<TextSpan> secretSpans(
  String value,
  TextStyle base, {
  bool grouped = true,
  TextScaler textScaler = TextScaler.noScaling,
}) {
  final chars = value.runes.toList();
  final group = grouped && secretGroupable(value);
  final gap = (base.letterSpacing ?? 0) + secretGroupGap(base, textScaler);

  final spans = <TextSpan>[];
  final run = StringBuffer();
  FontWeight? weight;
  var spaced = false;

  void flush() {
    if (run.isEmpty) return;
    spans.add(
      TextSpan(
        text: run.toString(),
        style: base.copyWith(
          fontWeight: weight,
          letterSpacing: spaced ? gap : null,
        ),
      ),
    );
    run.clear();
  }

  for (var i = 0; i < chars.length; i++) {
    final w = SecretCharKind.of(chars[i]).weight;
    final s =
        group &&
        i % secretGroupSize == secretGroupSize - 1 &&
        i != chars.length - 1;
    if (w != weight || s != spaced) flush();
    weight = w;
    spaced = s;
    run.writeCharCode(chars[i]);
  }
  flush();
  return spans;
}

/// Controlador que dibuja el texto con los pesos y los grupos de
/// [secretSpans] cuando el campo está revelado. Oculto, Flutter pinta los
/// puntos de siempre.
class SecretTextController extends TextEditingController {
  SecretTextController({super.text});

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (value.composing.isValid && withComposing) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    return TextSpan(
      style: style,
      children: secretSpans(
        text,
        style!,
        textScaler: MediaQuery.textScalerOf(context),
      ),
    );
  }
}

/// Un secreto de solo lectura (detalle de una credencial). Oculto muestra diez
/// puntos siempre, para no delatar el largo. Revelado, en grupos de cuatro
/// (DIS-18), un grupo por pieza de un [Wrap] para que el renglón nunca parta
/// uno; seleccionar y copiar dan el secreto sin los huecos (la selección une
/// las piezas sin separador) y el lector de pantalla lo lee de una vez.
class SecretText extends StatelessWidget {
  const SecretText({
    super.key,
    required this.value,
    required this.revealed,
    this.style,
  });

  final String value;
  final bool revealed;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final base = AppTheme.mono(
      style ?? Theme.of(context).textTheme.titleMedium,
    ).copyWith(fontWeight: FontWeight.w400);
    if (!revealed) {
      return Text('•' * 10, style: base, semanticsLabel: '');
    }
    if (!secretGroupable(value)) {
      return SelectableText.rich(
        TextSpan(children: secretSpans(value, base, grouped: false)),
      );
    }
    final chars = value.runes.toList();
    return Semantics(
      label: value,
      child: ExcludeSemantics(
        child: SelectionArea(
          child: Wrap(
            spacing: secretGroupGap(base, MediaQuery.textScalerOf(context)),
            children: [
              for (var g = 0; g < chars.length; g += secretGroupSize)
                Text.rich(
                  TextSpan(
                    children: secretSpans(
                      String.fromCharCodes(chars.skip(g).take(secretGroupSize)),
                      base,
                      grouped: false,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Campo para escribir un secreto: monoespaciado, con **mostrar**, (opcional)
/// **generar** y (opcional) **copiar** a la vista, dentro del campo. Los textos
/// llegan del llamador ya traducidos.
///
/// Generar va junto al ojo (DIS-16), no como botón aparte: quien llena la
/// contraseña la genera ahí mismo. Generar no la revela; el ojo sigue mandando.
class SecretField extends StatefulWidget {
  const SecretField({
    super.key,
    required this.label,
    required this.revealTooltip,
    required this.hideTooltip,
    this.controller,
    this.hint,
    this.helper,
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.onCopy,
    this.copyTooltip,
    this.onGenerate,
    this.generateTooltip,
    this.autofocus = false,
    this.enabled = true,
    this.textInputAction,
    this.autofillHints,
  }) : assert(onCopy == null || copyTooltip != null),
       assert(onGenerate == null || generateTooltip != null);

  final String label;
  final String revealTooltip;
  final String hideTooltip;

  /// Mejor un [SecretTextController] (pesos al revelar). Si es `null`, el campo
  /// crea uno.
  final TextEditingController? controller;
  final String? hint;
  final String? helper;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final CopyAction? onCopy;
  final String? copyTooltip;

  /// Llena el campo con una contraseña nueva. Si es `null`, no hay botón.
  final VoidCallback? onGenerate;
  final String? generateTooltip;
  final bool autofocus;
  final bool enabled;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;

  @override
  State<SecretField> createState() => _SecretFieldState();
}

class _SecretFieldState extends State<SecretField> {
  SecretTextController? _own;
  bool _revealed = false;

  TextEditingController get _controller =>
      widget.controller ?? (_own ??= SecretTextController());

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      CaptureShield(active: _revealed, child: _build(context));

  Widget _build(BuildContext context) {
    final p = context.palette;
    return TextFormField(
      controller: _controller,
      obscureText: !_revealed,
      obscuringCharacter: '•',
      enableSuggestions: false,
      autocorrect: false,
      autofocus: widget.autofocus,
      enabled: widget.enabled,
      validator: widget.validator,
      onChanged: widget.onChanged,
      onFieldSubmitted: widget.onSubmitted,
      textInputAction: widget.textInputAction,
      autofillHints: widget.autofillHints,
      keyboardType: TextInputType.visiblePassword,
      style: AppTheme.mono(Theme.of(context).textTheme.bodyLarge),
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        helperText: widget.helper,
        suffixIcon: Padding(
          padding: const EdgeInsetsDirectional.only(end: AppSpace.xs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: _revealed ? widget.hideTooltip : widget.revealTooltip,
                onPressed: () => setState(() => _revealed = !_revealed),
                icon: Icon(
                  _revealed
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: p.ink,
                ),
              ),
              if (widget.onGenerate != null)
                IconButton(
                  tooltip: widget.generateTooltip,
                  onPressed: widget.enabled ? widget.onGenerate : null,
                  icon: Icon(Icons.autorenew, color: p.ink),
                ),
              if (widget.onCopy != null)
                CopyButton(
                  tooltip: widget.copyTooltip!,
                  onCopy: widget.onCopy!,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
