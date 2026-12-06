import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../features/credentials/application/credential_health_provider.dart';
import '../../../features/credentials/application/credentials_provider.dart';
import '../../../features/credentials/domain/entities/credential.dart';
import '../../../features/credentials/application/vault_view_provider.dart';
import '../../../features/credentials/presentation/credential_detail_screen.dart';
import '../../../features/credentials/presentation/credential_form_screen.dart';
import '../../../features/credentials/presentation/security/security_view.dart';
import '../../../features/credentials/presentation/vault/vault_list.dart';
import '../../../features/credentials/presentation/widgets/command_palette.dart';
import '../../../features/folders/presentation/widgets/sidebar_folders.dart';
import '../../../features/settings/domain/entities/app_security_settings.dart';
import '../../../features/settings/presentation/settings_screen.dart';
import '../../../features/sync/application/sync_status_provider.dart';
import '../../../features/sync/presentation/sync_screen.dart';
import '../../../features/vault_access/application/vault_state_provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../router/app_router.dart';
import '../../../shared/widgets/kit/kit.dart';
import '../../services/notification_navigation.dart';
import '../shortcuts/app_shortcuts.dart';
import 'auto_lock_manager.dart';
import 'desktop_layout_state.dart';
import '../../../app/develop_build.dart';

/// Ancho del área de contenido (ventana menos barra) desde el que la lista y el
/// detalle van lado a lado; por debajo, un solo panel.
const double _kTwoPaneMinWidth = 640;

/// Desde este ancho la lista se ensancha un poco.
const double _kWideWindowWidth = 1180;

/// Las pestañas del escritorio (ver `desktop_layout_state.dart`).
const int _tabVault = 0;
const int _tabSecurity = 3;
const int _tabSettings = 4;
const int _tabSync = 5;

/// El escritorio (PAN-9): barra lateral como la del celular, la bóveda con su
/// detalle y el teclado entero (atajos que se cambian en Ajustes, flechas, Esc).
class DesktopMainLayout extends ConsumerStatefulWidget {
  const DesktopMainLayout({super.key});

  @override
  ConsumerState<DesktopMainLayout> createState() => _DesktopMainLayoutState();
}

class _DesktopMainLayoutState extends ConsumerState<DesktopMainLayout> {
  /// Si ya se aplicaron la barra plegada y la última pestaña guardadas.
  bool _seededDesktopPrefs = false;

  /// La búsqueda de la bóveda, para Ctrl+F y para saber si las flechas y los
  /// atajos de copiar le tocan a la lista.
  final _searchFocus = FocusNode(debugLabel: 'vault-search');

  /// El nodo que escucha el teclado. Los eventos suben desde el foco, así que
  /// tiene que estar en el camino: ver [_refocus].
  final _keysFocus = FocusNode(debugLabel: 'desktop-keys');

  @override
  void initState() {
    super.initState();
    NotificationNavigation.rotationRequested.addListener(_rotationAsked);
    FocusManager.instance.addListener(_refocus);
  }

  /// Si un campo suelta el foco, este cae en el ámbito de la ruta, que está
  /// por encima de [_keysFocus], y los atajos dejarían de oírse. Se lo
  /// devuelve aquí (no si hay una hoja o un diálogo encima: ese es otro ámbito).
  void _refocus() {
    final scope = _keysFocus.enclosingScope;
    if (mounted &&
        scope != null &&
        FocusManager.instance.primaryFocus == scope) {
      _keysFocus.requestFocus();
    }
  }

  @override
  void dispose() {
    NotificationNavigation.rotationRequested.removeListener(_rotationAsked);
    FocusManager.instance.removeListener(_refocus);
    _searchFocus.dispose();
    _keysFocus.dispose();
    super.dispose();
  }

