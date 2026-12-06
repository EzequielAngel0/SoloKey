import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/di/injection.dart';
import '../../../core/infrastructure/security/double_envelope_service.dart';
import '../../../core/infrastructure/vault/vault_store.dart';
import '../../../core/presentation/layouts/desktop_layout_state.dart';
import '../../../core/presentation/layouts/responsive_layout.dart';
import '../../../core/services/biometric_auth_service.dart';
import '../../../core/utils/auth_helper.dart';
import '../../../l10n/app_localizations.dart';
import '../../../router/app_router.dart';
import '../../../shared/widgets/clipboard_countdown.dart';
import '../../../shared/widgets/kit/kit.dart';
import '../application/credential_health_provider.dart';
import '../application/credentials_provider.dart';
import '../domain/entities/credential.dart';
import '../domain/repositories/i_credential_repository.dart';
import 'widgets/move_to_folder.dart';
import '../../../shared/widgets/capture_shield.dart';

/// El nombre de cada tipo, dicho como lo dice la bóveda.
String credentialTypeName(CredentialType t, AppLocalizations l) => switch (t) {
  CredentialType.password => l.typePassword,
  CredentialType.apiKey => l.typeApiKey,
  CredentialType.secureNote => l.typeSecureNote,
  CredentialType.totp => l.typeTotp,
  CredentialType.passkey => l.typePasskey,
  CredentialType.sshKey => l.typeSshKey,
};

/// Detalle de una credencial (PAN-3): lo que más se usa de cada tipo, grande y
/// arriba, con copiar a la vista; las acciones abajo como botones, sin menús.
/// En el celular es una ruta; en el escritorio, el panel derecho.
class CredentialDetailScreen extends ConsumerWidget {
  const CredentialDetailScreen({super.key, required this.credentialId});
  final String credentialId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final credentialsAsync = ref.watch(credentialsNotifierProvider);

    return credentialsAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) =>
          Scaffold(body: Center(child: Text(l.commonErrorDetail('$e')))),
      data: (creds) {
        final cred = creds.where((c) => c.id == credentialId).firstOrNull;
        if (cred == null) {
          return Scaffold(
            appBar: const PaperTopBar(title: ''),
            body: EmptyNote(
              icon: Icons.search_off_outlined,
              title: l.detailNotFound,
            ),
          );
        }
        return _DetailView(credential: cred);
      },
    );
  }
}

class _DetailView extends ConsumerWidget {
  const _DetailView({required this.credential});
  final Credential credential;

  bool _desktop(BuildContext context) => ResponsiveLayout.isDesktop(context);

  void _closePane(WidgetRef ref) {
    ref.read(desktopSelectedCredentialIdProvider.notifier).state = null;
    ref.read(desktopRightPaneModeProvider.notifier).state = RightPaneMode.none;
  }

  void _edit(BuildContext context, WidgetRef ref) {
    if (_desktop(context)) {
      ref.read(desktopRightPaneModeProvider.notifier).state =
          RightPaneMode.edit;
    } else {
      context.push(AppRoutes.credentialEdit.replaceFirst(':id', credential.id));
    }
  }

