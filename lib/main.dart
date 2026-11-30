import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hotkey_manager/hotkey_manager.dart';
import 'package:local_notifier/local_notifier.dart';
import 'package:window_manager/window_manager.dart' show OffsetToNative, SizeToNative;
import 'package:windows_single_instance/windows_single_instance.dart';
import 'package:workmanager/workmanager.dart';

import 'app/app.dart';
import 'app/desktop_window.dart';
import 'app/di/injection.dart';
import 'app/di/provider_overrides.dart';
import 'app/di/provider_retry.dart';
import 'core/services/notification_navigation.dart';
import 'core/services/notification_service.dart';
import 'features/autofill/infrastructure/autofill_fetch_service.dart';
import 'features/settings/domain/entities/app_security_settings.dart';
import 'features/settings/domain/repositories/i_settings_repository.dart';
import 'features/sync/infrastructure/sync_service.dart';
import 'router/app_router.dart';

/// WorkManager background entry point (Android). Runs in its own isolate, so it
/// opens a fresh DB handle and notifies without GetIt or the master key.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    // Background isolates don't auto-register plugins; without this the DB
    // (path_provider/sqlite) and notification plugin fail to load.
    DartPluginRegistrant.ensureInitialized();
    await runBackgroundRotationCheck();
    return true;
  });
}

/// Dedicated Dart entry point for the Android autofill flow. Launched by the
/// native `AutofillAuthActivity` in a short-lived headless FlutterEngine AFTER
/// the user passes biometric auth. It exposes the `com.solokey/autofill` channel
/// so the native side can fetch the decrypted credential matches for the caller
/// app. The engine is destroyed by the activity once it has the result.
@pragma('vm:entry-point')
void autofillEntrypoint() {
  WidgetsFlutterBinding.ensureInitialized();
  // Headless isolate: plugins (secure storage, sqlite) need explicit registration.
  DartPluginRegistrant.ensureInitialized();

  // Register the channel handler synchronously to avoid a missing-handler race
  // with the native invoke; DI readiness is awaited inside each call.
  final ready = configureDependencies();
  const channel = MethodChannel('com.solokey/autofill');
  channel.setMethodCallHandler((call) async {
    if (call.method != 'fetchMatches') return const <Map<String, String>>[];
    await ready;
    final args = (call.arguments as Map?) ?? const {};
    return getIt<AutofillFetchService>().fetchMatches(
      package: (args['package'] as String?) ?? '',
      domain: (args['domain'] as String?) ?? '',
    );
  });
}

