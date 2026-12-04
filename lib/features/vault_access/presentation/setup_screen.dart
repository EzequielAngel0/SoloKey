import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/injection.dart';
import '../../../core/infrastructure/vault/vault_store.dart' show v1ConfigLost;
import '../../../core/services/recovery_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../router/app_router.dart';
import '../../../shared/widgets/kit/kit.dart';
import '../application/vault_state_provider.dart';
import 'widgets/access_layout.dart';
import 'widgets/master_password_rules.dart';
import 'widgets/recovery_code_confirm.dart';

enum _Step { create, code, import }

/// Primer uso en tres pasos (REDISENO_V2 §4): crear la contraseña maestra,
/// guardar el código de recuperación (hay que confirmarlo) e importar, que es
/// opcional. La bóveda se crea y queda abierta al terminar el paso 1.
class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key});

  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  _Step _step = _Step.create;

  // Paso 1
  final _formKey = GlobalKey<FormState>();
  final _passCtrl = SecretTextController();
  final _confirmCtrl = SecretTextController();
  bool _busy = false;
  String? _error;

  // Paso 2
  String? _code;

  @override
  void dispose() {
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final l10n = AppLocalizations.of(context);
    // SEC-003: la maestra sale de los controladores antes del await.
    final password = _passCtrl.text;
    _passCtrl.clear();
    _confirmCtrl.clear();
    setState(() {
      _busy = true;
      _error = null;
    });

    await ref.read(vaultNotifierProvider.notifier).setup(password);
    if (!mounted) return;
    final ok = ref.read(vaultNotifierProvider).maybeWhen(
          unlocked: (_) => true,
          orElse: () => false,
        );
    if (!ok) {
      setState(() {
        _busy = false;
        _error = l10n.unlockGenericError;
      });
      return;
    }

    final code = await getIt<RecoveryService>().generateRecoveryCode();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _code = code;
      _step = _Step.code;
    });
  }

  void _codeConfirmed() => setState(() {
        _code = null; // ya no hace falta en memoria
        _step = _Step.import;
      });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AccessLayout(
      children: switch (_step) {
        _Step.create => _createStep(l10n),
        _Step.code => _codeStep(l10n),
        _Step.import => _importStep(l10n),
      },
    );
  }

  String _stepLabel(AppLocalizations l10n, int n) => l10n.accessStepOf(n, 3);

  List<Widget> _createStep(AppLocalizations l10n) {
    return [
      // PLA-20: la 1.x dejo su bóveda, pero esta versión no pudo leer su configuración.
      if (v1ConfigLost.value) ...[
        Notice(title: l10n.setupV1ConfigLost, icon: Icons.info_outline),
        const SizedBox(height: AppSpace.lg),
      ],
      AccessHeader(
        step: _stepLabel(l10n, 1),
        title: l10n.setupStepCreate,
        subtitle: l10n.setupSubtitle,
      ),
      const SizedBox(height: AppSpace.xl),
      Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SecretField(
              controller: _passCtrl,
              label: l10n.unlockMasterPasswordHint,
              revealTooltip: l10n.commonShowPassword,
              hideTooltip: l10n.commonHidePassword,
              autofocus: true,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              onChanged: (_) => setState(() {}),
              validator: (v) => masterPasswordError(l10n, v ?? ''),
            ),
            const SizedBox(height: AppSpace.md),
            MasterPasswordRules(password: _passCtrl.text),
            const SizedBox(height: AppSpace.lg),
            SecretField(
              controller: _confirmCtrl,
              label: l10n.setupConfirmLabel,
              revealTooltip: l10n.commonShowPassword,
              hideTooltip: l10n.commonHidePassword,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.newPassword],
              validator: (v) =>
                  v != _passCtrl.text ? l10n.setupPasswordsMismatch : null,
              onSubmitted: (_) => _create(),
            ),
          ],
        ),
      ),
      if (_error != null) ...[
        const SizedBox(height: AppSpace.lg),
        Notice(title: _error!, tone: SafetyTone.breach),
      ],
      const SizedBox(height: AppSpace.xl),
      PaperButton(
        label: l10n.setupCreateButton,
        onPressed: _create,
        busy: _busy,
        expand: true,
      ),
    ];
  }

  List<Widget> _codeStep(AppLocalizations l10n) {
    return [
      AccessHeader(
        step: _stepLabel(l10n, 2),
        title: l10n.setupStepSaveCode,
        subtitle: l10n.setupCodeIntro,
      ),
      const SizedBox(height: AppSpace.xl),
      RecoveryCodeConfirm(code: _code!, onConfirmed: _codeConfirmed),
    ];
  }

  List<Widget> _importStep(AppLocalizations l10n) {
    return [
      AccessHeader(
        step: _stepLabel(l10n, 3),
        title: l10n.setupStepImport,
        subtitle: l10n.setupImportBody,
      ),
      const SizedBox(height: AppSpace.xl),
      PaperButton.secondary(
        label: l10n.setupImportButton,
        icon: Icons.file_download_outlined,
        // La bóveda ya está abierta: Importar se apila sobre este paso y al
        // volver se entra con el botón principal.
        onPressed: () => context.push(AppRoutes.importData),
        expand: true,
      ),
      const SizedBox(height: AppSpace.md),
      PaperButton(
        label: l10n.setupImportDone,
        icon: Icons.arrow_forward_rounded,
        onPressed: () => context.go(AppRoutes.home),
        expand: true,
      ),
    ];
  }

}
