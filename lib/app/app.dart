import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';
import 'package:tray_manager/tray_manager.dart';

import '../core/infrastructure/security/app_lifecycle_observer.dart';
import '../core/presentation/layouts/desktop_layout_state.dart';
import '../core/services/notification_service.dart';
import '../core/services/scheduled_backup_service.dart';
import '../features/sync/application/sync_status_provider.dart';
import '../features/sync/infrastructure/sync_service.dart';
import '../features/settings/domain/repositories/i_settings_repository.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/vault_access/application/vault_state_provider.dart';
import '../l10n/app_localizations.dart';
import '../l10n/app_delegates.dart';
import '../l10n/language_mode.dart';
import '../router/app_router.dart';
import '../theme/app_theme.dart';
import '../theme/app_transitions.dart';
import '../theme/reduce_motion.dart';
import '../theme/ui_density.dart';
import 'di/injection.dart';

class App extends ConsumerStatefulWidget {
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> with WindowListener, TrayListener {
  late final AppLifecycleObserver _observer;
  Timer? _trayLockTimer;
  Timer? _saveBoundsTimer;
  StreamSubscription<String>? _approvalSub;

  @override
  void initState() {
    super.initState();
    _observer = getIt<AppLifecycleObserver>();
    _observer.initialize();
    _observer.onLockRequested = () {
      if (mounted) {
        ref.read(vaultNotifierProvider.notifier).lock();
      }
    };

    // Instantiate the app-wide sync status provider so it starts listening from
    // launch: it refreshes the vault lists the moment a background delta lands
    // (server residente) and drives the sidebar sync badge. Kept alive by
    // keepAlive:true. Guarded because DI/SyncService may be absent in tests.
    try {
      ref.read(syncStatusProvider);
    } catch (_) {
      // Sync layer unavailable (e.g. widget tests without DI) — ignore.
    }

    // M3: en movil, cuando el escritorio pide aprobacion de login por el canal
    // E2EE, mostramos una notificacion local (sin FCM). Al tocarla se abre la
    // pantalla de Sincronizar para aprobar con biometria.
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      try {
        _approvalSub = getIt<SyncService>().clientEvents.listen((event) {
          if (event == 'approval_request') {
            getIt<NotificationService>().showLoginApprovalRequest();
          }
        });
      } catch (_) {
        // SyncService/NotificationService pueden no existir en tests.
      }
    }

    if (!kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
      windowManager.addListener(this);
      trayManager.addListener(this);
      _initSystemTray();
    }
  }

  @override
  void dispose() {
    _cancelTrayLockTimer();
    _saveBoundsTimer?.cancel();
    _approvalSub?.cancel();
    if (!kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
      windowManager.removeListener(this);
      trayManager.removeListener(this);
    }
    _observer.dispose();
    super.dispose();
  }

  /// Language the tray context menu was last built for, so we only rebuild it
  /// when the app language actually changes.
  String? _trayMenuLang;

  Future<void> _initSystemTray() async {
    try {
      // Windows tray needs a small multi-res .ico; the large PNG fails to
      // render in the 16×16 notification area. Other platforms use the PNG.
      await trayManager.setIcon(
        Platform.isWindows
            ? 'assets/logo/SoloKey.ico'
            : 'assets/logo/SoloKey.png',
      );
      // The menu labels are localized, so they're set from [build] (which has
      // the resolved locale) via [_maybeRefreshTrayMenu], not here.
    } catch (_) {
      // Best-effort
    }
  }

