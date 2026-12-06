import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../features/password_generator/domain/password_generator.dart';
import 'kit/strength_meter.dart';

/// v1: la fuerza de [PasswordGenerator] en el medidor del kit
/// ([StrengthMeter]) con la palabra traducida.
class PasswordStrengthIndicator extends StatelessWidget {
  const PasswordStrengthIndicator({
    super.key,
    required this.strength,
    this.showLabel = true,
  });

  final PasswordStrength strength;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final label = switch (strength) {
      PasswordStrength.none => null,
      PasswordStrength.weak => l10n.strengthWeak,
      PasswordStrength.fair => l10n.strengthFair,
      PasswordStrength.good => l10n.strengthGood,
      PasswordStrength.strong => l10n.strengthStrong,
    };
    return StrengthMeter(
      level: strength.index,
      label: showLabel ? label : null,
    );
  }
}
