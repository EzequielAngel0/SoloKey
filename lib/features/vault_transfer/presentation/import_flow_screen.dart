import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/injection.dart';
import '../../../core/infrastructure/rust/api/backup.dart' show ImportSource;
import '../../../core/services/vault_export_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/kit/kit.dart';
import '../../credentials/application/credentials_provider.dart';
import '../../credentials/domain/entities/credential.dart';
import '../../folders/application/folders_provider.dart';
import 'transfer_flow.dart';

enum _Source { backup, csv, otpauth }

/// Importar (PAN-8), en tres pasos: de donde (un respaldo con su contrasena, un CSV de otra app o enlaces de
/// autenticador), que entra (tipos, carpetas, lo repetido, lo que no se entendio y si se suma o se reemplaza) y
/// listo. Nada se guarda hasta el segundo paso; lo abierto vive en el nucleo y se cierra al salir.
class ImportFlowScreen extends ConsumerStatefulWidget {
  const ImportFlowScreen({super.key});

  @override
  ConsumerState<ImportFlowScreen> createState() => _ImportFlowScreenState();
}

class _ImportFlowScreenState extends ConsumerState<ImportFlowScreen> {
  final _password = TextEditingController();

  int _step = 0;
  _Source? _source;
  bool _busy = false;
  String? _error;

  DecryptedBackup? _opened;
  final Set<CredentialType> _types = {};
  final Set<String> _folders = {};
  ImportMode _mode = ImportMode.merge;
  ImportResult? _done;

  @override
  void dispose() {
    _password.dispose();
    _opened?.close();
    super.dispose();
  }

  Future<void> _close() async {
    final o = _opened;
    _opened = null;
    await o?.close();
  }

  void _back() {
    _close();
    setState(() {
      _error = null;
      if (_step == 0) {
        _source = null;
        _password.clear();
      }
      _step = 0;
    });
  }

