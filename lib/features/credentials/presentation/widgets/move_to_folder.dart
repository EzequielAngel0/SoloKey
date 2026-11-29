import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../theme/app_palette.dart';
import '../../application/credentials_provider.dart';
import '../../domain/entities/credential.dart';
import 'folder_picker_sheet.dart';

/// Mueve [credential] a la carpeta que se elija en el árbol (con "crear
/// subcarpeta"). Antes vivía en el menú de mantener presionado de la tarjeta; en
/// la v2 está a la vista en el detalle (PAN-2: nada escondido).
///
/// Es un cambio de columna sin volver a cifrar ni tocar el historial; sube
/// `updatedAt` para que se sincronice.
Future<void> moveCredentialToFolder(
  BuildContext context,
  WidgetRef ref,
  Credential credential,
) async {
  final l10n = AppLocalizations.of(context);
  // El selector devuelve `[folderId]` (o `[null]` para la raíz); `null` si se
  // cerró sin elegir.
  final picked = await showModalBottomSheet<List<String?>>(
    context: context,
    backgroundColor: context.palette.sheet,
    isScrollControlled: true,
    builder: (_) => FolderPickerSheet(selectedFolderId: credential.categoryId),
  );
  if (picked == null) return;
  final target = picked.first;
  if (target == credential.categoryId) return;

  await ref
      .read(credentialsNotifierProvider.notifier)
      .moveToFolder(credential.id, target);
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.cardMovedSuccess),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}