  void _toggleHidden(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final hide = !credential.isHidden;
    ref
        .read(credentialsNotifierProvider.notifier)
        .setHidden(credential.id, hide);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(hide ? l.detailHidden : l.detailUnhidden)),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final confirmed = await showPaperConfirm(
      context,
      title: l.detailDeleteTitle,
      message: l.detailDeleteBody(credential.title),
      confirmLabel: l.commonDelete,
      cancelLabel: l.commonCancel,
      destructive: true,
      icon: Icons.delete_outline,
    );
    if (!confirmed || !context.mounted) return;
    final auth = await AuthHelper.requireAuth(
      context,
      reason: l.detailDeleteAuthReason,
    );
    if (!auth) return;
    await ref.read(credentialsNotifierProvider.notifier).delete(credential.id);
    if (!context.mounted) return;
    if (_desktop(context)) {
      _closePane(ref);
    } else {
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final c = credential;
    final health = ref.watch(credentialHealthProvider)[c.id];
    final desktop = _desktop(context);

    final fields = _fields(l);

    return Scaffold(
      appBar: PaperTopBar(
        title: c.title,
        textScale: MediaQuery.textScalerOf(context).scale(1),
        // El panel derecho no tiene pila de rutas: su "atrás" es cerrar.
        leading: desktop
            ? IconButton(
                icon: const Icon(Icons.close),
                tooltip: l.commonClose,
                onPressed: () => _closePane(ref),
              )
            : null,
        actions: [
          IconButton(
            icon: Icon(c.isFavorite ? Icons.star : Icons.star_border),
            tooltip: c.isFavorite
                ? l.detailRemoveFavorite
                : l.detailAddFavorite,
            onPressed: () => ref
                .read(credentialsNotifierProvider.notifier)
                .updateCredential(c.copyWith(isFavorite: !c.isFavorite)),
          ),
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: l.commonEdit,
            onPressed: () => _edit(context, ref),
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.lg,
              AppSpace.lg,
              AppSpace.lg,
              AppSpace.xxl,
            ),
            children: [
              _Header(credential: c, health: health),
              const SizedBox(height: AppSpace.lg),
              if (c.type == CredentialType.totp && c.hasPassword) ...[
                _TotpCard(
                  id: c.id,
                  secret: c.password ?? '',
                  issuer: c.title,
                  account: c.username ?? '',
                ),
                const SizedBox(height: AppSpace.lg),
              ],
              if (c.type == CredentialType.secureNote &&
                  c.hasSecret(SecretPath.notes)) ...[
                _NoteBody(credential: c),
                const SizedBox(height: AppSpace.lg),
              ],
              if (fields.isNotEmpty)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < fields.length; i++) ...[
                      if (i > 0)
                        Divider(height: 1, color: context.palette.ruleSoft),
                      fields[i],
                    ],
                  ],
                ),
              if (c.type == CredentialType.passkey) ...[
                const SizedBox(height: AppSpace.md),
                Text(
                  l.detailPasskeyHandleNote,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.palette.inkSoft,
                  ),
                ),
              ],
              _RotationNotice(credential: c),
              const SizedBox(height: AppSpace.xl),
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                children: [
                  PaperButton.secondary(
                    label: l.cardMoveToFolder,
                    icon: Icons.drive_file_move_outlined,
                    onPressed: () => moveCredentialToFolder(context, ref, c),
                  ),
                  PaperButton.secondary(
                    label: c.isHidden ? l.detailUnhide : l.detailHide,
                    icon: c.isHidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    onPressed: () => _toggleHidden(context, ref),
                  ),
                  if (c.type == CredentialType.password ||
                      c.type == CredentialType.apiKey)
                    PaperButton.secondary(
                      label: l.detailViewHistory,
                      icon: Icons.history,
                      onPressed: () => context.push(
                        AppRoutes.passwordHistory.replaceAll(':id', c.id),
                      ),
                    ),
                  PaperButton.destructive(
                    label: l.commonDelete,
                    icon: Icons.delete_outline,
                    onPressed: () => _confirmDelete(context, ref),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Los campos de cada tipo, el más usado primero. Los secretos se revelan y
  /// se copian con huella o Windows Hello; lo demás se copia directo.
  List<Widget> _fields(AppLocalizations l) {
    final c = credential;
    final rows = <Widget>[];
    void plain(String label, String? value, {bool mono = false, String? url}) {
      if (value == null || value.trim().isEmpty) return;
      rows.add(_Field(label: label, value: value, mono: mono, openUrl: url));
    }

    // SEC-007: el secreto puede venir redactado (vacío); el campo lo pide al
    // núcleo por su ruta al revelar o copiar.
    void secret(String label, String path) {
      if (!c.hasSecret(path)) return;
      rows.add(
        _Field(
          label: label,
          value: c.loadedSecret(path) ?? '',
          path: path,
          secret: true,
          doubleEncrypted: c.isDoubleEncrypted,
          credentialId: c.id,
        ),
      );
    }

    switch (c.type) {
      case CredentialType.password:
        plain(l.fieldUsername, c.username);
        secret(l.fieldPassword, SecretPath.password);
      case CredentialType.apiKey:
        plain(l.fieldUsername, c.username);
        secret(l.typeApiKey, SecretPath.password);
      case CredentialType.totp:
        plain(l.fieldUsername, c.username);
        secret(l.detailTotpSecret, SecretPath.password);
      case CredentialType.sshKey:
        final m = c.sshKeyMetadata;
        if (m != null) {
          plain(l.fieldKeyType, m.keyType);
          plain(l.fieldPublicKey, m.publicKey, mono: true);
          secret(l.fieldPrivateKey, SecretPath.sshPrivateKey);
          secret(l.fieldKeyPassphrase, SecretPath.sshPassphrase);
        }
      case CredentialType.passkey:
        // El identificador cifrado de la llave privada (c.password) nunca se
        // muestra: es un dato interno.
        plain(l.fieldUsername, c.username);
        final m = c.passkeyMetadata;
        if (m != null) {
          plain(l.passkeyDomain, m.rpId);
          plain(l.passkeyService, m.rpName);
          plain(l.passkeyCredentialId, m.credentialId, mono: true);
        }
      case CredentialType.secureNote:
        break;
    }

    final site = c.website;
    if (site != null && site.trim().isNotEmpty) {
      plain(l.fieldWebsite, site, url: site);
    }
    for (final (i, f) in c.customFields.indexed) {
      if (f.isSecret) {
        secret(f.label, SecretPath.customField(i));
      } else {
        plain(f.label, f.value);
      }
    }
    if (c.type != CredentialType.secureNote) plain(l.fieldNotes, c.notes);
    return rows;
  }
}

/// Icono del tipo, su nombre y los estados (débil, repetida) en pastillas.
class _Header extends StatelessWidget {
  const _Header({required this.credential, required this.health});
  final Credential credential;
  final Set<CredentialHealth>? health;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final l = AppLocalizations.of(context);
    final weak = health?.contains(CredentialHealth.weak) ?? false;
    final reused = health?.contains(CredentialHealth.reused) ?? false;

    return Wrap(
      spacing: AppSpace.md,
      runSpacing: AppSpace.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpace.md),
          decoration: BoxDecoration(
            color: p.inset,
            borderRadius: AppRadius.cardAll,
          ),
          child: Icon(credentialTypeIcon(credential.type), color: p.ink),
        ),
        Text(
          credentialTypeName(credential.type, l),
          style: t.titleSmall?.copyWith(color: p.inkSoft),
        ),
        if (reused) StatePill(label: l.healthReused, tone: SafetyTone.weak),
        if (weak) StatePill(label: l.strengthWeak, tone: SafetyTone.weak),
      ],
    );
  }
}

