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
import 'desktop_window.dart';
import 'di/injection.dart';
import 'develop_build.dart';

class App extends ConsumerStatefulWidget {
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> {
  late final AppLifecycleObserver _observer;
  Timer? _trayLockTimer;
  Timer? _saveBoundsTimer;
  StreamSubscription<String>? _approvalSub;
  ListenerId? _windowListener;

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
      // La X esconde en la bandeja; solo 'Salir' del menu cierra (window_manager 0.7, pla-10).
      DesktopWindow.preventClose(_startTrayLockTimer);
      _windowListener = DesktopWindow.current?.addListener(_onWindowEvent);
      _initSystemTray();
    }
  }

  @override
  void dispose() {
    _cancelTrayLockTimer();
    _saveBoundsTimer?.cancel();
    _approvalSub?.cancel();
    if (!kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
      final id = _windowListener;
      if (id != null) DesktopWindow.current?.removeListener(id);
      _trayIcon?.dispose();
      for (final r in _trayMenuRefs) {
        if (r is Menu) r.dispose();
        if (r is MenuItem) r.dispose();
      }
    }
    _observer.dispose();
    super.dispose();
  }

  /// Language the tray context menu was last built for, so we only rebuild it
  /// when the app language actually changes.
  String? _trayMenuLang;

  // tray_manager 0.9 (pla-10): API nativa. Hay que guardar el icono: si el objeto se recolecta,
  // el icono desaparece de la bandeja.
  TrayIcon? _trayIcon;
  // El menu y sus entradas tambien: su NativeFinalizer libera el objeto nativo al recolectarse.
  List<Object> _trayMenuRefs = const [];

  void _initSystemTray() {
    try {
      final icon = TrayIcon.create();
      if (icon == null) return;
      // Windows tray needs a small multi-res .ico; the large PNG fails to
      // render in the 16×16 notification area. Other platforms use the PNG.
      icon.icon = ImageAsset.fromAsset(
        Platform.isWindows ? 'assets/logo/SoloKey.ico' : 'assets/logo/SoloKey.png',
      );
      icon.setContextMenuTrigger(ContextMenuTrigger.rightClicked);
      icon.addListener((event) {
        if (event is TrayIconClickedEvent) _trayShow();
      });
      icon.setVisible(true);
      _trayIcon = icon;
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

  void _setTrayMenu(AppLocalizations l10n) {
    final icon = _trayIcon;
    if (icon == null) return;
    try {
      final menu = Menu.create();
      if (menu == null) return;
      final refs = <Object>[menu];
      void add(String label, void Function() onClick) {
        final item = MenuItem.createWithLabelAndType(label, MenuItemType.normal);
        item?.addListener((event) {
          if (event is MenuItemClickedEvent) onClick();
        });
        menu.addItem(item);
        if (item != null) refs.add(item);
      }

      add(l10n.trayShowVault, _trayShow);
      add(l10n.desktopNewCredentialTooltip, _trayNewCredential);
      add(l10n.navSync, _traySync);
      menu.addSeparator();
      add(l10n.homeLockTooltip, () => ref.read(vaultNotifierProvider.notifier).lock());
      menu.addSeparator();
      add(l10n.trayExit, DesktopWindow.quit);
      icon.setContextMenu(menu);
      _trayMenuRefs = refs;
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

  void _onWindowEvent(WindowEvent event) {
    switch (event) {
      case WindowMinimizedEvent():
        _startTrayLockTimer();
      case WindowRestoredEvent() || WindowFocusedEvent():
        _cancelTrayLockTimer();
      case WindowResizedEvent() || WindowMovedEvent():
        _scheduleSaveBounds();
      default:
        break;
    }
  }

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
      final window = DesktopWindow.current;
      if (window == null || !window.isVisible) return;
      if (window.isMinimized || window.isMaximized) return;
      final bounds = window.bounds.toRect();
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

  void _trayShow() {
    DesktopWindow.bringToFront();
    _cancelTrayLockTimer();
  }

  // Trae la ventana al frente y abre el formulario de nueva credencial en la
  // pestana Boveda. Si esta bloqueada, el guard del router redirige a /unlock y
  // el modo create queda listo tras desbloquear.
  void _trayNewCredential() {
    _trayShow();
    ref.read(desktopSelectedNavigationProvider.notifier).state = 0;
    ref.read(desktopSelectedCredentialIdProvider.notifier).state = null;
    ref.read(desktopRightPaneModeProvider.notifier).state = RightPaneMode.create;
  }

  void _traySync() {
    _trayShow();
    ref.read(desktopSelectedNavigationProvider.notifier).state = 5;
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

    // DIS-19: each theme has a high-contrast twin; MaterialApp picks it only
    // when the OS asks (MediaQuery.highContrast).
    final ThemeData theme;
    final ThemeData highContrastTheme;
    ThemeData? darkTheme;
    ThemeData? highContrastDarkTheme;
    final ThemeMode themeMode;
    switch (mode) {
      case AppThemeMode.system:
        // Let Flutter pick light/dark based on the OS brightness.
        theme = withExtras(AppTheme.light());
        highContrastTheme = withExtras(AppTheme.light(highContrast: true));
        darkTheme = withExtras(AppTheme.dark());
        highContrastDarkTheme = withExtras(AppTheme.dark(highContrast: true));
        themeMode = ThemeMode.system;
      case AppThemeMode.light:
        theme = withExtras(AppTheme.light());
        highContrastTheme = withExtras(AppTheme.light(highContrast: true));
        themeMode = ThemeMode.light;
      case AppThemeMode.dark:
        theme = withExtras(AppTheme.dark());
        highContrastTheme = withExtras(AppTheme.dark(highContrast: true));
        themeMode = ThemeMode.light;
    }

    return Listener(
      // Reset inactivity timer on any pointer event (tap, scroll, drag).
      onPointerDown: (_) => _onUserActivity(),
      child: MaterialApp.router(
        title: kAppName,
        debugShowCheckedModeBanner: false,
        theme: theme,
        darkTheme: darkTheme,
        highContrastTheme: highContrastTheme,
        highContrastDarkTheme: highContrastDarkTheme,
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
