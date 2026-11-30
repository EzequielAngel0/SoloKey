import 'package:material_ui/material_ui.dart';

import '../../../app/di/injection.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/kit/kit.dart';
import '../../vault_access/presentation/widgets/access_layout.dart';
import '../infrastructure/autofill_settings_service.dart';

/// Autocompletar en otras apps (Android, PAN-8): si SoloKey ya es el servicio del sistema, y si no, los tres
/// pasos y el boton a los ajustes de Android. Al volver de ellos se comprueba solo.
class AutofillOnboardingScreen extends StatefulWidget {
  const AutofillOnboardingScreen({super.key});

  @override
  State<AutofillOnboardingScreen> createState() =>
      _AutofillOnboardingScreenState();
}

class _AutofillOnboardingScreenState extends State<AutofillOnboardingScreen>
    with WidgetsBindingObserver {
  final _service = getIt<AutofillSettingsService>();
  bool _enabled = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    setState(() => _loading = true);
    final enabled = await _service.isAutofillEnabled();
    if (mounted) {
      setState(() {
        _enabled = enabled;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final p = context.palette;
    final t = Theme.of(context).textTheme;

    final steps = [
      (l.autofillStep1Title, l.autofillStep1Sub),
      (l.autofillStep2Title, l.autofillStep2Sub),
      (l.autofillStep3Title, l.autofillStep3Sub),
    ];
    final features = [
      (Icons.bolt_outlined, l.autofillFeatureDetection),
      (Icons.fingerprint, l.autofillFeatureBiometric),
      (Icons.shield_outlined, l.autofillFeatureNeverExposed),
    ];

    return Scaffold(
      appBar: PaperTopBar(
        title: l.autofillOnboardingTitle,
        textScale: MediaQuery.textScalerOf(context).scale(1),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.lg,
              AppSpace.lg,
              AppSpace.lg,
              AppSpace.xxl,
            ),
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: _loading
                    ? SizedBox.square(
                        dimension: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: p.ink,
                        ),
                      )
                    : StatePill(
                        label: _enabled
                            ? l.autofillStatusActive
                            : l.autofillStatusInactive,
                        tone: _enabled ? SafetyTone.sound : SafetyTone.neutral,
                        icon: _enabled ? Icons.check : Icons.remove,
                      ),
              ),
              const SizedBox(height: AppSpace.lg),
              AccessHeader(
                showMark: false,
                title: _enabled ? l.autofillActiveTitle : l.autofillEnableTitle,
                subtitle: _enabled
                    ? l.autofillActiveDesc
                    : l.autofillEnableDesc,
              ),
              const SizedBox(height: AppSpace.xl),
              if (!_enabled) ...[
                PaperCard(
                  child: Column(
                    children: [
                      for (final (i, (title, sub)) in steps.indexed) ...[
                        if (i > 0) const SizedBox(height: AppSpace.md),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: p.ink,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                '${i + 1}',
                                style: t.labelLarge!.copyWith(color: p.onInk),
                              ),
                            ),
                            const SizedBox(width: AppSpace.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    style: t.titleSmall!.copyWith(color: p.ink),
                                  ),
                                  Text(
                                    sub,
                                    style: t.bodySmall!.copyWith(
                                      color: p.inkSoft,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.xl),
                PaperButton(
                  label: l.autofillOpenSettings,
                  icon: Icons.open_in_new,
                  expand: true,
                  onPressed: _service.openAutofillSettings,
                ),
                const SizedBox(height: AppSpace.sm),
                PaperButton.quiet(
                  label: l.autofillVerifyStatus,
                  expand: true,
                  onPressed: _loading ? null : _check,
                ),
              ] else
                PaperCard(
                  child: Column(
                    children: [
                      for (final (i, (icon, label)) in features.indexed) ...[
                        if (i > 0) const SizedBox(height: AppSpace.md),
                        Row(
                          children: [
                            Icon(icon, color: p.inkSoft, size: 20),
                            const SizedBox(width: AppSpace.md),
                            Expanded(
                              child: Text(
                                label,
                                style: t.bodyMedium!.copyWith(color: p.ink),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
