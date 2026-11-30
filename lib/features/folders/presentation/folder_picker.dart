import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/kit/kit.dart';
import '../application/folders_provider.dart';
import '../domain/entities/folder.dart';
import '../domain/folder_tree.dart';
import 'folder_actions.dart';

/// Lo que se eligió en [showFolderPicker]: [id] `null` es la bóveda (sin
/// carpeta). Que el resultado entero sea `null` quiere decir que se cerró.
typedef FolderPick = ({String? id});

/// Hoja para elegir una carpeta (PAN-5): "sin carpeta" arriba ([noneLabel]:
/// "Toda la bóveda" al filtrar, "Sin carpeta" al mover) y el árbol entero
/// abierto debajo, sangrado por nivel (nada escondido). "Nueva carpeta" la crea
/// en la raíz y la devuelve elegida.
Future<FolderPick?> showFolderPicker(
  BuildContext context, {
  required String title,
  required String noneLabel,
  String? selectedId,
}) {
  return showPaperSheet<FolderPick>(
    context,
    title: title,
    builder: (_) =>
        _FolderPickerBody(selectedId: selectedId, noneLabel: noneLabel),
  );
}

class _FolderPickerBody extends ConsumerWidget {
  const _FolderPickerBody({required this.selectedId, required this.noneLabel});

  final String? selectedId;
  final String noneLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final folders =
        ref.watch(foldersNotifierProvider).value ?? const <Folder>[];

    final rows = <Widget>[
      SheetActionTile(
        action: SheetAction(
          label: noneLabel,
          icon: Icons.inventory_2_outlined,
          selected: selectedId == null,
          onSelected: () {},
        ),
        onTap: () => Navigator.of(context).pop<FolderPick>((id: null)),
      ),
    ];
    void walk(String? parentId, int depth) {
      // El tope evita un ciclo si llegara uno por sync.
      if (depth > 32) return;
      for (final f in folderChildren(folders, parentId)) {
        rows.add(
          Padding(
            padding: EdgeInsetsDirectional.only(start: AppSpace.xl * depth),
            child: SheetActionTile(
              action: SheetAction(
                label: f.name,
                icon: Icons.folder_outlined,
                selected: f.id == selectedId,
                onSelected: () {},
              ),
              onTap: () => Navigator.of(context).pop<FolderPick>((id: f.id)),
            ),
          ),
        );
        walk(f.id, depth + 1);
      }
    }

    walk(null, 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ...rows,
        const SizedBox(height: AppSpace.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: PaperButton.secondary(
              label: l.folderNew,
              icon: Icons.create_new_folder_outlined,
              onPressed: () async {
                final created = await promptCreateFolder(context, ref);
                if (created != null && context.mounted) {
                  Navigator.of(context).pop<FolderPick>((id: created.id));
                }
              },
            ),
          ),
        ),
      ],
    );
  }
}
