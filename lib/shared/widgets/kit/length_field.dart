import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../theme/app_palette.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/app_tokens.dart';

/// El largo de una contraseña generada (DIS-16): un **deslizador para lo común**
/// ([min] a [sliderMax]) y al lado el **número exacto, escribible**, que llega
/// hasta [max]. Si el número pasa del tope del deslizador, este se queda al
/// final: el número manda.
///
/// El campo acepta solo cifras; mientras lo escrito está fuera de rango no
/// cambia nada, y al salir del campo (o con Enter) vuelve al valor vigente.
/// Los textos llegan del llamador ya traducidos.
class LengthField extends StatefulWidget {
  const LengthField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.min = 8,
    this.max = 256,
    this.sliderMax = 64,
    this.hint,
  }) : assert(min < sliderMax && sliderMax <= max);

  /// "Largo", arriba de los controles; también nombra el número para el
  /// lector de pantalla.
  final String label;
  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;
  final int sliderMax;

  /// Una línea bajo los controles, por ejemplo "De 8 a 256 caracteres".
  final String? hint;

  @override
  State<LengthField> createState() => _LengthFieldState();
}

class _LengthFieldState extends State<LengthField> {
  late final _text = TextEditingController(text: '${widget.value}');
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _settle();
    });
  }

  @override
  void didUpdateWidget(LengthField old) {
    super.didUpdateWidget(old);
    // El valor cambió por el deslizador o desde fuera: el número lo sigue,
    // salvo que lo escrito ya diga eso mismo.
    if (int.tryParse(_text.text) != widget.value) {
      _text.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _typed(String s) {
    final n = int.tryParse(s);
    if (n != null && n >= widget.min && n <= widget.max && n != widget.value) {
      widget.onChanged(n);
    }
  }

  /// Lo escrito fuera de rango (o vacío) vuelve al valor vigente.
  void _settle() {
    if (int.tryParse(_text.text) != widget.value) {
      _text.text = '${widget.value}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.palette;
    final scaler = MediaQuery.textScalerOf(context);
    final digits = '${widget.max}'.length;
    final slider = widget.value.clamp(widget.min, widget.sliderMax);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.label, style: t.labelLarge),
        Row(
          children: [
            Expanded(
              child: Slider(
                value: slider.toDouble(),
                min: widget.min.toDouble(),
                max: widget.sliderMax.toDouble(),
                divisions: widget.sliderMax - widget.min,
                semanticFormatterCallback: (v) => '${v.round()}',
                onChanged: (v) {
                  final n = v.round();
                  if (n != widget.value) widget.onChanged(n);
                },
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            // El rótulo ya está arriba; aquí solo para el lector de pantalla.
            Semantics(
              label: widget.label,
              child: SizedBox(
                // Cabe el número más largo a cualquier tamaño de letra.
                width: scaler.scale(digits * 11.0) + 2 * AppSpace.lg,
                child: TextField(
                  controller: _text,
                  focusNode: _focus,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(digits),
                  ],
                  style: AppTheme.mono(t.bodyLarge),
                  decoration: const InputDecoration(
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: AppSpace.sm,
                      vertical: AppSpace.md + 2,
                    ),
                  ),
                  onChanged: _typed,
                  onSubmitted: (_) => _settle(),
                ),
              ),
            ),
          ],
        ),
        if (widget.hint != null)
          Text(widget.hint!, style: t.bodySmall?.copyWith(color: p.inkSoft)),
      ],
    );
  }
}
