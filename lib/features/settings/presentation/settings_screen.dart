import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../app/autostart.dart';
import '../../../app/di/injection.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/presentation/shortcuts/app_shortcuts.dart';
import '../../credentials/presentation/widgets/command_palette.dart';
import '../../../core/infrastructure/security/app_lifecycle_observer.dart';
import '../../../core/infrastructure/security/system_biometric_key.dart';
import '../../../core/infrastructure/vault/vault_store.dart';
import '../../../core/services/scheduled_backup_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../l10n/language_mode.dart';
import '../../../router/app_router.dart';
import '../../../shared/widgets/kit/kit.dart';
import '../../../shared/widgets/single_copy_notice.dart';
import '../../vault_access/application/v1_copy.dart';
import '../../vault_access/application/vault_state_provider.dart';
import '../domain/entities/app_security_settings.dart';
import '../domain/repositories/i_settings_repository.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/ui_density.dart';

part 'settings_screen.g.dart';

// ── Settings provider ─────────────────────────────────────────────────────────

@riverpod
class SettingsNotifier extends _$SettingsNotifier {
  @override
  Future<AppSecuritySettings> build() async {
    return ref.read(settingsRepositoryProvider).getSettings();
  }

  /// Guarda los ajustes. Si encender la biometria falla, el interruptor vuelve a
  /// apagado y devuelve por que (SEC-010), para que la pantalla lo diga.
  Future<SystemKeyError?> save(AppSecuritySettings settings) async {
    final previous = state.value;
    SystemKeyError? bioError;
    state = AsyncData(settings);
    await ref.read(settingsRepositoryProvider).saveSettings(settings);

    // ── Side-effect: Biometric key persistence ────────────────────────────
    if (previous != null &&
        previous.biometricEnabled != settings.biometricEnabled) {
      // SEC-010 y 013: el nucleo envuelve la clave; Dart solo guarda la envoltura.
      if (settings.biometricEnabled) {
        try {
          await getIt<VaultStore>().enableBiometrics();
        } catch (e) {
          // SEC-010: el sistema no la sello (cancelada o sin biometria): el interruptor vuelve a apagado.
          bioError = e is SystemKeyException ? e.error : SystemKeyError.failed;
          final off = settings.copyWith(biometricEnabled: false);
          state = AsyncData(off);
          await ref.read(settingsRepositoryProvider).saveSettings(off);
        }
      } else {
        await getIt<VaultStore>().disableBiometrics();
      }
    }

    // ── Side-effect: Screen protection toggle ────────────────────────────
    if (previous != null &&
        previous.obscureOnBackground != settings.obscureOnBackground) {
      await getIt<AppLifecycleObserver>().syncScreenProtection();
    }

    // ── Side-effect: Autostart (escritorio) ──────────────────────────────
    if (previous != null &&
        previous.autostartEnabled != settings.autostartEnabled &&
        !kIsWeb &&
        Platform.isWindows) {
      try {
        if (settings.autostartEnabled) {
          Autostart.enable();
        } else {
          Autostart.disable();
        }
      } catch (_) {
        // No bloquear el guardado si el registro de autostart falla.
      }
    }
    return bioError;
  }
}

@riverpod
ISettingsRepository settingsRepository(Ref ref) {
  throw UnimplementedError('Register via get_it override');
}

// ── Pantalla ──────────────────────────────────────────────────────────────────

/// Ajustes con barra de arriba: la ruta `/settings` y el panel del escritorio ([embedded], sin flecha de volver).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PaperTopBar(
        title: AppLocalizations.of(context).navSettings,
        automaticallyImplyLeading: !embedded,
        textScale: MediaQuery.textScalerOf(context).scale(1),
      ),
      body: const SettingsView(),
    );
  }
}

/// Ajustes (PAN-8), una lista por intencion con lo que decidio el dueno: acceso y bloqueo, tus datos, entre
/// equipos, apariencia, lo de cada sistema, acerca de y al final la zona peligrosa. Cada fila dice su valor de
/// hoy; un valor se elige en una hoja con la opcion vigente marcada (nada de deslizadores). Sin [Scaffold]: es
/// tambien la pestana Ajustes del celular.
class SettingsView extends ConsumerWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsNotifierProvider).value;
    if (settings == null) {
      return Center(
        child: CircularProgressIndicator(color: context.palette.ink),
      );
    }
    return _SettingsBody(
      settings: settings,
      onUpdate: (s) => ref.read(settingsNotifierProvider.notifier).save(s),
    );
  }
}

