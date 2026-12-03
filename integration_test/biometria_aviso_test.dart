import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:solokey/app/di/injection.dart';
import 'package:solokey/app/di/provider_overrides.dart';
import 'package:solokey/core/infrastructure/security/session_manager.dart';
import 'package:solokey/core/infrastructure/vault/vault_store.dart';
import 'package:solokey/features/settings/domain/repositories/i_settings_repository.dart';
import 'package:solokey/features/settings/presentation/settings_screen.dart';
import 'package:solokey/features/vault_access/application/setup_vault_use_case.dart';
import 'package:solokey/l10n/app_delegates.dart';
import 'package:solokey/l10n/app_localizations.dart';
import 'package:solokey/theme/app_theme.dart';

import 'support/e2e_helpers.dart';
import 'support/secretos_e2e.dart';

/// SEC-010: si encender la biometria falla, Ajustes lo dice y el interruptor queda apagado. Con la llave real del
/// sistema (`SOLOKEY_SYSTEM_KEY=1`) en el emulador de Android sin huella ni PIN: el sistema no puede sellar.
///
///   `.\tool\build.ps1 -E2e -Comando 'bash tool/probar-aviso-biometria.sh'`
///
/// Borra la carpeta aislada: corre solo con `E2E_ALLOW_WIPE=1` y `SOLOKEY_DATA_DIR`.
const _systemKey = String.fromEnvironment('SOLOKEY_SYSTEM_KEY') == '1';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('biometria: si no se puede encender, Ajustes lo dice', (tester) async {
    if (!getIt.isRegistered<VaultStore>()) await configureDependencies();
    final session = getIt<SessionManager>();
    if (session.hasActiveKey) session.lock();
    await resetVault();
    await getIt<SetupVaultUseCase>().execute(maestraAvisoBiometria);
    final l = await AppLocalizations.delegate.load(const Locale('es'));

    await tester.pumpWidget(ProviderScope(
      overrides: buildProviderOverrides(),
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('es'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const SettingsScreen(),
      ),
    ));
    await waitFor(tester, find.text(l.settingsBiometricLabel));
    await tapVisible(tester, find.text(l.settingsBiometricLabel));

    await waitFor(tester, find.text(l.settingsBiometricUnavailable));
    final settings = await getIt<ISettingsRepository>().getSettings();
    expect(settings.biometricEnabled, isFalse, reason: 'el interruptor vuelve a apagado');

    await tester.pumpWidget(const SizedBox());
    session.lock();
  }, skip: !_systemKey || !Platform.isAndroid);
}
