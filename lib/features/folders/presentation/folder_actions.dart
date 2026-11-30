import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/kit/kit.dart';
import '../../credentials/application/credentials_provider.dart';
import '../application/folders_provider.dart';
import '../domain/entities/folder.dart';

/// Los flujos de carpeta en UN lugar (PAN-5): crear, renombrar, administrar y
/// borrar, con el kit, iguales en el celular y en el escritorio. Las carpetas
/// van en tinta: en Tinta y papel el único color es el estado de seguridad
/// (ADR-0013), así que ya no se elige color.

/// Pide el nombre y crea la carpeta bajo [parentId] (`null` = raíz). Devuelve
/// la carpeta nueva, o `null` si se canceló o quedó vacío.
Future<Folder?> promptCreateFolder(
  BuildContext context,
  WidgetRef ref, {
  String? parentId,
}) async {
  final l = AppLocalizations.of(context);
  final name = await promptFolderName(
    context,
    title: parentId == null ? l.folderNew : l.folderNewSubfolder,
    confirmLabel: l.commonCreate,
  );
  if (name == null) return null;
  return ref
      .read(foldersNotifierProvider.notifier)
      .createFolder(name: name, parentId: parentId);
}

/// Pide el nombre nuevo de [folder] y lo guarda.
Future<void> promptRenameFolder(
  BuildContext context,
  WidgetRef ref,
  Folder folder,
) async {
  final l = AppLocalizations.of(context);
  final name = await promptFolderName(
    context,
    title: l.folderRenameTitle,
    confirmLabel: l.commonSave,
    initial: folder.name,
  );
  if (name == null || name == folder.name) return;
  await ref
      .read(foldersNotifierProvider.notifier)
      .updateFolder(folder.copyWith(name: name));
}

/// La hoja de una carpeta, con todo a la vista: renombrar, crear subcarpeta,
/// favorita y borrar (lo último, en rojo). [onDeleted] corre si se borró.
Future<void> showFolderManageSheet(
  BuildContext context,
  WidgetRef ref,
  Folder folder, {
  VoidCallback? onDeleted,
}) {
  final l = AppLocalizations.of(context);
  return showPaperActions(
    context,
    title: folder.name,
    actions: [
      SheetAction(
        label: l.folderRename,
        icon: Icons.edit_outlined,
        onSelected: () => promptRenameFolder(context, ref, folder),
      ),
      SheetAction(
        label: l.folderNewSubfolder,
        icon: Icons.create_new_folder_outlined,
        onSelected: () => promptCreateFolder(context, ref, parentId: folder.id),
      ),
      SheetAction(
        label: folder.isFavorite ? l.detailRemoveFavorite : l.detailAddFavorite,
        icon: folder.isFavorite ? Icons.star : Icons.star_border,
        onSelected: () => ref
            .read(foldersNotifierProvider.notifier)
            .toggleFavorite(folder.id),
      ),
      SheetAction(
        label: l.folderDeleteTitle,
        icon: Icons.delete_outline,
        detail: l.folderDeleteKeepsItems,
        destructive: true,
        onSelected: () =>
            confirmDeleteFolder(context, ref, folder, onDeleted: onDeleted),
      ),
    ],
  );
}

/// Borra [folder] sin borrar nada de adentro: se elige a dónde pasan sus
/// subcarpetas y credenciales (la carpeta de arriba o la bóveda). Corre
/// [onDeleted] tras borrar.
Future<void> confirmDeleteFolder(
  BuildContext context,
  WidgetRef ref,
  Folder folder, {
  VoidCallback? onDeleted,
}) async {
  final l = AppLocalizations.of(context);
  final folders = ref.read(foldersNotifierProvider).value ?? const <Folder>[];
  final parent = folder.parentId == null
      ? null
      : folders.where((f) => f.id == folder.parentId).firstOrNull;
  // Se toma antes: si [onDeleted] cierra la pantalla, el aviso igual sale.
  final messenger = ScaffoldMessenger.maybeOf(context);

  String? destination;
  var chosen = false;
  await showPaperActions(
    context,
    title: l.folderDeleteTitle,
    message: l.folderDeleteKeepBody(folder.name),
    actions: [
      if (parent != null)
        SheetAction(
          label: l.folderDeleteMoveTo(parent.name),
          icon: Icons.drive_file_move_outline,
          destructive: true,
          onSelected: () {
            chosen = true;
            destination = parent.id;
          },
        ),
      SheetAction(
        label: l.folderDeleteMoveToVault,
        icon: Icons.inventory_2_outlined,
        destructive: true,
        onSelected: () => chosen = true,
      ),
    ],
  );
  if (!chosen) return;

  // Primero las credenciales (cambio de columna, sube updatedAt para el sync),
  // luego las subcarpetas y la fila de la carpeta.
  await ref
      .read(credentialsNotifierProvider.notifier)
      .reassignFolder(folder.id, destination);
  await ref
      .read(foldersNotifierProvider.notifier)
      .deleteFolder(folder.id, reparentSubfoldersTo: destination);
  onDeleted?.call();
  messenger?.showSnackBar(SnackBar(content: Text(l.folderDeleted)));
}

/// Diálogo de un solo campo para el nombre de una carpeta. Devuelve el nombre
/// sin espacios a los lados, o `null` si se canceló o quedó vacío.
Future<String?> promptFolderName(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String initial = '',
}) async {
  final name = await showDialog<String>(
    context: context,
    animationStyle: AppMotion.style(context),
    builder: (_) => _FolderNameDialog(
      title: title,
      confirmLabel: confirmLabel,
      initial: initial,
    ),
  );
  final trimmed = name?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

class _FolderNameDialog extends StatefulWidget {
  const _FolderNameDialog({
    required this.title,
    required this.confirmLabel,
    required this.initial,
  });

  final String title;
  final String confirmLabel;
  final String initial;

  @override
  State<_FolderNameDialog> createState() => _FolderNameDialogState();
}

class _FolderNameDialogState extends State<_FolderNameDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    if (_name.text.trim().isNotEmpty) Navigator.of(context).pop(_name.text);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpace.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text(widget.title, style: t.titleLarge),
              ),
              const SizedBox(height: AppSpace.lg),
              TextField(
                controller: _name,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: l.folderNameLabel,
                  hintText: l.folderNameHint,
                ),
              ),
              const SizedBox(height: AppSpace.xl),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _name,
                builder: (context, value, _) => Wrap(
                  alignment: WrapAlignment.end,
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.sm,
                  children: [
                    PaperButton.quiet(
                      label: l.commonCancel,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    PaperButton(
                      label: widget.confirmLabel,
                      onPressed: value.text.trim().isEmpty ? null : _submit,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