bool get _isDesktop =>
    !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

class _SettingsBody extends ConsumerWidget {
  const _SettingsBody({required this.settings, required this.onUpdate});

  final AppSecuritySettings settings;
  final ValueChanged<AppSecuritySettings> onUpdate;

  static const _autoLock = [1, 2, 5, 10, 15, 30, 60];
  static const _clipboard = [10, 20, 30, 45, 60, 90, 120];
  static const _wipe = [0, 5, 10, 15, 20];

  /// SEC-010: encender la biometria pide la huella (o Windows Hello) para sellar
  /// la llave; si el sistema no la sella, el interruptor vuelve a apagado y aqui
  /// se dice por que. Cancelar el aviso no dice nada.
  Future<void> _setBiometric(
    BuildContext context,
    WidgetRef ref,
    AppSecuritySettings s,
    bool on,
  ) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final error = await ref
        .read(settingsNotifierProvider.notifier)
        .save(s.copyWith(biometricEnabled: on));
    final String what;
    switch (error) {
      case null || SystemKeyError.cancelled:
        return;
      case SystemKeyError.unavailable:
        what = _isDesktop
            ? l.settingsHelloUnavailable
            : l.settingsBiometricUnavailable;
      case SystemKeyError.invalidated || SystemKeyError.failed:
        what = l.settingsBiometricFailed;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(what)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final s = settings;
    final theme = AppThemeMode.fromKey(s.themeMode);
    final language = LanguageMode.fromKey(s.locale);
    final density = UiDensity.fromKey(s.uiDensity);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.lg,
            AppSpace.md,
            AppSpace.lg,
            AppSpace.xxl,
          ),
          children: [
            // Lo pendiente tras migrar, arriba: "Ver en Ajustes" cae aqui (SEC-016).
            const _V1CopyNote(),
            // ── Acceso y bloqueo ──────────────────────────────────────────
            SectionLabel(l.settingsGroupAccess),
            SettingGroup(
              children: [
                SettingLink(
                  icon: Icons.lock_outline,
                  label: l.settingsLockNowTitle,
                  detail: l.settingsLockNowSubtitle,
                  onTap: () {
                    ref.read(vaultNotifierProvider.notifier).lock();
                    Navigator.of(context).popUntil((r) => r.isFirst);
                  },
                ),
                SettingToggle(
                  icon: Icons.fingerprint,
                  label: _isDesktop
                      ? l.settingsHelloLabel
                      : l.settingsBiometricLabel,
                  detail: l.settingsBiometricSubtitle,
                  value: s.biometricEnabled,
                  onChanged: (v) => _setBiometric(context, ref, s, v),
                ),
                SettingLink(
                  icon: Icons.timer_outlined,
                  label: l.settingsAutoLockLabel,
                  detail: l.settingsAutoLockDetail,
                  value: l.settingsAutoLockValue(s.autoLockMinutes),
                  onTap: () => _pick<int>(
                    context,
                    title: l.settingsAutoLockLabel,
                    options: _withCurrent(_autoLock, s.autoLockMinutes),
                    current: s.autoLockMinutes,
                    label: l.settingsAutoLockValue,
                    onPicked: (v) => onUpdate(s.copyWith(autoLockMinutes: v)),
                  ),
                ),
                SettingLink(
                  icon: Icons.content_paste_off_outlined,
                  label: l.settingsClearClipboardLabel,
                  detail: l.settingsClearClipboardDetail,
                  value: l.settingsClearClipboardValue(s.clearClipboardSeconds),
                  onTap: () => _pick<int>(
                    context,
                    title: l.settingsClearClipboardLabel,
                    options: _withCurrent(_clipboard, s.clearClipboardSeconds),
                    current: s.clearClipboardSeconds,
                    label: l.settingsClearClipboardValue,
                    onPicked: (v) =>
                        onUpdate(s.copyWith(clearClipboardSeconds: v)),
                  ),
                ),
                SettingToggle(
                  icon: Icons.visibility_off_outlined,
                  label: l.settingsObscureLabel,
                  detail: l.settingsObscureSubtitle,
                  value: s.obscureOnBackground,
                  onChanged: (v) =>
                      onUpdate(s.copyWith(obscureOnBackground: v)),
                ),
                SettingLink(
                  icon: Icons.restore,
                  label: l.recoveryTitle,
                  detail: l.securityHubRecoveryDesc,
                  onTap: () => context.push(AppRoutes.recovery),
                ),
              ],
            ),

            // ── Tus datos ────────────────────────────────────────────────
            SectionLabel(l.settingsGroupData),
            if (!kExternalAuditPassed) ...[
              const SingleCopyNotice(),
              const SizedBox(height: AppSpace.sm),
            ],
            SettingGroup(
              footnote: l.settingsPasskeysNote,
              children: [
                SettingLink(
                  icon: Icons.upload_outlined,
                  label: l.settingsBackupCreateTitle,
                  detail: l.settingsBackupCreateSubtitle,
                  onTap: () => context.push(AppRoutes.backup),
                ),
                SettingLink(
                  icon: Icons.download_outlined,
                  label: l.settingsImportTitle,
                  detail: l.settingsImportSubtitle,
                  onTap: () => context.push(AppRoutes.importData),
                ),
                _ScheduledBackupLink(settings: s),
                SettingLink(
                  icon: Icons.folder_zip_outlined,
                  label: l.navSecureFiles,
                  detail: l.securityHubSecureFilesDesc,
                  onTap: () => context.push(AppRoutes.secureFiles),
                ),
              ],
            ),

            // ── Entre equipos ────────────────────────────────────────────
            SectionLabel(l.settingsGroupDevices),
            SettingGroup(
              children: [
                SettingLink(
                  icon: Icons.sync,
                  label: l.settingsSyncComputerTitle,
                  detail: l.settingsSyncComputerSubtitle,
                  onTap: () => context.push(AppRoutes.sync),
                ),
              ],
            ),

            // ── Apariencia ───────────────────────────────────────────────
            SectionLabel(l.settingsSectionAppearance),
            SettingGroup(
              children: [
                SettingLink(
                  icon: theme.icon,
                  label: l.settingsThemeTitle,
                  value: _themeLabel(l, theme),
                  onTap: () => _pick<AppThemeMode>(
                    context,
                    title: l.settingsThemeTitle,
                    options: AppThemeMode.values,
                    current: theme,
                    label: (m) => _themeLabel(l, m),
                    icon: (m) => m.icon,
                    onPicked: (m) => onUpdate(s.copyWith(themeMode: m.key)),
                  ),
                ),
                SettingLink(
                  icon: Icons.translate,
                  label: l.settingsSectionLanguage,
                  value: _languageLabel(l, language),
                  onTap: () => _pick<LanguageMode>(
                    context,
                    title: l.settingsSectionLanguage,
                    options: LanguageMode.values,
                    current: language,
                    label: (m) => _languageLabel(l, m),
                    onPicked: (m) => onUpdate(s.copyWith(locale: m.key)),
                  ),
                ),
                SettingLink(
                  icon: Icons.density_medium,
                  label: l.settingsDensityTitle,
                  value: _densityLabel(l, density),
                  onTap: () => _pick<UiDensity>(
                    context,
                    title: l.settingsDensityTitle,
                    options: UiDensity.values,
                    current: density,
                    label: (d) => _densityLabel(l, d),
                    onPicked: (d) => onUpdate(s.copyWith(uiDensity: d.key)),
                  ),
                ),
              ],
            ),

            // ── Lo de cada sistema ───────────────────────────────────────
            if (_isDesktop) ...[
              SectionLabel(l.settingsGroupWindows),
              SettingGroup(
                children: [
                  SettingToggle(
                    icon: Icons.rocket_launch_outlined,
                    label: l.settingsAutostartLabel,
                    detail: l.settingsAutostartSubtitle,
                    value: s.autostartEnabled,
                    onChanged: (v) => onUpdate(s.copyWith(autostartEnabled: v)),
                  ),
                  SettingLink(
                    icon: Icons.bolt_outlined,
                    label: l.settingsSectionQuickFill,
                    detail: l.settingsQuickFillDescription,
                    value: 'Ctrl + Shift + L',
                    onTap: () => context.push(AppRoutes.quickFill),
                  ),
                ],
              ),
              _ShortcutsGroup(
                overrides: s.shortcutOverrides,
                onChanged: (m) => onUpdate(s.copyWith(shortcutOverrides: m)),
              ),
            ] else ...[
              SectionLabel(l.settingsGroupAndroid),
              SettingGroup(
                children: [
                  SettingLink(
                    icon: Icons.password_outlined,
                    label: l.settingsAutofillTitle,
                    detail: l.settingsAutofillSubtitle,
                    onTap: () => context.push(AppRoutes.autofillOnboarding),
                  ),
                ],
              ),
            ],

            // ── Acerca de ────────────────────────────────────────────────
            SectionLabel(l.settingsSectionAbout),
            SettingGroup(
              children: [
                SettingLink(
                  icon: Icons.info_outline,
                  label: 'SoloKey',
                  detail: l.settingsAboutTagline,
                  value: '${l.settingsVersionLabel} ${AppConstants.appVersion}',
                  onTap: null,
                ),
              ],
            ),

            // ── Zona peligrosa ───────────────────────────────────────────
            SectionLabel(l.settingsSectionDanger),
            SettingGroup(
              children: [
                SettingLink(
                  icon: Icons.delete_forever_outlined,
                  label: l.settingsWipeTitle,
                  detail: l.settingsWipeSubtitle,
                  value: s.wipeAfterFailedAttempts == 0
                      ? l.commonDisabled
                      : l.settingsWipeValue(s.wipeAfterFailedAttempts),
                  destructive: true,
                  onTap: () => _pick<int>(
                    context,
                    title: l.settingsWipeTitle,
                    options: _withCurrent(_wipe, s.wipeAfterFailedAttempts),
                    current: s.wipeAfterFailedAttempts,
                    label: (n) =>
                        n == 0 ? l.commonDisabled : l.settingsWipeValue(n),
                    onPicked: (n) async {
                      if (n > 0) {
                        final ok = await showPaperConfirm(
                          context,
                          title: l.settingsWipeConfirmTitle(n),
                          message: l.settingsWipeConfirmMessage(n),
                          confirmLabel: l.settingsWipeConfirm,
                          cancelLabel: l.commonCancel,
                          destructive: true,
                          icon: Icons.delete_forever_outlined,
                        );
                        if (!ok) return;
                      }
                      onUpdate(s.copyWith(wipeAfterFailedAttempts: n));
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Un valor guardado que no esta en la lista (de la v1, con deslizador) se queda como opcion.
List<int> _withCurrent(List<int> options, int current) =>
    options.contains(current) ? options : ([...options, current]..sort());

/// Hoja para elegir un valor, con la opcion vigente marcada.
Future<void> _pick<T>(
  BuildContext context, {
  required String title,
  required List<T> options,
  required T current,
  required String Function(T) label,
  required void Function(T) onPicked,
  IconData Function(T)? icon,
}) => showPaperActions(
  context,
  title: title,
  actions: [
    for (final o in options)
      SheetAction(
        label: label(o),
        icon:
            icon?.call(o) ??
            (o == current ? Icons.check : Icons.circle_outlined),
        selected: o == current,
        onSelected: () {
          if (o != current) onPicked(o);
        },
      ),
  ],
);

String _themeLabel(AppLocalizations l, AppThemeMode m) => switch (m) {
  AppThemeMode.system => l.themeSystem,
  AppThemeMode.light => l.themeLight,
  AppThemeMode.dark => l.themeDark,
};

String _languageLabel(AppLocalizations l, LanguageMode m) => switch (m) {
  LanguageMode.system => l.languageSystem,
  LanguageMode.spanish => l.languageSpanish,
  LanguageMode.english => l.languageEnglish,
};

String _densityLabel(AppLocalizations l, UiDensity d) => switch (d) {
  UiDensity.comfortable => l.densityComfortable,
  UiDensity.compact => l.densityCompact,
};

// ── Respaldo automatico ───────────────────────────────────────────────────────

String _intervalLabel(AppLocalizations l, int days) => switch (days) {
  0 => l.commonDisabled,
  1 => l.settingsBackupDaily,
  7 => l.settingsBackupWeekly,
  30 => l.settingsBackupMonthly,
  _ => l.settingsBackupEveryNDays(days),
};

String _folderName(String path) => path.split(RegExp(r'[\\/]')).last;

/// SEC-016: la copia de la v1 que dejó la migración, dónde está y el botón
/// para borrarla. Solo aparece mientras exista.
class _V1CopyNote extends ConsumerWidget {
  const _V1CopyNote();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final copy = ref.watch(v1CopyProvider).value;
    if (copy == null || !copy.exists) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.sm, bottom: AppSpace.lg),
      child: Notice(
        title: l.v1CopyTitle,
        message: l.v1CopyBody(copy.paths.first),
        tone: SafetyTone.weak,
        icon: Icons.history,
        action: PaperButton.quiet(
          label: l.v1CopyDelete,
          icon: Icons.delete_outline,
          onPressed: () => _delete(context, ref),
        ),
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final ok = await showPaperConfirm(
      context,
      title: l.v1CopyDeleteConfirmTitle,
      message: l.v1CopyDeleteConfirmMessage,
      confirmLabel: l.v1CopyDelete,
      cancelLabel: l.commonCancel,
      destructive: true,
      icon: Icons.delete_forever_outlined,
    );
    if (!ok || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    String what;
    try {
      await deleteV1Copy(ref);
      what = l.v1CopyDeleted;
    } catch (_) {
      what = l.v1CopyDeleteFailed;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(what)));
  }
}

class _ScheduledBackupLink extends ConsumerWidget {
  const _ScheduledBackupLink({required this.settings});

  final AppSecuritySettings settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final days = settings.scheduledBackupIntervalDays;
    final dir = settings.backupDirectory;
    return SettingLink(
      icon: Icons.schedule,
      label: l.settingsBackupTitle,
      detail: days == 0
          ? null
          : dir == null
          ? l.settingsBackupNoFolderYet
          : l.settingsBackupFolder(_folderName(dir)),
      value: _intervalLabel(l, days),
      onTap: () async {
        final hasPassword = await getIt<ScheduledBackupService>()
            .hasBackupPassword();
        if (!context.mounted) return;
        await showPaperSheet<void>(
          context,
          title: l.settingsBackupTitle,
          builder: (_) => _ScheduledBackupSheet(
            settings: settings,
            hasPassword: hasPassword,
          ),
        );
      },
    );
  }
}

/// Cada cuanto, en que carpeta y con que contrasena. Sin carpeta o sin contrasena no se activa.
class _ScheduledBackupSheet extends ConsumerStatefulWidget {
  const _ScheduledBackupSheet({
    required this.settings,
    required this.hasPassword,
  });

  final AppSecuritySettings settings;
  final bool hasPassword;

  @override
  ConsumerState<_ScheduledBackupSheet> createState() =>
      _ScheduledBackupSheetState();
}

class _ScheduledBackupSheetState extends ConsumerState<_ScheduledBackupSheet> {
  static const _intervals = [0, 1, 7, 30];

  late int _days = widget.settings.scheduledBackupIntervalDays;
  late String? _dir = widget.settings.backupDirectory;
  final _password = TextEditingController();
  bool _missing = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _chooseFolder() async {
    final picked = await FilePicker.pickDirectory();
    if (picked != null && picked.scheme == 'file') {
      setState(() => _dir = picked.toFilePath());
    }
  }

  Future<void> _save() async {
    final hasPassword = widget.hasPassword || _password.text.isNotEmpty;
    if (_days > 0 && (_dir == null || !hasPassword)) {
      setState(() => _missing = true);
      return;
    }
    final svc = getIt<ScheduledBackupService>();
    if (_password.text.isNotEmpty) {
      await svc.setBackupPassword(_password.text);
    }
    await ref
        .read(settingsNotifierProvider.notifier)
        .save(
          widget.settings.copyWith(
            scheduledBackupIntervalDays: _days,
            backupDirectory: _dir,
          ),
        );
    if (mounted) Navigator.of(context).pop();
    // Hace el primero de una vez si ya toca.
    await svc.runIfDue();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SectionLabel(l.settingsBackupFrequency),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: [
            for (final d in _intervals)
              FilterPill(
                label: _intervalLabel(l, d),
                selected: d == _days,
                onTap: () => setState(() {
                  _days = d;
                  _missing = false;
                }),
              ),
          ],
        ),
        if (_days > 0) ...[
          const SizedBox(height: AppSpace.lg),
          if (_dir != null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.sm),
              child: Text(
                _dir!,
                style: AppTheme.mono(t.bodySmall).copyWith(color: p.inkSoft),
              ),
            ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: PaperButton.secondary(
              label: _dir == null
                  ? l.settingsBackupChooseFolder
                  : l.settingsBackupChangeFolder,
              icon: Icons.folder_open_outlined,
              onPressed: _chooseFolder,
            ),
          ),
          const SizedBox(height: AppSpace.lg),
          SecretField(
            controller: _password,
            label: widget.hasPassword
                ? l.settingsBackupPasswordKeep
                : l.settingsBackupPassword,
            revealTooltip: l.commonShowPassword,
            hideTooltip: l.commonHidePassword,
          ),
        ],
        if (_missing) ...[
          const SizedBox(height: AppSpace.md),
          Notice(title: l.settingsBackupNeedsAll, tone: SafetyTone.weak),
        ],
        const SizedBox(height: AppSpace.lg),
        PaperButton(label: l.commonSave, onPressed: _save, expand: true),
      ],
    );
  }
}

// ── Atajos (escritorio) ───────────────────────────────────────────────────────

/// Los atajos que se pueden cambiar: cada fila dice su combinacion; al tocarla, una hoja la captura.
class _ShortcutsGroup extends StatelessWidget {
  const _ShortcutsGroup({required this.overrides, required this.onChanged});