/// El cuerpo de una nota segura, lo que se abrió para leer. Es secreto
/// (SEC-007): si vino redactado se pide al núcleo al abrir y vive solo en
/// este estado; mientras se ve, la ventana sale de las capturas (SEC-018).
class _NoteBody extends StatefulWidget {
  const _NoteBody({required this.credential});
  final Credential credential;

  @override
  State<_NoteBody> createState() => _NoteBodyState();
}

class _NoteBodyState extends State<_NoteBody> {
  String? _body;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _NoteBody old) {
    super.didUpdateWidget(old);
    if (old.credential.id != widget.credential.id ||
        old.credential.notes != widget.credential.notes) {
      _load();
    }
  }

  Future<void> _load() async {
    final c = widget.credential;
    final loaded = c.notes ?? '';
    if (loaded.isNotEmpty) return setState(() => _body = loaded);
    setState(() => _body = null);
    final body = await getIt<ICredentialRepository>().revealSecret(
      c.id,
      SecretPath.notes,
    );
    if (mounted && widget.credential.id == c.id) setState(() => _body = body);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final body = _body;
    return CaptureShield(
      active: body != null && body.isNotEmpty,
      child: PaperSection(
        title: l.fieldNotes,
        trailing: body == null || body.isEmpty
            ? null
            : CopyButton(
                tooltip: l.detailCopyField(l.fieldNotes),
                onCopy: () => showClipboardCountdownSnackBar(
                  context: context,
                  label: l.fieldNotes,
                  value: body,
                ),
              ),
        child: SelectableText(
          body ?? '',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ),
    );
  }
}

