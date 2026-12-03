import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/presentation/layouts/desktop_main_layout.dart';
import '../../../core/presentation/layouts/responsive_layout.dart';
import '../../../core/services/notification_navigation.dart';
import '../../../l10n/app_localizations.dart';
import '../../../router/app_router.dart';
import '../../../shared/widgets/kit/kit.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../vault_access/application/vault_state_provider.dart';
import '../application/vault_view_provider.dart';
import 'vault/vault_list.dart';
import 'security/security_view.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const ResponsiveLayout(
      mobile: MobileHomeScreen(),
      desktop: DesktopMainLayout(),
    );
  }
}

/// El celular (PAN-2): barra inferior **Bóveda · Seguridad · Ajustes**
/// (REDISENO_V2 §4). Las carpetas y las favoritas ya no son pestañas: son
/// filtros de la bóveda (DEC-7).
class MobileHomeScreen extends ConsumerStatefulWidget {
  const MobileHomeScreen({super.key});

  @override
  ConsumerState<MobileHomeScreen> createState() => _MobileHomeScreenState();
}

class _MobileHomeScreenState extends ConsumerState<MobileHomeScreen> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    NotificationNavigation.rotationRequested.addListener(_rotationAsked);
    WidgetsBinding.instance.addPostFrameCallback((_) => _rotationAsked());
  }

  @override
  void dispose() {
    NotificationNavigation.rotationRequested.removeListener(_rotationAsked);
    super.dispose();
  }

  /// El aviso agrupado de rotación: Seguridad, filtrada en "Por cambiar".
  void _rotationAsked() {
    if (!mounted || !NotificationNavigation.rotationRequested.value) return;
    NotificationNavigation.rotationRequested.value = false;
    ref.read(securityFilterProvider.notifier).set(AuditGroup.rotation);
    setState(() => _tab = 1);
  }

  void _openDetail(String id) =>
      context.push(AppRoutes.credentialDetail.replaceFirst(':id', id));

  void _lock() {
    ref.read(vaultNotifierProvider.notifier).lock();
    context.go(AppRoutes.unlock);
  }

  void _create() => context.push(AppRoutes.credentialCreate);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final canReorder = _tab == 0 && vaultCanReorder(ref);
    final reordering = canReorder && ref.watch(vaultReorderModeProvider);

    return Scaffold(
      appBar: PaperTopBar(
        title: switch (_tab) {
          1 => l.navSecurity,
          2 => l.navSettings,
          _ => l.navVault,
        },
        textScale: scale,
        actions: [
          if (canReorder)
            IconButton(
              icon: Icon(reordering ? Icons.check : Icons.swap_vert),
              tooltip: reordering ? l.homeReorderDone : l.homeReorderStart,
              onPressed: () =>
                  ref.read(vaultReorderModeProvider.notifier).toggle(),
            ),
          IconButton(
            icon: const Icon(Icons.lock_outline),
            tooltip: l.homeLockTooltip,
            onPressed: _lock,
          ),
        ],
      ),
      floatingActionButton: _tab == 0 && !reordering
          ? FloatingActionButton.extended(
              onPressed: _create,
              icon: const Icon(Icons.add),
              label: Text(l.homeFabNew),
            )
          : null,
      bottomNavigationBar: PaperBottomBar(
        index: _tab,
        onSelect: (i) => setState(() => _tab = i),
        destinations: [
          BarDestination(
            icon: Icons.inventory_2_outlined,
            selectedIcon: Icons.inventory_2,
            label: l.navVault,
          ),
          BarDestination(
            icon: Icons.shield_outlined,
            selectedIcon: Icons.shield,
            label: l.navSecurity,
          ),
          BarDestination(
            icon: Icons.settings_outlined,
            selectedIcon: Icons.settings,
            label: l.navSettings,
          ),
        ],
      ),
      body: switch (_tab) {
        1 => SecurityView(onOpen: (c) => _openDetail(c.id)),
        2 => const SettingsView(),
        _ => VaultList(
          onOpen: (c) => _openDetail(c.id),
          onAdd: _create,
          onOpenSecurity: () => setState(() => _tab = 1),
          onOpenSettings: () => setState(() => _tab = 2),
          // El botón flotante "Nueva" tapa la última fila sin este aire.
          bottomPadding: 96,
        ),
      },
    );
  }
}