Future<void> main(List<String> args) async {
  // Capture Flutter framework errors (widget build failures, layout, etc.)
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    // In production: forward to a crash reporter (Sentry, Crashlytics) if
    // opted in. Never print secrets — Zero-Print Policy.
  };

  // Capture Dart async errors not caught by Flutter framework
  PlatformDispatcher.instance.onError = (error, stack) {
    // Silently handled — prevents crash. Same prod forwarding note applies.
    return true;
  };

  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      // Instancia unica (Windows): si ya hay una instancia viva (p.ej. oculta en
      // la bandeja), reenvia los args a la primera, la trae al frente y termina
      // ESTE proceso (exit(0) interno del paquete). Asi reabrir el icono no crea
      // procesos/daemons/tray duplicados. Es no-op fuera de Windows.
      if (!kIsWeb && Platform.isWindows) {
        await WindowsSingleInstance.ensureSingleInstance(
          args,
          'solokey_single_instance',
          onSecondWindow: (_) async => DesktopWindow.bringToFront(),
        );
      }

      await configureDependencies();

      final notifications = getIt<NotificationService>();
      final isDesktop = !kIsWeb &&
          (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

      if (isDesktop) {
        // PLA-12: local_notifier usa appName como AppUserModelID del proceso (pisaba el de main.cpp) y,
        // salvo con ignore, crea Programs\<appName>.lnk sin corregir nunca su destino. Con el mismo
        // id del runner y del instalador, los avisos y la barra de tareas toman el acceso del instalador.
        await localNotifier.setup(
          appName: 'com.angelezequiel.solokey',
          shortcutPolicy: ShortcutPolicy.ignore,
        );
        await hotKeyManager.unregisterAll();

        // Restaura el tamano/posicion de la ultima sesion (persistidos en
        // AppSecuritySettings). Sin valor previo -> tamano por defecto centrado.
        AppSecuritySettings? savedWin;
        try {
          savedWin = await getIt<ISettingsRepository>().getSettings();
        } catch (_) {
          savedWin = null;
        }
        final w = savedWin;
        final window = DesktopWindow.current;
        if (window != null) {
          // window_manager 0.7 (pla-10): API nativa y sincrona. El runner muestra la ventana con el
          // primer frame, salvo con --minimized (autoarranque: queda en la bandeja).
          try {
            window.title = 'SoloKey Secure Vault';
            window.minimumSize = const Size(850, 650).toNative();
            final ww = w?.windowWidth, wh = w?.windowHeight;
            window.setSize(
                (ww != null && wh != null ? Size(ww, wh) : const Size(1080, 780))
                    .toNative(),
                false);
            final wx = w?.windowX, wy = w?.windowY;
            if (wx != null && wy != null) {
              window.position = Offset(wx, wy).toNative();
            } else {
              window.center();
            }
          } catch (_) {
            // best-effort; no debe impedir el arranque.
          }
        }

        // Hotkey global tipo spotlight (Ctrl+Shift+K): trae SoloKey al frente
        // desde cualquier app, sin abrir la ventana manualmente.
        try {
          await hotKeyManager.register(
            HotKey(
              key: PhysicalKeyboardKey.keyK,
              modifiers: [HotKeyModifier.control, HotKeyModifier.shift],
              scope: HotKeyScope.system,
            ),
            keyDownHandler: (_) async => DesktopWindow.bringToFront(),
          );
        } catch (_) {
          // El hotkey es best-effort; no debe impedir el arranque.
        }

        // Quick-Fill (Ctrl+Shift+L): trae SoloKey al frente y abre el overlay
        // de autocompletado rapido para copiar credenciales hacia otra app.
        // Es el equivalente de escritorio al autofill del SO (que no existe
        // fuera de Android). Si la boveda esta bloqueada, el guard del router
        // redirige a /unlock primero.
        try {
          await hotKeyManager.register(
            HotKey(
              key: PhysicalKeyboardKey.keyL,
              modifiers: [HotKeyModifier.control, HotKeyModifier.shift],
              scope: HotKeyScope.system,
            ),
            keyDownHandler: (_) async {
              DesktopWindow.bringToFront();
              rootNavigatorKey.currentContext?.go(AppRoutes.quickFill);
            },
          );
        } catch (_) {
          // best-effort; no debe impedir el arranque.
        }
      }

      // Android: schedule a daily background rotation sweep + foreground setup.
      if (!kIsWeb && Platform.isAndroid) {
        await Workmanager().initialize(callbackDispatcher);
        await Workmanager().registerPeriodicTask(
          'solokey-rotation-check',
          'rotationCheck',
          frequency: const Duration(hours: 24),
          initialDelay: const Duration(hours: 1),
          existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        );
        await notifications.initialize();
      }

      runApp(
        ProviderScope(
          retry: noProviderRetry,
          overrides: buildProviderOverrides(),
          child: const App(),
        ),
      );

      // Desktop tray daemon: periodic in-process rotation sweeps.
      if (isDesktop) {
        notifications.startDesktopDaemon();

        // G1: si ya hay un dispositivo emparejado, deja el servidor de sync
        // escuchando desde el arranque (no solo al abrir la pantalla de
        // Sincronizar). Asi el celular puede reconectarse, sincronizar y aprobar
        // el desbloqueo remoto aunque la boveda este bloqueada.
        unawaited(() async {
          try {
            final sync = getIt<SyncService>();
            if (!sync.isServerRunning && await sync.hasPairingKey()) {
              await sync.startServer();
            }
          } catch (_) {
            // Best-effort: nunca debe impedir el arranque.
          }
        }());
      }
    },
    (error, stack) {
      // Zone-level error handler — last resort safety net.
    },
  );
}
