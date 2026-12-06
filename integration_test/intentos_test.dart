import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:solokey/app/di/injection.dart';
import 'package:solokey/core/infrastructure/security/session_manager.dart';
import 'package:solokey/core/infrastructure/vault/vault_store.dart';
import 'package:solokey/features/settings/domain/repositories/i_settings_repository.dart';
import 'package:solokey/features/vault_access/application/setup_vault_use_case.dart';
import 'package:solokey/features/vault_access/application/unlock_vault_use_case.dart';
import 'package:solokey/features/vault_access/application/vault_exceptions.dart';
import 'package:solokey/features/vault_access/presentation/unlock_screen.dart';
import 'package:solokey/l10n/app_delegates.dart';
import 'package:solokey/l10n/app_localizations.dart';
import 'package:solokey/theme/app_theme.dart';

import 'support/e2e_helpers.dart';

/// Intentos fallidos de la maestra en el nucleo (SEC-015), con la DLL o el `.so` real: el nucleo cuenta, pone el
/// plazo con reloj monotono y con plazo ni la maestra buena abre. El contador viejo de Dart ya no manda.
///
/// Borra la carpeta aislada: corre solo con `E2E_ALLOW_WIPE=1` y `SOLOKEY_DATA_DIR`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const maestra = 'Maestra de prueba intentos';

  testWidgets('intentos: el nucleo cuenta los fallos y bloquea con plazo', (
    tester,
  ) async {
    if (!getIt.isRegistered<VaultStore>()) await configureDependencies();
    final session = getIt<SessionManager>();
    final store = getIt<VaultStore>();
    final unlock = getIt<UnlockVaultUseCase>();
    final storage = getIt<FlutterSecureStorage>();
    if (session.hasActiveKey) session.lock();
    await resetVault();
    await getIt<SetupVaultUseCase>().execute(maestra);
    session.lock();

    // El contador de la v1 (Dart, con la hora del sistema) ya no bloquea, y abrir lo borra.
    await storage.write(key: 'bf_failed_attempts', value: '99');
    await storage.write(
      key: 'bf_lockout_until',
      value:
          '${DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch}',
    );
    await unlock.execute(maestra);
    expect(session.hasActiveKey, isTrue);
    final quedan = await storage.readAll();
    expect(quedan.keys.where((k) => k.startsWith('bf_')), isEmpty);
    session.lock();

    // Cuatro fallos sin castigo; la pantalla lee cuantos quedan del nucleo.
    for (var i = 1; i <= 4; i++) {
      await expectLater(
        unlock.execute('mala $i'),
        throwsA(
          isA<WrongMasterPasswordException>().having(
            (e) => e.lockoutAfter,
            'plazo',
            Duration.zero,
          ),
        ),
      );
      final a = await store.attempts();
      expect((a.failed, a.freeLeft), (i, 4 - i));
    }
    // El quinto pone el plazo, y con el ni la buena abre.
    await expectLater(
      unlock.execute('mala 5'),
      throwsA(
        isA<WrongMasterPasswordException>().having(
          (e) => e.lockoutAfter.inMilliseconds,
          'plazo',
          inInclusiveRange(1, 15000),
        ),
      ),
    );
    await expectLater(
      unlock.execute(maestra),
      throwsA(
        isA<VaultLockedOutException>().having(
          (e) => e.remaining,
          'resta',
          greaterThan(Duration.zero),
        ),
      ),
    );
    expect(session.hasActiveKey, isFalse);

    // La pantalla de desbloqueo lee el plazo del nucleo y avisa que reiniciar
    // no lo acorta (texto de C).
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('es'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const UnlockScreen(),
      ),
    ));
    final l = AppLocalizations.of(tester.element(find.byType(UnlockScreen)));
    await waitFor(tester, find.text(l.unlockLockoutRestarts));
    await tester.pumpWidget(const SizedBox());

    // Borrado tras N fallos (ajuste del usuario): lo decide Dart con la cuenta del nucleo.
    await resetVault();
    await getIt<SetupVaultUseCase>().execute(maestra);
    session.lock();
    final repo = getIt<ISettingsRepository>();
    final antes = await repo.getSettings();
    await repo.saveSettings(antes.copyWith(wipeAfterFailedAttempts: 2));
    try {
      await expectLater(
        unlock.execute('mala'),
        throwsA(isA<WrongMasterPasswordException>()),
      );
      await expectLater(
        unlock.execute('mala'),
        throwsA(isA<VaultWipedException>()),
      );
      expect(await store.exists(), isFalse);
    } finally {
      await repo.saveSettings(antes);
    }
  }, skip: !e2eCanWipe);
}
