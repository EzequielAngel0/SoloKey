import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/injection.dart';
import '../../../../core/services/security_audit_service.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../router/app_router.dart';
import '../../../../shared/widgets/clipboard_countdown.dart';
import '../../../../shared/widgets/kit/kit.dart';
import '../../../settings/domain/entities/app_security_settings.dart';
import '../../../settings/presentation/settings_screen.dart';
import '../../application/credentials_provider.dart';
import '../../domain/entities/credential.dart';
import '../vault/vault_list.dart';
import '../widgets/password_generator_panel.dart';

/// La revisión de la bóveda. Corre otra vez cuando cambian las credenciales.
/// [checkBreaches] es el interruptor de filtraciones en línea (HIBP).
final auditResultsProvider = FutureProvider.autoDispose
    .family<List<AuditIssue>, bool>((ref, checkBreaches) {
      ref.watch(credentialsNotifierProvider);
      return getIt<SecurityAuditService>().runAudit(
        checkBreaches: checkBreaches,
      );
    });

/// Los grupos de la lista de Seguridad, del más grave al menos grave.
enum AuditGroup {
  breached,
  weak,
  reused,
  rotation;

  static AuditGroup of(AuditIssueType type) => switch (type) {
    AuditIssueType.breached => AuditGroup.breached,
    AuditIssueType.tooShort ||
    AuditIssueType.weakLettersOnly ||
    AuditIssueType.weakNumbersOnly ||
    AuditIssueType.noPassword => AuditGroup.weak,
    AuditIssueType.reused => AuditGroup.reused,
    AuditIssueType.rotationDue || AuditIssueType.stale => AuditGroup.rotation,
  };

  SafetyTone get tone =>
      this == AuditGroup.breached ? SafetyTone.breach : SafetyTone.weak;

  IconData get icon => switch (this) {
    AuditGroup.breached => Icons.error_outline,
    AuditGroup.weak => Icons.warning_amber_outlined,
    AuditGroup.reused => Icons.content_copy_outlined,
    AuditGroup.rotation => Icons.update,
  };

  String label(AppLocalizations l) => switch (this) {
    AuditGroup.breached => l.securityGroupBreached,
    AuditGroup.weak => l.securityGroupWeak,
    AuditGroup.reused => l.securityGroupReused,
    AuditGroup.rotation => l.securityGroupRotation,
  };
}

/// El grupo que filtra la lista de Seguridad (`null` = todos). Vive fuera de
/// la pantalla para que el aviso de rotación la abra ya filtrada.
final securityFilterProvider =
    NotifierProvider<SecurityFilterNotifier, AuditGroup?>(
      SecurityFilterNotifier.new,
    );

class SecurityFilterNotifier extends Notifier<AuditGroup?> {
  @override
  AuditGroup? build() => null;

  void set(AuditGroup? group) => state = group;
}

/// Seguridad (PAN-6), igual en el celular y en el escritorio: la salud de la
/// bóveda arriba (los conteos filtran), lo que hay que arreglar por estado y
/// lo más grave primero, el interruptor de filtraciones en línea y unas pocas
/// herramientas. [onOpen] abre una credencial (su detalle).
class SecurityView extends ConsumerWidget {
  const SecurityView({super.key, required this.onOpen});

  final ValueChanged<Credential> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final p = context.palette;
    final settings = ref.watch(settingsNotifierProvider).value;
    final online = settings?.hibpCheckEnabled ?? false;
    final audit = ref.watch(auditResultsProvider(online));
    final filter = ref.watch(securityFilterProvider);
    final credentials = ref.watch(credentialsNotifierProvider).value ?? const [];

    void toggleOnline(bool on) {
      final current = settings ?? AppSecuritySettings.defaults();
      ref
          .read(settingsNotifierProvider.notifier)
          .save(current.copyWith(hibpCheckEnabled: on));
    }

    final body = <Widget>[];
    final issues = audit.value;
    if (issues == null) {
      body.add(
        audit.hasError
            ? Notice(
                title: l.commonErrorDetail('${audit.error}'),
                tone: SafetyTone.breach,
              )
            : Padding(
                padding: const EdgeInsets.all(AppSpace.xxl),
                child: Center(
                  child: CircularProgressIndicator(color: p.ink),
                ),
              ),
      );
    } else {
      body.addAll(
        _results(context, ref, l, issues, credentials, filter, online),
      );
    }

