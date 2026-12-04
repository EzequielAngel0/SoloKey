import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/di/injection.dart';
import '../../../../core/infrastructure/vault/vault_store.dart';
import '../../../../core/utils/auth_helper.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/widgets/clipboard_countdown.dart';
import '../../../../shared/widgets/kit/kit.dart';
import '../../../folders/application/folders_provider.dart';
import '../../../folders/domain/entities/folder.dart';
import '../../../folders/presentation/folder_actions.dart';
import '../../../folders/presentation/folder_picker.dart';
import '../../../vault_access/application/v1_copy.dart';
import '../../application/credential_health_provider.dart';
import '../../application/credentials_provider.dart';
import '../../application/vault_view_provider.dart';
import '../../domain/entities/credential.dart';
import '../../domain/repositories/i_credential_repository.dart';
import '../widgets/move_to_folder.dart';

/// La bóveda (PAN-2, REDISENO_V2 §4): búsqueda fija arriba, filtros a la vista
/// (todo, favoritas, tipo, carpeta, ocultas y el orden), la ruta de la carpeta
/// elegida y **copiar en un toque** desde cada fila. La misma pieza va en el
/// celular (pestaña Bóveda) y en el panel central del escritorio.
class VaultList extends ConsumerStatefulWidget {
  const VaultList({
    super.key,
    required this.onOpen,
    required this.onAdd,
    required this.onOpenSecurity,
    this.onOpenSettings,
    this.selectedId,
    this.bottomPadding = AppSpace.lg,
    this.dragToFolders = false,
    this.searchFocus,
    this.searchShortcut,
  });

  /// Abre el detalle (ruta en el celular, panel derecho en el escritorio).
  final ValueChanged<Credential> onOpen;

  /// Crear la primera credencial desde la bóveda vacía.
  final VoidCallback onAdd;

  /// El aviso "3 por revisar" lleva a Seguridad.
  final VoidCallback onOpenSecurity;

  /// El aviso de la copia de la v1 lleva a Ajustes (SEC-016). Sin él, no se
  /// muestra.
  final VoidCallback? onOpenSettings;

  /// Fila marcada como abierta (panel de escritorio).
  final String? selectedId;

  /// Aire al final de la lista (el botón flotante del celular la tapa).
  final double bottomPadding;

  /// Escritorio: las filas se arrastran a una carpeta de la barra lateral
  /// (llevan un [VaultDragIds]).
  final bool dragToFolders;

  /// Escritorio: el foco de la búsqueda (Ctrl+F) y su atajo a la vista.
  final FocusNode? searchFocus;
  final String? searchShortcut;

  @override
  ConsumerState<VaultList> createState() => _VaultListState();
}

/// Lo que la bóveda muestra, en su orden: búsqueda, filtro, carpeta y orden.
/// Las flechas del escritorio la recorren (PAN-9).
final vaultShownProvider = Provider<List<Credential>>((ref) {
  final found = ref.watch(filteredCredentialsProvider).value;
  final filter = ref.watch(vaultFilterProvider);
  final sort = ref.watch(vaultSortProvider);
  final folders = ref.watch(foldersNotifierProvider).value ?? const <Folder>[];
  final folderId = ref.watch(vaultFolderProvider);
  final folder = folderId == null
      ? null
      : folders.where((f) => f.id == folderId).firstOrNull;
  return sortCredentials(
    (found ?? const <Credential>[])
        .where((c) => matchesVaultFilter(c, filter))
        .where((c) => folder == null || c.categoryId == folder.id)
        .toList(),
    sort,
  );
});

/// Reordenar a mano solo tiene sentido viendo la bóveda entera en su orden
/// manual: sin búsqueda, sin filtro y sin carpeta.
bool vaultCanReorder(WidgetRef ref) =>
    ref.watch(vaultSortProvider) == VaultSort.manual &&
    ref.watch(vaultFilterProvider) == VaultFilter.all &&
    ref.watch(vaultFolderProvider) == null &&
    ref.watch(credentialSearchNotifierProvider).isEmpty;

class _VaultListState extends ConsumerState<VaultList> {
  late final TextEditingController _search = TextEditingController(
    text: ref.read(credentialSearchNotifierProvider),
  );
  Timer? _debounce;

