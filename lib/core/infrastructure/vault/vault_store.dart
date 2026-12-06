import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:injectable/injectable.dart';
import 'package:path/path.dart' as p;

import '../../constants/app_constants.dart';
import '../rust/api/error.dart';
import '../rust/api/totp.dart' as core_totp;
import '../rust/api/vault.dart' as core;
import '../rust/vault.dart' as core show WrapPurpose;
import '../security/biometric_key_store.dart';
import '../security/session_manager.dart';
import 'data_location.dart';

/// Tipos de registro de la boveda v2 (los mismos que escribe la migracion de la v1, `migrate_v1.rs`).
abstract final class RecordKind {
  static const credential = 'credential';
  static const folder = 'folder';
  static const category = 'category';
  static const history = 'history';
  static const file = 'file';
}

/// Argon2id de la boveda: los de la v1 (ADR-0003), el piso que acepta el nucleo (SEC-012).
const core.KdfConfig kVaultKdf =
    core.KdfConfig(memoryKib: 65536, iterations: 3, parallelism: 4);

/// Lo que se pasa al nucleo del almacen seguro de la v1 (nada secreto: ni la clave de la biometria ni la
/// contrasena de los respaldos programados ni las llaves de sync). Los dos de recuperacion solo le dicen que
/// habia codigo: el nucleo NO los copia (SEC-016, `V1_BACKUP_KEYS` en `migrate_v1.rs`).
const List<String> _v1BackupKeys = [
  AppConstants.kMasterKeyConfig,
  AppConstants.kVaultMetadata,
  AppConstants.kSecuritySettings,
  'recovery_key_hash',
  'recovery_encrypted_master',
];

/// Claves de la v1 que sobran tras migrar (la v2 guarda todo eso en su cabecera).
const List<String> _v1ObsoleteKeys = [
  AppConstants.kMasterKeyConfig,
  AppConstants.kVaultMetadata,
  'recovery_key_hash',
  'recovery_encrypted_master',
  'bio_master_key',
  'master_password',
  // Desbloqueo por WiFi: envolvia la clave de la v1, que ya no existe (hay que volver a emparejar).
  'solokey_remote_unlock_wrapped',
];

/// La v1 tenia codigo de recuperacion y ya no sirve: la interfaz pide generar uno nuevo (C).
const String kRecoveryResetNeeded = 'recovery_reset_needed';

/// La DEK envuelta para la biometria (SEC-010 y 013). Sola no abre nada: falta la llave de [BiometricKeyStore].
const String _kBioWrapped = 'bio_wrapped';

/// Lo que guardaba la DEK en claro antes de SEC-013 (builds de develop): se borra al activar o apagar la biometria.
const String _kLegacyBioKey = 'bio_master_key';

/// PLA-20: un celular que salta de la 1.x (flutter_secure_storage 9 con EncryptedSharedPreferences) a la v2.0.0 (la
/// 11) sin pasar por un build con la 10 pierde la configuracion de la v1: la BD sigue, pero sin su config la app va a
/// Primer uso. Lo marca [VaultStore.checkV1ConfigLost] en el arranque y Primer uso lo dice. Las pruebas lo encienden a
/// mano (letra_200_test).
final ValueNotifier<bool> v1ConfigLost = ValueNotifier<bool>(false);

/// La boveda v2 del nucleo Rust (NUC-2): abrirla, migrar la v1 una vez y leer o escribir registros.
/// El handle abierto vive en [SessionManager]; bloquear lo cierra.
@lazySingleton
class VaultStore {
  VaultStore(this._session, this._storage, this._bio);

  final SessionManager _session;
  final FlutterSecureStorage _storage;
  final BiometricKeyStore _bio;

  DataLocation? _location;
  String? _createdRecoveryCode;
  bool _recoveryUpdatePending = false;

  Future<DataLocation> location() async =>
      _location ??= await resolveDataLocation();

  bool get isOpen => _session.hasActiveKey;

  /// PLA-20: en Android, si el almacen seguro no pudo leer lo que dejo la 1.x, enciende [v1ConfigLost]. Solo lee
  /// (`checkUpgradeStatus` no escribe ni borra); nunca lo apaga, y si falla no dice nada.
  Future<void> checkV1ConfigLost() async {
    if (!Platform.isAndroid || isIsolatedDataDir) return;
    try {
      if ((await _storage.checkUpgradeStatus()).hasDataLoss) {
        v1ConfigLost.value = true;
      }
    } catch (_) {
      // Sin aviso: no es motivo para no arrancar.
    }
  }

  /// Hay boveda: la v2, o una v1 que se migra al desbloquear.
  Future<bool> exists() async {
    final loc = await location();
    if (await _hasV2(loc)) return true;
    return _hasV1(loc);
  }

