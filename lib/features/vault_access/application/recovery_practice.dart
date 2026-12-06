import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:injectable/injectable.dart';

import '../../../core/services/recovery_service.dart';

/// PAN-14: cada tres meses, tras desbloquear, se pide escribir el código de
/// recuperación (sin mostrarlo) para comprobar que sigue a mano. Guarda solo
/// la fecha en que toca la próxima práctica (nada del código). El guardia de
/// rutas lee [due] de forma síncrona: se calcula al abrir la bóveda.
@lazySingleton
class RecoveryPractice {
  RecoveryPractice(this._storage, this._recovery);

  final FlutterSecureStorage _storage;
  final RecoveryService _recovery;

  /// Milisegundos desde la época en que toca practicar.
  static const kDueAt = 'recovery_practice_due_at';
  static const every = Duration(days: 90);
  static const snooze = Duration(days: 7);

  bool _due = false;

  /// Toca practicar en esta sesión.
  bool get due => _due;

  /// Tras abrir la bóveda. Sin fecha (bóveda nueva o anterior a PAN-14),
  /// empieza a contar hoy.
  Future<void> load() async {
    _due = false;
    try {
      if (!await _recovery.hasRecoveryCode()) return;
      final ms = int.tryParse(await _storage.read(key: kDueAt) ?? '');
      if (ms == null) {
        await _schedule(every);
        return;
      }
      _due = !DateTime.now().isBefore(DateTime.fromMillisecondsSinceEpoch(ms));
    } catch (_) {
      // Es un recordatorio: si falla, el desbloqueo sigue.
    }
  }

  /// Lo escribió bien, o guardó uno nuevo: la próxima, en tres meses.
  Future<void> done() => _schedule(every);

  /// "Ahora no": se vuelve a pedir en una semana.
  Future<void> later() => _schedule(snooze);

  Future<void> _schedule(Duration after) async {
    _due = false;
    await _storage.write(
      key: kDueAt,
      value: '${DateTime.now().add(after).millisecondsSinceEpoch}',
    );
  }
}
