import 'connected_device.dart';
import 'pairing_payload.dart';
import 'sync_events_source.dart';

/// UI-facing contract of the sync engine. `SyncService` (the concrete
/// `@lazySingleton`) implements it; the DI layer also registers the same
/// instance under this interface so the pairing UI resolves it via
/// `getIt<ISyncService>()`.
///
/// Extracting it is a TEST SEAM only — it does not change the P2P E2EE protocol
/// or the pairing behavior. It lets a test inject a fake instead of the real
/// socket/mDNS/crypto stack that the concrete class carries.
///
/// Extends [SyncEventsSource] (the narrow read-only view the Riverpod status
/// layer already consumes) and adds the imperative members the pairing screen
/// and notifier drive.
abstract interface class ISyncService implements SyncEventsSource {
  // ── Desktop server ────────────────────────────────────────────────────────
  Future<PairingPayload> startServer();
  Future<void> stopServer();

  /// Snapshot of the mobile devices currently connected to the desktop server.
  List<ConnectedDevice> get connectedDevices;

  /// Asks every connected phone to approve unlocking this desktop. Returns how
  /// many phones the request reached.
  Future<int> requestApproval();

  /// Desktop-initiated sync: asks every connected phone to start a delta-sync
  /// round NOW (the delta is bidirectional, so one round brings both vaults to
  /// parity). Returns how many phones the request reached.
  Future<int> requestSyncFromDevices();

  // ── Mobile client ─────────────────────────────────────────────────────────
  Future<bool> pairWithDesktop(PairingPayload payload);
  Future<bool> requestSync();

  /// True once this phone has resume data (endpoint + K_sync) to reconnect.
  Future<bool> canResume();

  /// Reconnects to the paired desktop without re-scanning the QR. Returns true
  /// when the link is up.
  Future<bool> resumeWithDesktop({String? ip, int? port});

  /// True if this phone holds a WiFi-unlock token (DUK) for the paired desktop.
  Future<bool> hasRemoteUnlockToken();

  /// Sends a remote-unlock request (the stored DUK) over the E2EE channel.
  Future<bool> sendRemoteUnlockRequest();

  // ── Shared pairing state ──────────────────────────────────────────────────
  /// Whether this device has paired before (mobile K_sync or desktop devices).
  Future<bool> hasPairingKey();

  /// El equipo al que este se unio escaneando su QR (computadora o, con PAN-19, otro celular), o null.
  Future<({String name, bool computer})?> joinedHost();

  /// Este equipo tiene equipos vinculados que escanearon SU QR (hace de anfitrion).
  Future<bool> hasHostedPeers();

  /// True si quedo un emparejamiento de la v1 y ninguno de la v2: hay que volver a vincular (PAN-7).
  Future<bool> hasV1Pairing();

  /// Removes all pairing state, effectively "un-pairing" the devices.
  Future<void> removePairingKey();
}