    body.addAll([
      SectionLabel(l.securityOnlineTitle),
      SettingGroup(
        footnote: l.securityOnlineFootnote,
        children: [
          SettingToggle(
            icon: Icons.travel_explore_outlined,
            label: l.securityOnlineToggle,
            detail: l.securityOnlineDetail,
            value: online,
            onChanged: toggleOnline,
          ),
        ],
      ),
      SectionLabel(l.securityToolsTitle),
      SettingGroup(
        children: [
          SettingLink(
            icon: Icons.password_outlined,
            label: l.securityHubGenerator,
            detail: l.securityHubGeneratorDesc,
            onTap: () => _openGenerator(context),
          ),
          // Hasta PAN-8, que los pasa a Ajustes.
          SettingLink(
            icon: Icons.folder_zip_outlined,
            label: l.navSecureFiles,
            detail: l.securityHubSecureFilesDesc,
            onTap: () => context.push(AppRoutes.secureFiles),
          ),
          SettingLink(
            icon: Icons.restore,
            label: l.recoveryTitle,
            detail: l.securityHubRecoveryDesc,
            onTap: () => context.push(AppRoutes.recovery),
          ),
        ],
      ),
    ]);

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
          children: body,
        ),
      ),
    );
  }

  List<Widget> _results(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l,
    List<AuditIssue> issues,
    List<Credential> credentials,
    AuditGroup? filter,
    bool online,
  ) {
    // Por grupo, una vez cada credencial y con su motivo más grave.
    final byGroup = <AuditGroup, Map<String, AuditIssue>>{
      for (final g in AuditGroup.values) g: {},
    };
    for (final i in issues) {
      byGroup[AuditGroup.of(i.type)]!.putIfAbsent(i.credential.id, () => i);
    }
    final flagged = {for (final i in issues) i.credential.id};
    final audited = credentials.where(_audited).length;
    final sound = (audited - flagged.length).clamp(0, audited);

    int count(AuditGroup g) => byGroup[g]!.length;
    void pick(AuditGroup g) => ref
        .read(securityFilterProvider.notifier)
        .set(filter == g ? null : g);

    final verdict = count(AuditGroup.breached) > 0
        ? l.securityVerdictBreached(count(AuditGroup.breached))
        : count(AuditGroup.weak) > 0
        ? l.securityVerdictWeak(count(AuditGroup.weak))
        : count(AuditGroup.reused) > 0
        ? l.securityVerdictReused(count(AuditGroup.reused))
        : count(AuditGroup.rotation) > 0
        ? l.securityVerdictRotation(count(AuditGroup.rotation))
        : l.securityVerdictAllGood;

    final out = <Widget>[
      HealthSummary(
        title: l.auditScoreTitle,
        score: _score(issues),
        scoreLabel: l.securityScoreLabel(_score(issues)),
        verdict: verdict,
        footnote: online ? l.securityCheckedOnline : l.securityCheckedOffline,
        counts: [
          for (final g in AuditGroup.values)
            HealthCount(
              label: g.label(l),
              count: count(g),
              tone: g.tone,
              icon: g.icon,
              selected: filter == g,
              onTap: () => pick(g),
            ),
          HealthCount(
            label: l.securityGroupSound,
            count: sound,
            tone: SafetyTone.sound,
          ),
        ],
      ),
    ];

    final shown = [
      for (final g in AuditGroup.values)
        if ((filter == null || filter == g) && count(g) > 0) g,
    ];
    if (filter != null) {
      out.add(
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.md),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: PaperButton.quiet(
              label: l.securityShowAll,
              icon: Icons.filter_alt_off_outlined,
              onPressed: () =>
                  ref.read(securityFilterProvider.notifier).set(null),
            ),
          ),
        ),
      );
    }
    if (shown.isEmpty) {
      out.add(
        EmptyNote(
          icon: Icons.verified_outlined,
          title: filter == null ? l.auditAllGoodTitle : l.securityGroupEmpty,
          message: filter == null ? l.auditAllGoodDesc : null,
        ),
      );
    }
    for (final g in shown) {
      out.add(SectionLabel('${g.label(l)} · ${count(g)}'));
      for (final issue in byGroup[g]!.values) {
        final c = issue.credential;
        out.add(
          CredentialRow(
            icon: credentialTypeIcon(c.type),
            title: c.title,
            subtitle: vaultSubtitle(c),
            status: StatePill(label: _reason(l, issue), tone: g.tone),
            favorite: c.isFavorite,
            favoriteLabel: l.a11yFavorite,
            onTap: () => onOpen(c),
          ),
        );
      }
    }
    return out;
  }

  /// Lo que revisa la auditoría (las notas, los autenticadores, las passkeys y
  /// las llaves SSH no llevan contraseña que revisar).
  static bool _audited(Credential c) =>
      c.type != CredentialType.secureNote &&
      c.type != CredentialType.totp &&
      c.type != CredentialType.passkey &&
      c.type != CredentialType.sshKey;

  /// De 100 hacia abajo, con más peso lo más grave.
  static int _score(List<AuditIssue> issues) {
    var penalty = 0;
    for (final i in issues) {
      penalty += switch (i.severity) {
        AuditSeverity.critical => 15,
        AuditSeverity.warning => 8,
        AuditSeverity.info => 3,
      };
    }
    return (100 - penalty).clamp(0, 100);
  }

  /// El motivo, corto, para la pastilla de la fila.
  static String _reason(AppLocalizations l, AuditIssue i) => switch (i.type) {
    AuditIssueType.breached => l.securityReasonBreached(i.breachCount),
    AuditIssueType.tooShort => l.securityReasonShort,
    AuditIssueType.weakLettersOnly ||
    AuditIssueType.weakNumbersOnly => l.strengthWeak,
    AuditIssueType.noPassword => l.securityReasonNoPassword,
    AuditIssueType.reused => l.healthReused,
    AuditIssueType.rotationDue => l.securityReasonRotation(i.daysOverdue),
    AuditIssueType.stale => l.securityReasonStale(i.daysSinceUpdate),
  };

  Future<void> _openGenerator(BuildContext context) {
    final l = AppLocalizations.of(context);
    return showPaperSheet<void>(
      context,
      title: l.generatorSheetTitle,
      builder: (_) => _GeneratorSheet(host: context),
    );
  }
}

