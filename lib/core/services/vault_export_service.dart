import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../features/credentials/domain/entities/credential.dart';
import '../../features/credentials/domain/repositories/i_credential_repository.dart';
import '../infrastructure/rust/api/backup.dart' as core;
import '../infrastructure/rust/api/error.dart';
import '../infrastructure/vault/vault_store.dart';
import 'rotation_schedule.dart';

/// Carpeta centinela de los filtros de respaldo: las credenciales sin carpeta.
const String kNoFolderFilterId = '__no_folder__';

/// Respaldo `.skvault` (NUC-7). El nucleo Rust arma, cifra, descifra e importa el contenido
/// (`rust/solokey-core/src/backup.rs`): aqui solo pasan los bytes cifrados, la contrasena y una vista previa sin
/// secretos. Escribe SKVE3 y lee SKVE3, SKVE2, y SKVE1 y VGVAULT1 en la boveda que salio de esa v1.
@lazySingleton
class VaultExportService {
  VaultExportService(this._credRepo, this._vault, this._rotation);

  final ICredentialRepository _credRepo;
  final VaultStore _vault;
  final RotationSchedule _rotation;

  // ── Exportar ────────────────────────────────────────────────────────────────

  /// Exporta a un `.skvault` cifrado con [exportPassword] (la que se pide al importar en otro equipo).
  /// [credentialIds] manda (y se lleva sus carpetas); si no, [typeFilter] y [folderFilter] (`null` = todo;
  /// [kNoFolderFilterId] = sin carpeta). `null` si se cancelo el dialogo de guardar del escritorio o la hoja de
  /// compartir del celular. [dialogTitle] va ya traducido.
  Future<ExportSummary?> exportVault({
    required String exportPassword,
    String dialogTitle = 'SoloKey',
    Set<CredentialType>? typeFilter,
    Set<String>? folderFilter,
    Set<String>? credentialIds,
  }) async {
    final built = await _build(
      exportPassword: exportPassword,
      typeFilter: typeFilter,
      folderFilter: folderFilter,
      credentialIds: credentialIds,
    );

    final fileName = 'solokey_${DateTime.now().millisecondsSinceEpoch}.skvault';

    if (!kIsWeb &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      // Escritorio: dialogo de guardar (compartir en Windows falla con apps sin empaquetar).
      final saved = await FilePicker.saveFile(
        dialogTitle: dialogTitle,
        fileName: fileName,
        bytes: built.bytes,
      );
      if (saved == null) return null;
      return built.summary.withSavedPath(
        saved.scheme == 'file' ? saved.toFilePath() : saved.toString(),
      );
    }

    // Movil: compartir desde un temporal que se borra despues.
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(built.bytes);
    try {
      final shared = await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], subject: dialogTitle),
      );
      if (shared.status == ShareResultStatus.dismissed) return null;
    } finally {
      if (await file.exists()) await file.delete();
    }
    return built.summary;
  }

  /// Escribe el respaldo en [directoryPath] sin dialogos (respaldo programado). Devuelve la ruta.
  Future<String> exportVaultToDirectory({
    required String exportPassword,
    required String directoryPath,
    Set<CredentialType>? typeFilter,
    Set<String>? folderFilter,
  }) async {
    final built = await _build(
      exportPassword: exportPassword,
      typeFilter: typeFilter,
      folderFilter: folderFilter,
    );
    final ts = DateTime.now();
    final stamp =
        '${ts.year}${_two(ts.month)}${_two(ts.day)}-'
        '${_two(ts.hour)}${_two(ts.minute)}${_two(ts.second)}';
    final file = File('$directoryPath/SoloKey-backup-$stamp.skvault');
    await file.writeAsBytes(built.bytes);
    return file.path;
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  Future<({Uint8List bytes, ExportSummary summary})> _build({
    required String exportPassword,
    Set<CredentialType>? typeFilter,
    Set<String>? folderFilter,
    Set<String>? credentialIds,
  }) async {
    if (exportPassword.isEmpty) {
      throw const TransferFailure(TransferError.noPassword);
    }
    final core.BackupExport out;
    try {
      out = await core.backupExport(
        vault: _vault.handle,
        password: utf8.encode(exportPassword),
        filter: core.BackupFilter(
          credentialIds: credentialIds?.toList(),
          types: typeFilter?.map((t) => t.name).toList(),
          folderIds: folderFilter?.toList(),
        ),
        nowMs: DateTime.now().millisecondsSinceEpoch,
      );
    } on CoreFailure catch (e) {
      throw TransferFailure.from(e);
    }
    return (
      bytes: out.bytes,
      summary: ExportSummary(
        totalCredentials: out.credentials,
        totalFolders: out.folders,
        countsByType: _byType(out.byType),
      ),
    );
  }

  // ── Importar ────────────────────────────────────────────────────────────────

  /// Abre un respaldo y da su vista previa; no guarda nada. Lo descifrado se queda en el nucleo hasta
  /// [DecryptedBackup.close]. Lo que falla, [TransferFailure].
  Future<DecryptedBackup> decryptBackup({
    required Uint8List fileBytes,
    required String exportPassword,
  }) async {
    try {
      final o = await core.backupOpen(
        vault: _vault.handle,
        bytes: fileBytes,
        password: utf8.encode(exportPassword),
        localOffsetMinutes: DateTime.now().timeZoneOffset.inMinutes,
      );
      return DecryptedBackup._core(o);
    } on CoreFailure catch (e) {
      throw TransferFailure.from(e);
    }
  }

  /// Abre un archivo de otro gestor (NUC-10): un CSV (Chrome, Bitwarden, Firefox o el generico) o un texto con
  /// enlaces `otpauth://`. Lo lee el nucleo (`importer.rs`) y queda en el nucleo igual que un respaldo: misma vista previa y
  /// mismo [performSelectiveImport]. Lo ilegible da [TransferError.unreadable]; el paquete `otpauth-migration://`
  /// de Google Authenticator, [TransferError.unsupported].
  Future<DecryptedBackup> openImport({
    required Uint8List fileBytes,
    required core.ImportSource source,
  }) async {
    try {
      final o = await core.importOpen(
        vault: _vault.handle,
        bytes: fileBytes,
        source: source,
        nowMs: DateTime.now().millisecondsSinceEpoch,
      );
      return DecryptedBackup._core(o);
    } on CoreFailure catch (e) {
      throw e.code == FailureCode.corrupt
          ? TransferFailure(TransferError.unreadable, e.message)
          : TransferFailure.from(e);
    }
  }

  /// Guarda de [backup] las credenciales de [typeFilter] en [folderFilter] (y esas carpetas). Lo que falla,
  /// [TransferFailure].
  Future<ImportResult> performSelectiveImport({
    required DecryptedBackup backup,
    required ImportMode mode,
    required Set<CredentialType> typeFilter,
    required Set<String> folderFilter,
  }) async {
    final core.BackupImportResult out;
    try {
      out = await core.backupImport(
        vault: _vault.handle,
        backup: backup._opened.backup,
        mode: mode == ImportMode.replace
            ? core.BackupImportMode.replace
            : core.BackupImportMode.merge,
        types: [for (final t in typeFilter) t.name],
        folderIds: folderFilter.toList(),
        nowMs: DateTime.now().millisecondsSinceEpoch,
      );
    } on CoreFailure catch (e) {
      throw TransferFailure.from(e);
    }
    await _rotation.rebuild(await _credRepo.getAll());
    return ImportResult(
      credentialsImported: out.credentials,
      foldersImported: out.folders,
      countsByType: _byType(out.byType),
    );
  }

  static Map<CredentialType, int> _byType(List<core.BackupTypeCount> counts) =>
      {for (final c in counts) ?_type(c.credentialType): c.count};

  static CredentialType? _type(String name) =>
      CredentialType.values.where((t) => t.name == name).firstOrNull;
}

