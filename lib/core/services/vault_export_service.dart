import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../features/credentials/domain/entities/credential.dart';
import '../../features/credentials/domain/repositories/i_credential_repository.dart';
import '../../features/folders/domain/entities/folder.dart';
import '../../features/folders/domain/repositories/i_folder_repository.dart';
import '../infrastructure/rust/api/backup.dart' as core;
import '../infrastructure/rust/api/error.dart';
import '../infrastructure/vault/vault_store.dart';
import 'csv_import_service.dart';
import 'rotation_schedule.dart';

/// Carpeta centinela de los filtros de respaldo: las credenciales sin carpeta.
const String kNoFolderFilterId = '__no_folder__';

/// Respaldo `.skvault` (NUC-7). El nucleo Rust arma, cifra, descifra e importa el contenido
/// (`rust/solokey-core/src/backup.rs`): aqui solo pasan los bytes cifrados, la contrasena y una vista previa sin
/// secretos. Escribe SKVE3 y lee SKVE3, SKVE2, y SKVE1 y VGVAULT1 en la boveda que salio de esa v1.
@lazySingleton
class VaultExportService {
  VaultExportService(
    this._credRepo,
    this._folderRepo,
    this._vault,
    this._rotation,
  );

  final ICredentialRepository _credRepo;
  final IFolderRepository _folderRepo;
  final VaultStore _vault;
  final RotationSchedule _rotation;

  // ── Exportar ────────────────────────────────────────────────────────────────

  /// Exporta a un `.skvault` cifrado con [exportPassword] (la que se pide al importar en otro equipo).
  /// [credentialIds] manda (y se lleva sus carpetas); si no, [typeFilter] y [folderFilter] (`null` = todo;
  /// [kNoFolderFilterId] = sin carpeta). `null` si se cancelo el dialogo de guardar del escritorio.
  Future<ExportSummary?> exportVault({
    required String exportPassword,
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
        dialogTitle: 'SoloKey Backup',
        fileName: fileName,
        bytes: built.bytes,
      );
      if (saved == null) return null;
      return built.summary.withSavedPath(
          saved.scheme == 'file' ? saved.toFilePath() : saved.toString());
    }

    // Movil: compartir desde un temporal que se borra despues.
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(built.bytes);
    try {
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], subject: 'SoloKey Backup'),
      );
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
    final stamp = '${ts.year}${_two(ts.month)}${_two(ts.day)}-'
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
      throw ArgumentError('Falta la contraseña del respaldo');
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
      throw ArgumentError(_message(e));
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
  /// [DecryptedBackup.close].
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
      throw ArgumentError(_message(e));
    }
  }

  /// CSV de otro gestor: se lee en Dart hasta NUC-10.
  DecryptedBackup parseCsvBackup(String csvContent, CsvImportService csvService) {
    final credentials = csvService.parseCsv(csvContent);
    if (credentials.isEmpty) {
      throw ArgumentError('No se encontraron credenciales válidas en el archivo CSV');
    }
    return DecryptedBackup(credentials: credentials, folders: const []);
  }

  /// Cuantas de [incoming] ya parecen estar en [existing] (mismo id, o mismo titulo y usuario).
  static int countDuplicates(
    List<Credential> incoming,
    List<Credential> existing,
  ) {
    final ids = existing.map((c) => c.id).toSet();
    final keys = existing.map(_dupKey).toSet();
    return incoming
        .where((c) => ids.contains(c.id) || keys.contains(_dupKey(c)))
        .length;
  }

  static String _dupKey(Credential c) =>
      '${c.title.trim().toLowerCase()} '
      '${(c.username ?? '').trim().toLowerCase()}';

  /// Guarda de [backup] las credenciales de [typeFilter] en [folderFilter] (y esas carpetas).
  Future<ImportResult> performSelectiveImport({
    required DecryptedBackup backup,
    required ImportMode mode,
    required Set<CredentialType> typeFilter,
    required Set<String> folderFilter,
  }) async {
    try {
      final opened = backup._opened;
      final _Imported r;
      if (opened != null) {
        final out = await core.backupImport(
          vault: _vault.handle,
          backup: opened.backup,
          mode: mode == ImportMode.replace
              ? core.BackupImportMode.replace
              : core.BackupImportMode.merge,
          types: [for (final t in typeFilter) t.name],
          folderIds: folderFilter.toList(),
          nowMs: DateTime.now().millisecondsSinceEpoch,
        );
        await _rotation.rebuild(await _credRepo.getAll());
        r = (
          credentials: out.credentials,
          folders: out.folders,
          byType: _byType(out.byType),
        );
      } else {
        r = await _importPlain(backup, mode, typeFilter, folderFilter);
      }
      return ImportResult(
        success: true,
        message:
            'Importadas ${r.credentials} credenciales y ${r.folders} carpetas',
        credentialsImported: r.credentials,
        foldersImported: r.folders,
        countsByType: r.byType,
      );
    } on CoreFailure catch (e) {
      return ImportResult(
          success: false, message: 'Error al importar: ${_message(e)}');
    } catch (e) {
      return ImportResult(success: false, message: 'Error al importar datos: $e');
    }
  }

  /// CSV y otpauth, por los repositorios (NUC-10 los pasa al nucleo).
  Future<_Imported> _importPlain(
    DecryptedBackup backup,
    ImportMode mode,
    Set<CredentialType> typeFilter,
    Set<String> folderFilter,
  ) async {
    final creds = backup.credentials
        .where((c) =>
            typeFilter.contains(c.type) &&
            folderFilter.contains(c.categoryId ?? kNoFolderFilterId))
        .toList();
    final folders =
        backup.folders.where((f) => folderFilter.contains(f.id)).toList();
    if (mode == ImportMode.replace) {
      for (final c in await _credRepo.getAll()) {
        await _credRepo.delete(c.id);
      }
      for (final f in await _folderRepo.getAll()) {
        await _folderRepo.delete(f.id);
      }
    }
    for (final f in folders) {
      await _folderRepo.save(f);
    }
    for (final c in creds) {
      await _credRepo.save(c);
    }
    final byType = <CredentialType, int>{};
    for (final c in creds) {
      byType[c.type] = (byType[c.type] ?? 0) + 1;
    }
    return (credentials: creds.length, folders: folders.length, byType: byType);
  }

  static Map<CredentialType, int> _byType(List<core.BackupTypeCount> counts) => {
        for (final c in counts) ?_type(c.credentialType): c.count,
      };

  static CredentialType? _type(String name) =>
      CredentialType.values.where((t) => t.name == name).firstOrNull;

  static String _message(CoreFailure e) => switch (e.code) {
        FailureCode.wrongPassword =>
          'Contraseña del respaldo incorrecta o archivo dañado',
        FailureCode.legacyBackup =>
          'Este respaldo es de la v1 y solo se abre en la bóveda de la que salió',
        FailureCode.newerFormat =>
          'El respaldo es de una versión más nueva de SoloKey',
        FailureCode.corrupt =>
          'El archivo no es un respaldo válido de SoloKey o está dañado',
        FailureCode.closed => 'La bóveda está bloqueada',
        _ => e.message,
      };
}