  final Map<String, String> overrides;
  final ValueChanged<Map<String, String>> onChanged;

  static String _label(AppLocalizations l, AppShortcut s) =>
      shortcutLabel(l, s);

  Future<void> _edit(BuildContext context, AppShortcut shortcut) async {
    final l = AppLocalizations.of(context);
    final captured = await showPaperSheet<ShortcutBinding>(
      context,
      title: l.shortcutEditTitle,
      message: _label(l, shortcut),
      builder: (_) => _ShortcutCapture(current: shortcut.resolve(overrides)),
    );
    if (captured == null || !context.mounted) return;
    // Una combinacion que ya usa otra accion no se acepta.
    final conflict = AppShortcut.values.any(
      (other) => other != shortcut && other.resolve(overrides) == captured,
    );
    if (conflict) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l.shortcutConflict)));
      return;
    }
    onChanged({...overrides, shortcut.id: captured.serialize()});
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(
          l.settingsSectionShortcuts,
          trailing: overrides.isEmpty
              ? null
              : PaperButton.quiet(
                  label: l.shortcutReset,
                  onPressed: () => onChanged(const {}),
                ),
        ),
        SettingGroup(
          children: [
            for (final s in AppShortcut.values)
              SettingLink(
                icon: Icons.keyboard_outlined,
                label: _label(l, s),
                value: s.resolve(overrides).label,
                onTap: () => _edit(context, s),
              ),
          ],
        ),
      ],
    );
  }
}