// ── Tipos ────────────────────────────────────────────────────────────────────

/// Por que fallo un respaldo o una importacion; la pantalla lo pone en palabras (l10n, PAN-8).
enum TransferError {
  noPassword,
  wrongPassword,
  legacyBackup,
  newerFormat,
  corrupt,

  /// Un CSV o un texto que no es UTF-8 o pasa de 16 MiB.
  unreadable,

  /// El paquete `otpauth-migration://` de Google Authenticator.
  unsupported,
  locked,
  other,
}

class TransferFailure implements Exception {
  const TransferFailure(this.error, [this.detail]);

  factory TransferFailure.from(CoreFailure e) =>
      TransferFailure(switch (e.code) {
        FailureCode.wrongPassword => TransferError.wrongPassword,
        FailureCode.legacyBackup => TransferError.legacyBackup,
        FailureCode.newerFormat => TransferError.newerFormat,
        FailureCode.corrupt => TransferError.corrupt,
        FailureCode.unsupported => TransferError.unsupported,
        FailureCode.closed => TransferError.locked,
        _ => TransferError.other,
      }, e.message);

  final TransferError error;

  /// Lo que dijo el nucleo, para [TransferError.other]. Sin secretos.
  final String? detail;

  @override
  String toString() => 'TransferFailure(${error.name})';
}

enum ImportMode { merge, replace }

/// Una credencial del respaldo para elegir que importar: tipo, carpeta y si ya existe.
typedef BackupItem = ({CredentialType type, String folderKey, bool duplicate});

/// Respaldo o archivo de otro gestor abierto: vive descifrado en el nucleo hasta [close] y aqui solo se ve su vista
/// previa (tipo, carpeta y si ya existe), sin nada secreto.
class DecryptedBackup {
  DecryptedBackup._core(this._opened);

  final core.BackupOpened _opened;

  /// Entradas que el nucleo no entendio y no se importaran.
  int get skipped => _opened.skipped;

  /// Nombre de cada carpeta por id.
  Map<String, String> get folderNames => {
    for (final f in _opened.folders) f.id: f.name,
  };

  /// Lo que trae, ya comparado con la boveda por el nucleo (mismo id, o mismo titulo y usuario).
  List<BackupItem> get items => [
    for (final e in _opened.entries)
      if (VaultExportService._type(e.credentialType) case final t?)
        (
          type: t,
          folderKey: e.folderId ?? kNoFolderFilterId,
          duplicate: e.duplicate,
        ),
  ];

  /// Pone a cero lo descifrado en el nucleo. Llamarlo al terminar (importado o cancelado).
  Future<void> close() async => _opened.backup.close();
}

class ExportSummary {
  const ExportSummary({
    required this.totalCredentials,
    required this.totalFolders,
    required this.countsByType,
    this.savedPath,
  });
  final int totalCredentials;
  final int totalFolders;
  final Map<CredentialType, int> countsByType;

  /// Donde se guardo el `.skvault`: solo en escritorio; `null` en movil (se compartio).
  final String? savedPath;

  ExportSummary withSavedPath(String path) => ExportSummary(
    totalCredentials: totalCredentials,
    totalFolders: totalFolders,
    countsByType: countsByType,
    savedPath: path,
  );
}

class ImportResult {
  const ImportResult({
    this.credentialsImported = 0,
    this.foldersImported = 0,
    this.countsByType = const {},
  });
  final int credentialsImported;
  final int foldersImported;
  final Map<CredentialType, int> countsByType;
}
