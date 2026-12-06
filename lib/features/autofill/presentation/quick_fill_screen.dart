import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../l10n/app_localizations.dart';
import '../../../router/app_router.dart';
import '../../../shared/widgets/kit/kit.dart';
import '../../credentials/application/credentials_provider.dart';
import '../../credentials/presentation/vault/vault_list.dart';
import '../../credentials/presentation/widgets/command_palette.dart';
import '../../settings/presentation/settings_screen.dart';

/// Quick-Fill (PAN-9): Ctrl+Shift+L desde cualquier app trae SoloKey al frente con la misma paleta de Ctrl+K,
/// ya escribiendo. Enter copia la contraseña (o el código, o la clave) con Windows Hello y Ctrl+B el usuario; el
/// portapapeles se borra solo. Esc vuelve a la bóveda. Bloqueada, el guardia de rutas pide desbloquear antes.
class QuickFillScreen extends ConsumerWidget {
  const QuickFillScreen({super.key});

  /// Se llega con `go` (el atajo global): volver es ir a la bóveda.
  void _close(BuildContext context) => context.go(AppRoutes.home);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final overrides =
        ref.watch(settingsNotifierProvider).value?.shortcutOverrides ??
        const <String, String>{};
    final creds = ref.watch(credentialsNotifierProvider).value ?? const [];

    // Esc se atrapa al subir desde el campo: el `DismissIntent` de la app lo
    // toma antes el propio campo (cerrar su menú de texto).
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () => _close(context),
      },
      child: Scaffold(
        appBar: PaperTopBar(
          title: l.quickFillTitle,
          textScale: MediaQuery.textScalerOf(context).scale(1),
          leading: IconButton(
            icon: const Icon(Icons.close),
            tooltip: l.commonClose,
            onPressed: () => _close(context),
          ),
        ),
        body: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            // Lo que hace cada tecla lo dicen la fila resaltada y la leyenda
            // de abajo; el aviso del portapapeles dice cuándo se borra.
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: CommandPanel.maxWidth,
              ),
              child: CommandPanel(
                hint: l.quickFillSearchHint,
                clearTooltip: l.commonClear,
                groups: [
                  CommandGroup(
                    title: l.commandCredentialsGroup,
                    limit: 30,
                    items: credentialCommands(
                      context,
                      l,
                      creds,
                      overrides,
                      close: () {},
                      secretAction: false,
                      onRun: (c) =>
                          vaultCopyKeys(context, c, l).secret?.onCopy(),
                    ),
                  ),
                ],
                emptyTitle: l.commandNoResults,
                moveLabel: l.commandHintNavigate,
                runLabel: l.quickFillCopyPassword,
                closeLabel: l.commandHintClose,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
