import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../folders/presentation/folder_picker.dart';
import '../../application/credentials_provider.dart';
import '../../domain/entities/credential.dart';

/// Mueve [credential] a la carpeta que se elija (botón "Mover" del detalle).
/// Es un cambio de columna sin volver a cifrar ni tocar el historial; sube
/// `updatedAt` para que se sincronice.
Future<void> moveCredentialToFolder(
  BuildContext context,
  WidgetRef ref,
  Credential credential,
) => moveCredentialsToFolder(context, ref, [
  credential.id,
], current: credential.categoryId);

/// Mueve las credenciales [ids] a la carpeta que se elija y lo dice con un
/// aviso. Devuelve `true` si se movieron. [current] marca la carpeta de hoy
/// (cuando es una sola) y no hace nada si se vuelve a elegir.
Future<bool> moveCredentialsToFolder(
  BuildContext context,
  WidgetRef ref,
  List<String> ids, {
  String? current,
}) async {
  final l = AppLocalizations.of(context);
  final picked = await showFolderPicker(
    context,
    title: l.vaultMoveTitle(ids.length),
    noneLabel: l.cardNoFolder,
    selectedId: current,
  );
  if (picked == null || ids.isEmpty) return false;
  if (ids.length == 1 && picked.id == current) return false;

  await ref
      .read(credentialsNotifierProvider.notifier)
      .moveManyToFolder(ids, picked.id);
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l.vaultMovedCount(ids.length)),
        duration: const Duration(seconds: 2),
      ),
    );
  }
  return true;
}
