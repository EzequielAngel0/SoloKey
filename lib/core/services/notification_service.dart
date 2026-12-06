import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:injectable/injectable.dart';
import 'package:path/path.dart' as p;

import '../../app/desktop_window.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/load_app_l10n.dart';
import '../infrastructure/vault/data_location.dart';
import 'notification_navigation.dart';
import 'rotation_schedule.dart';
import '../../app/develop_build.dart';

// ── Notification copy & channel constants ─────────────────────────────────────

const String _kChannelId = 'rotation_reminders';

/// Textos de los avisos sin BuildContext: el idioma de Ajustes manda (PLA-17: el aviso salía en el de Windows).
Future<AppLocalizations> _loadNotifL10n() => loadAppL10n();

bool get _isDesktop =>
    !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);
bool get _isMobile => !kIsWeb && (Platform.isAndroid || Platform.isIOS);
bool get _isWindows => !kIsWeb && Platform.isWindows;

// PLA-17: avisos de Windows con flutter_local_notifications (antes local_notifier, que fijaba el AUMID con
// su appName y creaba un acceso directo que nunca corregia, PLA-12). El AUMID es el del runner (main.cpp) y
// el del acceso del instalador. El GUID es el activador COM del toque: fijo, porque va al registro
// (HKCU\Software\Classes\AppUserModelId\<aumid>, CustomActivator) y el desinstalador lo borra. El
// instalador registra ademas el .exe como servidor de ese activador (CLSID\{guid}\LocalServer32): tocar un
// aviso con la app cerrada la abre.
// Con datos aislados (E2E, nunca en release) van otro AUMID y otro GUID: el plugin reescribe su registro en
// cada arranque y una prueba no debe dejar el de la app instalada apuntando al icono de un build de prueba.
// "SoloKey develop" (PLA-19) lleva los suyos, los mismos que main.cpp e windows/installer/SoloKey.iss con /DDevelop.
String get _kWindowsAumid => isIsolatedDataDir
    ? 'com.angelezequiel.solokey.e2e'
    : kDevelopBuild
        ? 'com.angelezequiel.solokey.develop'
        : 'com.angelezequiel.solokey';
String get _kWindowsActivatorGuid => isIsolatedDataDir
    ? 'c0a1e2e5-7d3b-4c8e-9f21-5b6a0d4e2e2e'
    : kDevelopBuild
        ? '7eab4bfc-b0ce-486b-8a1e-33e7aabef124'
        : '83b37c09-441c-4fac-a098-7efee4487cb0';

/// Icono del aviso en Windows: el logo que va en los assets, junto al .exe.
String? _windowsIconPath() {
  final icon = p.join(
    File(Platform.resolvedExecutable).parent.path,
    'data',
    'flutter_assets',
    'assets',
    'logo',
    'solokey_icon.png',
  );
  return File(icon).existsSync() ? icon : null;
}

/// Creates/updates the Android channel so [Importance.high] is honoured.
Future<void> _ensureAndroidChannel(
  FlutterLocalNotificationsPlugin plugin,
  AppLocalizations l10n,
) async {
  final android = plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();
  await android?.createNotificationChannel(
    AndroidNotificationChannel(
      _kChannelId,
      l10n.notifRotationChannelName,
      description: l10n.notifRotationChannelDesc,
      importance: Importance.high,
    ),
  );
}

/// Pushes a single mobile rotation notification. Shared by foreground and the
/// background isolate. Payload carries the credential id for deep-linking.
// Action ids for the rotation notification buttons.
const String _kActionChangePassword = 'change_password';
const String _kActionSnooze3d = 'snooze_3d';
const Duration _kSnoozeDuration = Duration(days: 3);

// Aviso de rotacion agrupado (NUC-2): id fijo; el payload son los ids de las credenciales, separados por coma.
const int _kRotationNotificationId = 990003;

// Login-approval notification (M3): fixed id + payload sentinel.
const int _kApprovalNotificationId = 990001;
const String _kApprovalPayload = '__approve_login__';

// "N changes synced" notification: fixed id + payload sentinel. Tapping it opens
// the Sync screen, whose summary card shows what changed.
const int _kSyncNotificationId = 990002;
const String _kSyncPayload = '__synced__';

// ── Tap routing (pure, shared by foreground tap and cold start) ───────────────

enum NotificationTapKind { none, openSync, snooze, openCredential, openApp }

/// Pure routing decision for a notification tap: sentinel payloads open the
/// Sync screen, the snooze action mutes a rotation reminder, anything else
/// deep-links to the credential in [payload]. Extracted from the plugin
/// callbacks so it is unit-testable (test/core/notification_tap_test.dart).
/// The snooze action only exists on rotation notifications, whose payload is
/// always a credential id — never one of the Sync sentinels.
({NotificationTapKind kind, String? credentialId}) decideNotificationTap({
  String? payload,
  String? actionId,
}) {
  if (payload == null) {
    return (kind: NotificationTapKind.none, credentialId: null);
  }
  if (payload == _kApprovalPayload || payload == _kSyncPayload) {
    return (kind: NotificationTapKind.openSync, credentialId: null);
  }
  if (actionId == _kActionSnooze3d) {
    return (kind: NotificationTapKind.snooze, credentialId: payload);
  }
  // Varias credenciales en un aviso: abrir la app (cuales son se ve dentro, tras desbloquear).
  if (payload.contains(',')) {
    return (kind: NotificationTapKind.openApp, credentialId: null);
  }
  return (kind: NotificationTapKind.openCredential, credentialId: payload);
}