/// Un campo: su nombre arriba, el valor completo abajo (baja de renglón en vez
/// de cortarse) y a la derecha sus acciones a la vista.
class _Field extends StatefulWidget {
  const _Field({
    required this.label,
    required this.value,
    this.secret = false,
    this.mono = false,
    this.doubleEncrypted = false,
    this.credentialId = '',
    this.path,
    this.openUrl,
  });

  final String label;

  /// El valor cargado; vacío si el secreto vino redactado (SEC-007).
  final String value;

  /// Ruta del secreto en el núcleo ([SecretPath]) para pedirlo al revelar.
  final String? path;
  final bool secret;
  final bool mono;
  final bool doubleEncrypted;
  final String credentialId;
  final String? openUrl;

  @override
  State<_Field> createState() => _FieldState();
}

class _FieldState extends State<_Field> with WidgetsBindingObserver {
  // Un secreto revelado se vuelve a ocultar a los 30 s (y al ir a segundo
  // plano): el texto en claro no se queda en pantalla ni en RAM.
  static const _revealHold = 30;

  bool _revealed = false;
  String? _plain;
  bool _decrypting = false;
  Timer? _timer;
  int _left = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(covariant _Field old) {
    super.didUpdateWidget(old);
    // El escritorio reusa este estado al cambiar de credencial.
    if (old.value != widget.value ||
        old.credentialId != widget.credentialId ||
        old.path != widget.path) {
      _hide();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _revealed) _hide();
  }

  /// Único lugar que oculta y borra el texto descifrado.
  void _hide() {
    _timer?.cancel();
    _timer = null;
    if (!mounted) return;
    setState(() {
      _revealed = false;
      _plain = null;
      _left = 0;
    });
  }

  /// SEC-007: el valor guardado (en claro o con doble cifrado). Si vino
  /// redactado, se pide al núcleo en este momento y no queda en el estado.
  Future<String?> _stored() async {
    if (widget.value.isNotEmpty) return widget.value;
    final path = widget.path;
    if (path == null) return null;
    return getIt<ICredentialRepository>().revealSecret(
      widget.credentialId,
      path,
    );
  }