  /// Desbloquear con la maestra migrara una v1 (solo hay v1).
  Future<bool> needsMigration() async {
    final loc = await location();
    return !await _hasV2(loc) && await _hasV1(loc);
  }

  /// Abierta y con el codigo de la v1 sin reemplazar: el guardia de rutas no deja pasar de la pantalla del
  /// codigo nuevo (C). Se lee al abrir, para que el guardia (sincrono) no espere al almacen.
  bool get recoveryUpdatePending => _recoveryUpdatePending && isOpen;

  /// El codigo nuevo ya se guardo y confirmo.
  Future<void> recoveryUpdated() async {
    await _storage.delete(key: kRecoveryResetNeeded);
    _recoveryUpdatePending = false;
  }

  Future<void> _readRecoveryFlag() async {
    _recoveryUpdatePending =
        await _storage.read(key: kRecoveryResetNeeded) == '1';
  }

  Future<bool> _hasV2(DataLocation loc) async =>
      await core.vaultState(dataDir: loc.dataDir) == core.VaultState.present;

  Future<bool> _hasV1(DataLocation loc) async =>
      File(loc.v1Db).existsSync() &&
      await _storage.read(key: AppConstants.kMasterKeyConfig) != null;

  /// Crea la boveda y la deja abierta. El codigo de recuperacion se toma una vez con [takeCreatedRecoveryCode].
  Future<void> create(String password) async {
    final loc = await location();
    final created = await core.vaultCreate(
      dataDir: loc.dataDir,
      password: utf8.encode(password),
      kdf: kVaultKdf,
    );
    _createdRecoveryCode = created.recoveryCode;
    _session.attach(created.vault);
  }

  /// El codigo de la boveda recien creada, una sola vez.
  String? takeCreatedRecoveryCode() {
    final c = _createdRecoveryCode;
    _createdRecoveryCode = null;
    return c;
  }

  /// Abre con la maestra. Si solo hay v1, la migra antes (copia previa, verificacion; si falla, la v1 queda intacta).
  /// Maestra incorrecta: [CoreFailure] con [FailureCode.wrongPassword].
  Future<core.MigrationSummary?> open(String password) async {
    final loc = await location();
    core.MigrationSummary? migrated;
    if (!await _hasV2(loc) && await _hasV1(loc)) {
      migrated = await _migrate(loc, password);
    }
    final handle = await core.vaultOpen(
      dataDir: loc.dataDir,
      password: utf8.encode(password),
    );
    _session.attach(handle);
    for (final k in _legacyAttemptKeys) {
      await _storage.delete(key: k);
    }
    await _readRecoveryFlag();
    return migrated;
  }

  /// Fallos de la maestra y plazo restante (SEC-015). Los cuenta el nucleo con reloj monotono: con plazo,
  /// [open] falla con [FailureCode.lockedOut] sin probar la maestra.
  Future<core.VaultAttempts> attempts() async =>
      core.vaultAttempts(dataDir: (await location()).dataDir);

  /// El contador de la v1 en Dart (`brute_force_guard.dart`, SEC-015): se borra al abrir.
  static const _legacyAttemptKeys = ['bf_failed_attempts', 'bf_lockout_until'];

  Future<core.MigrationSummary> _migrate(
      DataLocation loc, String password) async {
    final all = await _storage.readAll();
    final config = all[AppConstants.kMasterKeyConfig]!;
    final backup = [
      for (final k in _v1BackupKeys)
        if (all[k] != null) (k, all[k]!),
    ];
    final summary = await core.migrateFromV1(
      v1DbPath: loc.v1Db,
      v1SecureFilesDir: loc.v1SecureFiles,
      masterKeyConfigJson: config,
      secureStorageBackup: backup,
      password: password,
      dataDir: loc.dataDir,
      backupDir: loc.backupDir(DateTime.now()),
    );
    for (final k in _v1ObsoleteKeys) {
      await _storage.delete(key: k);
    }
    if (summary.v1HadRecovery) {
      await _storage.write(key: kRecoveryResetNeeded, value: '1');
    }
    return summary;
  }

  /// Envuelve la DEK de la boveda abierta con una llave nueva (SEC-013): la DEK no sale del nucleo. Quien la
  /// recibe guarda `wrapped` y pone a cero `key` tras entregarla (al SO o al otro equipo).
  Future<core.WrappedKey> wrapKey(core.WrapPurpose purpose) =>
      _session.handle.wrapKey(purpose: purpose);