typedef _Imported = ({
  int credentials,
  int folders,
  Map<CredentialType, int> byType,
});

// ── Tipos ────────────────────────────────────────────────────────────────────

enum ImportMode { merge, replace }

/// Una credencial del respaldo para elegir que importar: tipo, carpeta y si ya existe.
typedef BackupItem = ({CredentialType type, String folderKey, bool duplicate});

/// Respaldo abierto. El `.skvault` vive descifrado en el nucleo (solo se ve su vista previa); el CSV y el
/// otpauth traen las credenciales en Dart ([credentials]) hasta NUC-10.
class DecryptedBackup {
  const DecryptedBackup({required this.credentials, required this.folders})
      : _opened = null;

  DecryptedBackup._core(core.BackupOpened o)
      : _opened = o,
        credentials = const [],
        folders = const [];

  final core.BackupOpened? _opened;

  /// Solo CSV y otpauth.
  final List<Credential> credentials;
  final List<Folder> folders;

  /// Entradas que el nucleo no entendio y no se importaran.
  int get skipped => _opened?.skipped ?? 0;

  /// Nombre de cada carpeta por id.
  Map<String, String> get folderNames {
    final o = _opened;
    return o == null
        ? {for (final f in folders) f.id: f.name}
        : {for (final f in o.folders) f.id: f.name};
  }

  /// Lo que trae, comparado con [existing] (el `.skvault` ya viene comparado por el nucleo).
  List<BackupItem> items(List<Credential> existing) {
    final o = _opened;
    if (o == null) {
      return [
        for (final c in credentials)
          (
            type: c.type,
            folderKey: c.categoryId ?? kNoFolderFilterId,
            duplicate: VaultExportService.countDuplicates([c], existing) > 0,
          ),
      ];
    }
    return [
      for (final e in o.entries)
        if (VaultExportService._type(e.credentialType) case final t?)
          (
            type: t,
            folderKey: e.folderId ?? kNoFolderFilterId,
            duplicate: e.duplicate,
          ),
    ];
  }

  /// Pone a cero lo descifrado en el nucleo. Llamarlo al terminar (importado o cancelado).
  Future<void> close() async => _opened?.backup.close();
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
    required this.success,
    required this.message,
    this.credentialsImported = 0,
    this.foldersImported = 0,
    this.countsByType = const {},
  });
  final bool success;
  final String message;
  final int credentialsImported;
  final int foldersImported;
  final Map<CredentialType, int> countsByType;
}