  Future<void> _pick(_Source source) async {
    final l = AppLocalizations.of(context);
    setState(() {
      _source = source;
      _error = null;
    });
    final picked = await FilePicker.pickFile();
    if (picked == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final bytes = await picked.readAsBytes();
      final svc = getIt<VaultExportService>();
      final opened = source == _Source.backup
          ? await svc.decryptBackup(
              fileBytes: bytes,
              exportPassword: _password.text.trim(),
            )
          : await svc.openImport(
              fileBytes: bytes,
              source: source == _Source.csv
                  ? ImportSource.csv
                  : ImportSource.otpauth,
            );
      if (!mounted) return await opened.close();
      if (opened.items.isEmpty) {
        await opened.close();
        return setState(
          () => _error = source == _Source.otpauth
              ? l.transferOtpauthNone
              : l.importNothing,
        );
      }
      _password.clear();
      setState(() {
        _opened = opened;
        _types
          ..clear()
          ..addAll(opened.items.map((i) => i.type));
        _folders
          ..clear()
          ..addAll(opened.items.map((i) => i.folderKey));
        _mode = ImportMode.merge;
        _step = 1;
      });
    } catch (e) {
      if (mounted) setState(() => _error = transferErrorText(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final l = AppLocalizations.of(context);
    final opened = _opened!;
    if (_mode == ImportMode.replace) {
      final ok = await showPaperConfirm(
        context,
        title: l.transferOverwriteTitle,
        message: l.transferOverwriteBody,
        confirmLabel: l.transferOverwriteConfirm,
        cancelLabel: l.commonCancel,
        destructive: true,
        icon: Icons.delete_sweep_outlined,
      );
      if (!ok || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await getIt<VaultExportService>().performSelectiveImport(
        backup: opened,
        mode: _mode,
        typeFilter: {..._types},
        folderFilter: {..._folders},
      );
      // Sin pantalla, dispose ya cerró el respaldo.
      if (!mounted) return;
      ref.read(credentialsNotifierProvider.notifier).refresh();
      ref.read(foldersNotifierProvider.notifier).refresh();
      // Primero el paso 3 y luego cerrar: el paso 2 lee el respaldo abierto y
      // un cuadro entre medias (el teclado al irse) lo leía ya cerrado.
      setState(() {
        _done = result;
        _step = 2;
      });
      await _close();
    } catch (e) {
      if (mounted) setState(() => _error = transferErrorText(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final backup = _step == 0 && _source == _Source.backup;
    final (title, subtitle, body) = switch (_step) {
      0 when backup => (
        l.importFromBackup,
        l.importFromBackupDetail,
        _backupPassword(l),
      ),
      0 => (l.importFromTitle, l.importFromSubtitle, _from(l)),
      1 => (
        l.importWhatTitle,
        l.importWhatSubtitle(_opened!.items.length),
        _what(l, _opened!),
      ),
      _ => (l.importDoneTitle, null, _finished(l)),
    };
    return TransferFlowScaffold(
      title: l.settingsImportTitle,
      step: _step,
      total: 3,
      stepTitle: title,
      stepSubtitle: subtitle,
      canLeave: _step == 2 || _busy,
      stay: backup && !_busy,
      onBack: _back,
      children: body,
    );
  }

  List<Widget> _from(AppLocalizations l) {
    final t = Theme.of(context).textTheme;
    return [
      SettingGroup(
        children: [
          SettingLink(
            icon: Icons.lock_outline,
            label: l.importFromBackup,
            detail: l.importFromBackupDetail,
            onTap: _busy
                ? null
                : () => setState(() {
                    _source = _Source.backup;
                    _error = null;
                  }),
          ),
          SettingLink(
            icon: Icons.description_outlined,
            label: l.importFromCsv,
            detail: l.importFromCsvDetail,
            onTap: _busy ? null : () => _pick(_Source.csv),
          ),
          SettingLink(
            icon: Icons.pin_outlined,
            label: l.importFromOtp,
            detail: l.importFromOtpDetail,
            onTap: _busy ? null : () => _pick(_Source.otpauth),
          ),
        ],
      ),
      const SizedBox(height: AppSpace.xl),
      if (_error != null)
        TransferErrorNotice(_error!)
      else if (_busy)
        Center(
          child: Text(
            l.commonLoading,
            style: t.bodyMedium!.copyWith(color: context.palette.inkSoft),
          ),
        ),
    ];
  }

  /// El respaldo pide su contrasena antes de elegir el archivo; volver regresa a las fuentes.
  List<Widget> _backupPassword(AppLocalizations l) => [
    SecretField(
      controller: _password,
      label: l.transferBackupPasswordLabel,
      helper: l.transferImportPasswordInfo,
      revealTooltip: l.commonShowPassword,
      hideTooltip: l.commonHidePassword,
      autofocus: true,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _busy ? null : _pick(_Source.backup),
    ),
    const SizedBox(height: AppSpace.lg),
    if (_error != null) TransferErrorNotice(_error!),
    PaperButton(
      label: l.importChooseFile,
      icon: Icons.folder_open_outlined,
      expand: true,
      busy: _busy,
      onPressed: _busy ? null : () => _pick(_Source.backup),
    ),
  ];

  static String _typeLabel(AppLocalizations l, CredentialType t) => switch (t) {
    CredentialType.password => l.transferTypePasswords,
    CredentialType.apiKey => l.transferTypeApiKeys,
    CredentialType.secureNote => l.transferTypeSecureNotes,
    CredentialType.totp => l.transferTypeTotp,
    CredentialType.passkey => l.transferTypePasskeys,
    CredentialType.sshKey => l.transferTypeSshKeys,
  };

  List<Widget> _what(AppLocalizations l, DecryptedBackup opened) {
    final items = opened.items;
    final typeCounts = <CredentialType, int>{};
    final folderCounts = <String, int>{};
    for (final i in items) {
      typeCounts[i.type] = (typeCounts[i.type] ?? 0) + 1;
      folderCounts[i.folderKey] = (folderCounts[i.folderKey] ?? 0) + 1;
    }
    final names = opened.folderNames;
    final folderKeys = folderCounts.keys.toList()
      ..sort((a, b) {
        if (a == kNoFolderFilterId) return 1;
        if (b == kNoFolderFilterId) return -1;
        return (names[a] ?? a).toLowerCase().compareTo(
          (names[b] ?? b).toLowerCase(),
        );
      });
    final picked = items
        .where((i) => _types.contains(i.type) && _folders.contains(i.folderKey))
        .toList();
    final duplicates = picked.where((i) => i.duplicate).length;
    final t = Theme.of(context).textTheme;

    Widget pills<T>(
      Iterable<T> keys,
      Set<T> selected,
      String Function(T) label,
    ) => Wrap(
      spacing: AppSpace.sm,
      runSpacing: AppSpace.sm,
      children: [
        for (final k in keys)
          FilterPill(
            label: label(k),
            selected: selected.contains(k),
            onTap: () => setState(() {
              if (!selected.remove(k)) selected.add(k);
            }),
          ),
      ],
    );

    return [
      if (opened.skipped > 0) ...[
        Notice(
          title: l.importSkipped(opened.skipped),
          tone: SafetyTone.weak,
          icon: Icons.help_outline,
        ),
        const SizedBox(height: AppSpace.lg),
      ],
      SectionLabel(l.transferSectionTypes),
      pills<CredentialType>(
        typeCounts.keys,
        _types,
        (k) => l.backupFolderCount(_typeLabel(l, k), typeCounts[k]!),
      ),
      if (folderKeys.length > 1 || folderKeys.first != kNoFolderFilterId) ...[
        const SizedBox(height: AppSpace.lg),
        SectionLabel(l.transferSectionFolders),
        pills<String>(
          folderKeys,
          _folders,
          (k) => l.backupFolderCount(
            k == kNoFolderFilterId ? l.transferNoFolder : (names[k] ?? k),
            folderCounts[k]!,
          ),
        ),
      ],
      if (duplicates > 0) ...[
        const SizedBox(height: AppSpace.lg),
        Notice(
          title: l.transferDuplicatesWarning(duplicates),
          tone: SafetyTone.neutral,
          icon: Icons.copy_all_outlined,
        ),
      ],
      const SizedBox(height: AppSpace.lg),
      SectionLabel(l.transferImportModeLabel),
      Wrap(
        spacing: AppSpace.sm,
        runSpacing: AppSpace.sm,
        children: [
          FilterPill(
            label: l.importModeMerge,
            selected: _mode == ImportMode.merge,
            onTap: () => setState(() => _mode = ImportMode.merge),
          ),
          FilterPill(
            label: l.importModeReplace,
            selected: _mode == ImportMode.replace,
            onTap: () => setState(() => _mode = ImportMode.replace),
          ),
        ],
      ),
      if (_mode == ImportMode.replace) ...[
        const SizedBox(height: AppSpace.sm),
        Text(
          l.importModeReplaceDetail,
          style: t.bodySmall!.copyWith(color: context.palette.breach),
        ),
      ],
      const SizedBox(height: AppSpace.xl),
      if (_error != null) TransferErrorNotice(_error!),
      if (_mode == ImportMode.replace)
        PaperButton.destructive(
          label: l.transferImportConfirm,
          expand: true,
          busy: _busy,
          onPressed: picked.isEmpty || _busy ? null : _import,
        )
      else
        PaperButton(
          label: l.transferImportConfirm,
          icon: Icons.download_outlined,
          expand: true,
          busy: _busy,
          onPressed: picked.isEmpty || _busy ? null : _import,
        ),
      if (picked.isEmpty) ...[
        const SizedBox(height: AppSpace.sm),
        Text(
          l.transferNothingSelected,
          textAlign: TextAlign.center,
          style: t.bodySmall!.copyWith(color: context.palette.inkSoft),
        ),
      ],
    ];
  }

  List<Widget> _finished(AppLocalizations l) {
    final done = _done!;
    return [
      Notice(
        title: l.transferSummary(
          done.credentialsImported,
          done.foldersImported,
        ),
        tone: SafetyTone.sound,
        icon: Icons.check_circle_outline,
      ),
      const SizedBox(height: AppSpace.xl),
      PaperButton(
        label: l.flowDone,
        expand: true,
        onPressed: () => Navigator.of(context).pop(),
      ),
    ];
  }
}
