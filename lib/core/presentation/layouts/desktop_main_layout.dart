import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../router/app_router.dart';
import '../shortcuts/app_shortcuts.dart';
import '../../../../theme/app_palette.dart';
import '../../../../theme/app_theme.dart';
import '../../../../features/credentials/application/credential_health_provider.dart';
import '../../../../features/credentials/application/credentials_provider.dart';
import '../../../../features/credentials/application/vault_view_provider.dart';
import '../../../../features/credentials/domain/entities/credential.dart';
import '../../../../features/credentials/presentation/credential_detail_screen.dart';
import '../../../../features/credentials/presentation/credential_form_screen.dart';
import '../../../../features/credentials/presentation/security_audit_screen.dart';
import '../../../../features/credentials/presentation/widgets/command_palette.dart';
import '../../../../features/credentials/presentation/widgets/credential_card.dart';
import '../../../../features/credentials/presentation/widgets/credential_list_widget.dart';
import '../../../../features/credentials/presentation/widgets/empty_state_widget.dart';
import '../../../../features/folders/application/folders_provider.dart';
import '../../../../features/folders/presentation/widgets/folder_tree.dart';
import '../../../../features/settings/domain/entities/app_security_settings.dart';
import '../../../../features/sync/application/sync_status_provider.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../../features/secure_files/presentation/secure_files_screen.dart';
import '../../../../features/settings/presentation/settings_screen.dart';
import '../../../../features/vault_access/application/vault_state_provider.dart';
import '../../../../features/sync/presentation/pairing_screen.dart';
import 'package:solokey/l10n/app_localizations.dart';
import 'desktop_layout_state.dart';
import 'auto_lock_manager.dart';

/// Content-area width (window minus sidebar) at/above which the list + detail
/// panes sit side by side; below it the content collapses to a single pane.
const double _kTwoPaneMinWidth = 640;

/// Content-area width at/above which the master list widens for extra breathing
/// room on large windows.
const double _kWideWindowWidth = 1180;

class DesktopMainLayout extends ConsumerStatefulWidget {
  const DesktopMainLayout({super.key});

  @override
  ConsumerState<DesktopMainLayout> createState() => _DesktopMainLayoutState();
}

class _DesktopMainLayoutState extends ConsumerState<DesktopMainLayout> {
  final _searchCtrl = TextEditingController();
  Timer? _searchDebounce;