  /// Modo "Elegir" (PAN-5): las marcadas para moverlas juntas; `null` = apagado.
  Set<String>? _picked;

  /// Una llave por fila, para llevar a la vista la que eligen las flechas.
  final _rowKeys = <String, GlobalKey>{};

  @override
  void didUpdateWidget(VaultList old) {
    super.didUpdateWidget(old);
    final id = widget.selectedId;
    if (id == null || id == old.selectedId) return;
    final shown = ref.read(vaultShownProvider);
    final from = shown.indexWhere((c) => c.id == old.selectedId);
    final to = shown.indexWhere((c) => c.id == id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _rowKeys[id]?.currentContext;
      if (ctx == null || !ctx.mounted) return;
      Scrollable.ensureVisible(
        ctx,
        duration: AppMotion.of(context, AppMotion.quick),
        alignmentPolicy: to >= from
            ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
            : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  /// Espera ~250 ms tras la última tecla antes de filtrar: una bóveda grande no
  /// se vuelve a filtrar por cada letra.
  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) {
        ref.read(credentialSearchNotifierProvider.notifier).update(value);
      }
    });
  }

  void _setFilter(VaultFilter f) {
    ref.read(vaultReorderModeProvider.notifier).set(false);
    ref.read(vaultFilterProvider.notifier).set(f);
  }

  void _setFolder(String? id) {
    ref.read(vaultReorderModeProvider.notifier).set(false);
    ref.read(vaultFolderProvider.notifier).set(id);
  }

  void _clearAll() {
    _debounce?.cancel();
    _search.clear();
    ref.read(credentialSearchNotifierProvider.notifier).update('');
    _setFilter(VaultFilter.all);
    _setFolder(null);
  }

  Future<void> _pickFolder() async {
    final picked = await showFolderPicker(
      context,
      title: AppLocalizations.of(context).vaultPickFolderTitle,
      noneLabel: AppLocalizations.of(context).vaultPickFolderAll,
      selectedId: ref.read(vaultFolderProvider),
    );
    if (picked != null) _setFolder(picked.id);
  }

  void _startPicking() {
    ref.read(vaultReorderModeProvider.notifier).set(false);
    setState(() => _picked = <String>{});
  }

  void _stopPicking() => setState(() => _picked = null);

  void _togglePicked(String id) => setState(() {
    final set = _picked!;
    if (!set.remove(id)) set.add(id);
  });

  Future<void> _movePicked() async {
    final ids = _picked!.toList();
    final moved = await moveCredentialsToFolder(context, ref, ids);
    if (moved && mounted) _stopPicking();
  }

  Future<void> _pickSort(AppLocalizations l) async {
    final current = ref.read(vaultSortProvider);
    final picked = await showPaperSheet<VaultSort>(
      context,
      title: l.vaultSortSheetTitle,
      builder: (context) => RadioGroup<VaultSort>(
        groupValue: current,
        onChanged: (s) => Navigator.pop(context, s),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in VaultSort.values)
              RadioListTile<VaultSort>(value: s, title: Text(_sortLong(s, l))),
          ],
        ),
      ),
    );
    if (picked != null && picked != current) {
      ref.read(vaultReorderModeProvider.notifier).set(false);
      ref.read(vaultSortProvider.notifier).set(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final p = context.palette;
    final async = ref.watch(filteredCredentialsProvider);
    final everything =
        ref.watch(credentialsNotifierProvider).value ?? const <Credential>[];
    final filter = ref.watch(vaultFilterProvider);
    final sort = ref.watch(vaultSortProvider);
    final folders =
        ref.watch(foldersNotifierProvider).value ?? const <Folder>[];
    final health = ref.watch(credentialHealthProvider);
    final canReorder = vaultCanReorder(ref);
    final reorder = canReorder && ref.watch(vaultReorderModeProvider);

    // Si la carpeta elegida se borró (aquí o por sync), se vuelve a la raíz.
    final folderId = ref.watch(vaultFolderProvider);
    final folder = folderId == null
        ? null
        : folders.where((f) => f.id == folderId).firstOrNull;

    final shown = ref.watch(vaultShownProvider);

    // Los filtros de tipo solo aparecen si hay algo de ese tipo (o si ya está
    // elegido): una bóveda solo de contraseñas no se llena de pastillas vacías.
    final types = everything.map((c) => c.type).toSet();
    bool offer(VaultFilter f, CredentialType t) =>
        filter == f || types.contains(t);
    final anyHidden = everything.any((c) => c.isHidden);

    final pills = <Widget>[
      FilterPill(
        label: l.filterAll,
        selected: filter == VaultFilter.all,
        onTap: () => _setFilter(VaultFilter.all),
      ),
      FilterPill(
        label: l.navFavorites,
        icon: filter == VaultFilter.favorites ? Icons.star : Icons.star_border,
        selected: filter == VaultFilter.favorites,
        onTap: () => _setFilter(VaultFilter.favorites),
      ),
      for (final (f, t, label) in [
        (VaultFilter.password, CredentialType.password, l.filterPasswords),
        (VaultFilter.totp, CredentialType.totp, l.vaultFilterTotp),
        (VaultFilter.passkey, CredentialType.passkey, l.vaultFilterPasskeys),
        (VaultFilter.ssh, CredentialType.sshKey, l.vaultFilterSsh),
        (VaultFilter.apiKey, CredentialType.apiKey, l.vaultFilterApiKeys),
        (VaultFilter.note, CredentialType.secureNote, l.vaultFilterNotes),
      ])
        if (offer(f, t))
          FilterPill(
            label: label,
            icon: credentialTypeIcon(t),
            selected: filter == f,
            onTap: () => _setFilter(f),
          ),
      FilterPill(
        label: folder?.name ?? l.vaultFilterFolder,
        icon: folder == null ? Icons.folder_outlined : Icons.folder,
        selected: folder != null,
        onTap: _pickFolder,
      ),
      if (anyHidden || filter == VaultFilter.hidden)
        FilterPill(
          label: l.vaultFilterHidden,
          icon: Icons.visibility_off_outlined,
          selected: filter == VaultFilter.hidden,
          onTap: () => _setFilter(
            filter == VaultFilter.hidden ? VaultFilter.all : VaultFilter.hidden,
          ),
        ),
      FilterPill(
        label: l.vaultSortPill(_sortShort(sort, l)),
        icon: Icons.swap_vert,
        selected: false,
        onTap: () => _pickSort(l),
      ),
      if (everything.isNotEmpty)
        FilterPill(
          label: l.vaultSelect,
          icon: Icons.checklist,
          selected: false,
          onTap: _startPicking,
        ),
    ];
    final picking = _picked;
    // Lo marcado que ya no existe (se borró aquí o por sync) no se mueve.
    picking?.retainWhere((id) => everything.any((c) => c.id == id));

    // Con la letra al 200 % en un celular chico, la cabecera (búsqueda, filtros, ruta de la carpeta, aviso) puede
    // pasar de la pantalla: se desliza sola, sin dejar la lista con menos de la mitad (PAN-12).
    return LayoutBuilder(
      builder: (context, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: box.maxHeight * 0.5),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.lg,
                      AppSpace.md,
                      AppSpace.lg,
                      AppSpace.xs,
                    ),
                    child: SearchField(
                      hint: l.homeSearchHint,
                      clearTooltip: l.commonClear,
                      controller: _search,
                      focusNode: widget.searchFocus,
                      shortcutHint: widget.searchShortcut,
                      onChanged: _onSearch,
                    ),
                  ),
                  if (picking != null)
                    _PickBar(
                      count: picking.length,
                      onAll: () => setState(
                        () => picking.addAll(shown.map((c) => c.id)),
                      ),
                      onCancel: _stopPicking,
                      onMove: picking.isEmpty ? null : _movePicked,
                    )
                  else
                    Semantics(
                      container: true,
                      label: l.vaultFiltersLabel,
                      // Con el ratón una fila que se desliza de lado deja fuera lo que no cabe (la pastilla del orden salía
                      // cortada en Windows): en escritorio bajan a otra línea; en el celular se deslizan con el dedo.
                      child: _wrapPills
                          ? Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpace.lg,
                              ),
                              child: Wrap(
                                spacing: AppSpace.sm,
                                children: pills,
                              ),
                            )
                          : SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpace.lg,
                              ),
                              child: Row(
                                children: [
                                  for (final pill in pills) ...[
                                    pill,
                                    const SizedBox(width: AppSpace.sm),
                                  ],
                                ],
                              ),
                            ),
                    ),
                  if (folder != null)
                    _FolderPath(
                      folder: folder,
                      folders: folders,
                      onSelect: _setFolder,
                      onManage: () =>
                          showFolderManageSheet(context, ref, folder),
                    ),
                  if (health.isNotEmpty && filter != VaultFilter.hidden)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpace.lg,
                        AppSpace.sm,
                        AppSpace.lg,
                        0,
                      ),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Tooltip(
                          message: l.vaultReviewOpen,
                          child: Semantics(
                            button: true,
                            hint: l.vaultReviewOpen,
                            child: InkWell(
                              onTap: widget.onOpenSecurity,
                              borderRadius: AppRadius.pillAll,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: AppSpace.touch,
                                ),
                                child: Center(
                                  widthFactor: 1,
                                  child: StatePill(
                                    label: l.vaultReviewCount(health.length),
                                    tone: SafetyTone.weak,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Tras migrar: dónde quedó la copia de la v1, una vez (SEC-016).
                  if (widget.onOpenSettings != null)
                    if (ref.watch(v1CopyProvider).value case V1CopyState(
                      exists: true,
                      seen: false,
                    ))
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpace.lg,
                          AppSpace.md,
                          AppSpace.lg,
                          0,
                        ),
                        child: Notice(
                          title: l.v1CopyTitle,
                          message: l.v1CopyHomeBody,
                          tone: SafetyTone.weak,
                          icon: Icons.history,
                          action: PaperButton.quiet(
                            label: l.v1CopySee,
                            icon: Icons.settings_outlined,
                            onPressed: () async {
                              await markV1CopySeen(ref);
                              widget.onOpenSettings?.call();
                            },
                          ),
                        ),
                      ),
                  if (reorder)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpace.lg,
                        AppSpace.sm,
                        AppSpace.lg,
                        0,
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.drag_handle, size: 18, color: p.inkSoft),
                          const SizedBox(width: AppSpace.sm),
                          Expanded(
                            child: Text(
                              l.homeReorderHint,
                              style: Theme.of(context).textTheme.bodyMedium!
                                  .copyWith(color: p.inkSoft),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: AppSpace.sm),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: p.rule),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                await ref.read(credentialsNotifierProvider.notifier).refresh();
                await ref.read(foldersNotifierProvider.notifier).refresh();
              },
              child: async.isLoading && !async.hasValue
                  ? const Center(child: CircularProgressIndicator())
                  : async.hasError
                  ? _scrollable(
                      EmptyNote(
                        icon: Icons.error_outline,
                        title: l.homeLoadError('${async.error}'),
                      ),
                    )
                  : shown.isEmpty
                  ? _scrollable(_empty(l, filter, folder, everything.isEmpty))
                  : reorder && picking == null
                  ? _reorderList(shown)
                  : ListView.separated(
                      padding: EdgeInsets.fromLTRB(
                        AppSpace.sm,
                        AppSpace.sm,
                        AppSpace.sm,
                        widget.bottomPadding,
                      ),
                      itemCount: shown.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        indent: AppSpace.md + 40 + AppSpace.md,
                        color: p.ruleSoft,
                      ),
                      itemBuilder: (context, i) => KeyedSubtree(
                        key: _rowKeys.putIfAbsent(shown[i].id, GlobalKey.new),
                        child: _row(shown[i], l, health),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  /// Escritorio: sin dedo para deslizar la fila de filtros.
  bool get _wrapPills => switch (Theme.of(context).platform) {
    TargetPlatform.windows ||
    TargetPlatform.linux ||
    TargetPlatform.macOS => true,
    _ => false,
  };

  /// Envuelve un vacío para que "jalar para refrescar" funcione igual.
  Widget _scrollable(Widget child) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxHeight),
        child: Center(child: child),
      ),
    ),
  );

  Widget _empty(
    AppLocalizations l,
    VaultFilter filter,
    Folder? folder,
    bool vaultEmpty,
  ) {
    if (vaultEmpty) {
      return EmptyNote(
        icon: Icons.lock_outline,
        title: l.homeEmptyVault,
        message: l.vaultEmptyHint,
        action: PaperButton(
          label: l.vaultEmptyAdd,
          icon: Icons.add,
          onPressed: widget.onAdd,
        ),
      );
    }
    if (filter == VaultFilter.hidden) {
      return EmptyNote(
        icon: Icons.visibility_off_outlined,
        title: l.homeNoHidden,
      );
    }
    final searching = _search.text.isNotEmpty;
    if (folder != null && filter == VaultFilter.all && !searching) {
      return EmptyNote(icon: Icons.folder_open, title: l.vaultFolderEmpty);
    }
    return EmptyNote(
      icon: Icons.search_off,
      title: l.commandNoResults,
      message: l.vaultNoResultsHint,
      action: PaperButton.secondary(
        label: l.vaultClearFilters,
        onPressed: _clearAll,
      ),
    );
  }

  Widget _row(
    Credential c,
    AppLocalizations l,
    Map<String, Set<CredentialHealth>> health,
  ) {
    final picking = _picked;
    if (picking != null) {
      final on = picking.contains(c.id);
      return Row(
        key: ValueKey('pick-${c.id}'),
        children: [
          Checkbox(
            value: on,
            semanticLabel: c.title,
            onChanged: (_) => _togglePicked(c.id),
          ),
          Expanded(
            child: CredentialRow(
              icon: credentialTypeIcon(c.type),
              title: c.title,
              subtitle: vaultSubtitle(c),
              favorite: c.isFavorite,
              favoriteLabel: l.a11yFavorite,
              selected: on,
              onTap: () => _togglePicked(c.id),
            ),
          ),
        ],
      );
    }
    final h = health[c.id];
    final row = CredentialRow(
      key: ValueKey(c.id),
      icon: credentialTypeIcon(c.type),
      title: c.title,
      subtitle: vaultSubtitle(c),
      status: h == null
          ? null
          : StatePill(
              label: h.contains(CredentialHealth.reused)
                  ? l.healthReused
                  : l.strengthWeak,
              tone: SafetyTone.weak,
            ),
      copies: vaultQuickCopies(context, c, l),
      favorite: c.isFavorite,
      favoriteLabel: l.a11yFavorite,
      selected: c.id == widget.selectedId,
      onTap: () => widget.onOpen(c),
    );
    if (!widget.dragToFolders) return row;
    return Draggable<VaultDragIds>(
      key: ValueKey(c.id),
      data: VaultDragIds([c.id]),
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: _DragChip(title: c.title),
      childWhenDragging: Opacity(opacity: 0.4, child: row),
      child: row,
    );
  }

  Widget _reorderList(List<Credential> shown) {
    final p = context.palette;
    final l = AppLocalizations.of(context);
    return ReorderableListView.builder(
      padding: EdgeInsets.fromLTRB(
        AppSpace.sm,
        AppSpace.sm,
        AppSpace.sm,
        widget.bottomPadding,
      ),
      buildDefaultDragHandles: false,
      itemCount: shown.length,
      onReorderItem: (from, to) {
        final ids = shown.map((c) => c.id).toList();
        ids.insert(to, ids.removeAt(from));
        ref.read(credentialsNotifierProvider.notifier).reorder(ids);
      },
      itemBuilder: (context, i) {
        final c = shown[i];
        return Material(
          key: ValueKey(c.id),
          color: p.paper,
          child: Row(
            children: [
              Expanded(
                child: CredentialRow(
                  icon: credentialTypeIcon(c.type),
                  title: c.title,
                  subtitle: vaultSubtitle(c),
                  favorite: c.isFavorite,
                  favoriteLabel: l.a11yFavorite,
                ),
              ),
              ReorderableDragStartListener(
                index: i,
                child: SizedBox.square(
                  dimension: AppSpace.touch,
                  child: Icon(Icons.drag_handle, color: p.inkSoft),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// La ruta de la carpeta elegida, a la vista: "Bóveda › Trabajo › Bancos".
/// Cada tramo se toca para subir; las subcarpetas salen como pastillas para
/// bajar, y "Administrar carpeta" abre su hoja (renombrar, subcarpeta,
/// favorita, borrar).
class _FolderPath extends StatelessWidget {
  const _FolderPath({
    required this.folder,
    required this.folders,
    required this.onSelect,
    required this.onManage,
  });

  final Folder folder;
  final List<Folder> folders;
  final ValueChanged<String?> onSelect;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final p = context.palette;
    final t = Theme.of(context).textTheme;

    // De la carpeta a la raíz; el tope evita un ciclo si llegara uno por sync.
    final path = <Folder>[folder];
    var parentId = folder.parentId;
    while (parentId != null && path.length < 32) {
      final parent = folders.where((f) => f.id == parentId).firstOrNull;
      if (parent == null) break;
      path.insert(0, parent);
      parentId = parent.parentId;
    }
    final children = folders.where((f) => f.parentId == folder.id).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    final chevron = ExcludeSemantics(
      child: Icon(Icons.chevron_right, size: 18, color: p.inkFaint),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.md,
        AppSpace.sm,
        AppSpace.lg,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            container: true,
            label: l.vaultPathLabel,
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton(
                  onPressed: () => onSelect(null),
                  child: Text(l.navVault),
                ),
                for (final f in path.take(path.length - 1)) ...[
                  chevron,
                  TextButton(
                    onPressed: () => onSelect(f.id),
                    child: Text(f.name),
                  ),
                ],
                chevron,
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.sm,
                    vertical: AppSpace.md,
                  ),
                  child: Text(
                    folder.name,
                    style: t.labelLarge!.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                PaperButton.quiet(
                  label: l.vaultManageFolder,
                  icon: Icons.edit_outlined,
                  onPressed: onManage,
                ),
              ],
            ),
          ),
          if (children.isNotEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: AppSpace.xs),
              child: Wrap(
                spacing: AppSpace.sm,
                children: [
                  for (final c in children)
                    FilterPill(
                      label: c.name,
                      icon: Icons.folder_outlined,
                      selected: false,
                      onTap: () => onSelect(c.id),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

String _sortShort(VaultSort s, AppLocalizations l) => switch (s) {
  VaultSort.manual => l.vaultSortManualShort,
  VaultSort.titleAsc => l.vaultSortTitleShort,
  VaultSort.updatedDesc => l.vaultSortRecentShort,
};

String _sortLong(VaultSort s, AppLocalizations l) => switch (s) {
  VaultSort.manual => l.sortManual,
  VaultSort.titleAsc => l.sortTitleAsc,
  VaultSort.updatedDesc => l.sortUpdatedDesc,
};

/// Segundo renglón de la fila: el usuario; si no hay, el sitio sin "www.".
String? vaultSubtitle(Credential c) {
  final u = c.username?.trim();
  if (u != null && u.isNotEmpty) return u;
  final w = c.website?.trim();
  if (w == null || w.isEmpty) return null;
  final host = Uri.tryParse(w)?.host ?? '';
  return host.isEmpty ? w : host.replaceFirst(RegExp(r'^www\.'), '');
}

/// Los dos atajos de copiar (PAN-9): el usuario y lo principal del tipo
/// (contraseña, código, clave), con las reglas de los botones de la fila.
({QuickCopy? user, QuickCopy? secret}) vaultCopyKeys(
  BuildContext context,
  Credential c,
  AppLocalizations l,
) {
  final all = vaultQuickCopies(context, c, l);
  return (
    user: all.where((q) => q.tooltip == l.vaultCopyUser).firstOrNull,
    secret: all.where((q) => q.tooltip != l.vaultCopyUser).firstOrNull,
  );
}

/// Lo que cada tipo deja copiar en un toque desde la lista. El usuario, el
/// código TOTP y la llave pública van directo; la contraseña y la clave de API
/// piden la huella o Windows Hello (decisión del dueño 2026-11-28). El
/// portapapeles se borra solo (`ClipboardService.copySecure`).
List<QuickCopy> vaultQuickCopies(
  BuildContext context,
  Credential c,
  AppLocalizations l,
) {
  Future<void> plain(String label, String value) =>
      showClipboardCountdownSnackBar(
        context: context,
        label: label,
        value: value,
      );

  // SEC-007: tras la huella se pide el secreto al núcleo (puede venir
  // redactado); no queda guardado en la lista.
  Future<void> secret(String label, String path) async {
    final ok = await AuthHelper.requireAuth(
      context,
      reason: l.vaultCopyAuthReason,
    );
    if (!ok || !context.mounted) return;
    final loaded = c.loadedSecret(path) ?? '';
    final value = loaded.isNotEmpty
        ? loaded
        : await getIt<ICredentialRepository>().revealSecret(c.id, path);
    if (value == null || value.isEmpty || !context.mounted) return;
    await plain(label, value);
  }

  final user = c.username?.trim();
  final hasUser = user != null && user.isNotEmpty;
  final hasPass = c.hasPassword;

  final userCopy = hasUser
      ? QuickCopy(
          tooltip: l.vaultCopyUser,
          icon: Icons.person_outline,
          onCopy: () => plain(l.fieldUsername, user),
        )
      : null;

  return switch (c.type) {
    CredentialType.password => [
      ?userCopy,
      if (hasPass)
        QuickCopy(
          tooltip: l.vaultCopyPassword,
          icon: Icons.key_outlined,
          onCopy: () => secret(l.fieldPassword, SecretPath.password),
        ),
    ],
    CredentialType.totp => [
      if (hasPass)
        QuickCopy(
          tooltip: l.detailCopyCode,
          icon: Icons.pin_outlined,
          onCopy: () async {
            final now = await getIt<VaultStore>().totpNow(c.id);
            if (now != null && context.mounted) {
              await plain(l.totpClipboardLabel, now.code);
            }
          },
        ),
    ],
    CredentialType.apiKey => [
      if (hasPass)
        QuickCopy(
          tooltip: l.vaultCopyApiKey,
          onCopy: () => secret(l.typeApiKey, SecretPath.password),
        ),
    ],
    CredentialType.sshKey => [
      if (c.sshKeyMetadata?.publicKey.isNotEmpty ?? false)
        QuickCopy(
          tooltip: l.vaultCopyPublicKey,
          onCopy: () =>
              plain(l.vaultCopyPublicKey, c.sshKeyMetadata!.publicKey),
        ),
    ],
    CredentialType.passkey => [?userCopy],
    CredentialType.secureNote => const [],
  };
}

/// Lo que lleva una fila arrastrada en el escritorio: las credenciales que se
/// mueven al soltarla sobre una carpeta de la barra lateral.
class VaultDragIds {
  const VaultDragIds(this.ids);
  final List<String> ids;
}

/// Lo que se ve bajo el puntero al arrastrar una fila.
class _DragChip extends StatelessWidget {
  const _DragChip({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: p.paper,
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.controlAll,
        side: BorderSide(color: p.rule),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md,
          vertical: AppSpace.sm,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.drive_file_move_outline, size: 18, color: p.ink),
            const SizedBox(width: AppSpace.sm),
            Text(title, style: Theme.of(context).textTheme.labelLarge),
          ],
        ),
      ),
    );
  }
}

/// En modo "Elegir", en lugar de los filtros: cuántas van, elegir todas las
/// que se ven, cancelar y mover. Con la letra grande, los botones bajan.
class _PickBar extends StatelessWidget {
  const _PickBar({
    required this.count,
    required this.onAll,
    required this.onCancel,
    required this.onMove,
  });

  final int count;
  final VoidCallback onAll;
  final VoidCallback onCancel;
  final VoidCallback? onMove;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpace.sm,
        runSpacing: AppSpace.sm,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              l.vaultSelectedCount(count),
              style: t.labelLarge!.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          PaperButton.quiet(label: l.vaultSelectAll, onPressed: onAll),
          PaperButton.quiet(label: l.commonCancel, onPressed: onCancel),
          PaperButton(
            label: l.cardMoveToFolder,
            icon: Icons.drive_file_move_outline,
            onPressed: onMove,
          ),
        ],
      ),
    );
  }
}