  /// Rebuilds the tray context menu with quick actions in [l10n]'s language.
  /// Only runs on desktop and only when the language changed since last build.
  void _maybeRefreshTrayMenu(String lang, AppLocalizations l10n) {
    if (kIsWeb ||
        !(Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
      return;
    }
    if (_trayMenuLang == lang) return;
    _trayMenuLang = lang;
    _setTrayMenu(l10n);
  }

  Future<void> _setTrayMenu(AppLocalizations l10n) async {
    try {
      final menu = Menu(
        items: [
          MenuItem(key: 'show_window', label: l10n.trayShowVault),
          MenuItem(key: 'new_credential', label: l10n.desktopNewCredentialTooltip),
          MenuItem(key: 'sync', label: l10n.navSync),
          MenuItem.separator(),
          MenuItem(key: 'lock_vault', label: l10n.homeLockTooltip),
          MenuItem.separator(),
          MenuItem(key: 'exit_app', label: l10n.trayExit),
        ],
      );
      await trayManager.setContextMenu(menu);
    } catch (_) {
      // Best-effort
    }
  }

  Future<void> _startTrayLockTimer() async {
    _trayLockTimer?.cancel();
    // Read the authoritative persisted timeout rather than the (possibly
    // still-loading) settings provider, so minimising to tray respects the
    // user's configured timeout instead of falling back to a short default.
    int minutes;
    try {
      final settings = await getIt<ISettingsRepository>().getSettings();
      minutes = settings.autoLockMinutes;
    } catch (_) {
      minutes =
          ref.read(settingsNotifierProvider).value?.autoLockMinutes ?? 5;
    }
    _trayLockTimer = Timer(Duration(minutes: minutes), () {
      ref.read(vaultNotifierProvider.notifier).lock();
    });
  }

  void _cancelTrayLockTimer() {
    _trayLockTimer?.cancel();
    _trayLockTimer = null;
  }

  @override
  void onWindowClose() async {
    final isPreventClose = await windowManager.isPreventClose();
    if (isPreventClose) {
      await windowManager.hide();
      _startTrayLockTimer();
    }
  }

  @override
  void onWindowMinimize() {
    _startTrayLockTimer();
  }

  @override
  void onWindowRestore() {
    _cancelTrayLockTimer();
  }

  @override
  void onWindowFocus() {
    _cancelTrayLockTimer();
  }

  @override
  void onWindowResized() => _scheduleSaveBounds();

  @override
  void onWindowMoved() => _scheduleSaveBounds();

  /// Debounces bounds persistence so a drag/resize gesture writes once when it
  /// settles, not per frame.
  void _scheduleSaveBounds() {
    _saveBoundsTimer?.cancel();
    _saveBoundsTimer =
        Timer(const Duration(milliseconds: 600), _persistWindowBounds);
  }

  /// Persists the current window geometry so the next launch restores it. Goes
  /// through the settings provider (single writer) so it never clobbers other
  /// persisted fields. Skips hidden/minimized/maximized states so we only ever
  /// store the "normal" bounds. Best-effort: failures never disrupt the app.
  Future<void> _persistWindowBounds() async {
    try {
      if (!await windowManager.isVisible()) return;
      if (await windowManager.isMinimized() ||
          await windowManager.isMaximized()) {
        return;
      }
      final bounds = await windowManager.getBounds();
      final notifier = ref.read(settingsNotifierProvider.notifier);
      final current = ref.read(settingsNotifierProvider).value;
      if (current == null) return;
      await notifier.save(current.copyWith(
        windowWidth: bounds.width,
        windowHeight: bounds.height,
        windowX: bounds.left,
        windowY: bounds.top,
      ));
    } catch (_) {
      // Best-effort; never disrupt the app.
    }
  }

  @override
  void onTrayIconMouseDown() {
    windowManager.show();
    windowManager.focus();
    _cancelTrayLockTimer();
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'show_window':
        windowManager.show();
        windowManager.focus();
        _cancelTrayLockTimer();
      case 'new_credential':
        // Trae la ventana al frente y abre el formulario de nueva credencial en
        // la pestana Boveda. Si esta bloqueada, el guard del router redirige a
        // /unlock y el modo create queda listo tras desbloquear.
        windowManager.show();
        windowManager.focus();
        _cancelTrayLockTimer();
        ref.read(desktopSelectedNavigationProvider.notifier).state = 0;
        ref.read(desktopSelectedCredentialIdProvider.notifier).state = null;
        ref.read(desktopRightPaneModeProvider.notifier).state =
            RightPaneMode.create;
      case 'sync':
        windowManager.show();
        windowManager.focus();
        _cancelTrayLockTimer();
        ref.read(desktopSelectedNavigationProvider.notifier).state = 5;
      case 'lock_vault':
        ref.read(vaultNotifierProvider.notifier).lock();
      case 'exit_app':
        windowManager.destroy();
    }
  }

