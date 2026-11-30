import 'package:material_ui/material_ui.dart';

import '../../../core/services/vault_export_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/kit/kit.dart';
import '../../vault_access/presentation/widgets/access_layout.dart';

/// Pantalla de un flujo por pasos (PAN-8): crear respaldo e importar. La flecha de volver (y el gesto del
/// sistema) regresa un paso con [onBack]; en el primero, o con [canLeave], sale.
class TransferFlowScaffold extends StatelessWidget {
  const TransferFlowScaffold({
    super.key,
    required this.title,
    required this.step,
    required this.total,
    required this.stepTitle,
    required this.onBack,
    required this.children,
    this.stepSubtitle,
    this.canLeave = false,
    this.stay = false,
  });

  final String title;

  /// Desde 0.
  final int step;
  final int total;
  final String stepTitle;
  final String? stepSubtitle;
  final VoidCallback onBack;
  final bool canLeave;

  /// Un paso dentro del primero (la contrasena del respaldo): volver no sale.
  final bool stay;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return PopScope(
      canPop: !stay && (step == 0 || canLeave),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onBack();
      },
      child: Scaffold(
        appBar: PaperTopBar(
          title: title,
          textScale: MediaQuery.textScalerOf(context).scale(1),
        ),
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.lg,
                AppSpace.lg,
                AppSpace.lg,
                AppSpace.xxl,
              ),
              children: [
                AccessHeader(
                  showMark: false,
                  step: l.accessStepOf(step + 1, total),
                  title: stepTitle,
                  subtitle: stepSubtitle,
                ),
                const SizedBox(height: AppSpace.xl),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lo que fallo, en palabras.
String transferErrorText(AppLocalizations l, Object e) {
  if (e is! TransferFailure) return l.transferErrOther('$e');
  return switch (e.error) {
    TransferError.noPassword => l.transferErrNoPassword,
    TransferError.wrongPassword => l.transferErrWrongPassword,
    TransferError.legacyBackup => l.transferErrLegacy,
    TransferError.newerFormat => l.transferErrNewer,
    TransferError.corrupt => l.transferErrCorrupt,
    TransferError.unreadable => l.transferErrUnreadable,
    TransferError.unsupported => l.transferOtpauthMigrationUnsupported,
    TransferError.locked => l.transferErrLocked,
    TransferError.other => l.transferErrOther(e.detail ?? e.error.name),
  };
}

/// Un error del paso, arriba del boton.
class TransferErrorNotice extends StatelessWidget {
  const TransferErrorNotice(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpace.lg),
    child: Notice(
      title: message,
      tone: SafetyTone.breach,
      icon: Icons.error_outline,
    ),
  );
}
