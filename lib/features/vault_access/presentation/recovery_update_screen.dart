import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/injection.dart';
import '../../../core/infrastructure/vault/vault_store.dart';
import '../../../core/services/recovery_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../router/app_router.dart';
import '../application/recovery_practice.dart';
import '../../../shared/widgets/kit/kit.dart';
import 'widgets/access_layout.dart';
import 'widgets/recovery_code_confirm.dart';

/// Tras migrar una v1 que tenía código de recuperación: ese código ya no sirve
/// y no se entra a la bóveda sin guardar uno nuevo (el guardia de rutas trae
/// aquí mientras falte). Mismo paso que el primer uso: el código una vez y la
/// confirmación de un grupo.
class RecoveryUpdateScreen extends StatefulWidget {
  const RecoveryUpdateScreen({super.key});

  @override
  State<RecoveryUpdateScreen> createState() => _RecoveryUpdateScreenState();
}

class _RecoveryUpdateScreenState extends State<RecoveryUpdateScreen> {
  String? _code;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _generate();
  }

  Future<void> _generate() async {
    setState(() => _failed = false);
    try {
      final code = await getIt<RecoveryService>().generateRecoveryCode();
      if (mounted) setState(() => _code = code);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _confirmed() async {
    await getIt<VaultStore>().recoveryUpdated();
    await getIt<RecoveryPractice>().done(); // recien guardado: practicar en tres meses
    if (!mounted) return;
    setState(() => _code = null); // ya no hace falta en memoria
    context.go(AppRoutes.home);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final code = _code;
    return PopScope(
      canPop: false,
      child: AccessLayout(
        children: [
          AccessHeader(
            title: l10n.recoveryUpdateTitle,
            subtitle: l10n.recoveryUpdateBody,
          ),
          const SizedBox(height: AppSpace.xl),
          if (code != null)
            RecoveryCodeConfirm(code: code, onConfirmed: _confirmed)
          else if (_failed) ...[
            Notice(title: l10n.unlockGenericError, tone: SafetyTone.breach),
            const SizedBox(height: AppSpace.lg),
            PaperButton(
              label: l10n.commonRetry,
              onPressed: _generate,
              expand: true,
            ),
          ] else
            const Center(child: CircularProgressIndicator()),
        ],
      ),
    );
  }
}