  /// Las preferencias guardadas se aplican una vez, tras el primer cuadro.
  void _seedDesktopPrefs(AppSecuritySettings settings) {
    if (_seededDesktopPrefs) return;
    _seededDesktopPrefs = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(desktopSidebarCollapsedProvider.notifier).state =
          settings.desktopSidebarCollapsed;
      // La 2 era Favoritas (hoy un filtro, PAN-2) y la 6 Archivos seguros (hoy
      // en Ajustes, PAN-9): las dos vuelven a la bóveda.
      final tab = settings.desktopLastTab;
      ref
          .read(desktopSelectedNavigationProvider.notifier)
          .state = const {_tabSecurity, _tabSettings, _tabSync}.contains(tab)
          ? tab
          : _tabVault;
      _rotationAsked();
    });
  }

  /// Guarda el cambio en los ajustes, solo si cambió y ya se sembró.
  void _persistDesktopPref(
    bool changed,
    AppSecuritySettings Function(AppSecuritySettings s) mutate,
  ) {
    if (!_seededDesktopPrefs || !changed) return;
    final s = ref.read(settingsNotifierProvider).value;
    if (s == null) return;
    ref.read(settingsNotifierProvider.notifier).save(mutate(s));
  }

  /// El aviso agrupado de rotación: Seguridad, filtrada en "Por cambiar".
  void _rotationAsked() {
    if (!mounted ||
        !_seededDesktopPrefs ||
        !NotificationNavigation.rotationRequested.value) {
      return;
    }
    NotificationNavigation.rotationRequested.value = false;
    ref.read(securityFilterProvider.notifier).set(AuditGroup.rotation);
    _goTo(_tabSecurity);
  }

  /// Cambia de pestaña y cierra el detalle. "Bóveda" es la bóveda entera.
  void _goTo(int tab) {
    ref.read(desktopSelectedNavigationProvider.notifier).state = tab;
    ref.read(desktopSelectedCredentialIdProvider.notifier).state = null;
    ref.read(desktopRightPaneModeProvider.notifier).state = RightPaneMode.none;
    if (tab == _tabVault) ref.read(vaultFolderProvider.notifier).set(null);
  }

  void _open(String id) {
    ref.read(desktopSelectedNavigationProvider.notifier).state = _tabVault;
    ref.read(desktopSelectedCredentialIdProvider.notifier).state = id;
    ref.read(desktopRightPaneModeProvider.notifier).state =
        RightPaneMode.details;
  }

  void _create() {
    ref.read(desktopSelectedNavigationProvider.notifier).state = _tabVault;
    ref.read(desktopSelectedCredentialIdProvider.notifier).state = null;
    ref.read(desktopRightPaneModeProvider.notifier).state =
        RightPaneMode.create;
  }

  void _lock() {
    ref.read(vaultNotifierProvider.notifier).lock();
    context.go(AppRoutes.unlock);
  }

  Map<String, String> get _overrides =>
      ref.read(settingsNotifierProvider).value?.shortcutOverrides ??
      const <String, String>{};

  // ── Teclado ────────────────────────────────────────────────────────────

  /// El campo de texto con el foco, si lo hay.
  EditableTextState? get _editing => FocusManager.instance.primaryFocus?.context
      ?.findAncestorStateOfType<EditableTextState>();

  /// Copiar le toca a la credencial si no se está escribiendo en otro campo y,
  /// en la búsqueda, si no hay texto marcado: ahí Ctrl+C copia ese texto.
  bool get _copyIsOurs {
    final field = _editing;
    if (field == null) return true;
    return _searchFocus.hasPrimaryFocus &&
        field.textEditingValue.selection.isCollapsed;
  }

  /// Las flechas recorren la lista desde la búsqueda o sin campo con foco.
  bool get _arrowsAreOurs => _editing == null || _searchFocus.hasPrimaryFocus;

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;

    for (final s in AppShortcut.values) {
      if (s.resolve(_overrides).toActivator().accepts(event, keyboard) ||
          _helpByLayout(s, event, keyboard)) {
        if (event is KeyRepeatEvent) return KeyEventResult.handled;
        return _runShortcut(s)
            ? KeyEventResult.handled
            : KeyEventResult.ignored;
      }
    }

    if (keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      return _move(down: key == LogicalKeyboardKey.arrowDown)
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.escape && event is KeyDownEvent) {
      return _closeDetail() ? KeyEventResult.handled : KeyEventResult.ignored;
    }
    return KeyEventResult.ignored;
  }

  /// Ctrl+/ por omisión: en el teclado español "/" lleva Mayús (Mayús+7), así
  /// que se acepta con o sin Mayús, y también la "/" del teclado numérico.
  bool _helpByLayout(AppShortcut s, KeyEvent event, HardwareKeyboard k) {
    if (s != AppShortcut.shortcutsHelp ||
        _overrides.containsKey(s.id) ||
        !k.isControlPressed ||
        k.isAltPressed) {
      return false;
    }
    return event.logicalKey == LogicalKeyboardKey.slash ||
        event.logicalKey == LogicalKeyboardKey.numpadDivide ||
        event.character == '/';
  }

  /// Corre un atajo; `false` si no le tocaba (y la tecla sigue su camino).
  bool _runShortcut(AppShortcut shortcut) {
    final l = AppLocalizations.of(context);
    switch (shortcut) {
      case AppShortcut.commandPalette:
        CommandPalette.show(context);
      case AppShortcut.newCredential:
        _create();
      case AppShortcut.editCredential:
        if (ref.read(desktopSelectedCredentialIdProvider) == null) return false;
        ref.read(desktopRightPaneModeProvider.notifier).state =
            RightPaneMode.edit;
      case AppShortcut.lock:
        _lock();
      case AppShortcut.copyUsername || AppShortcut.copyPassword:
        if (!_copyIsOurs) return false;
        final c = _selected();
        if (c == null) return false;
        final keys = vaultCopyKeys(context, c, l);
        final copy = shortcut == AppShortcut.copyUsername
            ? keys.user
            : keys.secret;
        if (copy == null) return false;
        copy.onCopy();
      case AppShortcut.search:
        if (ref.read(desktopSelectedNavigationProvider) != _tabVault) {
          _goTo(_tabVault);
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _searchFocus.requestFocus();
        });
      case AppShortcut.shortcutsHelp:
        showShortcutsSheet(
          context,
          _overrides,
          onChange: () => _goTo(_tabSettings),
        );
    }
    return true;
  }

  /// La credencial abierta en el detalle, si la hay.
  Credential? _selected() {
    final id = ref.read(desktopSelectedCredentialIdProvider);
    if (id == null) return null;
    final all = ref.read(credentialsNotifierProvider).value ?? const [];
    return all.where((c) => c.id == id).firstOrNull;
  }

  /// ↑ ↓: la anterior o la siguiente de la lista, con su detalle abierto. No
  /// cuando hay un formulario abierto, para no perder lo escrito.
  bool _move({required bool down}) {
    if (!_arrowsAreOurs ||
        ref.read(desktopSelectedNavigationProvider) != _tabVault) {
      return false;
    }
    final mode = ref.read(desktopRightPaneModeProvider);
    if (mode == RightPaneMode.create || mode == RightPaneMode.edit) {
      return false;
    }
    final shown = ref.read(vaultShownProvider);
    if (shown.isEmpty) return false;
    final id = ref.read(desktopSelectedCredentialIdProvider);
    final at = shown.indexWhere((c) => c.id == id);
    final next = at < 0
        ? (down ? 0 : shown.length - 1)
        : (at + (down ? 1 : -1)).clamp(0, shown.length - 1);
    _open(shown[next].id);
    return true;
  }

  /// Esc cierra el detalle (no un formulario: ese tiene su Cancelar).
  bool _closeDetail() {
    if (ref.read(desktopRightPaneModeProvider) != RightPaneMode.details) {
      return false;
    }
    final field = _editing;
    if (field != null && !_searchFocus.hasPrimaryFocus) return false;
    ref.read(desktopSelectedCredentialIdProvider.notifier).state = null;
    ref.read(desktopRightPaneModeProvider.notifier).state = RightPaneMode.none;
    return true;
  }

  // ── Pantalla ───────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final activeTab = ref.watch(desktopSelectedNavigationProvider);

    final settings = ref.watch(settingsNotifierProvider).value;
    if (settings != null) _seedDesktopPrefs(settings);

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

    return AutoLockManager(
      child: Focus(
        focusNode: _keysFocus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Scaffold(
          backgroundColor: p.paper,
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DesktopSidebar(
                goTo: _goTo,
                lock: _lock,
                searchKeys: AppShortcut.commandPalette
                    .resolve(settings?.shortcutOverrides ?? const {})
                    .label,
              ),
              VerticalDivider(width: 1, thickness: 1, color: p.rule),
              Expanded(child: _buildContentArea(activeTab)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContentArea(int tab) {
    switch (tab) {
      case _tabSecurity:
        return _buildSecurityPane();
      case _tabSettings:
        return const SettingsScreen(embedded: true);
      case _tabSync:
        return const SyncScreen(embedded: true);
    }

    // La bóveda: lista y detalle lado a lado; angosto, uno solo (el detalle
    // tiene su propio cerrar para volver a la lista).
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
          return showDetail ? _buildRightPane() : _buildVaultPane();
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: w >= _kWideWindowWidth ? 400.0 : 360.0,
              child: _buildVaultPane(),
            ),
            VerticalDivider(
              width: 1,
              thickness: 1,
              color: context.palette.rule,
            ),
            Expanded(child: _buildRightPane()),
          ],
        );
      },
    );
  }

  /// Seguridad (PAN-6) a todo el ancho; una fila abre su credencial.
  Widget _buildSecurityPane() {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: PaperTopBar(
        title: l.navSecurity,
        automaticallyImplyLeading: false,
        textScale: MediaQuery.textScalerOf(context).scale(1),
      ),
      body: SecurityView(onOpen: (c) => _open(c.id)),
    );
  }

  /// La bóveda (PAN-2): la misma lista del celular, con la búsqueda en Ctrl+F.
  Widget _buildVaultPane() {
    final l = AppLocalizations.of(context);
    final canReorder = vaultCanReorder(ref);
    final reordering = canReorder && ref.watch(vaultReorderModeProvider);
    final overrides =
        ref.watch(settingsNotifierProvider).value?.shortcutOverrides ??
        const <String, String>{};

    return Scaffold(
      appBar: PaperTopBar(
        title: l.navVault,
        automaticallyImplyLeading: false,
        textScale: MediaQuery.textScalerOf(context).scale(1),
        actions: [
          if (canReorder)
            IconButton(
              icon: Icon(reordering ? Icons.check : Icons.swap_vert),
              tooltip: reordering ? l.homeReorderDone : l.homeReorderStart,
              onPressed: () =>
                  ref.read(vaultReorderModeProvider.notifier).toggle(),
            ),
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: l.desktopNewCredentialTooltip,
            onPressed: _create,
          ),
        ],
      ),
      body: VaultList(
        dragToFolders: true,
        selectedId: ref.watch(desktopSelectedCredentialIdProvider),
        searchFocus: _searchFocus,
        searchShortcut: AppShortcut.search.resolve(overrides).label,
        onOpen: (c) => _open(c.id),
        onAdd: _create,
        onOpenSecurity: () => _goTo(_tabSecurity),
        onOpenSettings: () => _goTo(_tabSettings),
      ),
    );
  }

  Widget _buildRightPane() {
    final l = AppLocalizations.of(context);
    final mode = ref.watch(desktopRightPaneModeProvider);
    final selectedId = ref.watch(desktopSelectedCredentialIdProvider);

    if (mode == RightPaneMode.create) return const CredentialFormScreen();

    if (selectedId == null) {
      return Center(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: EmptyNote(
              icon: Icons.key_outlined,
              title: l.desktopPickCredential,
              message: l.desktopPickCredentialHint,
            ),
          ),
        ),
      );
    }

    // Con llave por id: cambiar de credencial rehace el subárbol y no arrastra
    // nada revelado ni lo escrito en otra.
    if (mode == RightPaneMode.edit) {
      return CredentialFormScreen(
        key: ValueKey('edit-$selectedId'),
        existingId: selectedId,
      );
    }
    return CredentialDetailScreen(
      key: ValueKey(selectedId),
      credentialId: selectedId,
    );
  }
}

