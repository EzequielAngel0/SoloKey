import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:solokey/core/infrastructure/rust/api/sync.dart' as core;
import 'package:solokey/core/infrastructure/rust/api/vault.dart' as core;
import 'package:web_socket_channel/io.dart';

/// Pares de sync hechos con la API cruda del nucleo, para las pruebas de punta a punta (`sync_v2_test` y la
/// pantalla de Sincronizacion de `vault_e2e_test`, PAN-7).

/// Una boveda de otro equipo en una carpeta temporal, con un registro; se cierra y se borra al terminar la prueba.
Future<core.VaultHandle> peerVault(String id, String title) async {
  final dir = Directory.systemTemp.createTempSync('solokey-e2e-par');
  addTearDown(() => dir.deleteSync(recursive: true));
  final v = (await core.vaultCreate(
    dataDir: dir.path,
    password: utf8.encode('par'),
    // La biblioteca real exige el KDF de la boveda (el barato solo existe en `cargo test`).
    kdf: const core.KdfConfig(memoryKib: 65536, iterations: 3, parallelism: 4),
  ))
      .vault;
  addTearDown(v.close); // corre antes que el borrado de la carpeta (orden inverso)
  await v.put(records: [
    core.VaultRecord(
        id: id,
        kind: 'credential',
        updatedAt: DateTime.now().millisecondsSinceEpoch,
        deleted: false,
        data: jsonEncode({'title': title})),
  ]);
  return v;
}

/// Hasta que [ok] se cumpla (como mucho 10 s): los eventos llegan despues.
Future<void> until(bool Function() ok) async {
  for (var i = 0; i < 100 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

/// Lo que llega por un socket, en orden; null si se cerro.
class Inbox {
  Inbox(Stream<dynamic> stream) {
    stream.listen((m) {
      final w = _waiter;
      if (w != null) {
        _waiter = null;
        w.complete(m);
      } else {
        _queue.add(m);
      }
    }, onDone: () {
      _closed = true;
      _waiter?.complete(null);
      _waiter = null;
    });
  }

  final _queue = <Object?>[];
  Completer<Object?>? _waiter;
  bool _closed = false;

  Future<Object?> next() {
    if (_queue.isNotEmpty) return Future.value(_queue.removeAt(0));
    if (_closed) return Future.value(null);
    _waiter = Completer<Object?>();
    return _waiter!.future.timeout(const Duration(seconds: 15));
  }
}

/// Un celular hecho con la API cruda del nucleo.
class SyncPeer {
  SyncPeer(this.ws) : inbox = Inbox(ws.stream);

  final IOWebSocketChannel ws;
  final Inbox inbox;
  core.SyncInitiator? _initiator;

  static Future<SyncPeer> connect(int port) async {
    final ws = IOWebSocketChannel.connect(Uri.parse('ws://127.0.0.1:$port/ws'));
    await ws.ready;
    return SyncPeer(ws);
  }

  void send(List<Uint8List> frames) => frames.forEach(ws.sink.add);

  void close() => ws.sink.close();

  Future<void> hello(core.SyncIdentity id, String desktopPublic,
      {String? token}) async {
    final start = await core.syncInitiatorStart(
      localSecret: id.secretKey,
      remotePublic: base64Decode(desktopPublic),
      payload: utf8.encode(
          jsonEncode({'id': 'cel-e2e', 'name': 'Celular E2E', 'token': ?token})),
    );
    _initiator = start.initiator;
    ws.sink.add(start.frame);
  }

  Future<core.SyncSession?> handshake(core.SyncIdentity id, String desktopPublic,
      {String? token}) async {
    await hello(id, desktopPublic, token: token);
    final frame = await inbox.next();
    if (frame is! List<int>) return null;
    return (await _initiator!.finish(frame: frame)).session;
  }

  /// El siguiente mensaje de control (ignora lo demas).
  Future<Map<String, dynamic>> control(core.SyncSession session) async {
    while (true) {
      final frame = await inbox.next();
      if (frame == null) throw StateError('socket cerrado');
      final inb = await session.onFrame(frame: frame as List<int>);
      if (inb.control != null) {
        return jsonDecode(utf8.decode(inb.control!)) as Map<String, dynamic>;
      }
    }
  }

  /// Una ronda que arranca el celular, hasta que termina.
  Future<void> round(core.SyncSession session, core.VaultHandle vault) async {
    send(await session.start(vault: vault));
    while (true) {
      final frame = await inbox.next();
      if (frame == null) throw StateError('socket cerrado');
      final inb = await session.onFrame(frame: frame as List<int>);
      if (!inb.syncPending) continue;
      final step = await session.process(vault: vault);
      send(step.frames);
      if (step.roundDone) return;
    }
  }
}

/// Un escritorio hecho con la API cruda del nucleo: acepta un celular con el token y contesta las rondas.
class RawDesktop {
  RawDesktop._(
      this._server, this.identity, this.vault, this.token, this.unlockToken);

  final HttpServer _server;
  final core.SyncIdentity identity;
  final core.VaultHandle vault;
  final String token;

  /// Si no es null, le da este token del desbloqueo por WiFi al celular y
  /// contesta `not_registered` cuando lo usa: una computadora emparejada antes
  /// de SEC-013, que ya no guarda la envoltura.
  final String? unlockToken;
  final roundDone = Completer<void>();

  int get port => _server.port;

  static Future<RawDesktop> start(core.VaultHandle vault,
      {required String token, String? unlockToken}) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final d = RawDesktop._(
        server, await core.syncGenerateIdentity(), vault, token, unlockToken);
    Future<void> control(
            WebSocket ws, core.SyncSession s, Map<String, dynamic> msg) async =>
        (await s.sendControl(msg: utf8.encode(jsonEncode(msg))))
            .forEach(ws.add);
    server.listen((req) async {
      final ws = await WebSocketTransformer.upgrade(req);
      core.SyncSession? session;
      var tail = Future<void>.value();
      ws.listen((m) {
        tail = tail.then((_) async {
          final frame = m as List<int>;
          if (session == null) {
            final r = await core.syncResponderAccept(
                localSecret: d.identity.secretKey, frame: frame);
            final hello = jsonDecode(utf8.decode(await r.payload()))
                as Map<String, dynamic>;
            if (hello['token'] != d.token) {
              await ws.close();
              return;
            }
            final done = await r.respond(
                payload: utf8.encode(
                    jsonEncode({'id': 'pc-crudo', 'name': 'PC cruda'})));
            session = done.session;
            ws.add(done.frame);
            if (d.unlockToken != null) {
              await control(ws, session!,
                  {'op': 'remote_unlock_token', 'duk': d.unlockToken});
            }
            return;
          }
          final inb = await session!.onFrame(frame: frame);
          if (inb.control != null) {
            final msg = jsonDecode(utf8.decode(inb.control!))
                as Map<String, dynamic>;
            if (msg['op'] == 'wifi_unlock') {
              await control(ws, session!, {
                'op': 'wifi_unlock_response',
                'success': false,
                'error': 'not_registered',
              });
            }
          }
          if (!inb.syncPending) return;
          final step = await session!.process(vault: d.vault);
          step.frames.forEach(ws.add);
          if (step.roundDone && !d.roundDone.isCompleted) d.roundDone.complete();
        });
      });
    });
    return d;
  }

  Future<void> close() => _server.close(force: true);
}
