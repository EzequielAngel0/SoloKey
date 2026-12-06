import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/auth_helper.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/utils/relative_time.dart';
import '../../../shared/widgets/kit/kit.dart';
import '../../folders/application/folders_provider.dart';
import '../application/secure_file_import.dart';
import '../application/secure_files_provider.dart';
import '../application/secure_files_view.dart';
import '../domain/entities/secure_file.dart';

/// Archivos seguros (PAN-8): una lista donde cada archivo tiene a la vista Abrir (las imagenes, solo en RAM),
/// Guardar una copia y Borrar; renombrar, la nota, la carpeta y favorito van en Editar. Arriba, anadir (y en la
/// computadora, arrastrar). Cifrados en disco con la boveda; abrir, guardar y borrar piden verificar.
class SecureFilesScreen extends ConsumerStatefulWidget {
  const SecureFilesScreen({super.key, this.embedded = false});

  /// Panel del escritorio: sin flecha de volver.
  final bool embedded;

  @override
  ConsumerState<SecureFilesScreen> createState() => _SecureFilesScreenState();
}

class _SecureFilesScreenState extends ConsumerState<SecureFilesScreen> {
  bool _busy = false;
  bool _dragging = false;

  /// (hechos, total) mientras se cifra un lote.
  ({int done, int total})? _progress;

  String _query = '';
  SecureFilesSort _sort = SecureFilesSort.recent;

  static bool get _desktop =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _addFromPicker() async {
    final picked = await FilePicker.pickFiles();
    if (picked.isEmpty || !mounted) return;
    final files = <({String name, Uint8List bytes})>[
      for (final f in picked) (name: f.name, bytes: await f.readAsBytes()),
    ];
    if (mounted) await _addAll(files);
  }