/// El generador suelto: la contraseña, el panel del formulario (PAN-4) y
/// "Copiar", que la deja en el portapapeles con su cuenta regresiva.
class _GeneratorSheet extends StatefulWidget {
  const _GeneratorSheet({required this.host});

  /// La pantalla de abajo: el aviso del portapapeles sale ahí, tras cerrar.
  final BuildContext host;

  @override
  State<_GeneratorSheet> createState() => _GeneratorSheetState();
}

class _GeneratorSheetState extends State<_GeneratorSheet> {
  final _value = TextEditingController();

  @override
  void dispose() {
    _value.clear();
    _value.dispose();
    super.dispose();
  }

  Future<void> _copy() async {
    final l = AppLocalizations.of(context);
    final value = _value.text;
    if (value.isEmpty) return;
    Navigator.of(context).pop();
    if (!widget.host.mounted) return;
    await showClipboardCountdownSnackBar(
      context: widget.host,
      label: l.generatorSheetTitle,
      value: value,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _value,
          readOnly: true,
          maxLines: null,
          style: AppTheme.mono(t.bodyLarge),
          decoration: InputDecoration(labelText: l.fieldPassword),
        ),
        const SizedBox(height: AppSpace.md),
        PasswordGeneratorPanel(target: _value),
        const SizedBox(height: AppSpace.md),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _value,
          builder: (context, v, _) => Align(
            alignment: AlignmentDirectional.centerEnd,
            child: PaperButton(
              label: l.securityGeneratorCopy,
              icon: Icons.content_copy_outlined,
              onPressed: v.text.isEmpty ? null : _copy,
            ),
          ),
        ),
      ],
    );
  }
}