/// Captura una combinacion: espera una tecla con al menos un modificador (Ctrl, Alt, Mayus o Win).
class _ShortcutCapture extends StatefulWidget {
  const _ShortcutCapture({required this.current});

  final ShortcutBinding current;

  @override
  State<_ShortcutCapture> createState() => _ShortcutCaptureState();
}

class _ShortcutCaptureState extends State<_ShortcutCapture> {
  static final Set<LogicalKeyboardKey> _modifiers = {
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.altRight,
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.metaRight,
  };

  ShortcutBinding? _captured;
  bool _needsModifier = false;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.handled;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }
    // Espera una tecla de verdad mientras se sostienen los modificadores.
    if (_modifiers.contains(key)) return KeyEventResult.handled;
    final keyboard = HardwareKeyboard.instance;
    final binding = ShortcutBinding(
      trigger: key,
      control: keyboard.isControlPressed,
      shift: keyboard.isShiftPressed,
      alt: keyboard.isAltPressed,
      meta: keyboard.isMetaPressed,
    );
    setState(() {
      _needsModifier = !binding.hasModifier;
      _captured = binding.hasModifier ? binding : null;
    });
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    final p = context.palette;
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
            child: Center(
              child: Text(
                (_captured ?? widget.current).label,
                style: AppTheme.mono(t.titleLarge).copyWith(color: p.ink),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.md),
          if (_needsModifier)
            Notice(title: l.shortcutNeedsModifier, tone: SafetyTone.weak)
          else
            Text(
              l.shortcutCapturePrompt,
              textAlign: TextAlign.center,
              style: t.bodyMedium!.copyWith(color: p.inkSoft),
            ),
          const SizedBox(height: AppSpace.lg),
          PaperButton(
            label: l.commonSave,
            expand: true,
            onPressed: _captured == null
                ? null
                : () => Navigator.of(context).pop(_captured),
          ),
        ],
      ),
    );
  }
}