  /// Abre con una envoltura de [wrapKey]. [CoreFailure] con [FailureCode.wrongPassword] si no corresponde. No pone
  /// a cero `key`: lo hace quien la tiene.
  Future<void> openWrapped(
      core.WrapPurpose purpose, Uint8List wrapped, Uint8List key) async {
    final loc = await location();
    final handle = await core.vaultOpenWrapped(
        dataDir: loc.dataDir, purpose: purpose, wrapped: wrapped, key: key);
    _session.attach(handle);
    await _readRecoveryFlag();
  }

  /// Activa la biometria con la boveda abierta (SEC-010): la llave va a [BiometricKeyStore] (que la sella con la
  /// llave del sistema y pide la biometria) y la envoltura al almacen seguro. Con la boveda bloqueada no hace
  /// nada. Si el sistema no la sella (sin biometria o cancelada) no deja nada a medias y relanza.
  Future<void> enableBiometrics() async {
    if (!isOpen) return;
    final w = await wrapKey(core.WrapPurpose.biometric);
    try {
      await _bio.protect(w.key);
      await _storage.write(key: _kBioWrapped, value: base64Encode(w.wrapped));
      await _storage.delete(key: _kLegacyBioKey);
    } catch (_) {
      await disableBiometrics();
      rethrow;
    } finally {
      w.key.fillRange(0, w.key.length, 0);
    }
  }

  /// Al desbloquear con la maestra y la biometria encendida: sella solo si falta algo (primera vez, migracion o
  /// llave invalidada por el sistema), para no pedir la biometria en cada desbloqueo. Nunca lanza.
  Future<void> ensureBiometrics() async {
    final wrapped = await _storage.read(key: _kBioWrapped);
    if (wrapped != null && wrapped.isNotEmpty && await _bio.hasKey()) return;
    try {
      await enableBiometrics();
    } catch (_) {
      // Sin biometria o cancelada: se sigue con la maestra; el siguiente desbloqueo lo intenta otra vez.
    }
  }

  /// Apaga la biometria: borra la llave y la envoltura.
  Future<void> disableBiometrics() async {
    await _bio.clear();
    await _storage.delete(key: _kBioWrapped);
    await _storage.delete(key: _kLegacyBioKey);
  }

  /// Abre con la biometria. False si no esta activada o se cancelo; [CoreFailure] si la llave no abre.
  Future<bool> openWithBiometrics() async {
    final wrapped = await _storage.read(key: _kBioWrapped);
    if (wrapped == null || wrapped.isEmpty) return false;
    final key = await _bio.unprotect();
    if (key == null) return false;
    try {
      await openWrapped(core.WrapPurpose.biometric, base64Decode(wrapped), key);
      return true;
    } finally {
      key.fillRange(0, key.length, 0);
    }
  }

  /// Si el codigo de recuperacion sirve, sin cambiar nada.
  Future<bool> checkRecovery(String code) async {
    final loc = await location();
    try {
      await core.vaultCheckRecovery(dataDir: loc.dataDir, recoveryCode: code);
      return true;
    } on CoreFailure catch (e) {
      if (e.code == FailureCode.wrongPassword ||
          e.code == FailureCode.noRecovery) {
        return false;
      }
      rethrow;
    }
  }

  /// Abre con el codigo de recuperacion y pone una maestra nueva.
  Future<void> recover(String code, String newPassword) async {
    final loc = await location();
    final handle = await core.vaultRecover(
      dataDir: loc.dataDir,
      recoveryCode: code,
      newPassword: utf8.encode(newPassword),
      kdf: kVaultKdf,
    );
    _session.attach(handle);
  }

  /// Bloquea: el nucleo pone a cero la clave.
  void lock() => _session.lock();

  /// Borra la boveda v2 del disco (bloquea antes).
  Future<void> wipe() async {
    _session.lock();
    final loc = await location();
    await core.vaultWipe(dataDir: loc.dataDir);
  }

  // ── Copia de la v1 (SEC-016) ─────────────────────────────────────────────

  /// Las carpetas que dejo la migracion con la v1 tal como estaba, la mas nueva primero.
  Future<List<String>> v1Copies() async {
    final dir = Directory((await location()).dataDir);
    if (!dir.existsSync()) return const [];
    final found = [
      for (final d in dir.listSync().whereType<Directory>())
        if (p.basename(d.path).startsWith(kV1BackupPrefix)) d.path,
    ]..sort((a, b) => b.compareTo(a));
    return found;
  }

  /// Borra todas las copias de la v1 (la boveda v2 no se toca).
  Future<void> deleteV1Copies() async {
    for (final path in await v1Copies()) {
      await Directory(path).delete(recursive: true);
    }
  }

  // ── Registros ────────────────────────────────────────────────────────────

