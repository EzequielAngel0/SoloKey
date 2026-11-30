import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/presentation/layouts/desktop_layout_state.dart';
import '../../../../core/presentation/shortcuts/app_shortcuts.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../router/app_router.dart';
import '../../../../shared/widgets/kit/kit.dart';
import '../../../folders/presentation/folder_actions.dart';
import '../../../settings/presentation/settings_screen.dart';
import '../../../vault_access/application/vault_state_provider.dart';
import '../../application/credentials_provider.dart';
import '../../application/vault_view_provider.dart';
import '../../domain/entities/credential.dart';
import '../vault/vault_list.dart';

/// El nombre de cada atajo, como lo dicen Ajustes y la hoja de atajos.
String shortcutLabel(AppLocalizations l, AppShortcut s) => switch (s) {
  AppShortcut.commandPalette => l.shortcutCommandPalette,
  AppShortcut.newCredential => l.shortcutNewCredential,
  AppShortcut.editCredential => l.shortcutEditCredential,
  AppShortcut.lock => l.shortcutLock,
  AppShortcut.copyUsername => l.shortcutCopyUsername,
  AppShortcut.copyPassword => l.shortcutCopyPassword,
  AppShortcut.search => l.shortcutSearch,
  AppShortcut.shortcutsHelp => l.shortcutHelp,
};

/// Las credenciales como filas de la paleta (Ctrl+K y Quick-Fill): nombre, usuario o sitio, y en la resaltada
/// "Copiar usuario" y "Copiar contraseña" (o código, o clave) con sus atajos. [close] corre antes de copiar,
/// para que el aviso del portapapeles salga en [host] y no en la paleta que se va.
List<CommandItem> credentialCommands(
  BuildContext host,
  AppLocalizations l,
  List<Credential> creds,
  Map<String, String> overrides, {
  required void Function(Credential) onRun,
  required VoidCallback close,
  bool secretAction = true,
}) {
  CommandAction? action(AppShortcut s, QuickCopy? q, String label) {
    if (q == null) return null;
    final b = s.resolve(overrides);
    return CommandAction(
      label: label,
      icon: q.icon,
      activator: b.toActivator(),
      keys: b.label,
      onRun: () {
        close();
        q.onCopy();
      },
    );
  }

  return [
    for (final c in creds.where((c) => matchesVaultFilter(c, VaultFilter.all)))
      if (vaultCopyKeys(host, c, l) case final copy)
        CommandItem(
          label: c.title,
          detail: vaultSubtitle(c),
          icon: credentialTypeIcon(c.type),
          keywords: c.website ?? '',
          onRun: () => onRun(c),
          actions: [
            ?action(AppShortcut.copyUsername, copy.user, l.shortcutCopyUsername),
            if (secretAction)
              ?action(
                AppShortcut.copyPassword,
                copy.secret,
                copy.secret?.tooltip ?? '',
              ),
          ],
        ),
  ];
}

/// Ctrl+K (PAN-9): buscar una credencial y abrirla o copiar de ella sin abrirla, o ir a cualquier parte.
class CommandPalette extends ConsumerStatefulWidget {
  const CommandPalette({super.key, required this.host});

  /// El escritorio que la abrió: ahí salen los avisos y las hojas que siguen.
  final BuildContext host;

  static Future<void> show(BuildContext context) => showCommandPanel<void>(
    context,
    builder: (_) => CommandPalette(host: context),
  );

  @override
  ConsumerState<CommandPalette> createState() => _CommandPaletteState();
}

class _CommandPaletteState extends ConsumerState<CommandPalette> {
  bool _searching = false;

  void _close() => Navigator.of(context).pop();

