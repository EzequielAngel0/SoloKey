import 'package:flutter_riverpod/legacy.dart';

import '../../../app/di/injection.dart';
import '../domain/i_sync_service.dart';
import '../domain/pairing_payload.dart';

enum PairingStatus { idle, loading, serverReady, connecting, paired, failed }

/// Por que fallo; la pantalla lo pone en palabras (l10n, PAN-7).
enum PairingError { serverFailed, pairingFailed, badQr, peerV1, peerOther, connect }

class PairingState {
  const PairingState({
    required this.status,
    this.payload,
    this.expiresAt,
    this.error,
  });

  final PairingStatus status;
  final PairingPayload? payload;

  /// Hasta cuando sirve el QR (un uso, [kPairingTokenLife]).
  final DateTime? expiresAt;
  final PairingError? error;

  factory PairingState.idle() => const PairingState(status: PairingStatus.idle);
}

class PairingNotifier extends StateNotifier<PairingState> {
  PairingNotifier() : super(PairingState.idle()) {
    final sync = getIt<ISyncService>();
    // Escritorio: un celular uso el QR (ya no sirve para otro).
    sync.serverEvents.listen((event) {
      if (event == 'paired') {
        state = const PairingState(status: PairingStatus.paired);
      }
    });
    // Celular: solo cuenta lo que pasa mientras se vincula.
    sync.clientEvents.listen((event) {
      if (state.status != PairingStatus.connecting) return;
      if (event == 'paired') {
        state = const PairingState(status: PairingStatus.paired);
      } else if (event == 'pairing_failed') {
        _fail(PairingError.pairingFailed);
      } else if (event.startsWith('error:')) {
        final code = event.substring('error:'.length).trim();
        _fail(switch (code) {
          kPeerV1Error => PairingError.peerV1,
          kPeerOtherError => PairingError.peerOther,
          _ => PairingError.connect,
        });
      }
    });
  }

  void _fail(PairingError e) =>
      state = PairingState(status: PairingStatus.failed, error: e);

  /// Escritorio: abre el servidor y saca un QR nuevo (el anterior deja de servir).
  Future<void> startDesktopServer() async {
    state = const PairingState(status: PairingStatus.loading);
    try {
      final payload = await getIt<ISyncService>().startServer();
      state = PairingState(
        status: PairingStatus.serverReady,
        payload: payload,
        expiresAt: DateTime.now().add(kPairingTokenLife),
      );
    } catch (_) {
      _fail(PairingError.serverFailed);
    }
  }

  Future<void> stopDesktopServer() async {
    await getIt<ISyncService>().stopServer();
    state = PairingState.idle();
  }

  /// Celular: vincula con el QR escaneado.
  Future<void> pairWithPc(String qrData) async {
    final PairingPayload payload;
    try {
      payload = PairingPayload.fromQrString(qrData);
    } on PeerVersionException catch (e) {
      // QR de otra version (la v1 no trae `v`): una v1 y una v2 no se mezclan.
      return _fail(e.isV1 ? PairingError.peerV1 : PairingError.peerOther);
    } catch (_) {
      return _fail(PairingError.badQr);
    }
    state = const PairingState(status: PairingStatus.connecting);
    try {
      final ok = await getIt<ISyncService>().pairWithDesktop(payload);
      if (state.status != PairingStatus.connecting) return;
      if (ok) {
        state = const PairingState(status: PairingStatus.paired);
      } else {
        _fail(PairingError.connect);
      }
    } catch (_) {
      if (state.status == PairingStatus.connecting) _fail(PairingError.connect);
    }
  }

  void reset() => state = PairingState.idle();
}

final pairingNotifierProvider =
    StateNotifierProvider<PairingNotifier, PairingState>(
        (ref) => PairingNotifier());