  /// El valor en claro, ya autorizado: los de doble cifrado piden huella o el
  /// PIN de la entrada; los demás, la huella o Windows Hello ([reason]).
  Future<String?> _plainValue(String reason) async {
    if (widget.doubleEncrypted && _plain != null) return _plain;
    final l = AppLocalizations.of(context);
    setState(() => _decrypting = true);
    try {
      final stored = await _stored();
      if (stored == null || stored.isEmpty || !mounted) return null;
      if (!widget.doubleEncrypted || !stored.startsWith('double_enc_v1:')) {
        setState(() => _decrypting = false);
        final ok = await AuthHelper.requireAuth(context, reason: reason);
        return ok ? stored : null;
      }
      final envelope = getIt<DoubleEnvelopeService>();
      final savedPin = await envelope.getPinFromSecureStorage(
        widget.credentialId,
      );
      if (savedPin != null &&
          await getIt<BiometricAuthService>().authenticate(
            reason: l.secretDecryptAuthReason,
          )) {
        final plain = await envelope.decryptField(
          encryptedValue: stored,
          pin: savedPin,
        );
        if (mounted) setState(() => _plain = plain);
        return plain;
      }
      if (!mounted) return null;
      final pin = await _askPin();
      if (pin == null || pin.isEmpty) return null;
      final plain = await envelope.decryptField(
        encryptedValue: stored,
        pin: pin,
      );
      if (mounted) setState(() => _plain = plain);
      return plain;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.secretDecryptError('$e'))));
      }
      return null;
    } finally {
      if (mounted) setState(() => _decrypting = false);
    }
  }

  Future<String?> _askPin() {
    final l = AppLocalizations.of(context);
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l.pinDialogTitle),
        content: TextField(
          controller: controller,
          obscureText: true,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: l.pinDialogLabel),
          onSubmitted: (v) => Navigator.pop(dialog, v),
        ),
        actions: [
          PaperButton.quiet(
            label: l.commonCancel,
            onPressed: () => Navigator.pop(dialog),
          ),
          PaperButton(
            label: l.commonAccept,
            onPressed: () => Navigator.pop(dialog, controller.text),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  Future<void> _copy() async {
    final l = AppLocalizations.of(context);
    final plain = widget.secret
        ? await _plainValue(l.vaultCopyAuthReason)
        : widget.value;
    if (plain == null || !mounted) return;
    await showClipboardCountdownSnackBar(
      context: context,
      label: widget.label,
      value: plain,
    );
  }

  Future<void> _toggleReveal() async {
    if (_revealed) return _hide();
    final plain = await _plainValue(
      AppLocalizations.of(context).detailRevealAuthReason,
    );
    if (plain == null || !mounted) return;
    setState(() {
      _plain = plain;
      _revealed = true;
      _left = _revealHold;
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _left--);
      if (_left <= 0) _hide();
    });
  }

  Future<void> _open() async {
    final l = AppLocalizations.of(context);
    var url = widget.openUrl!.trim();
    if (!url.contains('://')) url = 'https://$url';
    final uri = Uri.tryParse(url);
    var ok = false;
    if (uri != null) {
      try {
        ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {
        ok = false;
      }
    }
    if (!ok && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l.detailOpenSiteError)));
    }
  }

  @override
  Widget build(BuildContext context) =>
      CaptureShield(active: widget.secret && _revealed, child: _build(context));

  Widget _build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final l = AppLocalizations.of(context);

    final Widget value;
    if (_decrypting) {
      value = Text(l.secretDecrypting, style: t.bodyLarge);
    } else if (widget.secret) {
      value = SecretText(
        value: _plain ?? widget.value,
        revealed: _revealed,
        style: t.bodyLarge,
      );
    } else {
      value = SelectableText(
        widget.value,
        style: widget.mono ? AppTheme.mono(t.bodyLarge) : t.bodyLarge,
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: AppSpace.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.label,
                  style: t.labelMedium?.copyWith(color: p.inkSoft),
                ),
                const SizedBox(height: AppSpace.xs),
                value,
                if (_revealed && _left > 0) ...[
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    l.detailHideCountdown(_left),
                    style: t.bodySmall?.copyWith(color: p.inkFaint),
                  ),
                ],
              ],
            ),
          ),
          if (widget.openUrl != null)
            IconButton(
              icon: const Icon(Icons.open_in_new),
              tooltip: l.detailOpenSite,
              onPressed: _open,
            ),
          if (widget.secret)
            IconButton(
              icon: Icon(
                _revealed
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
              tooltip: _revealed ? l.detailHideSecret : l.detailRevealSecret,
              onPressed: _toggleReveal,
            ),
          CopyButton(tooltip: l.detailCopyField(widget.label), onCopy: _copy),
        ],
      ),
    );
  }
}

/// El código TOTP en vivo, lo primero que se ve. Copiar el código no pide
/// huella (decisión del dueño, como en la lista); mostrar el QR sí.
class _TotpCard extends StatefulWidget {
  const _TotpCard({
    required this.id,
    required this.secret,
    required this.issuer,
    required this.account,
  });

  final String id;

  /// Solo para el QR de exportar (vacio si vino redactado: se pide al nucleo
  /// al abrirlo, SEC-007); el codigo lo calcula el nucleo con [id].
  final String secret;
  final String issuer;
  final String account;

  @override
  State<_TotpCard> createState() => _TotpCardState();
}

class _TotpCardState extends State<_TotpCard> {
  late Timer _timer;
  bool _ready = false;
  String? _code;
  int _left = 30;
  int _period = 30;