  void _goTo(int tab) {
    ref.read(desktopSelectedNavigationProvider.notifier).state = tab;
    ref.read(desktopSelectedCredentialIdProvider.notifier).state = null;
    ref.read(desktopRightPaneModeProvider.notifier).state = RightPaneMode.none;
    if (tab == 0) ref.read(vaultFolderProvider.notifier).set(null);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final host = widget.host;
    final overrides =
        ref.watch(settingsNotifierProvider).value?.shortcutOverrides ??
        const <String, String>{};
    String keys(AppShortcut s) => s.resolve(overrides).label;
    final creds = ref.watch(credentialsNotifierProvider).value ?? const [];

    final actions = CommandGroup(
      title: l.commandActionsGroup,
      items: [
        CommandItem(
          label: l.desktopNewCredentialTooltip,
          icon: Icons.add,
          shortcut: keys(AppShortcut.newCredential),
          keywords: 'nueva crear agregar new create add',
          onRun: () {
            _goTo(0);
            ref.read(desktopRightPaneModeProvider.notifier).state =
                RightPaneMode.create;
            _close();
          },
        ),
        CommandItem(
          label: l.desktopNewFolderTooltip,
          icon: Icons.create_new_folder_outlined,
          keywords: 'carpeta nueva crear folder new create',
          onRun: () async {
            final created = await promptCreateFolder(context, ref);
            if (!mounted) return;
            if (created != null) {
              _goTo(0);
              ref.read(vaultFolderProvider.notifier).set(created.id);
            }
            _close();
          },
        ),
        CommandItem(
          label: l.navVault,
          icon: Icons.inventory_2_outlined,
          keywords: 'boveda vault',
          onRun: () {
            _goTo(0);
            _close();
          },
        ),
        CommandItem(
          label: l.navSecurity,
          icon: Icons.shield_outlined,
          keywords: 'seguridad salud auditoria security health audit',
          onRun: () {
            _goTo(3);
            _close();
          },
        ),
        CommandItem(
          label: l.navSync,
          icon: Icons.sync,
          keywords: 'sincronizar celular vincular sync phone pair',
          onRun: () {
            _goTo(5);
            _close();
          },
        ),
        CommandItem(
          label: l.navSecureFiles,
          icon: Icons.folder_zip_outlined,
          keywords: 'archivos files',
          onRun: () {
            _close();
            host.push(AppRoutes.secureFiles);
          },
        ),
        CommandItem(
          label: l.navSettings,
          icon: Icons.settings_outlined,
          keywords: 'ajustes preferencias settings preferences',
          onRun: () {
            _goTo(4);
            _close();
          },
        ),
        CommandItem(
          label: l.shortcutHelp,
          icon: Icons.keyboard_outlined,
          shortcut: keys(AppShortcut.shortcutsHelp),
          keywords: 'atajos teclado shortcuts keyboard',
          onRun: () {
            _close();
            showShortcutsSheet(host, overrides, onChange: () => _goTo(4));
          },
        ),
        CommandItem(
          label: l.homeLockTooltip,
          icon: Icons.lock_outline,
          shortcut: keys(AppShortcut.lock),
          keywords: 'bloquear salir lock',
          onRun: () {
            _close();
            ref.read(vaultNotifierProvider.notifier).lock();
            host.go(AppRoutes.unlock);
          },
        ),
      ],
    );
    final found = CommandGroup(
      title: l.commandCredentialsGroup,
      limit: 8,
      items: credentialCommands(
        host,
        l,
        creds,
        overrides,
        close: _close,
        onRun: (c) {
          _goTo(0);
          ref.read(desktopSelectedCredentialIdProvider.notifier).state = c.id;
          ref.read(desktopRightPaneModeProvider.notifier).state =
              RightPaneMode.details;
          _close();
        },
      ),
    );

    return CommandPanel(
      hint: l.commandSearchHint,
      clearTooltip: l.commonClear,
      // Escribiendo, lo primero son las credenciales; sin texto, las acciones.
      groups: _searching ? [found, actions] : [actions, found],
      emptyTitle: l.commandNoResults,
      moveLabel: l.commandHintNavigate,
      runLabel: l.commandHintSelect,
      closeLabel: l.commandHintClose,
      onQueryChanged: (q) {
        final searching = q.trim().isNotEmpty;
        if (searching != _searching) setState(() => _searching = searching);
      },
    );
  }
}

/// Ctrl+/: todos los atajos, con su tecla. [onChange] lleva a Ajustes.
Future<void> showShortcutsSheet(
  BuildContext context,
  Map<String, String> overrides, {
  required VoidCallback onChange,
}) {
  final l = AppLocalizations.of(context);
  return showPaperSheet<void>(
    context,
    title: l.shortcutsSheetTitle,
    builder: (sheet) {
      final p = sheet.palette;
      final t = Theme.of(sheet).textTheme;
      Widget row(String label, String keys) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
        child: Row(
          children: [
            Expanded(
              child: Text(label, style: t.bodyMedium!.copyWith(color: p.ink)),
            ),
            const SizedBox(width: AppSpace.md),
            KeyHint(keys),
          ],
        ),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final s in AppShortcut.values)
            row(shortcutLabel(l, s), s.resolve(overrides).label),
          row(l.shortcutsListMove, '↑ ↓'),
          row(l.shortcutsCloseDetail, 'Esc'),
          row(l.shortcutsQuickFill, 'Ctrl + Shift + L'),
          row(l.shortcutsBringFront, 'Ctrl + Shift + K'),
          const SizedBox(height: AppSpace.md),
          PaperButton.secondary(
            label: l.shortcutsChange,
            icon: Icons.tune,
            expand: true,
            onPressed: () {
              Navigator.of(sheet).pop();
              onChange();
            },
          ),
        ],
      );
    },
  );
}
