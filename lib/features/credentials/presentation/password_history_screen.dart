import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/auth_helper.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/clipboard_countdown.dart';
import '../../../shared/widgets/kit/kit.dart';
import '../application/credentials_provider.dart';
import '../application/password_history_provider.dart';
import '../domain/entities/credential.dart';

/// Contraseñas anteriores de una credencial (PAN-3): la fecha, el secreto
/// oculto y, a la vista, copiar y restaurar (las dos con huella).
class PasswordHistoryScreen extends ConsumerWidget {
  const PasswordHistoryScreen({super.key, required this.credentialId});
  final String credentialId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final historyAsync = ref.watch(passwordHistoryProvider(credentialId));

    return Scaffold(
      appBar: PaperTopBar(
        title: l.historyTitle,
        textScale: MediaQuery.textScalerOf(context).scale(1),
      ),
      body: historyAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => EmptyNote(
          icon: Icons.error_outline,
          title: l.commonErrorDetail('$e'),
        ),
        data: (history) {
          if (history.isEmpty) {
            return EmptyNote(icon: Icons.history, title: l.historyEmpty);
          }
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView.separated(
                padding: const EdgeInsets.all(AppSpace.lg),
                itemCount: history.length,
                separatorBuilder: (_, _) => const SizedBox(height: AppSpace.md),
                itemBuilder: (context, i) {
                  final entry = history[i];
                  return _Entry(
                    date: MaterialLocalizations.of(
                      context,
                    ).formatMediumDate(entry.createdAt),
                    onCopy: () => _copy(context, entry.password),
                    onRestore: () => _restore(context, ref, entry.password),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _copy(BuildContext context, String password) async {
    final l = AppLocalizations.of(context);
    final ok = await AuthHelper.requireAuth(
      context,
      reason: l.vaultCopyAuthReason,
    );
    if (!ok || !context.mounted) return;
    await showClipboardCountdownSnackBar(
      context: context,
      label: l.historyClipboardLabel,
      value: password,
    );
  }

  Future<void> _restore(
    BuildContext context,
    WidgetRef ref,
    String password,
  ) async {
    final l = AppLocalizations.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l.historyRestoreTitle),
        content: Text(l.historyRestoreBody),
        actions: [
          PaperButton.quiet(
            label: l.commonCancel,
            onPressed: () => Navigator.pop(dialog, false),
          ),
          PaperButton(
            label: l.historyRestoreConfirm,
            onPressed: () => Navigator.pop(dialog, true),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;
    final ok = await AuthHelper.requireAuth(context);
    if (!ok || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      final existing = ref
          .read(credentialsNotifierProvider)
          .value
          ?.where((c) => c.id == credentialId)
          .firstOrNull;
      if (existing == null) throw StateError(l.detailNotFound);
      var updated = existing.copyWith(
        password: password,
        updatedAt: DateTime.now(),
      );
      final ssh = existing.sshKeyMetadata;
      if (existing.type == CredentialType.sshKey && ssh != null) {
        updated = updated.copyWith(
          sshKeyMetadata: ssh.copyWith(privateKey: password),
        );
      }
      await ref
          .read(credentialsNotifierProvider.notifier)
          .updateCredential(updated);
      messenger.showSnackBar(SnackBar(content: Text(l.historyRestoreSuccess)));
      if (context.mounted) Navigator.pop(context);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(l.historyRestoreError('$e'))),
      );
    }
  }
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.date,
    required this.onCopy,
    required this.onRestore,
  });

  final String date;
  final Future<void> Function() onCopy;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final l = AppLocalizations.of(context);
    return PaperCard(
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpace.md,
        runSpacing: AppSpace.sm,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(date, style: t.labelMedium?.copyWith(color: p.inkSoft)),
              const SizedBox(height: AppSpace.xs),
              const SecretText(value: '', revealed: false),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CopyButton(tooltip: l.historyCopyTooltip, onCopy: onCopy),
              PaperButton.quiet(
                label: l.historyRestoreTooltip,
                icon: Icons.restore,
                onPressed: onRestore,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
