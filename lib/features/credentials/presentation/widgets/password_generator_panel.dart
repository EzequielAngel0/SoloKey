import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/widgets/kit/kit.dart';
import '../../../../shared/widgets/password_strength_indicator.dart';
import '../../../password_generator/application/password_generator_provider.dart';
import '../../../password_generator/domain/password_generator.dart';

/// El generador bajo el campo de la contraseña (PAN-4): "Generar" la llena al
/// instante y el largo y los tipos de letra quedan a la vista debajo. Si se
/// cambia una opción mientras el campo tiene lo último que se generó, se vuelve
/// a generar con la opción nueva. La fuerza se mide de lo que haya en el campo,
/// escrito o generado; es guía, no bloquea.
class PasswordGeneratorPanel extends ConsumerStatefulWidget {
  const PasswordGeneratorPanel({super.key, required this.target});

  /// El campo que se llena.
  final TextEditingController target;

  @override
  ConsumerState<PasswordGeneratorPanel> createState() =>
      _PasswordGeneratorPanelState();
}

class _PasswordGeneratorPanelState
    extends ConsumerState<PasswordGeneratorPanel> {
  String? _last;

  @override
  void initState() {
    super.initState();
    widget.target.addListener(_changed);
  }

  @override
  void dispose() {
    widget.target.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _generate() {
    final value = PasswordGenerator.generate(
      ref.read(passwordConfigNotifierProvider),
    );
    _last = value;
    widget.target.text = value;
  }

  /// Aplica [change] a las opciones y, si el campo sigue con lo generado,
  /// genera otra con las opciones nuevas.
  void _option(void Function(PasswordConfigNotifier n) change) {
    change(ref.read(passwordConfigNotifierProvider.notifier));
    if (_last != null && widget.target.text == _last) _generate();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final config = ref.watch(passwordConfigNotifierProvider);
    final text = widget.target.text;

    final sets = <(String, bool, void Function(PasswordConfigNotifier))>[
      ('A-Z', config.useUppercase, (n) => n.toggleUppercase()),
      ('a-z', config.useLowercase, (n) => n.toggleLowercase()),
      ('0-9', config.useNumbers, (n) => n.toggleNumbers()),
      ('!@#', config.useSymbols, (n) => n.toggleSymbols()),
    ];
    final onCount = sets.where((s) => s.$2).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (text.isNotEmpty) ...[
          const SizedBox(height: AppSpace.sm),
          PasswordStrengthIndicator(strength: PasswordGenerator.evaluate(text)),
        ],
        const SizedBox(height: AppSpace.md),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: PaperButton.secondary(
            label: l.formGenerate,
            icon: Icons.autorenew,
            onPressed: _generate,
          ),
        ),
        const SizedBox(height: AppSpace.md),
        Text(l.genLength(config.length), style: t.labelLarge),
        Slider(
          value: config.length.toDouble(),
          min: 8,
          max: 64,
          divisions: 56,
          label: '${config.length}',
          onChanged: (v) => _option((n) => n.setLength(v.round())),
        ),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: [
            for (final s in sets)
              FilterPill(
                label: s.$1,
                selected: s.$2,
                // Siempre queda al menos un tipo de letra encendido.
                onTap: s.$2 && onCount == 1 ? () {} : () => _option(s.$3),
              ),
          ],
        ),
      ],
    );
  }
}
