import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../app/di/injection.dart';
import '../../../core/infrastructure/vault/vault_store.dart';

/// SEC-016: la migración deja la v1 tal como estaba en una carpeta de datos.
/// Ajustes dice dónde y deja borrarla; la bóveda avisa una vez, hasta que se
/// toca "Ver en Ajustes".
class V1CopyState {
  const V1CopyState({this.paths = const [], this.seen = true});

  /// Las carpetas de la copia, la más nueva primero.
  final List<String> paths;

  /// Ya se vio el aviso de la bóveda.
  final bool seen;

  bool get exists => paths.isNotEmpty;
}

/// Se guarda solo que se vio el aviso; la copia se busca en disco cada vez.
const String kV1CopyNoticeSeen = 'v1_copy_notice_seen';

final v1CopyProvider = FutureProvider.autoDispose<V1CopyState>((ref) async {
  try {
    final paths = await getIt<VaultStore>().v1Copies();
    if (paths.isEmpty) return const V1CopyState();
    final seen =
        await getIt<FlutterSecureStorage>().read(key: kV1CopyNoticeSeen) == '1';
    return V1CopyState(paths: paths, seen: seen);
  } catch (_) {
    // Es un aviso: si falla la lectura, no se muestra.
    return const V1CopyState();
  }
});

/// El aviso de la bóveda ya llevó a Ajustes: no se repite.
Future<void> markV1CopySeen(WidgetRef ref) async {
  await getIt<FlutterSecureStorage>().write(key: kV1CopyNoticeSeen, value: '1');
  ref.invalidate(v1CopyProvider);
}

/// Borra la copia (la bóveda de ahora no cambia).
Future<void> deleteV1Copy(WidgetRef ref) async {
  await getIt<VaultStore>().deleteV1Copies();
  await getIt<FlutterSecureStorage>().delete(key: kV1CopyNoticeSeen);
  ref.invalidate(v1CopyProvider);
}