  /// El handle abierto (para las llamadas del nucleo que no son de registros, como el respaldo).
  core.VaultHandle get handle => _session.handle;

  core.VaultHandle get _handle => handle;

  /// El codigo TOTP de la credencial [id] en este momento (NUC-8): el nucleo lee la semilla del registro y solo
  /// devuelve el codigo. null si no es un TOTP valido, si va con doble cifrado o si la boveda esta cerrada.
  Future<core_totp.TotpNow?> totpNow(String id) async {
    try {
      return await core_totp.totpNow(
        vault: _handle,
        id: id,
        nowMs: DateTime.now().millisecondsSinceEpoch,
      );
    } catch (_) {
      return null;
    }
  }

  /// Los registros vivos de [kind], como el JSON de cada entidad.
  Future<List<Map<String, dynamic>>> list(String kind) async {
    final records = await _handle.list(kind: kind, includeDeleted: false);
    return [for (final r in records) jsonDecode(r.data) as Map<String, dynamic>];
  }

  /// Un registro vivo de [kind], o null.
  Future<Map<String, dynamic>?> get(String kind, String id) async {
    final r = await _handle.get_(id: id);
    if (r == null || r.deleted || r.kind != kind) return null;
    return jsonDecode(r.data) as Map<String, dynamic>;
  }

  /// Como [list], sin secretos (SEC-007): cada secreto presente va `null` y su ruta en `_secrets`. Escribirlo de
  /// vuelta con [put] conserva los secretos guardados.
  Future<List<Map<String, dynamic>>> listRedacted(String kind) async {
    final records = await _handle.listRedacted(kind: kind);
    return [for (final r in records) jsonDecode(r.data) as Map<String, dynamic>];
  }

  /// Como [get], sin secretos (SEC-007).
  Future<Map<String, dynamic>?> getRedacted(String kind, String id) async {
    final r = await _handle.getRedacted(id: id);
    if (r == null || r.deleted || r.kind != kind) return null;
    return jsonDecode(r.data) as Map<String, dynamic>;
  }

  /// Un secreto del registro [id] al revelar o copiar (SEC-007); [path] es un `SecretPath`. null si esta vacio
  /// o no hay registro.
  Future<String?> revealSecret(String id, String path) =>
      _handle.secret(id: id, path: path);

  /// Debil y reusada de cada credencial con contrasena, calculado en el nucleo (SEC-007).
  Future<List<core.PasswordCheck>> passwordChecks() => _handle.passwordChecks();

  /// Prefijo de 5 hex para preguntar a HIBP por la contrasena de [id]; null si no tiene (SEC-007).
  Future<String?> hibpPrefix(String id) => _handle.hibpPrefix(id: id);

  /// Veces que la contrasena de [id] sale en el cuerpo de `range/<prefijo>` de HIBP (SEC-007).
  Future<int> hibpCount(String id, String rangeBody) =>
      _handle.hibpCount(id: id, rangeBody: rangeBody);

  /// Inserta o reemplaza en una transaccion. `updatedAt` (LWW de la sync) es ahora.
  Future<void> put(String kind, Map<String, Map<String, dynamic>> byId) async {
    if (byId.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    await _handle.put(records: [
      for (final e in byId.entries)
        core.VaultRecord(
          id: e.key,
          kind: kind,
          updatedAt: now,
          deleted: false,
          data: jsonEncode(e.value),
        ),
    ]);
  }

  /// Borra dejando lapida (la sync propaga el borrado). [at] = cuando, por defecto ahora.
  Future<void> remove(String id, {int? at}) =>
      _handle.remove(id: id, at: at ?? DateTime.now().millisecondsSinceEpoch);

  /// Los registros de [kind] tal cual, lapidas incluidas (manifiesto de la sync).
  Future<List<core.VaultRecord>> records(String kind) =>
      _handle.list(kind: kind, includeDeleted: true);

  /// Un registro tal cual, lapida incluida, o null.
  Future<core.VaultRecord?> record(String id) => _handle.get_(id: id);

  /// Escribe registros que llegan de la sync conservando su `updatedAt` (LWW).
  Future<void> putSynced(List<core.VaultRecord> records) async {
    if (records.isEmpty) return;
    await _handle.put(records: records);
  }

  Future<void> putBlob(String id, Uint8List bytes) =>
      _handle.putBlob(id: id, bytes: bytes);

  Future<Uint8List?> getBlob(String id) => _handle.getBlob(id: id);

  Future<void> deleteBlob(String id) => _handle.deleteBlob(id: id);

  /// Vacia la boveda (misma maestra).
  Future<void> clear() => _handle.clear();
}
