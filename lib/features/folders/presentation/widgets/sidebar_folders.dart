import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../shared/widgets/kit/kit.dart';
import '../../../credentials/application/credentials_provider.dart';
import '../../../credentials/presentation/vault/vault_list.dart';
import '../../application/folders_provider.dart';
import '../../domain/entities/folder.dart';
import '../../domain/folder_tree.dart';
import '../folder_actions.dart';

/// Las carpetas en la barra lateral del escritorio (PAN-5): el árbol entero a
/// la vista bajo "Bóveda". Un clic filtra la bóveda por esa carpeta; soltar
/// encima una fila arrastrada la mueve ahí. Administrar (renombrar, borrar)
/// está junto a la ruta de la carpeta, en la lista.
class SidebarFolders extends ConsumerWidget {
  const SidebarFolders({
    super.key,
    required this.selectedId,
    required this.onPick,
  });

  /// La carpeta que filtra la bóveda hoy, si la bóveda está a la vista.
  final String? selectedId;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final p = context.palette;
    final folders =
        ref.watch(foldersNotifierProvider).value ?? const <Folder>[];

    final rows = <Widget>[];
    void walk(String? parentId, int depth) {
      if (depth > 32) return; // un ciclo llegado por sync no cuelga la app
      for (final f in folderChildren(folders, parentId)) {
        rows.add(
          SidebarFolderDrop(
            folderId: f.id,
            builder: (hovering) => _FolderRow(
              folder: f,
              depth: depth,
              selected: f.id == selectedId,
              hovering: hovering,
              onTap: () => onPick(f.id),
            ),
          ),
        );
        walk(f.id, depth + 1);
      }
    }

    walk(null, 0);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.md,
        AppSpace.xs,
        AppSpace.sm,
        AppSpace.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: AppSpace.md,
                    ),
                    child: Text(
                      l.navFolders,
                      style: Theme.of(
                        context,
                      ).textTheme.labelLarge!.copyWith(color: p.inkSoft),
                    ),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.create_new_folder_outlined, size: 20),
                tooltip: l.desktopNewFolderTooltip,
                onPressed: () async {
                  final created = await promptCreateFolder(context, ref);
                  if (created != null) onPick(created.id);
                },
              ),
            ],
          ),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.md,
                vertical: AppSpace.xs,
              ),
              child: Text(
                l.sidebarFoldersEmpty,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall!.copyWith(color: p.inkFaint),
              ),
            ),
          ...rows,
        ],
      ),
    );
  }
}

/// Recibe las filas arrastradas de la bóveda y las mueve a [folderId] (`null`
/// es la bóveda, sin carpeta), con un aviso.
class SidebarFolderDrop extends ConsumerWidget {
  const SidebarFolderDrop({
    super.key,
    required this.folderId,
    required this.builder,
  });

  final String? folderId;
  final Widget Function(bool hovering) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DragTarget<VaultDragIds>(
      onAcceptWithDetails: (d) async {
        final l = AppLocalizations.of(context);
        final messenger = ScaffoldMessenger.maybeOf(context);
        await ref
            .read(credentialsNotifierProvider.notifier)
            .moveManyToFolder(d.data.ids, folderId);
        messenger?.showSnackBar(
          SnackBar(
            content: Text(l.vaultMovedCount(d.data.ids.length)),
            duration: const Duration(seconds: 2),
          ),
        );
      },
      builder: (context, candidate, _) => builder(candidate.isNotEmpty),
    );
  }
}

class _FolderRow extends StatelessWidget {
  const _FolderRow({
    required this.folder,
    required this.depth,
    required this.selected,
    required this.hovering,
    required this.onTap,
  });

  final Folder folder;
  final int depth;
  final bool selected;
  final bool hovering;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.controlAll,
          child: AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.quick),
            constraints: const BoxConstraints(minHeight: 40),
            padding: EdgeInsetsDirectional.only(
              start: AppSpace.md + AppSpace.lg * depth,
              end: AppSpace.sm,
              top: AppSpace.xs,
              bottom: AppSpace.xs,
            ),
            decoration: BoxDecoration(
              color: selected || hovering ? p.inset : null,
              borderRadius: AppRadius.controlAll,
              border: hovering ? Border.all(color: p.ruleStrong) : null,
            ),
            child: Row(
              children: [
                Icon(
                  selected ? Icons.folder : Icons.folder_outlined,
                  size: 18,
                  color: selected ? p.ink : p.inkSoft,
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text(
                    folder.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.bodyMedium!.copyWith(
                      color: p.ink,
                      fontWeight: selected ? FontWeight.w700 : null,
                    ),
                  ),
                ),
                if (folder.isFavorite)
                  Icon(Icons.star, size: 14, color: p.inkSoft),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