  Future<void> _addAll(List<({String name, Uint8List bytes})> files) async {
    if (files.isEmpty) return;
    final l = AppLocalizations.of(context);

    // El tope por archivo, antes de nada: un archivo enorme no llena la memoria.
    final tooLarge = <String>[];
    final accepted = <({String name, Uint8List bytes})>[];
    for (final f in files) {
      if (isWithinSecureFileLimit(f.bytes.length)) {
        accepted.add(f);
      } else {
        tooLarge.add(f.name);
      }
    }
    if (accepted.isEmpty) {
      return _snack(
        tooLarge.length == 1
            ? l.secureFilesTooLarge(
                tooLarge.first,
                formatFileSize(kMaxSecureFileBytes),
              )
            : l.secureFilesSkippedLarge(tooLarge.length),
      );
    }

    // Un nombre que ya esta no se pisa: se numera.
    final existing = <String>{
      for (final f in ref.read(secureFilesNotifierProvider).value ?? []) f.name,
    };
    setState(() {
      _busy = true;
      _progress = (done: 0, total: accepted.length);
    });
    var ok = 0;
    String? lastName;
    try {
      final notifier = ref.read(secureFilesNotifierProvider.notifier);
      for (final f in accepted) {
        final name = uniqueSecureFileName(f.name, existing);
        existing.add(name);
        await notifier.addFile(name: name, bytes: f.bytes);
        lastName = name;
        ok++;
        if (mounted) {
          setState(() => _progress = (done: ok, total: accepted.length));
        }
      }
      _snack(
        [
          ok == 1
              ? l.secureFilesAddedSummary(lastName ?? accepted.first.name)
              : l.secureFilesAddedCount(ok),
          if (tooLarge.isNotEmpty) l.secureFilesSkippedLarge(tooLarge.length),
        ].join('. '),
      );
    } catch (e) {
      _snack(l.secureFilesAddError('$e'));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  Future<void> _onDrop(DropDoneDetails detail) async {
    setState(() => _dragging = false);
    final files = <({String name, Uint8List bytes})>[];
    for (final x in detail.files) {
      try {
        files.add((name: x.name, bytes: await x.readAsBytes()));
      } catch (_) {
        // Una carpeta soltada no se lee: se salta.
      }
    }
    if (mounted) await _addAll(files);
  }

  /// Descifra la imagen en RAM (tras verificar) y la muestra; al cerrar se pone a cero, nunca va a disco.
  Future<void> _open(SecureFile file) async {
    final l = AppLocalizations.of(context);
    final ok = await AuthHelper.requireAuth(
      context,
      reason: l.secureFilesAuthReason,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    Uint8List? bytes;
    try {
      bytes = await ref
          .read(secureFileRepositoryProvider)
          .readDecrypted(file.id);
    } catch (e) {
      _snack(l.secureFilesPreviewError('$e'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (bytes == null) return;
    if (!mounted) return bytes.fillRange(0, bytes.length, 0);
    await showDialog<void>(
      context: context,
      builder: (_) => _ImagePreview(name: file.name, bytes: bytes!),
    );
  }

  Future<void> _save(SecureFile file) async {
    final l = AppLocalizations.of(context);
    final ok = await AuthHelper.requireAuth(
      context,
      reason: l.secureFilesAuthReason,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    Uint8List? bytes;
    try {
      bytes = await ref
          .read(secureFileRepositoryProvider)
          .readDecrypted(file.id);
      // file_picker 13 escribe los bytes en todos los sistemas.
      final saved = await FilePicker.saveFile(
        dialogTitle: l.secureFilesExport,
        fileName: file.name,
        bytes: bytes,
      );
      if (saved != null) _snack(l.secureFilesSaved);
    } catch (e) {
      _snack(l.secureFilesExportError('$e'));
    } finally {
      bytes?.fillRange(0, bytes.length, 0);
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(SecureFile file) async {
    final l = AppLocalizations.of(context);
    final ok = await showPaperConfirm(
      context,
      title: l.secureFilesDeleteConfirmTitle,
      message: l.secureFilesDeleteConfirmBody(file.name),
      confirmLabel: l.secureFilesDelete,
      cancelLabel: l.commonCancel,
      destructive: true,
      icon: Icons.delete_outline,
    );
    if (!ok || !mounted) return;
    final verified = await AuthHelper.requireAuth(
      context,
      reason: l.secureFilesAuthReason,
    );
    if (!verified || !mounted) return;
    try {
      await ref.read(secureFilesNotifierProvider.notifier).deleteFile(file.id);
      _snack(l.secureFilesDeleted);
    } catch (e) {
      _snack(l.secureFilesExportError('$e'));
    }
  }

  Future<void> _edit(SecureFile file) async {
    final l = AppLocalizations.of(context);
    final notifier = ref.read(secureFilesNotifierProvider.notifier);
    await showPaperActions(
      context,
      title: file.name,
      actions: [
        SheetAction(
          label: l.secureFilesRename,
          icon: Icons.drive_file_rename_outline,
          onSelected: () => _rename(file),
        ),
        SheetAction(
          label: l.secureFilesEditNote,
          icon: Icons.sticky_note_2_outlined,
          detail: file.note,
          onSelected: () => _note(file),
        ),
        SheetAction(
          label: l.secureFilesMove,
          icon: Icons.drive_file_move_outline,
          onSelected: () => _move(file),
        ),
        SheetAction(
          label: l.secureFilesFavorite,
          icon: file.isFavorite ? Icons.star : Icons.star_border,
          selected: file.isFavorite,
          onSelected: () => notifier.toggleFavorite(file),
        ),
      ],
    );
  }

  Future<String?> _askText({
    required String title,
    required String initial,
    String? label,
    String? hint,
    bool multiline = false,
  }) {
    final l = AppLocalizations.of(context);
    final ctrl = TextEditingController(text: initial);
    return showPaperSheet<String>(
      context,
      title: title,
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: ctrl,
            autofocus: true,
            minLines: multiline ? 2 : 1,
            maxLines: multiline ? 4 : 1,
            decoration: InputDecoration(labelText: label, hintText: hint),
            onSubmitted: multiline
                ? null
                : (v) => Navigator.of(sheet).pop(v.trim()),
          ),
          const SizedBox(height: AppSpace.lg),
          PaperButton(
            label: l.commonSave,
            expand: true,
            onPressed: () => Navigator.of(
              sheet,
            ).pop(multiline ? ctrl.text : ctrl.text.trim()),
          ),
        ],
      ),
    ).whenComplete(ctrl.dispose);
  }

  Future<void> _rename(SecureFile file) async {
    final l = AppLocalizations.of(context);
    final name = await _askText(
      title: l.secureFilesRenameTitle,
      initial: file.name,
      label: l.folderNewNameLabel,
    );
    if (name == null || name.isEmpty || name == file.name || !mounted) return;
    await ref.read(secureFilesNotifierProvider.notifier).rename(file, name);
  }

  Future<void> _note(SecureFile file) async {
    final l = AppLocalizations.of(context);
    final note = await _askText(
      title: l.secureFilesEditNote,
      initial: file.note ?? '',
      hint: l.secureFilesNoteHint,
      multiline: true,
    );
    if (note == null || !mounted) return;
    await ref.read(secureFilesNotifierProvider.notifier).updateNote(file, note);
  }

  Future<void> _move(SecureFile file) async {
    final l = AppLocalizations.of(context);
    final folders = ref.read(foldersNotifierProvider).value ?? [];
    final notifier = ref.read(secureFilesNotifierProvider.notifier);
    await showPaperActions(
      context,
      title: l.secureFilesMoveTitle,
      actions: [
        SheetAction(
          label: l.transferNoFolder,
          icon: Icons.folder_off_outlined,
          selected: file.folderId == null,
          onSelected: () => notifier.moveToFolder(file, null),
        ),
        for (final f in folders)
          SheetAction(
            label: f.name,
            icon: Icons.folder_outlined,
            selected: file.folderId == f.id,
            onSelected: () => notifier.moveToFolder(file, f.id),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final filesAsync = ref.watch(secureFilesNotifierProvider);
    final folders = ref.watch(foldersNotifierProvider).value ?? [];
    final folderNames = {for (final f in folders) f.id: f.name};
    final files = filesAsync.value ?? const <SecureFile>[];
    final visible = visibleSecureFiles(files, query: _query, sort: _sort);

    final add = PaperButton(
      label: l.secureFilesAdd,
      icon: Icons.add,
      busy: _busy,
      onPressed: _busy ? null : _addFromPicker,
    );

    final list = ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.lg,
        AppSpace.md,
        AppSpace.lg,
        AppSpace.xxl,
      ),
      children: [
        Wrap(
          spacing: AppSpace.md,
          runSpacing: AppSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            add,
            if (_desktop)
              Text(
                l.secureFilesDropLine,
                style: t.bodySmall!.copyWith(color: p.inkSoft),
              ),
          ],
        ),
        if (_progress != null) ...[
          const SizedBox(height: AppSpace.md),
          Text(
            l.secureFilesProcessing(_progress!.done, _progress!.total),
            style: t.bodyMedium!.copyWith(color: p.inkSoft),
          ),
        ],
        const SizedBox(height: AppSpace.lg),
        if (filesAsync.isLoading && files.isEmpty)
          Center(child: CircularProgressIndicator(color: p.ink))
        else if (filesAsync.hasError)
          Notice(
            title: '${filesAsync.error}',
            tone: SafetyTone.breach,
            icon: Icons.error_outline,
          )
        else if (files.isEmpty)
          Notice(
            title: l.secureFilesEmptyTitle,
            message: l.secureFilesEmptyDesc,
            icon: Icons.folder_zip_outlined,
          )
        else ...[
          SearchField(
            hint: l.secureFilesSearchHint,
            clearTooltip: l.commonClear,
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: AppSpace.md),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              for (final (sort, label) in [
                (SecureFilesSort.recent, l.secureFilesSortRecent),
                (SecureFilesSort.name, l.secureFilesSortName),
                (SecureFilesSort.size, l.secureFilesSortSize),
              ])
                FilterPill(
                  label: label,
                  selected: _sort == sort,
                  onTap: () => setState(() => _sort = sort),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.lg),
          if (visible.isEmpty)
            Text(
              l.secureFilesNoResults,
              style: t.bodyMedium!.copyWith(color: p.inkSoft),
            ),
          for (final (i, f) in visible.indexed) ...[
            if (i > 0)
              Divider(
                height: AppSpace.xl,
                thickness: AppDepth.hairline,
                color: p.rule,
              ),
            _FileRow(
              file: f,
              folderName: f.folderId == null ? null : folderNames[f.folderId],
              busy: _busy,
              onOpen: isPreviewableImage(f.mimeHint) ? () => _open(f) : null,
              onSave: () => _save(f),
              onDelete: () => _delete(f),
              onEdit: () => _edit(f),
            ),
          ],
        ],
      ],
    );

    return Scaffold(
      appBar: PaperTopBar(
        title: l.secureFilesTitle,
        automaticallyImplyLeading: !widget.embedded,
        textScale: MediaQuery.textScalerOf(context).scale(1),
      ),
      body: DropTarget(
        onDragDone: _onDrop,
        onDragEntered: (_) => setState(() => _dragging = true),
        onDragExited: (_) => setState(() => _dragging = false),
        child: Stack(
          children: [
            Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: list,
              ),
            ),
            if (_dragging)
              Positioned.fill(
                child: Container(
                  margin: const EdgeInsets.all(AppSpace.md),
                  decoration: BoxDecoration(
                    color: p.inset,
                    borderRadius: AppRadius.cardAll,
                    border: Border.all(color: p.ruleStrong, width: 2),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.file_download_outlined,
                          size: 48,
                          color: p.ink,
                        ),
                        const SizedBox(height: AppSpace.md),
                        Text(
                          l.secureFilesDropHint,
                          textAlign: TextAlign.center,
                          style: t.titleMedium!.copyWith(color: p.ink),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({
    required this.file,
    required this.folderName,
    required this.busy,
    required this.onOpen,
    required this.onSave,
    required this.onDelete,
    required this.onEdit,
  });

  final SecureFile file;
  final String? folderName;
  final bool busy;

  /// Solo las imagenes se abren (en RAM).
  final VoidCallback? onOpen;
  final VoidCallback onSave;
  final VoidCallback onDelete;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final locale = Localizations.localeOf(context).languageCode;
    final meta = [
      formatFileSize(file.sizeBytes),
      relativeTime(l, file.createdAt, locale: locale),
      ?folderName,
    ].join(' · ');
    final typeLabel = file.mimeHint == null
        ? l.secureFilesFileGeneric
        : l.secureFilesFileTypeLabel(file.mimeHint!.toUpperCase());

    // Sin caja (PAN-18); el lector dice el tipo y el nombre del archivo al entrar a la fila.
    return Semantics(
      container: true,
      label: '$typeLabel, ${file.name}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(_iconFor(file.mimeHint), color: p.inkSoft),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      file.name,
                      style: t.titleSmall!.copyWith(color: p.ink),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(meta, style: t.bodySmall!.copyWith(color: p.inkSoft)),
                    if (file.note != null && file.note!.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.xs),
                      Text(
                        file.note!,
                        style: t.bodySmall!.copyWith(color: p.inkFaint),
                      ),
                    ],
                  ],
                ),
              ),
              if (file.isFavorite) ...[
                const SizedBox(width: AppSpace.sm),
                StatePill(
                  label: l.secureFilesFavorite,
                  tone: SafetyTone.neutral,
                  icon: Icons.star,
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              if (onOpen != null)
                PaperButton.secondary(
                  label: l.secureFilesOpen,
                  icon: Icons.visibility_outlined,
                  onPressed: busy ? null : onOpen,
                ),
              PaperButton.secondary(
                label: l.secureFilesExport,
                icon: Icons.save_alt_outlined,
                onPressed: busy ? null : onSave,
              ),
              PaperButton.quiet(
                label: l.commonEdit,
                icon: Icons.edit_outlined,
                onPressed: busy ? null : onEdit,
              ),
              PaperButton.destructive(
                label: l.secureFilesDelete,
                icon: Icons.delete_outline,
                onPressed: busy ? null : onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }

  static IconData _iconFor(String? ext) => switch (ext) {
    'json' => Icons.data_object,
    'pem' || 'key' || 'ppk' || 'pub' => Icons.vpn_key_outlined,
    'txt' || 'md' => Icons.description_outlined,
    'zip' || 'tar' || 'gz' => Icons.folder_zip_outlined,
    'png' || 'jpg' || 'jpeg' || 'gif' => Icons.image_outlined,
    'pdf' => Icons.picture_as_pdf_outlined,
    _ => Icons.insert_drive_file_outlined,
  };
}

/// La imagen descifrada, solo en RAM: al cerrar se pone a cero y sale del cache.
class _ImagePreview extends StatefulWidget {
  const _ImagePreview({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;

  @override
  State<_ImagePreview> createState() => _ImagePreviewState();
}

class _ImagePreviewState extends State<_ImagePreview> {
  late final MemoryImage _image = MemoryImage(widget.bytes);

  @override
  void dispose() {
    _image.evict();
    widget.bytes.fillRange(0, widget.bytes.length, 0);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final p = context.palette;
    return Dialog.fullscreen(
      backgroundColor: p.paper,
      child: Scaffold(
        appBar: PaperTopBar(
          title: widget.name,
          automaticallyImplyLeading: false,
          textScale: MediaQuery.textScalerOf(context).scale(1),
          actions: [
            IconButton(
              icon: Icon(Icons.close, color: p.ink),
              tooltip: l.commonClose,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
        body: InteractiveViewer(
          minScale: 0.5,
          maxScale: 5,
          child: Center(
            child: Image(
              image: _image,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => Padding(
                padding: const EdgeInsets.all(AppSpace.xl),
                child: Text(
                  l.secureFilesPreviewUnsupported,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.inkSoft),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
