import 'package:material_ui/material_ui.dart';

import '../../core/infrastructure/clipboard/clipboard_service.dart';
import '../../app/di/injection.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_tokens.dart';
import 'kit/clipboard_notice.dart';

/// Copia [value] con borrado automático y muestra el aviso del kit
/// ([clipboardSnackBar]) con los segundos que faltan.
Future<void> showClipboardCountdownSnackBar({
  required BuildContext context,
  required String label,
  required String value,
}) async {
  final seconds = await getIt<ClipboardService>().copySecure(value);
  if (!context.mounted) return;
  final l10n = AppLocalizations.of(context);
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      clipboardSnackBar(
        message: (s) => l10n.clipboardCopiedClears(label, s),
        seconds: seconds,
      ),
      snackBarAnimationStyle: AppMotion.style(context),
    );
}