/// La barra lateral (PAN-9), como la navegación del celular: Bóveda con sus
/// carpetas, Seguridad con su cuenta, Sincronización con su estado; Ajustes y
/// Bloquear abajo. Se pliega a solo iconos.
class _DesktopSidebar extends ConsumerWidget {
  const _DesktopSidebar({
    required this.goTo,
    required this.lock,
    required this.searchKeys,
  });

  final ValueChanged<int> goTo;
  final VoidCallback lock;

  /// El atajo de la paleta, como se ve ("Ctrl + K").
  final String searchKeys;

  static String? _syncStatus(AppLocalizations l, SyncStatusState s) =>
      switch (s.phase) {
        SyncPhase.connecting || SyncPhase.syncing => l.syncDeviceSyncing,
        SyncPhase.error => l.syncNavError,
        SyncPhase.success => l.syncDeviceSynced,
        SyncPhase.active when s.connectedDevices > 0 => l.syncDeviceConnected,
        _ => null,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final l = AppLocalizations.of(context);
    final tab = ref.watch(desktopSelectedNavigationProvider);
    final collapsed = ref.watch(desktopSidebarCollapsedProvider);
    final folder = ref.watch(vaultFolderProvider);
    final issues = ref.watch(credentialHealthProvider).length;
    final sync = _syncStatus(l, ref.watch(syncStatusProvider));

    // Con la letra grande la barra se ensancha, para no partir los nombres.
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final width = collapsed ? 72.0 : 232.0 + 96.0 * (scale - 1);

    void fold(bool v) =>
        ref.read(desktopSidebarCollapsedProvider.notifier).state = v;

    Widget item(
      IconData icon,
      String label,
      int index, {
      int? count,
      String? status,
    }) => NavItem(
      icon: icon,
      label: label,
      selected: tab == index && (index != 0 || folder == null),
      count: count,
      status: status,
      compact: collapsed,
      onTap: () => goTo(index),
    );

    final vault = SidebarFolderDrop(
      // Soltar una fila sobre "Bóveda" la saca de su carpeta.
      folderId: null,
      builder: (hovering) {
        final row = item(Icons.inventory_2_outlined, l.navVault, _tabVault);
        if (!hovering) return row;
        return DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: p.ruleStrong),
            borderRadius: AppRadius.controlAll,
          ),
          child: row,
        );
      },
    );

    return AnimatedContainer(
      duration: AppMotion.of(context),
      curve: AppMotion.curve,
      width: width,
      color: p.paper,
      // El contenido ya va con el ancho final y se recorta mientras la barra
      // crece o se encoge: así no se desborda a medio camino.
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: width,
          maxWidth: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  collapsed ? 0 : AppSpace.lg,
                  AppSpace.lg,
                  collapsed ? 0 : AppSpace.xs,
                  AppSpace.sm,
                ),
                child: collapsed
                    ? Column(
                        children: [
                          SoloKeyMark(size: 28, color: p.ink),
                          const SizedBox(height: AppSpace.sm),
                          IconButton(
                            icon: Icon(Icons.menu, color: p.inkSoft),
                            tooltip: l.desktopSidebarUnfold,
                            onPressed: () => fold(false),
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          SoloKeyMark(size: 28, color: p.ink),
                          const SizedBox(width: AppSpace.sm),
                          Expanded(
                            child: Text(
                              kAppName,
                              style: t.titleMedium!.copyWith(
                                color: p.ink,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: Icon(Icons.menu_open, color: p.inkSoft),
                            tooltip: l.desktopSidebarFold,
                            onPressed: () => fold(true),
                          ),
                        ],
                      ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: collapsed ? 0 : AppSpace.sm,
                ),
                child: _PaletteButton(collapsed: collapsed, keys: searchKeys),
              ),
              const SizedBox(height: AppSpace.sm),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    vault,
                    if (!collapsed)
                      SidebarFolders(
                        selectedId: tab == _tabVault ? folder : null,
                        onPick: (id) {
                          goTo(_tabVault);
                          ref.read(vaultFolderProvider.notifier).set(id);
                        },
                      ),
                    item(
                      Icons.shield_outlined,
                      l.navSecurity,
                      _tabSecurity,
                      count: issues > 0 ? issues : null,
                    ),
                    item(Icons.sync, l.navSync, _tabSync, status: sync),
                  ],
                ),
              ),
              Divider(height: 1, thickness: 1, color: p.rule),
              const SizedBox(height: AppSpace.xs),
              item(Icons.settings_outlined, l.navSettings, _tabSettings),
              // Bloquear no destruye nada: sin rojo, igual que los demás.
              NavItem(
                icon: Icons.lock_outline,
                label: l.homeLockTooltip,
                selected: false,
                compact: collapsed,
                onTap: lock,
              ),
              const SizedBox(height: AppSpace.sm),
            ],
          ),
        ),
      ),
    );
  }
}

/// Abre la paleta (Ctrl+K): buscar una credencial o ir a cualquier parte.
class _PaletteButton extends StatelessWidget {
  const _PaletteButton({required this.collapsed, required this.keys});

  final bool collapsed;
  final String keys;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = AppLocalizations.of(context);
    void open() => CommandPalette.show(context);

    if (collapsed) {
      return Center(
        child: IconButton(
          icon: Icon(Icons.search, color: p.inkSoft),
          tooltip: '${l.commonSearch} · $keys',
          onPressed: open,
        ),
      );
    }
    return Material(
      color: p.inset,
      borderRadius: AppRadius.controlAll,
      child: InkWell(
        onTap: open,
        borderRadius: AppRadius.controlAll,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.md,
              vertical: AppSpace.sm,
            ),
            child: Row(
              children: [
                Icon(Icons.search, size: 20, color: p.inkSoft),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text(
                    l.commonSearch,
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium!.copyWith(color: p.inkFaint),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                KeyHint(keys),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
