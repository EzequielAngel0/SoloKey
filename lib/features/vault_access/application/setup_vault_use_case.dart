import 'package:injectable/injectable.dart';

import '../../../core/infrastructure/vault/vault_store.dart';
import '../../../features/settings/domain/repositories/i_settings_repository.dart';
import '../domain/entities/vault_session.dart';
import 'recovery_practice.dart';

/// Crea la boveda v2 en el nucleo Rust (NUC-2) y la deja abierta.
@lazySingleton
class SetupVaultUseCase {
  const SetupVaultUseCase(
    this._vault,
    this._settingsRepo,
    this._practice,
  );

  final VaultStore _vault;
  final ISettingsRepository _settingsRepo;
  final RecoveryPractice _practice;

  Future<VaultSession> execute(String masterPassword) async {
    await _vault.create(masterPassword);
    await _practice.done(); // PAN-14: la primera practica, en tres meses

    final settings = await _settingsRepo.getSettings();
    if (settings.biometricEnabled) {
      // Crear la boveda no falla si el equipo no tiene biometria o se cancela el aviso: se sigue con la maestra.
      try {
        await _vault.enableBiometrics();
      } catch (_) {}
    }
    return VaultSession.unlocked(autoLockMinutes: settings.autoLockMinutes);
  }
}