  @override
  void initState() {
    super.initState();
    _tick();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void didUpdateWidget(covariant _TotpCard old) {
    super.didUpdateWidget(old);
    if (old.secret != widget.secret || old.id != widget.id) _tick();
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  /// El codigo y lo que le queda los da el nucleo (NUC-8).
  Future<void> _tick() async {
    final now = await getIt<VaultStore>().totpNow(widget.id);
    if (!mounted) return;
    setState(() {
      _ready = true;
      _code = now?.code;
      if (now != null) {
        _left = now.secondsLeft;
        _period = now.period;
      }
    });
  }

  /// `otpauth://totp/...` para que otro autenticador importe la semilla.
  String _otpauthUri(String seed) {
    // Si el campo ya es el enlace (importado de un CSV), va tal cual: trae su algoritmo, digitos y periodo.
    final stored = seed.trim();
    if (stored.toLowerCase().startsWith('otpauth://')) return stored;
    final issuer = widget.issuer.trim();
    final account = widget.account.trim();
    final source = account.isEmpty ? issuer : '$issuer:$account';
    final label = Uri.encodeComponent(source.isEmpty ? 'TOTP' : source);
    final params = [
      'secret=${stored.replaceAll(RegExp(r'\s|-'), '').toUpperCase()}',
      if (issuer.isNotEmpty) 'issuer=${Uri.encodeComponent(issuer)}',
      'algorithm=SHA1',
      'digits=6',
      'period=30',
    ];
    return 'otpauth://totp/$label?${params.join('&')}';
  }

  Future<void> _showQr() async {
    final l = AppLocalizations.of(context);
    final ok = await AuthHelper.requireAuth(
      context,
      reason: l.detailTotpExportQrAuthReason,
    );
    if (!ok || !mounted) return;
    // SEC-007: la semilla se pide al nucleo al abrir y solo vive en la hoja.
    final seed = widget.secret.isNotEmpty
        ? widget.secret
        : await getIt<ICredentialRepository>().revealSecret(
            widget.id,
            SecretPath.password,
          );
    if (seed == null || seed.isEmpty || !mounted) return;
    // El QR se lee mejor oscuro sobre claro: va siempre en la hoja del tema
    // claro, también en oscuro (un token, no un color fijo).
    const qr = AppPalette.light;
    final uri = _otpauthUri(seed);
    await showPaperSheet<void>(
      context,
      title: l.detailTotpExportQrTitle,
      builder: (sheet) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpace.lg),
              decoration: BoxDecoration(
                color: qr.sheet,
                borderRadius: AppRadius.cardAll,
              ),
              child: CaptureShield(
                // SEC-018: el QR lleva la semilla del autenticador.
                active: true,
                child: QrImageView(
                  data: uri,
                  size: 220,
                  backgroundColor: qr.sheet,
                  eyeStyle: QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: qr.ink,
                  ),
                  dataModuleStyle: QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: qr.ink,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpace.lg),
            Notice(title: l.detailTotpExportQrWarning, tone: SafetyTone.weak),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final code = _code;
    return PaperSection(
      title: l.totpTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!_ready)
            const SizedBox.shrink()
          else if (code == null)
            Notice(title: l.totpInvalid, tone: SafetyTone.breach)
          else
            TotpCode(code: code, secondsLeft: _left, period: _period),
          if (code != null) ...[
            const SizedBox(height: AppSpace.lg),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                PaperButton(
                  label: l.detailCopyCode,
                  icon: Icons.content_copy_outlined,
                  onPressed: () => showClipboardCountdownSnackBar(
                    context: context,
                    label: l.totpClipboardLabel,
                    value: code,
                  ),
                ),
                PaperButton.quiet(
                  label: l.detailTotpExportQr,
                  icon: Icons.qr_code_2,
                  onPressed: _showQr,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Recordatorio de cambio: ámbar si ya venció, neutro si falta.
class _RotationNotice extends StatelessWidget {
  const _RotationNotice({required this.credential});
  final Credential credential;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = credential;
    final days = switch (c.rotationInterval) {
      'monthly' => 30,
      'quarterly' => 90,
      'semiAnnually' => 180,
      'custom' => c.customRotationDays ?? 30,
      _ => 0,
    };
    if (days == 0) return const SizedBox.shrink();
    final interval = switch (c.rotationInterval) {
      'monthly' => l.rotationMonthly,
      'quarterly' => l.rotationQuarterly,
      'semiAnnually' => l.rotationSemiAnnually,
      _ => l.rotationCustom(days),
    };
    final left = c.updatedAt
        .add(Duration(days: days))
        .difference(DateTime.now())
        .inDays;
    final overdue = left <= 0;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.lg),
      child: Notice(
        tone: overdue ? SafetyTone.weak : SafetyTone.neutral,
        icon: overdue ? null : Icons.schedule_outlined,
        title: overdue ? l.rotationOverdueTitle : l.rotationReminderTitle,
        message: overdue
            ? l.rotationOverdueBody(days)
            : l.rotationReminderBody(left, interval),
      ),
    );
  }
}
