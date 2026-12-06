import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:solokey/app/di/injection.dart';
import 'package:solokey/core/infrastructure/rust/api/sync.dart' as core;
import 'package:solokey/core/infrastructure/security/session_manager.dart';
import 'package:solokey/core/infrastructure/vault/vault_store.dart';
import 'package:solokey/features/sync/domain/pairing_payload.dart';
import 'package:solokey/features/sync/infrastructure/sync_service.dart';
import 'package:solokey/features/vault_access/application/setup_vault_use_case.dart';

import 'support/e2e_helpers.dart';
import 'support/sync_peers.dart';

/// Sync v2 (NUC-3) de punta a punta: el [SyncService] de la app (DLL o `.so` real, WebSocket real en loopback)
/// contra un par hecho con la API cruda del nucleo y una segunda boveda en una carpeta temporal.
///
/// - Escritorio: el par hace de celular. El QR con el token empareja una vez; con otro token o reusado, no; reconecta sin QR
///   con la llave fijada; la ronda cruza registros en los dos sentidos; control (pedir sync, aprobacion, desbloqueo
///   por WiFi con la clave de la boveda); un celular con la v1 recibe el aviso.
/// - Celular: el par hace de escritorio. Empareja con el QR, sincroniza y avisa si el escritorio tiene la v1.
///
/// Borra la carpeta aislada: corre solo con `E2E_ALLOW_WIPE=1` y `SOLOKEY_DATA_DIR`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const master = 'Maestra de prueba sync v2';

  Future<void> freshVault() async {
    // Cerrar antes de borrar: en Windows un archivo abierto no se borra.
    if (!getIt.isRegistered<SyncService>()) await configureDependencies();
    final session = getIt<SessionManager>();
    if (session.hasActiveKey) session.lock();
    await resetVault();
    await getIt<SetupVaultUseCase>().execute(master);
  }

  testWidgets('escritorio: empareja con el QR, sincroniza, control y reconexion',
      (tester) async {
    await freshVault();
    final store = getIt<VaultStore>();
    await store.put(RecordKind.credential, {
      'd1': {'title': 'Del escritorio'}
    });
    final sync = getIt<SyncService>();
    final events = <String>[];
    final sub = sync.serverEvents.listen(events.add);
    addTearDown(sub.cancel);
    final qr = await sync.startServer();
    addTearDown(sync.stopServer);
    // PLA-13: un celular de anfitrion mantiene el Wi-Fi y la pantalla mientras sirve.
    const host = MethodChannel('com.solokey/sync_host');
    if (Platform.isAndroid) {
      expect(await host.invokeMapMethod<String, bool>('state'),
          {'wifi': true, 'screen': true});
    }
    final phoneVault = await peerVault('p1', 'Del celular');
    final phoneId = await core.syncGenerateIdentity();

    // Token equivocado: el escritorio corta sin contestar.
    final bad = await SyncPeer.connect(qr.port);
    await bad.hello(phoneId, qr.desktopPublicKey, token: 'malo');
    expect(await bad.inbox.next(), isNull);

    // Con el token del QR: empareja.
    final phone = await SyncPeer.connect(qr.port);
    final session = await phone.handshake(phoneId, qr.desktopPublicKey,
        token: qr.pairingToken);
    expect(session, isNotNull);
    await until(() => events.contains('paired')); // los eventos llegan despues
    expect(events, containsAll(['pairing_token_used', 'paired']));

    // El escritorio le da el token del desbloqueo por WiFi; un celular anfitrion no (PAN-19: solo se desbloquea
    // a distancia una computadora).
    final computadora = !Platform.isAndroid;
    Map<String, dynamic>? unlockToken;
    if (computadora) {
      unlockToken = await phone.control(session!);
      expect(unlockToken['op'], 'remote_unlock_token');
      expect((unlockToken['duk'] as String).isNotEmpty, isTrue);
    }

    // Ronda que arranca el celular: cada lado recibe lo del otro.
    await phone.round(session!, phoneVault);
    expect(await phoneVault.get_(id: 'd1'), isNotNull);
    expect((await store.get(RecordKind.credential, 'p1'))?['title'],
        'Del celular');
    // El escritorio manda su ultima trama antes de anotar el resumen.
    await until(() => sync.lastSummary != null);
    expect(sync.lastSummary?.changes.map((c) => c.name), ['Del celular']);

    // Pedir sync y aprobacion desde el escritorio.
    await sync.requestSyncFromDevices();
    expect((await phone.control(session))['op'], 'sync_request');
    await sync.requestApproval();
    expect((await phone.control(session))['op'], 'approval_request');

    // Desbloqueo por WiFi (SEC-013): con la boveda bloqueada, el nucleo del escritorio la abre con el DUK; la
    // clave no pasa por Dart y el evento no lleva nada. Un DUK equivocado no abre. Un celular anfitrion no guardo
    // ninguna envoltura: contesta que no y no abre.
    getIt<SessionManager>().lock();
    Future<Map<String, dynamic>> wifiUnlock(String duk) async {
      phone.send(await session.sendControl(
          msg: utf8.encode(jsonEncode({'op': 'wifi_unlock', 'duk': duk}))));
      return phone.control(session);
    }

    if (computadora) {
      final otro = base64Encode(List<int>.filled(32, 7));
      expect((await wifiUnlock(otro))['success'], isFalse);
      expect(getIt<SessionManager>().hasActiveKey, isFalse);
      expect(await wifiUnlock(unlockToken!['duk'] as String),
          {'op': 'wifi_unlock_response', 'success': true});
      await until(() => events.contains('remote_unlocked'));
      expect(getIt<SessionManager>().hasActiveKey, isTrue);
      expect((await store.get(RecordKind.credential, 'p1'))?['title'],
          'Del celular');
      expect(events.where((e) => e.contains('key')), isEmpty);
    } else {
      expect(await wifiUnlock('AAAA'), {
        'op': 'wifi_unlock_response',
        'success': false,
        'error': 'not_registered',
      });
      expect(getIt<SessionManager>().hasActiveKey, isFalse);
      expect(events, isNot(contains('remote_unlocked')));
    }
    phone.close();

    // Reconexion sin QR: la llave ya esta fijada.
    events.clear();
    final again = await SyncPeer.connect(qr.port);
    expect(await again.handshake(phoneId, qr.desktopPublicKey), isNotNull);
    await until(() => events.contains('client_resumed'));
    expect(events, contains('client_resumed'));
    again.close();

    // Otra identidad con el mismo QR: no, el token es de un solo uso.
    final stranger = await SyncPeer.connect(qr.port);
    await stranger.hello(
        await core.syncGenerateIdentity(), qr.desktopPublicKey,
        token: qr.pairingToken);
    expect(await stranger.inbox.next(), isNull);

    // Un celular con la v1 (JSON en texto) recibe el aviso en su formato.
    final v1 = await SyncPeer.connect(qr.port);
    v1.ws.sink.add(jsonEncode({'type': 'ecdh_exchange'}));
    final v1Reply =
        jsonDecode(await v1.inbox.next() as String) as Map<String, dynamic>;
    expect(v1Reply, {'type': 'error', 'message': peerV2Reply()});
    await until(() => events.contains('error: $kPeerV1Error'));
    expect(events, contains('error: $kPeerV1Error'));

    // Al cerrar el servidor, Android suelta los dos.
    await sync.stopServer();
    if (Platform.isAndroid) {
      expect(await host.invokeMapMethod<String, bool>('state'),
          {'wifi': false, 'screen': false});
    }
  }, skip: !e2eCanWipe);

  testWidgets('celular: empareja con un escritorio, sincroniza y avisa de la v1',
      (tester) async {
    await freshVault();
    final store = getIt<VaultStore>();
    await store.put(RecordKind.credential, {
      'm1': {'title': 'Del celular de la app'}
    });
    final sync = getIt<SyncService>();
    final events = <String>[];
    final sub = sync.clientEvents.listen(events.add);
    addTearDown(sub.cancel);

    // El QR de la v1 no trae version: aviso, sin conectar.
    expect(
        () => PairingPayload.fromQrString(jsonEncode({
              'ip': '127.0.0.1',
              'port': 1,
              'pairing_token': 'x',
              'desktop_public_key': 'x',
            })),
        throwsA(isA<PeerVersionException>()
            .having((e) => e.isV1, 'isV1', isTrue)));

    // Un escritorio hecho con la API cruda.
    final deskVault = await peerVault('w1', 'Del escritorio crudo');
    final desk = await RawDesktop.start(deskVault, token: 'token-qr');
    addTearDown(desk.close);

    final ok = await sync.pairWithDesktop(PairingPayload(
      ip: '127.0.0.1',
      port: desk.port,
      pairingToken: 'token-qr',
      desktopPublicKey: base64Encode(desk.identity.publicKey),
    ));
    expect(ok, isTrue);
    await until(() => events.contains('paired'));
    expect(events, contains('paired'));

    expect(await sync.requestSync(), isTrue);
    await desk.roundDone.future.timeout(const Duration(seconds: 20));
    await until(() => events.any((e) => e.startsWith('sync_completed:')));
    expect(events.firstWhere((e) => e.startsWith('sync_completed:')),
        'sync_completed:creds=1,folders=0,files=0');
    expect((await store.get(RecordKind.credential, 'w1'))?['title'],
        'Del escritorio crudo');
    expect(await deskVault.get_(id: 'm1'), isNotNull);
    sync.stopAutoReconnect();

    // Un escritorio con la v1 contesta JSON en texto: aviso.
    final old = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => old.close(force: true));
    old.listen((req) async {
      final ws = await WebSocketTransformer.upgrade(req);
      ws.listen((_) => ws.add(jsonEncode({'type': 'error', 'message': 'x'})));
    });
    events.clear();
    expect(
        await sync.pairWithDesktop(PairingPayload(
          ip: '127.0.0.1',
          port: old.port,
          pairingToken: 't',
          desktopPublicKey: base64Encode(desk.identity.publicKey),
        )),
        isFalse);
    await until(() => events.contains('error: $kPeerV1Error'));
    expect(events, contains('error: $kPeerV1Error'));
  }, skip: !e2eCanWipe);
}
