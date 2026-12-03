import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/widgets/clipboard_countdown.dart';
import '../../../../shared/widgets/kit/kit.dart';
import '../../../../shared/widgets/single_copy_notice.dart';
import '../../../../shared/widgets/capture_shield.dart';

/// El código de recuperación a la vista una sola vez y la confirmación de uno
/// de sus grupos, elegido al azar: lo usan el primer uso y la pantalla que
/// sigue a la migración de la v1.
class RecoveryCodeConfirm extends StatefulWidget {
  const RecoveryCodeConfirm({
    super.key,
    required this.code,
    required this.onConfirmed,
  });

  final String code;
  final VoidCallback onConfirmed;

  @override
  State<RecoveryCodeConfirm> createState() => _RecoveryCodeConfirmState();
}

class _RecoveryCodeConfirmState extends State<RecoveryCodeConfirm> {
  late final int _group = Random.secure().nextInt(
    widget.code.split('-').length,
  );
  final _groupCtrl = TextEditingController();
  String? _groupError;

  @override
  void dispose() {
    _groupCtrl.dispose();
    super.dispose();
  }

  void _confirm() {
    final l10n = AppLocalizations.of(context);
    final want = widget.code.split('-')[_group];
    if (_groupCtrl.text.trim() != want) {
      setState(() => _groupError = l10n.setupCodeConfirmWrong(_group + 1));
      return;
    }
    FocusScope.of(context).unfocus();
    _groupCtrl.clear();
    widget.onConfirmed();
  }

  @override
  Widget build(BuildContext context) =>
      CaptureShield(active: true, child: _build(context));

  Widget _build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Notice(
          title: l10n.recoveryCodeWarning,
          tone: SafetyTone.weak,
          icon: Icons.priority_high_rounded,
        ),
        const SizedBox(height: AppSpace.lg),
        // Sin caja (PAN-16, ADR-0014): el nombre y el código entre dos líneas finas.
        Text(
          l10n.recoveryCodeTitle,
          style: t.labelLarge?.copyWith(color: p.inkSoft),
        ),
        const SizedBox(height: AppSpace.sm),
        SecretBlock(
          value: widget.code,
          copyTooltip: l10n.recoveryCopyCode,
          onCopy: () => showClipboardCountdownSnackBar(
            context: context,
            label: l10n.recoveryCodeTitle,
            value: widget.code,
          ),
        ),
        const SizedBox(height: AppSpace.md),
        const SingleCopyNotice(),
        const SizedBox(height: AppSpace.xl),
        TextField(
          controller: _groupCtrl,
          autocorrect: false,
          enableSuggestions: false,
          style: AppTheme.mono(t.bodyLarge),
          textInputAction: TextInputAction.done,
          // Si no coincide, el campo se queda con el foco y el teclado para
          // corregir; _confirm lo suelta al acertar.
          onEditingComplete: () {},
          onSubmitted: (_) => _confirm(),
          decoration: InputDecoration(
            labelText: l10n.setupCodeConfirmLabel(_group + 1),
            helperText: l10n.setupCodeConfirmHelp,
            helperMaxLines: 3,
            errorText: _groupError,
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: AppSpace.xl),
        PaperButton(
          label: l10n.setupCodeConfirmButton,
          onPressed: _confirm,
          expand: true,
        ),
      ],
    );
  }
}
