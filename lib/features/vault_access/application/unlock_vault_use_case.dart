import 'package:injectable/injectable.dart';

import '../../../core/infrastructure/rust/api/error.dart';
import '../../../core/infrastructure/security/session_manager.dart';
import '../../../core/infrastructure/vault/vault_store.dart';
import '../../../core/services/rotation_schedule.dart';
import '../../credentials/infrastructure/credential_dto.dart';
import '../../settings/domain/repositories/i_settings_repository.dart';
import '../domain/entities/vault_session.dart';
import 'recovery_practice.dart';
import 'vault_exceptions.dart';
import 'wipe_vault_use_case.dart';

/// Abre la boveda v2 del nucleo Rust (NUC-2). La primera vez con una v1 en el equipo, la migra antes.
@lazySingleton
class UnlockVaultUseCase {
  const UnlockVaultUseCase(
    this._vault,
    this._settingsRepo,
    this._session,
    this._wipe,
    this._rotation,
    this._practice,
  );

  final VaultStore _vault;
  final ISettingsRepository _settingsRepo;
  final SessionManager _session;
  final WipeVaultUseCase _wipe;
  final RotationSchedule _rotation;
  final RecoveryPractice _practice;

  Future<VaultSession> execute(String masterPassword) async {
    final settings = await _settingsRepo.getSettings();
    final migrating = await _vault.needsMigration();
    try {
      await _vault.open(masterPassword);
    } on CoreFailure catch (e) {
      // SEC-015: el nucleo cuenta los fallos y pone el plazo (reloj monotono); con plazo ni prueba la maestra.
      if (e.code == FailureCode.lockedOut) {
        final a = await _vault.attempts();
        throw VaultLockedOutException(
            Duration(milliseconds: a.lockoutRemainingMs.toInt()));
      }
      if (e.code != FailureCode.wrongPassword) {
        if (migrating) throw const VaultMigrationFailedException();
        rethrow;
      }
      final a = await _vault.attempts();
      final wipeAt = settings.wipeAfterFailedAttempts;
      if (wipeAt > 0 && a.failed >= wipeAt) {
        await _wipe.execute();
        throw const VaultWipedException();
      }
      throw WrongMasterPasswordException(
          Duration(milliseconds: a.lockoutRemainingMs.toInt()));
    } catch (_) {
      if (migrating) throw const VaultMigrationFailedException();
      rethrow;
    }

    if (settings.biometricEnabled) {
      await _vault.ensureBiometrics();
    } else {
      await _vault.disableBiometrics();
    }
    await _afterOpen();
    return VaultSession.unlocked(autoLockMinutes: settings.autoLockMinutes);
  }

  /// Desbloquear con la maestra migrara la v1 (la pantalla lo dice en el boton).
  Future<bool> willMigrate() => _vault.needsMigration();

  Future<VaultSession> executeBiometrics() async {
    final settings = await _settingsRepo.getSettings();
    if (!settings.biometricEnabled) throw StateError('Biometría desactivada');

    // SEC-010 y 013: el nucleo abre con la envoltura; la DEK no pasa por Dart.
    if (!await _vault.openWithBiometrics()) {
      throw const BiometricCancelledException();
    }
    await _afterOpen();
    return VaultSession.unlocked(autoLockMinutes: settings.autoLockMinutes);
  }

  /// Termina el desbloqueo remoto por WiFi: la sync ya abrio la boveda en el nucleo con el DUK del celular
  /// (SEC-013, evento `remote_unlocked`); la clave no pasa por aqui.
  Future<VaultSession> completeRemoteUnlock() async {
    if (!_session.hasActiveKey) throw StateError('Vault is locked');
    await _afterOpen();
    final settings = await _settingsRepo.getSettings();
    return VaultSession.unlocked(autoLockMinutes: settings.autoLockMinutes);
  }

  /// Rehace la agenda de rotacion (sin secretos) que lee el aviso de segundo plano.
  Future<void> _afterOpen() async {
    try {
      final rows = await _vault.listRedacted(RecordKind.credential);
      await _rotation.rebuild([for (final r in rows) CredentialDto.fromRecord(r)]);
    } catch (_) {
      // La agenda es un aviso: si falla, el desbloqueo sigue.
    }
    await _practice.load(); // PAN-14: si toca practicar el codigo
  }

  void lock() => _vault.lock();
}

/// SEC-010: el aviso de la biometria se cancelo o la llave del sistema ya no sirve (se borro sola: el siguiente
/// desbloqueo con la maestra la vuelve a sellar). La pantalla sigue en el desbloqueo sin decir nada.
class BiometricCancelledException implements Exception {
  const BiometricCancelledException();
}
