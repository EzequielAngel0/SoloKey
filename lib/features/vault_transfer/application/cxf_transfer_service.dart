import 'package:injectable/injectable.dart';

import '../../../core/infrastructure/rust/api/cxf.dart' as core;
import '../../../core/infrastructure/vault/vault_store.dart';

/// Exportar e importar con CXF 1.0, el formato de intercambio de la FIDO Alliance (NUC-5).
///
/// El archivo va **en texto plano** (así lo define el formato): lleva las contraseñas y las llaves de las passkeys a la
/// vista de quien lo abra. Quien llama debe avisarlo al usuario y dejar que borre el archivo al terminar. Lo escribe y
/// lo lee el núcleo por ruta: el contenido no pasa por Dart.
@lazySingleton
class CxfTransferService {
  CxfTransferService(this._store);

  final VaultStore _store;

  /// Escribe en [path] las credenciales vivas de la bóveda. [account] se anota en el archivo.
  Future<core.CxfExportSummary> export({
    required String path,
    required String account,
  }) => core.cxfExport(
    vault: _store.handle,
    path: path,
    account: account,
    nowMs: DateTime.now().millisecondsSinceEpoch,
  );

  /// Agrega a la bóveda lo que reconoce de [path]. Lanza `CoreFailure` con `FailureCode.unsupported` si no es CXF 1.x.
  Future<core.CxfImportSummary> import({required String path}) => core.cxfImport(
    vault: _store.handle,
    path: path,
    nowMs: DateTime.now().millisecondsSinceEpoch,
  );
}
