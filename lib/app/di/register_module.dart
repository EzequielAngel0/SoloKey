import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:injectable/injectable.dart';

import '../../core/infrastructure/vault/data_location.dart';
import '../../core/infrastructure/vault/file_secure_storage.dart';
import '../../features/sync/domain/i_sync_service.dart';
import '../../features/sync/infrastructure/sync_service.dart';

@module
abstract class RegisterModule {
  @lazySingleton
  /// En Android, la 11 (PLA-9) ya no lee lo que la v9 (app 1.x) guardó con
  /// EncryptedSharedPreferences: solo lo que la 10 ya migró. El dueño eligió
  /// subir aunque una 1.x que salte la 10 pierda la config de la v1 (2026-11-30).
  /// `resetOnError: false` porque su default borra TODO el almacén ante un
  /// error de lectura, y ahí vive la configuración de la bóveda.
  ///
  /// Con datos aislados (NUC-6, `SOLOKEY_DATA_DIR`, nunca en release) el almacen es un JSON en esa carpeta: las
  /// pruebas no tocan el almacen real del sistema.
  FlutterSecureStorage get secureStorage => isIsolatedDataDir
      ? FileSecureStorage()
      : const FlutterSecureStorage(
          aOptions: AndroidOptions(
            resetOnError: false,
            migrateOnAlgorithmChange: true,
          ),
        );

  /// Registers the concrete [SyncService] singleton ALSO under its UI-facing
  /// interface, so the pairing screen/notifier can resolve `getIt<ISyncService>()`
  /// (and tests can register a fake by that interface). Same instance — this is
  /// a test seam, not a behavior change.
  @lazySingleton
  ISyncService syncService(SyncService service) => service;
}
