import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../app/di/injection.dart';
import '../../../core/services/backup_reminder_service.dart';
import '../../../core/services/vault_export_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/kit/kit.dart';
import '../../credentials/application/credentials_provider.dart';
import '../../credentials/domain/entities/credential.dart';
import '../../folders/application/folders_provider.dart';
import '../../folders/domain/entities/folder.dart';
import 'transfer_flow.dart';

/// Crear respaldo (PAN-8), en tres pasos: que va (toda la boveda o algunas carpetas), la contrasena (dos veces:
/// si se escribe mal, el respaldo no se abre) y listo, con donde quedo.
class BackupFlowScreen extends ConsumerStatefulWidget {
  const BackupFlowScreen({super.key});

  @override
  ConsumerState<BackupFlowScreen> createState() => _BackupFlowScreenState();
}

class _BackupFlowScreenState extends ConsumerState<BackupFlowScreen> {
  final _reminder = BackupReminderService(getIt<FlutterSecureStorage>());
  final _password = TextEditingController();
  final _repeat = TextEditingController();

  int _step = 0;
  bool _stale = false;
  bool _all = true;
  final Set<String> _folders = {};
  bool _busy = false;
  String? _error;
  ExportSummary? _done;

  @override
  void initState() {
    super.initState();
    _reminder.isBackupStale().then((v) {
      if (mounted) setState(() => _stale = v);
    });
  }

