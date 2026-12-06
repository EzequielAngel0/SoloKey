import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/injection.dart';
import '../../../core/infrastructure/vault/vault_store.dart';
import '../../../core/services/recovery_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../router/app_router.dart';
import '../../../shared/widgets/kit/kit.dart';
import '../application/recovery_practice.dart';
import 'widgets/access_layout.dart';
import 'widgets/recovery_code_confirm.dart';

/// PAN-14: cada tres meses, al entrar, escribir el código de recuperación sin
/// verlo. El núcleo comprueba el código entero (no guarda el código, solo lo
/// usa para envolver la clave), así que se pide completo. Si no coincide se
/// puede reintentar o generar uno nuevo, que se guarda como en el primer uso.
class RecoveryPracticeScreen extends StatefulWidget {
  const RecoveryPracticeScreen({super.key});

  @override
  State<RecoveryPracticeScreen> createState() => _RecoveryPracticeScreenState();
}

class _RecoveryPracticeScreenState extends State<RecoveryPracticeScreen> {
  final _codeCtrl = TextEditingController();
  bool _busy = false;
  bool _wrong = false;
  String? _error;

  /// El código nuevo, mientras se guarda y se confirma.
  String? _newCode;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final l10n = AppLocalizations.of(context);
    final code = _codeCtrl.text.trim();
    if (code.isEmpty) {
      setState(() => _error = l10n.recoveryEnterCode);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ok = await getIt<VaultStore>().checkRecovery(code);
      if (!mounted) return;
      if (!ok) {
        setState(() => _wrong = true);
        return;
      }
      _codeCtrl.clear();
      await getIt<RecoveryPractice>().done();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.recoveryPracticeOk)),
      );
      context.go(AppRoutes.home);
    } catch (e) {
      if (mounted) setState(() => _error = l10n.commonErrorDetail('$e'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _later() async {
    FocusManager.instance.primaryFocus?.unfocus(); // a la bóveda sin el teclado encima
    _codeCtrl.clear();
    await getIt<RecoveryPractice>().later();
    if (mounted) context.go(AppRoutes.home);
  }

  Future<void> _generate() async {
    final l10n = AppLocalizations.of(context);
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final code = await getIt<RecoveryService>().generateRecoveryCode();
      if (!mounted) return;
      _codeCtrl.clear();
      setState(() => _newCode = code);
    } catch (e) {
      if (mounted) setState(() => _error = l10n.commonErrorDetail('$e'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _newCodeSaved() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await getIt<RecoveryPractice>().done();
    if (!mounted) return;
    setState(() => _newCode = null); // ya no hace falta en memoria
    context.go(AppRoutes.home);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final newCode = _newCode;
    return PopScope(
      // Con el código nuevo a la vista no se sale sin confirmarlo (el viejo ya
      // no sirve); antes, atrás es "Ahora no".
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && newCode == null && !_busy) _later();
      },
      child: AccessLayout(
        children: newCode != null
            ? [
                AccessHeader(
                  showMark: false,
                  title: l10n.recoveryPracticeNewTitle,
                  subtitle: l10n.recoveryPracticeNewBody,
                ),
                const SizedBox(height: AppSpace.xl),
                RecoveryCodeConfirm(code: newCode, onConfirmed: _newCodeSaved),
              ]
            : _practice(l10n),
      ),
    );
  }

  List<Widget> _practice(AppLocalizations l10n) {
    final t = Theme.of(context).textTheme;
    return [
      AccessHeader(
        showMark: false,
        title: l10n.recoveryPracticeTitle,
        subtitle: l10n.recoveryPracticeBody,
      ),
      const SizedBox(height: AppSpace.xl),
      TextField(
        controller: _codeCtrl,
        autocorrect: false,
        enableSuggestions: false,
        minLines: 2,
        maxLines: 4,
        style: AppTheme.mono(t.bodyLarge),
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _check(),
        decoration: InputDecoration(
          labelText: l10n.recoveryCodeTitle,
          hintText: 'XXXX-XXXX-XXXX-…',
          errorText: _error,
          errorMaxLines: 3,
        ),
      ),
      if (_wrong) ...[
        const SizedBox(height: AppSpace.lg),
        Notice(
          title: l10n.recoveryPracticeWrong,
          message: l10n.recoveryPracticeWrongBody,
          tone: SafetyTone.weak,
        ),
      ],
      const SizedBox(height: AppSpace.xl),
      PaperButton(
        label: l10n.recoveryPracticeCheck,
        icon: Icons.check_rounded,
        onPressed: _check,
        busy: _busy,
        expand: true,
      ),
      if (_wrong) ...[
        const SizedBox(height: AppSpace.md),
        PaperButton.secondary(
          label: l10n.recoveryPracticeNewCode,
          icon: Icons.autorenew_rounded,
          onPressed: _busy ? null : _generate,
          expand: true,
        ),
      ],
      const SizedBox(height: AppSpace.md),
      PaperButton.quiet(
        label: l10n.recoveryPracticeLater,
        onPressed: _busy ? null : _later,
        expand: true,
      ),
    ];
  }
}
