import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:solokey/app/di/injection.dart';
import 'package:solokey/core/infrastructure/security/session_manager.dart';
import 'package:solokey/core/infrastructure/vault/vault_store.dart';
import 'package:solokey/features/vault_access/application/setup_vault_use_case.dart';

import 'support/e2e_helpers.dart';

/// Biometria con la DEK envuelta por el nucleo (SEC-010 y SEC-013), con la DLL o el `.so` real: activarla guarda
/// una envoltura y no la clave; bloqueada, abre con la envoltura; apagada, ya no abre.
///
/// El aviso de la biometria lo pone `BiometricKeyStore.unprotect` cuando D lo cambie por la llave del sistema; hasta
/// entonces la llave va en el almacen seguro y esta prueba no necesita dedo.
///
/// Borra la carpeta aislada: corre solo con `E2E_ALLOW_WIPE=1` y `SOLOKEY_DATA_DIR`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('biometria: abre con la envoltura del nucleo, sin la clave en Dart',
      (tester) async {
    if (!getIt.isRegistered<VaultStore>()) await configureDependencies();
    final session = getIt<SessionManager>();
    if (session.hasActiveKey) session.lock();
    await resetVault();
    await getIt<SetupVaultUseCase>().execute('Maestra de prueba biometria');
    final store = getIt<VaultStore>();
    await store.put(RecordKind.credential, {
      'b1': {'title': 'Con biometria'}
    });

    await store.enableBiometrics();
    final saved = await getIt<FlutterSecureStorage>().readAll();
    expect(saved['bio_wrapped'], isNotNull);
    expect(saved.containsKey('bio_master_key'), isFalse,
        reason: 'la clave de la boveda ya no se guarda');

    session.lock();
    expect(await store.openWithBiometrics(), isTrue);
    expect(session.hasActiveKey, isTrue);
    expect((await store.get(RecordKind.credential, 'b1'))?['title'],
        'Con biometria');

    await store.disableBiometrics();
    session.lock();
    expect(await store.openWithBiometrics(), isFalse);
    expect(session.hasActiveKey, isFalse);
  }, skip: !e2eCanWipe);
}