Future<void> _showMobileRotation(
  FlutterLocalNotificationsPlugin plugin,
  List<DueRotation> due,
  AppLocalizations l10n,
) async {
  final details = NotificationDetails(
    android: AndroidNotificationDetails(
      _kChannelId,
      l10n.notifRotationChannelName,
      channelDescription: l10n.notifRotationChannelDesc,
      importance: Importance.high,
      priority: Priority.high,
      actions: <AndroidNotificationAction>[
        AndroidNotificationAction(
          _kActionChangePassword,
          l10n.notifActionChangePassword,
          showsUserInterface: true,
        ),
        AndroidNotificationAction(_kActionSnooze3d, l10n.notifActionSnooze3d),
      ],
    ),
    iOS: const DarwinNotificationDetails(),
  );
  await plugin.show(
    id: _kRotationNotificationId,
    title: l10n.notifRotationTitle,
    body: l10n.notifRotationBodyCount(due.length),
    notificationDetails: details,
    payload: due.map((d) => d.id).join(','),
  );
}

/// Pospone 3 dias los avisos de las credenciales del [payload].
Future<void> _snooze(String payload) async {
  final until = DateTime.now().add(_kSnoozeDuration).millisecondsSinceEpoch;
  markRotationPrompted(await rotationFile(), payload.split(','), until);
}

/// Handles a notification ACTION tapped while the app is in the background or
/// terminated (runs in its own isolate). Opens a fresh DB handle for the snooze.
/// `change_password` from a closed app launches the app; the cold-start path in
/// [NotificationService.initialize] then deep-links to the credential.
@pragma('vm:entry-point')
Future<void> notificationActionBackground(NotificationResponse response) async {
  if (response.actionId == _kActionSnooze3d && response.payload != null) {
    try {
      await _snooze(response.payload!);
    } catch (_) {
      // Silent — background work must not throw.
    }
  }
}

/// Top-level routine run by `rotationEntrypoint` (RotacionWorker, PLA-21; no
/// GetIt, no master key). Opens its own DB handle, notifies, then closes it.
@pragma('vm:entry-point')
Future<void> runBackgroundRotationCheck() async {
  try {
    final file = await rotationFile();
    final due = findDueRotations(file);
    if (due.isEmpty) return;

    final plugin = FlutterLocalNotificationsPlugin();
    const init = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await plugin.initialize(settings: init);
    final l10n = await _loadNotifL10n();
    await _ensureAndroidChannel(plugin, l10n);
    await _showMobileRotation(plugin, due, l10n);
    markRotationPrompted(
      file,
      due.map((d) => d.id),
      DateTime.now().millisecondsSinceEpoch,
    );
  } catch (_) {
    // Background work must never throw — failures stay silent by design.
  }
}

// ── Foreground service (DI singleton) ─────────────────────────────────────────

/// Coordinates native rotation reminders in the foreground:
/// `flutter_local_notifications` on Android and Windows (PLA-17).
/// On desktop it also runs a periodic in-process daemon while the app sits in
/// the system tray.
@lazySingleton
class NotificationService {
  NotificationService(this._rotation);

  final RotationSchedule _rotation;
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  Timer? _desktopTimer;