  void _onUserActivity() => _observer.onUserActivity();

  static const _pageTransitions = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: PaperPageTransition(),
      TargetPlatform.iOS: PaperPageTransition(),
      TargetPlatform.windows: PaperPageTransition(),
      TargetPlatform.linux: PaperPageTransition(),
      TargetPlatform.macOS: PaperPageTransition(),
    },
  );

  @override
  Widget build(BuildContext context) {
    final router = ref.read(appRouterProvider);

    // Backup automatico: al desbloquear, corre un export si esta vencido.
    ref.listen(vaultNotifierProvider, (prev, next) {
      next.maybeWhen(
        unlocked: (_) => getIt<ScheduledBackupService>().runIfDue(),
        orElse: () {},
      );
    });

    // Resolve the active theme reactively from the persisted settings. While the
    // settings are still loading we follow the system (the v2 default).
    final settings = ref.watch(settingsNotifierProvider).value;
    final mode = AppThemeMode.fromKey(settings?.themeMode);

    // Active locale; null = follow the system language.
    final locale = settings == null
        ? null
        : LanguageMode.fromKey(settings.locale).locale;

    // Keep the (localized) tray menu in the app's language. This widget sits
    // ABOVE MaterialApp, so there's no Localizations in context — resolve the
    // strings directly from the effective locale (es is the only non-en one).
    final effLang = (locale ??
                WidgetsBinding.instance.platformDispatcher.locale)
            .languageCode ==
            'es'
        ? 'es'
        : 'en';
    _maybeRefreshTrayMenu(effLang, lookupAppLocalizations(Locale(effLang)));

    // Visual density picked in Settings ('comfortable' | 'compact'). Applied to
    // every built theme below so the whole UI tightens/relaxes consistently.
    final density = UiDensity.fromKey(settings?.uiDensity).visualDensity;
    ThemeData withExtras(ThemeData t) => t.copyWith(
          pageTransitionsTheme: _pageTransitions,
          visualDensity: density,
        );

    final ThemeData theme;
    ThemeData? darkTheme;
    final ThemeMode themeMode;
    switch (mode) {
      case AppThemeMode.system:
        // Let Flutter pick light/dark based on the OS brightness.
        theme = withExtras(AppTheme.light());
        darkTheme = withExtras(AppTheme.dark());
        themeMode = ThemeMode.system;
      case AppThemeMode.light:
        theme = withExtras(AppTheme.light());
        themeMode = ThemeMode.light;
      case AppThemeMode.dark:
        theme = withExtras(AppTheme.dark());
        themeMode = ThemeMode.light;
    }

    return Listener(
      // Reset inactivity timer on any pointer event (tap, scroll, drag).
      onPointerDown: (_) => _onUserActivity(),
      child: MaterialApp.router(
        title: 'SoloKey',
        debugShowCheckedModeBanner: false,
        theme: theme,
        darkTheme: darkTheme,
        themeMode: themeMode,
        locale: locale,
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
        // DIS-9: "reducir movimiento" del sistema (Windows lo lee ReduceMotion).
        themeAnimationStyle:
            ReduceMotion.systemAsks() ? AnimationStyle.noAnimation : null,
        builder: (context, child) =>
            ReduceMotion(child: child ?? const SizedBox.shrink()),
      ),
    );
  }
}