  @override
  void dispose() {
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  void _back() => setState(() {
    _error = null;
    _step--;
  });

  /// Las credenciales de las carpetas elegidas ([kNoFolderFilterId], las sueltas).
  Set<String> _pickedIds(List<Credential> creds, Set<String> folderIds) => {
    for (final c in creds)
      if (_folders.contains(_folderOf(c, folderIds))) c.id,
  };

  static String _folderOf(Credential c, Set<String> folderIds) =>
      c.categoryId != null && folderIds.contains(c.categoryId)
      ? c.categoryId!
      : kNoFolderFilterId;

  Future<void> _create(List<Credential> creds, Set<String> folderIds) async {
    final l = AppLocalizations.of(context);
    final password = _password.text.trim();
    if (password.isEmpty) {
      return setState(() => _error = l.transferErrNoPassword);
    }
    if (password != _repeat.text.trim()) {
      return setState(() => _error = l.backupPasswordMismatch);
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final summary = await getIt<VaultExportService>().exportVault(
        exportPassword: password,
        dialogTitle: l.settingsBackupCreateTitle,
        credentialIds: _all ? null : _pickedIds(creds, folderIds),
      );
      if (summary == null || !mounted) return;
      await _reminder.markExportedNow();
      _password.clear();
      _repeat.clear();
      setState(() {
        _done = summary;
        _step = 2;
      });
    } catch (e) {
      if (mounted) setState(() => _error = transferErrorText(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final creds = ref.watch(credentialsNotifierProvider).value ?? const [];
    final folders = ref.watch(foldersNotifierProvider).value ?? const [];
    final folderIds = {for (final f in folders) f.id};

    final (title, subtitle, body) = switch (_step) {
      0 => (
        l.backupWhatTitle,
        l.backupWhatSubtitle,
        _what(l, creds, folders, folderIds),
      ),
      1 => (
        l.backupPasswordTitle,
        l.backupPasswordSubtitle,
        _secret(l, creds, folderIds),
      ),
      _ => (l.backupDoneTitle, null, _finished(l)),
    };
    return TransferFlowScaffold(
      title: l.settingsBackupCreateTitle,
      step: _step,
      total: 3,
      stepTitle: title,
      stepSubtitle: subtitle,
      canLeave: _step == 2 || _busy,
      onBack: _back,
      children: body,
    );
  }

  List<Widget> _what(
    AppLocalizations l,
    List<Credential> creds,
    List<Folder> folders,
    Set<String> folderIds,
  ) {
    final counts = <String, int>{};
    for (final c in creds) {
      final k = _folderOf(c, folderIds);
      counts[k] = (counts[k] ?? 0) + 1;
    }
    final byId = {for (final f in folders) f.id: f};
    String path(Folder f) {
      final parts = <String>[f.name];
      var parent = f.parentId == null ? null : byId[f.parentId];
      // Un ciclo roto en los datos no cuelga la pantalla.
      for (var i = 0; parent != null && i < 16; i++) {
        parts.insert(0, parent.name);
        parent = parent.parentId == null ? null : byId[parent.parentId];
      }
      return parts.join(' / ');
    }

    final named = [
      for (final f in folders)
        if ((counts[f.id] ?? 0) > 0) (id: f.id, name: path(f)),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    if ((counts[kNoFolderFilterId] ?? 0) > 0) {
      named.add((id: kNoFolderFilterId, name: l.transferNoFolder));
    }
    final picked = _all ? creds.length : _pickedIds(creds, folderIds).length;

    return [
      if (_stale) ...[
        Notice(
          title: l.backupStale,
          tone: SafetyTone.weak,
          icon: Icons.history_toggle_off,
        ),
        const SizedBox(height: AppSpace.lg),
      ],
      Wrap(
        spacing: AppSpace.sm,
        runSpacing: AppSpace.sm,
        children: [
          FilterPill(
            label: l.backupAll,
            selected: _all,
            onTap: () => setState(() => _all = true),
          ),
          FilterPill(
            label: l.backupSomeFolders,
            selected: !_all,
            onTap: () => setState(() => _all = false),
          ),
        ],
      ),
      const SizedBox(height: AppSpace.lg),
      if (_all)
        Text(
          l.transferSummary(creds.length, folders.length),
          style: Theme.of(
            context,
          ).textTheme.bodyMedium!.copyWith(color: context.palette.inkSoft),
        )
      else ...[
        SectionLabel(l.backupPickFolders),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: [
            for (final f in named)
              FilterPill(
                label: l.backupFolderCount(f.name, counts[f.id] ?? 0),
                selected: _folders.contains(f.id),
                onTap: () => setState(() {
                  _error = null;
                  if (!_folders.remove(f.id)) _folders.add(f.id);
                }),
              ),
          ],
        ),
      ],
      const SizedBox(height: AppSpace.xl),
      if (_error != null) TransferErrorNotice(_error!),
      PaperButton(
        label: l.flowNext,
        icon: Icons.arrow_forward,
        expand: true,
        onPressed: creds.isEmpty
            ? null
            : () => setState(() {
                if (picked == 0) {
                  _error = l.backupNothingPicked;
                } else {
                  _error = null;
                  _step = 1;
                }
              }),
      ),
    ];
  }

  List<Widget> _secret(
    AppLocalizations l,
    List<Credential> creds,
    Set<String> folderIds,
  ) => [
    SecretField(
      controller: _password,
      label: l.settingsBackupPassword,
      revealTooltip: l.commonShowPassword,
      hideTooltip: l.commonHidePassword,
      autofocus: true,
      textInputAction: TextInputAction.next,
    ),
    const SizedBox(height: AppSpace.md),
    SecretField(
      controller: _repeat,
      label: l.backupPasswordRepeat,
      revealTooltip: l.commonShowPassword,
      hideTooltip: l.commonHidePassword,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _busy ? null : _create(creds, folderIds),
    ),
    const SizedBox(height: AppSpace.md),
    Text(
      l.transferEncryptionInfo,
      style: Theme.of(
        context,
      ).textTheme.bodySmall!.copyWith(color: context.palette.inkSoft),
    ),
    const SizedBox(height: AppSpace.xl),
    if (_error != null) TransferErrorNotice(_error!),
    PaperButton(
      label: l.backupCreate,
      icon: Icons.lock_outline,
      expand: true,
      busy: _busy,
      onPressed: _busy ? null : () => _create(creds, folderIds),
    ),
  ];

  List<Widget> _finished(AppLocalizations l) {
    final done = _done!;
    final t = Theme.of(context).textTheme;
    return [
      Notice(
        title: l.transferSummary(done.totalCredentials, done.totalFolders),
        message: done.savedPath == null ? l.backupDoneShared : null,
        tone: SafetyTone.sound,
        icon: Icons.check_circle_outline,
      ),
      if (done.savedPath != null) ...[
        const SizedBox(height: AppSpace.md),
        Text(
          l.transferSavedTo(done.savedPath!),
          style: AppTheme.mono(
            t.bodySmall,
          ).copyWith(color: context.palette.inkSoft),
        ),
        const SizedBox(height: AppSpace.sm),
        Text(
          l.backupDoneShared,
          style: t.bodyMedium!.copyWith(color: context.palette.inkSoft),
        ),
      ],
      const SizedBox(height: AppSpace.xl),
      PaperButton(
        label: l.flowDone,
        expand: true,
        onPressed: () => Navigator.of(context).pop(),
      ),
    ];
  }
}