  Future<void> initialize() async {
    if (_initialized) return;
    try {
      if (_isMobile) {
        const init = InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(),
        );
        await _plugin.initialize(
          settings: init,
          onDidReceiveNotificationResponse: _onMobileTap,
          onDidReceiveBackgroundNotificationResponse:
              notificationActionBackground,
        );
        await _ensureAndroidChannel(_plugin, await _loadNotifL10n());

        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        // Con datos de prueba aislados (nunca en release) no se pide: el dialogo
        // del sistema tapa la app y la E2E se queda esperando.
        if (!isIsolatedDataDir) await android?.requestNotificationsPermission();

        final ios = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        await ios?.requestPermissions(alert: true, badge: true, sound: true);

        // Handle a cold start triggered by tapping a notification (or action).
        final launch = await _plugin.getNotificationAppLaunchDetails();
        final resp = launch?.notificationResponse;
        final payload = resp?.payload;
        if ((launch?.didNotificationLaunchApp ?? false) && payload != null) {
          final action = decideNotificationTap(
            payload: payload,
            actionId: resp!.actionId,
          );
          switch (action.kind) {
            case NotificationTapKind.snooze:
              await _snooze(payload);
            case NotificationTapKind.openSync:
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => NotificationNavigation.openSync(),
              );
            case NotificationTapKind.openCredential:
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => NotificationNavigation.openCredential(payload),
              );
            case NotificationTapKind.openApp:
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => NotificationNavigation.openRotation(),
              );
            case NotificationTapKind.none:
              break;
          }
        }
      }
      if (_isWindows) {
        await _plugin.initialize(
          settings: InitializationSettings(
            windows: WindowsInitializationSettings(
              appName: kAppName,
              appUserModelId: _kWindowsAumid,
              guid: _kWindowsActivatorGuid,
              iconPath: _windowsIconPath(),
            ),
          ),
          onDidReceiveNotificationResponse: _onDesktopTap,
        );
      }
      _initialized = true;
    } catch (_) {
      // Never let notification setup crash the app.
    }
  }

  /// Shows a local notification asking the user to approve a desktop login (M3).
  /// No FCM: only delivered while the phone app is running/connected. Tapping it
  /// opens the Sync screen where the user approves (biometric + DUK send).
  Future<void> showLoginApprovalRequest({String desktopName = ''}) async {
    await initialize();
    if (!_isMobile) return;
    final l10n = await _loadNotifL10n();
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _kChannelId,
        l10n.notifRotationChannelName,
        channelDescription: l10n.notifRotationChannelDesc,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: const DarwinNotificationDetails(),
    );
    await _plugin.show(
      id: _kApprovalNotificationId,
      title: l10n.notifApprovalTitle,
      body: desktopName.isEmpty
          ? l10n.notifApprovalBody
          : l10n.notifApprovalBodyNamed(desktopName),
      notificationDetails: details,
      payload: _kApprovalPayload,
    );
  }

  /// Fires a local "N changes synced" banner after a delta lands on THIS device.
  /// [count] is the number of vault items applied locally; no-op when <= 0.
  /// Tapping opens the Sync screen (its summary card shows what changed).
  Future<void> showSyncCompleted(int count) async {
    if (count <= 0) return;
    await initialize();
    final l10n = await _loadNotifL10n();
    if (_isWindows) {
      await _plugin.show(
        id: _kSyncNotificationId,
        title: l10n.notifSyncTitle,
        body: l10n.notifSyncBody(count),
        payload: _kSyncPayload,
      );
    } else if (_isMobile) {
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          _kChannelId,
          l10n.notifRotationChannelName,
          channelDescription: l10n.notifRotationChannelDesc,
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
        iOS: const DarwinNotificationDetails(),
      );
      await _plugin.show(
        id: _kSyncNotificationId,
        title: l10n.notifSyncTitle,
        body: l10n.notifSyncBody(count),
        notificationDetails: details,
        payload: _kSyncPayload,
      );
    }
  }

  /// Lee la agenda de rotacion y, si hay vencidas, lanza UN aviso agrupado sin nombres (NUC-2).
  Future<void> checkAndNotify() async {
    await initialize();
    try {
      final due = await _rotation.due();
      if (due.isEmpty) return;

      final l10n = await _loadNotifL10n();
      if (_isWindows) {
        await _plugin.show(
          id: _kRotationNotificationId,
          title: l10n.notifRotationTitle,
          body: l10n.notifRotationBodyCount(due.length),
          payload: due.map((d) => d.id).join(','),
        );
      } else if (_isMobile) {
        await _showMobileRotation(_plugin, due, l10n);
      }
      await _rotation.markPrompted(
        due.map((d) => d.id),
        DateTime.now().millisecondsSinceEpoch,
      );
    } catch (_) {
      // Best-effort.
    }
  }

  /// Starts the desktop tray daemon: an immediate check plus a recurring sweep
  /// every 6 hours while the app stays resident. No-op off desktop.
  void startDesktopDaemon() {
    if (!_isDesktop) return;
    unawaited(checkAndNotify());
    _desktopTimer?.cancel();
    _desktopTimer = Timer.periodic(
      const Duration(hours: 6),
      (_) => checkAndNotify(),
    );
  }

  /// Toque en un aviso de Windows: trae la ventana (puede estar en la bandeja) y navega como en el celular.
  void _onDesktopTap(NotificationResponse response) {
    DesktopWindow.bringToFront();
    _onMobileTap(response);
  }

  void _onMobileTap(NotificationResponse response) {
    final action = decideNotificationTap(
      payload: response.payload,
      actionId: response.actionId,
    );
    switch (action.kind) {
      case NotificationTapKind.none:
        return;
      case NotificationTapKind.openApp:
        // Varias por cambiar: Seguridad filtrada, tras desbloquear (PAN-6).
        NotificationNavigation.openRotation();
      case NotificationTapKind.openSync:
        // Aprobacion de login (M3) o "N cambios sincronizados".
        NotificationNavigation.openSync();
      case NotificationTapKind.snooze:
        // Posponer 3 dias: empuja el ultimo aviso al futuro en la agenda.
        unawaited(_snooze(action.credentialId!));
        unawaited(_plugin.cancel(id: _kRotationNotificationId));
      case NotificationTapKind.openCredential:
        // Toque normal o [Cambiar contraseña] → abre el detalle de la credencial.
        NotificationNavigation.openCredential(action.credentialId!);
    }
  }

  @disposeMethod
  void dispose() {
    _desktopTimer?.cancel();
    _desktopTimer = null;
  }
}
