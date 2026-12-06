import 'package:material_ui/material_ui.dart';

import '../../app/di/injection.dart';
import '../../l10n/app_localizations.dart';
import '../services/biometric_auth_service.dart';

/// Pide huella, rostro o Windows Hello antes de una acción sensible.
class AuthHelper {
  /// `true` si se verificó; si no, avisa con un snackbar y devuelve `false`.
  static Future<bool> requireAuth(
    BuildContext context, {
    String? reason,
  }) async {
    final l = AppLocalizations.of(context);
    final ok = await getIt<BiometricAuthService>().authenticate(
      reason: reason ?? l.authDefaultReason,
    );
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l.authCancelled)));
    }
    return ok;
  }
}
