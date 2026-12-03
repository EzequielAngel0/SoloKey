import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:solokey/app/di/injection.dart';
import 'package:solokey/core/infrastructure/security/biometric_key_store.dart';
import 'package:solokey/core/infrastructure/security/session_manager.dart';
import 'package:solokey/core/infrastructure/vault/vault_store.dart';
import 'package:solokey/features/vault_access/application/setup_vault_use_case.dart';

import 'support/e2e_helpers.dart';

/// Biometria con la DEK envuelta por el nucleo (SEC-010 y SEC-013), con la DLL o el `.so` real: activarla guarda
/// una envoltura y no la clave; bloqueada, abre con la envoltura; apagada, ya no abre.
///
/// El aviso de la biometria lo pone la llave del sistema (`BiometricKeyStore`, SEC-010); con datos aislados la llave
/// va en el almacen seguro y esta prueba no necesita dedo (la llave real: `llave_sistema_test.dart`). Tambien
/// comprueba que desbloquear con la maestra no vuelve a sellar si ya esta todo (`ensureBiometrics`): con la llave
/// del sistema cada sellado pide la biometria.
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

    // Desbloquear con la maestra con todo en su sitio no sella otra vez (no pide la biometria).
    final storage = getIt<FlutterSecureStorage>();
    final sealed = await storage.read(key: 'bio_wrapped');
    await store.ensureBiometrics();
    expect(await storage.read(key: 'bio_wrapped'), sealed,
        reason: 'ensureBiometrics no debe sellar de nuevo si ya hay envoltura y llave');

    // Sin la llave (el sistema la invalido) si vuelve a sellar.
    await getIt<BiometricKeyStore>().clear();
    await store.ensureBiometrics();
    expect(await getIt<BiometricKeyStore>().hasKey(), isTrue);
    expect(await storage.read(key: 'bio_wrapped'), isNot(sealed));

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