  /// Whether the persisted sidebar/tab prefs have been applied to the ephemeral
  /// state providers yet. Seeded once, after the settings first load.
  bool _seededDesktopPrefs = false;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  /// Applies the persisted sidebar-collapsed + last-tab prefs to the ephemeral
  /// providers once the settings have loaded (they reset every launch). Done in
  /// a post-frame callback so it never mutates providers during build.
  void _seedDesktopPrefs(AppSecuritySettings settings) {
    if (_seededDesktopPrefs) return;
    _seededDesktopPrefs = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(desktopSidebarCollapsedProvider.notifier).state =
          settings.desktopSidebarCollapsed;
      // Guard against a stale/out-of-range persisted index.
      final tab = settings.desktopLastTab;
      if (tab >= 0 && tab <= 6) {
        ref.read(desktopSelectedNavigationProvider.notifier).state = tab;
      }
    });
  }

  /// Write-through: persists [next] into [AppSecuritySettings] via [mutate] when
  /// it actually differs, and only after the initial seed (so restoring the
  /// saved value never triggers a redundant save).
  void _persistDesktopPref(
    bool changed,
    AppSecuritySettings Function(AppSecuritySettings s) mutate,
  ) {
    if (!_seededDesktopPrefs || !changed) return;
    final s = ref.read(settingsNotifierProvider).value;
    if (s == null) return;
    ref.read(settingsNotifierProvider.notifier).save(mutate(s));
  }

  /// Debounced search, mirroring mobile: waits ~250ms after the last keystroke
  /// before hitting the filtering provider so typing in a large vault does not
  /// refilter per character. The immediate `setState` refreshes the clear button
  /// / reorder affordance without waiting for the debounce.
  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) {
        ref.read(credentialSearchNotifierProvider.notifier).update(value);
      }
    });
    setState(() {});
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchCtrl.clear();
    ref.read(credentialSearchNotifierProvider.notifier).update('');
    setState(() {});
  }

  /// Runs a remappable desktop [AppShortcut]. The key combinations themselves
  /// come from settings (see [build]); this maps each action to its effect.
  void _runShortcut(AppShortcut shortcut) {
    switch (shortcut) {
      case AppShortcut.commandPalette:
        CommandPalette.show(context);
      case AppShortcut.newCredential:
        // Nueva credencial (en la pestaña Boveda).
        ref.read(desktopSelectedNavigationProvider.notifier).state = 0;
        ref.read(desktopSelectedCredentialIdProvider.notifier).state = null;
        ref.read(desktopRightPaneModeProvider.notifier).state =
            RightPaneMode.create;
      case AppShortcut.editCredential:
        // Editar la credencial seleccionada (no-op si no hay ninguna).
        if (ref.read(desktopSelectedCredentialIdProvider) != null) {
          ref.read(desktopRightPaneModeProvider.notifier).state =
              RightPaneMode.edit;
        }
      case AppShortcut.lock:
        ref.read(vaultNotifierProvider.notifier).lock();
        context.go(AppRoutes.unlock);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final activeTab = ref.watch(desktopSelectedNavigationProvider);

    // Seed the ephemeral sidebar/tab providers from the persisted settings once
    // they've loaded (they reset on every launch).
    final settings = ref.watch(settingsNotifierProvider).value;
    if (settings != null) _seedDesktopPrefs(settings);

    // Write-through: persist collapse/tab changes so they survive a restart.
    ref.listen<bool>(desktopSidebarCollapsedProvider, (prev, next) {
      _persistDesktopPref(
        settings?.desktopSidebarCollapsed != next,
        (s) => s.copyWith(desktopSidebarCollapsed: next),
      );
    });
    ref.listen<int>(desktopSelectedNavigationProvider, (prev, next) {
      _persistDesktopPref(
        settings?.desktopLastTab != next,
        (s) => s.copyWith(desktopLastTab: next),
      );
    });

    // Keyboard shortcuts are user-remappable: resolve each action's current
    // combination from the persisted overrides (falling back to its default).
    final overrides = settings?.shortcutOverrides ?? const <String, String>{};

    return AutoLockManager(
      child: CallbackShortcuts(
        bindings: {
          for (final shortcut in AppShortcut.values)
            shortcut.resolve(overrides).toActivator(): () =>
                _runShortcut(shortcut),
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            body: Row(
              children: [
                // Column 1: Sidebar Navigation
                const _DesktopSidebar(),
                // Vertical divider
                Container(width: 1, color: palette.divider),
                // Content Area (Middle Column + Right Column)
                Expanded(child: _buildContentArea(activeTab)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Persists the new manual order after a drag in the desktop credentials list.
  void _onReorder(List<Credential> visible, int oldIndex, int newIndex) {
    // newIndex ya viene ajustado por onReorderItem (no restar 1).
    final ids = visible.map((c) => c.id).toList();
    final moved = ids.removeAt(oldIndex);
    ids.insert(newIndex, moved);
    ref.read(credentialsNotifierProvider.notifier).reorder(ids);
  }

  Widget _buildContentArea(int tabIndex) {
    final palette = context.palette;
    // For tabs that take full width (Security Audit, Settings, Sync/Transfer)
    if (tabIndex == 3) {
      return const SecurityAuditScreen();
    } else if (tabIndex == 4) {
      return const SettingsScreen();
    } else if (tabIndex == 5) {
      return const PairingScreen();
    } else if (tabIndex == 6) {
      return const SecureFilesScreen();
    }

    // Tabs with lists (Credentials, Folders, Favorites): master-detail that
    // adapts to the content-area width (which shrinks as the sidebar expands or
    // the window narrows).
    //  - Wide  → 3 columns (sidebar · list · detail); the list widens a bit on
    //    very wide windows so the master column breathes.
    //  - Narrow → 2 columns (sidebar · one pane): the list, or the detail once a
    //    credential/form is open. The detail's own close button returns to the
    //    list, and the sidebar stays for tab switching.
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        if (w < _kTwoPaneMinWidth) {
          final mode = ref.watch(desktopRightPaneModeProvider);
          final selectedId = ref.watch(desktopSelectedCredentialIdProvider);
          final showDetail =
              mode == RightPaneMode.create ||
              mode == RightPaneMode.edit ||
              selectedId != null;
          return showDetail
              ? _buildRightPane(tabIndex)
              : _buildMiddleListPane(tabIndex);
        }

        final listWidth = w >= _kWideWindowWidth ? 400.0 : 360.0;
        return Row(
          children: [
            // Column 2: Middle List Pane
            SizedBox(width: listWidth, child: _buildMiddleListPane(tabIndex)),
            // Vertical divider
            Container(width: 1, color: palette.divider),
            // Column 3: Right Details/Form Pane
            Expanded(child: _buildRightPane(tabIndex)),
          ],
        );
      },
    );
  }

  Widget _buildMiddleListPane(int tabIndex) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final credentialsAsync = ref.watch(filteredCredentialsProvider);
    final foldersAsync = ref.watch(foldersNotifierProvider);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        title: Text(
          tabIndex == 0
              ? l10n.navVault
              : tabIndex == 1
              ? l10n.navFolders
              : l10n.navFavorites,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        centerTitle: false,
        actions: [
          if (tabIndex == 1)
            IconButton(
              icon: Icon(
                Icons.create_new_folder_rounded,
                color: palette.primary,
              ),
              tooltip: l10n.desktopNewFolderTooltip,
              onPressed: () => _createRootFolder(context, ref),
            )
          else
            IconButton(
              icon: Icon(Icons.add_rounded, color: palette.primary),
              tooltip: l10n.desktopNewCredentialTooltip,
              onPressed: () {
                ref.read(desktopRightPaneModeProvider.notifier).state =
                    RightPaneMode.create;
                ref.read(desktopSelectedCredentialIdProvider.notifier).state =
                    null;
              },
            ),
          const SizedBox(width: 8),
        ],
        bottom: tabIndex == 1
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(60),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: _onSearchChanged,
                    style: TextStyle(color: palette.textPrimary, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: l10n.commonSearch,
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: palette.textMuted,
                        size: 20,
                      ),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: Icon(
                                Icons.close_rounded,
                                color: palette.textMuted,
                                size: 18,
                              ),
                              tooltip: l10n.commonClear,
                              onPressed: _clearSearch,
                            )
                          : null,
                      filled: true,
                      fillColor: palette.card,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: palette.divider),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: palette.divider),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: palette.primary,
                          width: 1.5,
                        ),
                      ),
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                  ),
                ),
              ),
      ),
      body: credentialsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Text(
            l10n.commonErrorDetail('$e'),
            style: TextStyle(color: palette.error),
          ),
        ),
        data: (creds) {
          if (tabIndex == 1) {
            // Folders: tree (navigate) on top + credentials of the selected
            // folder below. Clicking a credential opens it in the right pane.
            final folders = foldersAsync.value ?? [];
            final selFolderId = ref.watch(desktopSelectedFolderIdProvider);
            final folderCreds = creds
                .where((c) => c.categoryId == selFolderId && !c.isHidden)
                .toList();
            final selFolder = selFolderId == null
                ? null
                : folders.where((f) => f.id == selFolderId).firstOrNull;
            final headerName = selFolder?.name ?? l10n.transferNoFolder;

            return Column(
              children: [
                Expanded(
                  flex: 5,
                  child: FolderTree(
                    folders: folders,
                    selectedId: selFolderId,
                    onSelect: (id) {
                      ref.read(desktopSelectedFolderIdProvider.notifier).state =
                          id;
                      ref
                              .read(
                                desktopSelectedCredentialIdProvider.notifier,
                              )
                              .state =
                          null;
                      ref.read(desktopRightPaneModeProvider.notifier).state =
                          RightPaneMode.none;
                    },
                  ),
                ),
                Divider(height: 1, color: palette.divider),
                Expanded(
                  flex: 4,
                  child: folderCreds.isEmpty
                      ? EmptyState(
                          icon: Icons.lock_open_rounded,
                          title: l10n.folderEmptyTitle,
                          subtitle: l10n.folderEmptyDesc,
                          compact: true,
                        )
                      : ListView(
                          padding: const EdgeInsets.all(12),
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
                              child: Text(
                                '$headerName · ${l10n.folderItemCount(folderCreds.length)}',
                                style: TextStyle(
                                  color: palette.textMuted,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ),
                            ...folderCreds.map(
                              (c) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: CredentialCard(
                                  credential: c,
                                  enableFolderDrag: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            );
          }

          // Credentials or Favorites list. La lista principal excluye las
          // ocultas (igual que en movil); las favoritas se mantienen tal cual.
          // El orden sigue el mismo selector que en movil (vaultSortProvider).
          final sort = ref.watch(vaultSortProvider);
          final list = sortCredentials(
            tabIndex == 0
                ? creds.where((c) => !c.isHidden).toList()
                : creds.where((c) => c.isFavorite).toList(),
            sort,
          );

          if (list.isEmpty) {
            return EmptyStateWidget(
              message: tabIndex == 0
                  ? l10n.desktopNoCredentials
                  : l10n.desktopNoFavorites,
              onAdd: () {
                ref.read(desktopRightPaneModeProvider.notifier).state =
                    RightPaneMode.create;
              },
            );
          }

          // Reorden por drag solo en la lista principal, sin busqueda y con el
          // orden manual (reordenar un orden calculado no aplica).
          final canReorder =
              tabIndex == 0 &&
              _searchCtrl.text.isEmpty &&
              sort == VaultSort.manual;
          return CredentialListWidget(
            credentials: list,
            reorderMode: canReorder,
            sectioned: sort == VaultSort.titleAsc,
            onReorder: canReorder ? (o, n) => _onReorder(list, o, n) : null,
          );
        },
      ),
    );
  }

  Widget _buildRightPane(int tabIndex) {
    final l10n = AppLocalizations.of(context);
    // Details/Form pane for Vault, Favorites AND Folders: selecting a credential
    // (incl. one inside a folder) shows its detail here.
    final mode = ref.watch(desktopRightPaneModeProvider);
    final selectedId = ref.watch(desktopSelectedCredentialIdProvider);

    if (mode == RightPaneMode.create) {
      return const CredentialFormScreen();
    }

    if (selectedId == null) {
      return _EmptyStateRightPane(
        icon: Icons.shield_rounded,
        title: l10n.desktopSecureVaultTitle,
        subtitle: l10n.desktopSelectCredentialSub,
      );
    }

    if (mode == RightPaneMode.edit) {
      // Keyed by id so switching the edited credential rebuilds the form State
      // from scratch — no field values leak across edits.
      return CredentialFormScreen(
        key: ValueKey('edit-$selectedId'),
        existingId: selectedId,
      );
    }

    // Default: Show Details. Keyed by id so switching credentials rebuilds the
    // subtree from scratch — no revealed secret / decrypted plaintext (or the
    // previous TOTP) leaks across selections.
    return CredentialDetailScreen(
      key: ValueKey(selectedId),
      credentialId: selectedId,
    );
  }

  Future<void> _createRootFolder(BuildContext context, WidgetRef ref) async {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: palette.drawer,
        title: Text(
          l10n.folderDialogTitle,
          style: TextStyle(color: palette.textPrimary),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: TextStyle(color: palette.textPrimary),
          decoration: InputDecoration(
            labelText: l10n.folderNameLabel,
            hintText: l10n.folderNameHint,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, ctrl.text.trim()),
            child: Text(l10n.commonCreate),
          ),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      await ref
          .read(foldersNotifierProvider.notifier)
          .createFolder(name: name, parentId: null);
    }
  }
}

class _DesktopSidebar extends ConsumerWidget {
  const _DesktopSidebar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final l10n = AppLocalizations.of(context);
    final selectedIndex = ref.watch(desktopSelectedNavigationProvider);
    final collapsed = ref.watch(desktopSidebarCollapsedProvider);
    final syncStatus = ref.watch(syncStatusProvider);
    final syncBadge = _syncBadge(context, syncStatus);
    // Watchtower: count of credentials with inline health flags (weak/reused);
    // surfaced as a numeric badge on the Audit item so problems are visible
    // without opening the audit screen.
    final auditIssues = ref.watch(credentialHealthProvider).length;

    // Nav grouped by purpose. Section headers hide when collapsed (replaced by a
    // hairline between groups). Settings + Lock live in the footer, not here.
    final sections = <_SidebarSection>[
      _SidebarSection(
        title: l10n.desktopSectionVault,
        items: [
          _SidebarItemData(
            icon: Icons.inventory_2_rounded,
            label: l10n.navVault,
            index: 0,
          ),
          _SidebarItemData(
            icon: Icons.folder_rounded,
            label: l10n.navFolders,
            index: 1,
          ),
          _SidebarItemData(
            icon: Icons.star_rounded,
            label: l10n.navFavorites,
            index: 2,
          ),
        ],
      ),
      _SidebarSection(
        title: l10n.desktopSectionSecurity,
        items: [
          _SidebarItemData(
            icon: Icons.shield_rounded,
            label: l10n.navAudit,
            index: 3,
            badge: auditIssues > 0 ? _CountBadge(count: auditIssues) : null,
            badgeSemantics: auditIssues > 0
                ? l10n.desktopWatchtowerBadge(auditIssues)
                : null,
          ),
          _SidebarItemData(
            icon: Icons.folder_shared_rounded,
            label: l10n.navSecureFiles,
            index: 6,
          ),
        ],
      ),
      _SidebarSection(
        title: l10n.desktopSectionDevices,
        items: [
          _SidebarItemData(
            icon: Icons.sync_rounded,
            label: l10n.navSync,
            index: 5,
            badge: syncBadge,
          ),
        ],
      ),
    ];

    void select(int index) {
      ref.read(desktopSelectedNavigationProvider.notifier).state = index;
      // Reset details state on tab switch
      ref.read(desktopSelectedCredentialIdProvider.notifier).state = null;
      ref.read(desktopSelectedFolderIdProvider.notifier).state = null;
      ref.read(desktopRightPaneModeProvider.notifier).state =
          RightPaneMode.none;
    }

    _SidebarItem buildItem(_SidebarItemData item) => _SidebarItem(
      icon: item.icon,
      label: item.label,
      isSelected: selectedIndex == item.index,
      collapsed: collapsed,
      badge: item.badge,
      badgeSemantics: item.badgeSemantics,
      onTap: () => select(item.index),
    );

    // Flatten sections into the scrollable nav column: a header (or a hairline
    // when collapsed) before each group, then its items.
    final navChildren = <Widget>[];
    for (final section in sections) {
      if (!collapsed) {
        navChildren.add(_SidebarSectionHeader(title: section.title));
      } else if (navChildren.isNotEmpty) {
        navChildren.add(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            child: Divider(height: 1, color: palette.divider),
          ),
        );
      }
      navChildren.addAll(section.items.map(buildItem));
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: collapsed ? 72 : 240,
      color: palette.surface,
      child: Column(
        children: [
          // Sidebar Header: brand + collapse toggle
          Padding(
            padding: EdgeInsets.fromLTRB(
              collapsed ? 0 : 16,
              20,
              collapsed ? 0 : 8,
              12,
            ),
            child: Row(
              mainAxisAlignment: collapsed
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: palette.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Image.asset(
                    'assets/logo/solokey_mark.png',
                    errorBuilder: (_, _, _) => Icon(
                      Icons.shield_rounded,
                      color: palette.primary,
                      size: 20,
                    ),
                  ),
                ),
                if (!collapsed) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'SoloKey',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.menu_open_rounded,
                      color: palette.textMuted,
                      size: 20,
                    ),
                    tooltip: l10n.desktopCollapseSidebar,
                    onPressed: () =>
                        ref
                                .read(desktopSidebarCollapsedProvider.notifier)
                                .state =
                            true,
                  ),
                ],
              ],
            ),
          ),
          if (collapsed)
            IconButton(
              icon: Icon(
                Icons.menu_rounded,
                color: palette.textMuted,
                size: 20,
              ),
              tooltip: l10n.desktopExpandSidebar,
              onPressed: () =>
                  ref.read(desktopSidebarCollapsedProvider.notifier).state =
                      false,
            ),
          // Global search / command palette (Ctrl+K)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: collapsed ? 0 : 12),
            child: _SidebarSearchButton(collapsed: collapsed),
          ),
          const SizedBox(height: 8),
          // Grouped nav items
          Expanded(
            child: ListView(padding: EdgeInsets.zero, children: navChildren),
          ),
          // Sidebar Footer: Settings sits next to the Lock action, separated from
          // the nav groups by a hairline.
          Divider(height: 1, color: palette.divider),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: buildItem(
              _SidebarItemData(
                icon: Icons.settings_rounded,
                label: l10n.navSettings,
                index: 4,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: Tooltip(
              message: collapsed ? l10n.homeLockTooltip : '',
              excludeFromSemantics: true,
              child: Semantics(
                button: true,
                label: l10n.homeLockTooltip,
                onTap: () {
                  ref.read(vaultNotifierProvider.notifier).lock();
                  context.go(AppRoutes.unlock);
                },
                child: ExcludeSemantics(
                  child: InkWell(
                    onTap: () {
                      ref.read(vaultNotifierProvider.notifier).lock();
                      context.go(AppRoutes.unlock);
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: collapsed ? 0 : 16,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: palette.error.withValues(alpha: 0.25),
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            color: palette.error,
                            size: 18,
                          ),
                          if (!collapsed) ...[
                            const SizedBox(width: 10),
                            Text(
                              l10n.homeLockTooltip,
                              style: TextStyle(
                                color: palette.error,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sidebar entry that opens the global command palette (Ctrl+K).
class _SidebarSearchButton extends StatelessWidget {
  const _SidebarSearchButton({required this.collapsed});

  final bool collapsed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: p.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: p.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => CommandPalette.show(context),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: collapsed ? 0 : 12,
            vertical: 9,
          ),
          child: Row(
            mainAxisAlignment: collapsed
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: [
              Icon(Icons.search_rounded, color: p.textMuted, size: 18),
              if (!collapsed) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context).commonSearch,
                    style: TextStyle(color: p.textMuted, fontSize: 13),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: p.divider),
                  ),
                  child: Text(
                    'Ctrl K',
                    style: TextStyle(
                      color: p.textDisabled,
                      fontSize: 10.5,
                      fontFamily: AppTheme.monoFamily,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Small status dot/spinner shown on the Sync nav item, reflecting the app-wide
/// [syncStatusProvider] phase (syncing · in-sync · error). Null when idle.
Widget? _syncBadge(BuildContext context, SyncStatusState s) {
  final p = context.palette;
  Widget dot(Color c) => Container(
    width: 8,
    height: 8,
    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
  );
  switch (s.phase) {
    case SyncPhase.connecting:
    case SyncPhase.syncing:
      return SizedBox(
        width: 10,
        height: 10,
        child: CircularProgressIndicator(strokeWidth: 1.6, color: p.accent),
      );
    case SyncPhase.error:
      return dot(p.danger);
    case SyncPhase.success:
      return dot(p.success);
    case SyncPhase.active:
      return dot(s.connectedDevices > 0 ? p.success : p.textMuted);
    case SyncPhase.idle:
      return null;
  }
}

/// A titled group of sidebar entries (its header hides when collapsed).
class _SidebarSection {
  const _SidebarSection({required this.title, required this.items});

  final String title;
  final List<_SidebarItemData> items;
}

/// Uppercase group label shown above each sidebar section (expanded only).
class _SidebarSectionHeader extends StatelessWidget {
  const _SidebarSectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 14, 16, 6),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          color: p.textMuted,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _SidebarItemData {
  const _SidebarItemData({
    required this.icon,
    required this.label,
    required this.index,
    this.badge,
    this.badgeSemantics,
  });

  final IconData icon;
  final String label;
  final int index;
  final Widget? badge;

  /// Screen-reader description of [badge] (e.g. "3 items need attention"),
  /// appended to the item's label since the badge itself is decorative.
  final String? badgeSemantics;
}

/// Small numeric pill used as the Audit "Watchtower" badge.
class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      constraints: const BoxConstraints(minWidth: 15),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: p.danger,
        borderRadius: BorderRadius.circular(8),
      ),
      alignment: Alignment.center,
      child: Text(
        count > 99 ? '99+' : '$count',
        style: TextStyle(
          color: p.onPrimary,
          fontSize: 9,
          height: 1.1,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SidebarItem extends StatefulWidget {
  const _SidebarItem({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.collapsed = false,
    this.badge,
    this.badgeSemantics,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final bool collapsed;
  final Widget? badge;
  final String? badgeSemantics;
  final VoidCallback onTap;

  @override
  State<_SidebarItem> createState() => _SidebarItemState();
}

class _SidebarItemState extends State<_SidebarItem> {
  bool _isHovered = false;

  /// The nav icon with the optional status badge pinned to its top-right.
  Widget _iconWithBadge(Color iconColor) {
    final icon = Icon(widget.icon, color: iconColor, size: 20);
    if (widget.badge == null) return icon;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        icon,
        Positioned(right: -3, top: -3, child: widget.badge!),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final activeColor = palette.primary;
    final isSelected = widget.isSelected;
    final collapsed = widget.collapsed;

    final iconColor = isSelected
        ? activeColor
        : _isHovered
        ? palette.textPrimary
        : palette.textMuted;

    final item = MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          margin: EdgeInsets.symmetric(
            horizontal: collapsed ? 10 : 12,
            vertical: 4,
          ),
          padding: EdgeInsets.symmetric(
            horizontal: collapsed ? 0 : 16,
            vertical: 12,
          ),
          decoration: BoxDecoration(
            color: isSelected
                ? activeColor.withValues(alpha: 0.12)
                : _isHovered
                ? palette.textPrimary.withValues(alpha: 0.04)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: collapsed
              ? Center(child: _iconWithBadge(iconColor))
              : Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 4,
                      height: 18,
                      decoration: BoxDecoration(
                        color: isSelected ? activeColor : Colors.transparent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    SizedBox(width: isSelected ? 12 : 16),
                    _iconWithBadge(iconColor),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        widget.label,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isSelected
                              ? palette.textPrimary
                              : _isHovered
                              ? palette.textPrimary
                              : palette.textMuted,
                          fontWeight: isSelected
                              ? FontWeight.w600
                              : FontWeight.normal,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );

    // One clean semantics node: role=button, selected state, label (+ badge
    // phrase), and an activation action. The inner InkWell/Text are excluded so
    // the label is not read twice.
    final semanticsLabel = widget.badgeSemantics == null
        ? widget.label
        : '${widget.label}. ${widget.badgeSemantics}';
    final semantic = Semantics(
      button: true,
      selected: isSelected,
      label: semanticsLabel,
      onTap: widget.onTap,
      child: ExcludeSemantics(child: item),
    );

    if (!collapsed) return semantic;
    return Tooltip(
      message: widget.label,
      excludeFromSemantics: true,
      child: semantic,
    );
  }
}

class _EmptyStateRightPane extends StatelessWidget {
  const _EmptyStateRightPane({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: palette.card,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 48,
                color: palette.primary.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              title,
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.textDisabled,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
