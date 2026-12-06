import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../app/desktop_window.dart';
import '../../../app/di/injection.dart';
import '../../../core/infrastructure/security/double_envelope_service.dart';
import '../../../core/presentation/layouts/desktop_layout_state.dart';
import '../../../core/presentation/layouts/responsive_layout.dart';
import '../../../core/services/ssh_key_generator_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/kit/kit.dart';
import '../../folders/application/folders_provider.dart';
import '../../folders/domain/entities/folder.dart';
import '../application/credentials_provider.dart';
import '../application/duplicate_detector.dart';
import '../domain/entities/credential.dart';
import '../domain/repositories/i_credential_repository.dart';
import '../../../core/infrastructure/rust/api/totp.dart' as core_totp;
import '../infrastructure/screen_qr_scanner.dart';
import 'credential_detail_screen.dart' show credentialTypeName;
import 'qr_scanner_screen.dart';
import '../../folders/presentation/folder_picker.dart';
import '../application/vault_view_provider.dart';
import 'widgets/password_generator_panel.dart';

/// Los tipos que se crean a mano. Las passkeys las crea cada sitio.
const _creatableTypes = [
  CredentialType.password,
  CredentialType.totp,
  CredentialType.apiKey,
  CredentialType.secureNote,
  CredentialType.sshKey,
];

/// Prefijo de un campo con cifrado doble (lo pone [DoubleEnvelopeService]).
const _doubleEnc = 'double_enc_v1:';

/// Crear y editar una credencial (PAN-4, PAN-17), en celular y en el panel
/// derecho del escritorio, directo sobre el papel (sin tarjetas, ADR-0014). El
/// tipo va en pastillas arriba (empieza en Contraseña; al editar queda fijo),
/// la contraseña trae "Generar" dentro del campo y el largo (8 a 256) y los
/// tipos de letra debajo, el autenticador sus botones de QR a la vista, y lo
/// poco usado (campos propios, PIN extra, recordatorio de cambio) se pliega
/// abajo en "Más opciones". Guardar queda fijo abajo. Salir con cambios sin
/// guardar pregunta antes.
class CredentialFormScreen extends ConsumerStatefulWidget {
  const CredentialFormScreen({super.key, this.existingId});
  final String? existingId;

  @override
  ConsumerState<CredentialFormScreen> createState() =>
      _CredentialFormScreenState();
}

class _CredentialFormScreenState extends ConsumerState<CredentialFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _generator = GlobalKey<PasswordGeneratorPanelState>();

  final _titleCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = SecretTextController();
  final _websiteCtrl = TextEditingController();
  final _serviceCtrl = TextEditingController();
  final _apiKeyCtrl = SecretTextController();
  final _endpointCtrl = TextEditingController();
  final _scopesCtrl = TextEditingController();
  final _totpSecretCtrl = SecretTextController();
  final _totpIssuerCtrl = TextEditingController();
  final _sshPrivateKeyCtrl = TextEditingController();
  final _sshPublicKeyCtrl = TextEditingController();
  final _sshPassphraseCtrl = SecretTextController();
  final _pinCtrl = SecretTextController();
  final _customDaysCtrl = TextEditingController();

  CredentialType _type = CredentialType.password;
  String? _folderId;
  bool _isFavorite = false;
  bool _isLoading = false;
  bool _isGeneratingSsh = false;
  bool _moreOpen = false;
  Credential? _existing;
  String _sshKeyType = 'Ed25519';
  bool _isDoubleEncrypted = false;
  bool _savePinBiometrically = false;
  String _rotationInterval = 'none';
  DateTime? _lastRotationPromptedAt;
  final List<_FieldDraft> _drafts = [];

  /// Lo que había al abrir: con él se sabe si hay cambios sin guardar.
  String _baseline = '';

  bool get _isEdit => _existing != null;

  @override
  void initState() {
    super.initState();
    if (widget.existingId != null) {
      _loadExisting();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        // La carpeta que filtra la bóveda es la de la credencial nueva.
        final folderId = ref.read(vaultFolderProvider);
        if (folderId != null) setState(() => _folderId = folderId);
        _captureBaseline();
      });
    }
    _captureBaseline();
  }

  String _snapshot() => [
    _type.name,
    for (final c in _controllers) c.text,
    _sshKeyType,
    _folderId ?? '',
    _rotationInterval,
    '$_isFavorite',
    '$_isDoubleEncrypted',
    '$_savePinBiometrically',
    for (final d in _drafts) '${d.label.text}${d.value.text}${d.secret}',
  ].join('\u0000');

  List<TextEditingController> get _controllers => [
    _titleCtrl,
    _notesCtrl,
    _usernameCtrl,
    _passwordCtrl,
    _websiteCtrl,
    _serviceCtrl,
    _apiKeyCtrl,
    _endpointCtrl,
    _scopesCtrl,
    _totpSecretCtrl,
    _totpIssuerCtrl,
    _sshPrivateKeyCtrl,
    _sshPublicKeyCtrl,
    _sshPassphraseCtrl,
    _pinCtrl,
    _customDaysCtrl,
  ];

  void _captureBaseline() => _baseline = _snapshot();

  bool get _isDirty => _snapshot() != _baseline;

  void _loadExisting() {
    final creds = ref.read(credentialsNotifierProvider).value;
    final c = creds?.where((c) => c.id == widget.existingId).firstOrNull;
    if (c == null) return;
    // SEC-007: se edita con todo a la vista. Si vino redactada, antes de llenar
    // se pide al núcleo cada secreto (reordenar o borrar campos propios con
    // índices redactados no se podría guardar bien).
    if (c.isRedacted && c.type != CredentialType.passkey) {
      _revealAll(c).then((full) {
        if (!mounted) return;
        setState(() => _fill(full));
      });
      return;
    }
    _fill(c);
  }

  Future<Credential> _revealAll(Credential c) async {
    final repo = getIt<ICredentialRepository>();
    final v = <String, String>{
      for (final p in c.redactedSecrets) p: await repo.revealSecret(c.id, p) ?? '',
    };
    String? pick(String path, String? loaded) => v[path] ?? loaded;
    final ssh = c.sshKeyMetadata;
    return c.copyWith(
      password: pick(SecretPath.password, c.password),
      notes: pick(SecretPath.notes, c.notes),
      sshKeyMetadata: ssh?.copyWith(
        privateKey: pick(SecretPath.sshPrivateKey, ssh.privateKey) ?? '',
        passphrase: pick(SecretPath.sshPassphrase, ssh.passphrase),
      ),
      customFields: [
        for (final (i, f) in c.customFields.indexed)
          f.copyWith(value: pick(SecretPath.customField(i), f.value) ?? ''),
      ],
      redactedSecrets: const {},
    );
  }

  void _fill(Credential c) {
    _existing = c;
    final cf = {for (final f in c.customFields) f.label: f.value};
    _titleCtrl.text = c.title;
    _notesCtrl.text = c.notes ?? '';
    _type = c.type;
    _isFavorite = c.isFavorite;
    _folderId = c.categoryId;
    _isDoubleEncrypted = c.isDoubleEncrypted;
    _usernameCtrl.text = c.username ?? '';
    _passwordCtrl.text = c.password ?? '';
    _websiteCtrl.text = c.website ?? '';
    // La clave de API guarda el servicio en `username` y la dirección en
    // `website` (las versiones viejas, en campos propios).
    _serviceCtrl.text = c.username ?? cf['service'] ?? '';
    _apiKeyCtrl.text = c.password ?? '';
    _endpointCtrl.text = c.website ?? cf['endpoint'] ?? '';
    _scopesCtrl.text = cf['scopes'] ?? '';
    _totpSecretCtrl.text = c.password ?? '';
    _totpIssuerCtrl.text = cf['issuer'] ?? '';
    final ssh = c.sshKeyMetadata;
    if (c.type == CredentialType.sshKey && ssh != null) {
      _sshPrivateKeyCtrl.text = ssh.privateKey;
      _sshPublicKeyCtrl.text = ssh.publicKey;
      _sshPassphraseCtrl.text = ssh.passphrase ?? '';
      _sshKeyType = ssh.keyType;
    }
    for (final f in c.customFields) {
      if (const {'scopes', 'issuer', 'service', 'endpoint'}.contains(f.label)) {
        continue;
      }
      _drafts.add(
        _FieldDraft(label: f.label, value: f.value, secret: f.isSecret),
      );
    }
    _rotationInterval = c.rotationInterval;
    _customDaysCtrl.text = c.customRotationDays?.toString() ?? '';
    _lastRotationPromptedAt = c.lastRotationPromptedAt;
    // Lo que ya está en uso no se esconde.
    _moreOpen =
        _drafts.isNotEmpty || _isDoubleEncrypted || _rotationInterval != 'none';

    if (_isDoubleEncrypted) {
      getIt<DoubleEnvelopeService>().getPinFromSecureStorage(c.id).then((pin) {
        if (!mounted || pin == null) return;
        setState(() {
          _savePinBiometrically = true;
          _pinCtrl.text = pin;
        });
        _captureBaseline();
      });
    }
    _captureBaseline();
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    for (final d in _drafts) {
      d.dispose();
    }
    super.dispose();
  }

  // ── Armar la credencial ────────────────────────────────────────────────

  String? _opt(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  List<CustomField> get _customFields => [
    for (final d in _drafts)
      if (d.label.text.trim().isNotEmpty)
        CustomField(
          label: d.label.text.trim(),
          value: d.value.text.trim(),
          isSecret: d.secret,
        ),
  ];

  bool get _hasRotation =>
      _type == CredentialType.password ||
      _type == CredentialType.apiKey ||
      _type == CredentialType.sshKey;

  Credential _buildCredential() {
    final now = DateTime.now();
    final e = _existing;

    // Cambiar el secreto reinicia el recordatorio de cambio.
    final secretNow = switch (_type) {
      CredentialType.password => _passwordCtrl.text,
      CredentialType.apiKey => _apiKeyCtrl.text,
      CredentialType.sshKey => _sshPrivateKeyCtrl.text.trim(),
      _ => null,
    };
    final rotated =
        e != null &&
        secretNow != null &&
        secretNow !=
            (_type == CredentialType.sshKey
                ? e.sshKeyMetadata?.privateKey
                : e.password);
    final rotation = _hasRotation ? _rotationInterval : 'none';
    final customDays = rotation == 'custom'
        ? int.tryParse(_customDaysCtrl.text.trim())
        : null;
    final lastPrompted = rotated ? null : _lastRotationPromptedAt;

    if (_type == CredentialType.passkey) {
      return e!.copyWith(
        title: _titleCtrl.text.trim(),
        notes: _opt(_notesCtrl),
        isFavorite: _isFavorite,
        categoryId: _folderId,
        updatedAt: now,
      );
    }

    final base = Credential(
      id: e?.id ?? const Uuid().v4(),
      type: _type,
      title: _titleCtrl.text.trim(),
      notes: _opt(_notesCtrl),
      customFields: _customFields,
      isFavorite: _isFavorite,
      categoryId: _folderId,
      isDoubleEncrypted: _isDoubleEncrypted,
      createdAt: e?.createdAt ?? now,
      updatedAt: now,
      rotationInterval: rotation,
      customRotationDays: customDays,
      lastRotationPromptedAt: lastPrompted,
    );

    return switch (_type) {
      CredentialType.password => base.copyWith(
        username: _opt(_usernameCtrl),
        password: _passwordCtrl.text.isEmpty ? null : _passwordCtrl.text,
        website: _opt(_websiteCtrl),
      ),
      CredentialType.apiKey => base.copyWith(
        username: _opt(_serviceCtrl),
        password: _apiKeyCtrl.text.isEmpty ? null : _apiKeyCtrl.text,
        website: _opt(_endpointCtrl),
        customFields: [
          ...base.customFields,
          if (_opt(_scopesCtrl) != null)
            CustomField(label: 'scopes', value: _opt(_scopesCtrl)!),
        ],
      ),
      CredentialType.totp => base.copyWith(
        password: _opt(_totpSecretCtrl),
        customFields: [
          ...base.customFields,
          if (_opt(_totpIssuerCtrl) != null)
            CustomField(label: 'issuer', value: _opt(_totpIssuerCtrl)!),
        ],
      ),
      CredentialType.sshKey => base.copyWith(
        password: _opt(_sshPrivateKeyCtrl),
        sshKeyMetadata: SshKeyMetadata(
          privateKey: _sshPrivateKeyCtrl.text.trim(),
          publicKey: _sshPublicKeyCtrl.text.trim(),
          passphrase: _opt(_sshPassphraseCtrl),
          keyType: _sshKeyType,
        ),
      ),
      CredentialType.secureNote || CredentialType.passkey => base,
    };
  }

  /// Cifrado doble: con PIN, cifra lo secreto que aún no lo esté; al apagarlo,
  /// lo descifra con el PIN. El PIN se guarda para la huella solo si se pidió.
  Future<Credential> _applyDoubleEnvelope(Credential c) async {
    final l = AppLocalizations.of(context);
    final svc = getIt<DoubleEnvelopeService>();
    final pin = _pinCtrl.text.trim();

    if (_isDoubleEncrypted) {
      if (pin.isEmpty && !_isEdit) throw Exception(l.formErrPinRequiredEnable);
      if (pin.isEmpty) return c;
      Future<String> enc(String v) async => v.startsWith(_doubleEnc)
          ? v
          : await svc.encryptField(plaintext: v, pin: pin);
      final ssh = c.sshKeyMetadata;
      final out = c.copyWith(
        password: c.password == null ? null : await enc(c.password!),
        sshKeyMetadata: ssh == null
            ? null
            : ssh.copyWith(
                privateKey: await enc(ssh.privateKey),
                passphrase: ssh.passphrase == null
                    ? null
                    : await enc(ssh.passphrase!),
              ),
        customFields: [
          for (final f in c.customFields)
            f.isSecret ? f.copyWith(value: await enc(f.value)) : f,
        ],
        isDoubleEncrypted: true,
      );
      if (_savePinBiometrically) {
        await svc.savePinToSecureStorage(credentialId: out.id, pin: pin);
      } else {
        await svc.deletePinFromSecureStorage(out.id);
      }
      return out;
    }

    if (_existing?.isDoubleEncrypted != true) return c;
    if (pin.isEmpty) throw Exception(l.formErrPinRequiredDisable);
    Future<String> dec(String v) async => v.startsWith(_doubleEnc)
        ? await svc.decryptField(encryptedValue: v, pin: pin)
        : v;
    final ssh = c.sshKeyMetadata;
    final out = c.copyWith(
      password: c.password == null ? null : await dec(c.password!),
      sshKeyMetadata: ssh == null
          ? null
          : ssh.copyWith(
              privateKey: await dec(ssh.privateKey),
              passphrase: ssh.passphrase == null
                  ? null
                  : await dec(ssh.passphrase!),
            ),
      customFields: [
        for (final f in c.customFields)
          f.isSecret ? f.copyWith(value: await dec(f.value)) : f,
      ],
      isDoubleEncrypted: false,
    );
    await svc.deletePinFromSecureStorage(out.id);
    return out;
  }

  Future<void> _save() async {
    final l = AppLocalizations.of(context);
    // Lo plegado también se revisa: si algo de "Más opciones" está en uso, se
    // abre antes de validar para que el error quede a la vista.
    final extrasInUse =
        _drafts.isNotEmpty ||
        _isDoubleEncrypted ||
        (_hasRotation && _rotationInterval == 'custom');
    if (extrasInUse && !_moreOpen) {
      setState(() => _moreOpen = true);
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted || !_formKey.currentState!.validate()) return;

    if (!_isEdit) {
      final all = ref.read(credentialsNotifierProvider).value ?? const [];
      final isApi = _type == CredentialType.apiKey;
      final dup = findDuplicate(
        all: all,
        type: _type,
        username: isApi ? _serviceCtrl.text : _usernameCtrl.text,
        website: isApi ? _endpointCtrl.text : _websiteCtrl.text,
      );
      if (dup != null) {
        final go = await showPaperConfirm(
          context,
          title: l.formDupTitle,
          message: l.formDupMessage(dup.title),
          confirmLabel: l.formDupSaveAnyway,
          cancelLabel: l.formDupReview,
          icon: Icons.content_copy_outlined,
        );
        if (!go || !mounted) return;
      }
    }

    setState(() => _isLoading = true);
    try {
      final credential = await _applyDoubleEnvelope(_buildCredential());
      final notifier = ref.read(credentialsNotifierProvider.notifier);
      if (_isEdit) {
        await notifier.updateCredential(credential);
      } else {
        await notifier.save(credential);
      }
      _captureBaseline(); // nada sin guardar: salir no pregunta
      if (!mounted) return;
      _say(_isEdit ? l.formSaved : l.formCreated);
      if (ResponsiveLayout.isDesktop(context)) {
        ref.read(desktopSelectedCredentialIdProvider.notifier).state =
            credential.id;
        ref.read(desktopRightPaneModeProvider.notifier).state =
            RightPaneMode.details;
      } else {
        context.pop();
      }
    } catch (e) {
      if (mounted) _say(l.commonErrorDetail('$e'));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _say(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  /// Sale si no hay cambios o si se aceptó descartarlos.
  Future<bool> _confirmDiscard() async {
    if (!_isDirty || _isLoading) return true;
    final l = AppLocalizations.of(context);
    return showPaperConfirm(
      context,
      title: l.formDiscardTitle,
      message: l.formDiscardMessage,
      confirmLabel: l.formDiscardLeave,
      cancelLabel: l.formDiscardKeep,
      destructive: true,
    );
  }

  /// Escritorio: el panel no tiene pila de rutas; cerrar vuelve al detalle
  /// (editar) o al panel vacío (crear).
  Future<void> _closePane() async {
    if (!await _confirmDiscard() || !mounted) return;
    ref.read(desktopRightPaneModeProvider.notifier).state = _isEdit
        ? RightPaneMode.details
        : RightPaneMode.none;
  }

  // ── Autenticador: QR y enlace ──────────────────────────────────────────

  /// Llena el autenticador con un enlace `otpauth://` (lo lee el nucleo, NUC-10). `false` si no era un TOTP valido.
  /// Si no es SHA-1, 6 digitos y 30 s, el campo guarda el enlace entero y el codigo sale con sus parametros.
  bool _applyOtpauth(String code, String okMsg) {
    final otp = core_totp.otpauthParse(text: code);
    if (otp == null) return false;
    final title = otp.account ?? otp.issuer;
    setState(() {
      _totpSecretCtrl.text = otp.field;
      if (otp.issuer != null && _totpIssuerCtrl.text.isEmpty) {
        _totpIssuerCtrl.text = otp.issuer!;
      }
      if (title != null && _titleCtrl.text.isEmpty) _titleCtrl.text = title;
    });
    _say(okMsg);
    return true;
  }

  Future<void> _scanCamera() async {
    final l = AppLocalizations.of(context);
    final code = await Navigator.of(
      context,
    ).push<String>(MaterialPageRoute(builder: (_) => const QrScannerScreen()));
    if (code == null || !mounted) return;
    if (!_applyOtpauth(code, l.formQrScanned)) _say(l.formQrNotTotp);
  }

  /// Windows: SoloKey se minimiza para no tapar el QR, se elige la zona y se
  /// lee el código. La captura vive solo en memoria.
  Future<void> _scanScreen() async {
    final l = AppLocalizations.of(context);
    DesktopWindow.minimize();
    await Future<void>.delayed(const Duration(milliseconds: 350));
    ScreenQrResult result;
    try {
      result = await ScreenQrScanner().captureAndDecode();
    } catch (_) {
      result = const ScreenQrResult(ScreenQrStatus.error);
    } finally {
      DesktopWindow.bringToFront();
    }
    if (!mounted) return;
    switch (result.status) {
      case ScreenQrStatus.ok:
        if (!_applyOtpauth(result.payload!, l.formQrScanned)) {
          _say(l.formQrNotTotp);
        }
      case ScreenQrStatus.noQr:
        _say(l.formQrScreenNoQr);
      case ScreenQrStatus.error:
      case ScreenQrStatus.unsupported:
        _say(l.formQrScreenError);
      case ScreenQrStatus.cancelled:
        break;
    }
  }

  Future<void> _pasteLink() async {
    final l = AppLocalizations.of(context);
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty || !_applyOtpauth(text, l.formPasteApplied)) {
      _say(l.formPasteNoOtpauth);
    }
  }

  Future<void> _generateSsh() async {
    final l = AppLocalizations.of(context);
    setState(() => _isGeneratingSsh = true);
    try {
      final title = _titleCtrl.text.trim();
      final pair = await getIt<SshKeyGeneratorService>().generateEd25519KeyPair(
        comment: title.isEmpty
            ? 'solokey-generated'
            : title.toLowerCase().replaceAll(RegExp(r'\s+'), '-'),
      );
      if (!mounted) return;
      setState(() {
        _sshPrivateKeyCtrl.text = pair.privateKey;
        _sshPublicKeyCtrl.text = pair.publicKey;
      });
      _say(l.formSshGenerated);
    } catch (_) {
      _say(l.formSshGenError);
    } finally {
      if (mounted) setState(() => _isGeneratingSsh = false);
    }
  }

  Future<void> _pickFolder() async {
    FocusScope.of(context).unfocus();
    final picked = await showFolderPicker(
      context,
      title: AppLocalizations.of(context).formFolderLabel,
      noneLabel: AppLocalizations.of(context).cardNoFolder,
      selectedId: _folderId,
    );
    if (picked != null && mounted) setState(() => _folderId = picked.id);
  }

  // ── Validación ─────────────────────────────────────────────────────────

  String? _required(String? v) => (v == null || v.trim().isEmpty)
      ? AppLocalizations.of(context).formFieldRequired
      : null;

  /// Dirección opcional: vacía pasa; si no, un host con punto ("github.com"
  /// vale, se asume https://).
  String? _urlOptional(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return null;
    final bad = AppLocalizations.of(context).formErrInvalidUrl;
    if (s.contains(' ')) return bad;
    final host = Uri.tryParse(s.contains('://') ? s : 'https://$s')?.host ?? '';
    if (host.isEmpty ||
        !host.contains('.') ||
        host.startsWith('.') ||
        host.endsWith('.')) {
      return bad;
    }
    return null;
  }

  /// Clave del autenticador: A a Z y 2 a 7 (se ignoran espacios y guiones).
  String? _totpSecret(String? v) {
    final l = AppLocalizations.of(context);
    final raw = (v ?? '').trim();
    if (raw.isEmpty) return l.formFieldRequired;
    final s = raw.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
    if (s.replaceAll('=', '').length < 8 ||
        !RegExp(r'^[A-Z2-7]+=*$').hasMatch(s)) {
      return l.formErrInvalidTotp;
    }
    return null;
  }

  String _titleHint(AppLocalizations l) => switch (_type) {
    CredentialType.password => l.formHintPassword,
    CredentialType.apiKey => l.formHintApiKey,
    CredentialType.secureNote => l.formHintSecureNote,
    CredentialType.totp => l.formHintTotp,
    CredentialType.passkey => l.formHintPasskey,
    CredentialType.sshKey => l.formHintSshKey,
  };

  // ── Pantalla ───────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final p = context.palette;
    final desktop = ResponsiveLayout.isDesktop(context);

    return PopScope(
      // Siempre se intercepta: escribir no reconstruye este State, así que un
      // `canPop` calculado al construir quedaría viejo.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        // En el panel del escritorio (también una tableta Android, PAN-15) no es una ruta: atrás cierra el
        // panel; quitar la página dejaría al router sin ninguna.
        if (!navigator.canPop()) return _closePane();
        if (await _confirmDiscard() && context.mounted) navigator.pop();
      },
      child: Scaffold(
        appBar: PaperTopBar(
          title: _isEdit ? l.formEditTitle : l.formNewTitle,
          textScale: MediaQuery.textScalerOf(context).scale(1),
          leading: desktop
              ? IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: l.commonClose,
                  onPressed: _closePane,
                )
              : null,
        ),
        body: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              // Todos los campos construidos (no una lista perezosa): con la letra al 200 % en un celular chico el
              // título quedaba fuera de lo construido y "Crear" no lo validaba (PAN-12).
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.lg,
                  AppSpace.lg,
                  AppSpace.lg,
                  AppSpace.xxl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _typeChooser(l),
                    const SizedBox(height: AppSpace.xl),
                    TextFormField(
                      controller: _titleCtrl,
                      decoration: InputDecoration(
                        labelText: l.formTitleLabel,
                        hintText: _titleHint(l),
                      ),
                      validator: _required,
                      textCapitalization: TextCapitalization.sentences,
                    ),
                    ..._typeFields(l),
                    if (_type != CredentialType.secureNote) ...[
                      const SizedBox(height: AppSpace.md),
                      TextFormField(
                        controller: _notesCtrl,
                        minLines: 2,
                        maxLines: 6,
                        decoration: InputDecoration(
                          labelText: l.formNotesLabel,
                          hintText: l.formNotesHint,
                          alignLabelWithHint: true,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpace.xl),
                    _organize(l),
                    if (_type != CredentialType.passkey) ...[
                      const SizedBox(height: AppSpace.xl),
                      _moreOptions(l),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            color: p.paper,
            border: Border(top: BorderSide(color: p.ruleSoft)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.lg,
                AppSpace.md,
                AppSpace.lg,
                AppSpace.md,
              ),
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: PaperButton(
                    label: _isEdit ? l.formSaveChanges : l.formCreateCredential,
                    icon: _isEdit ? Icons.check : Icons.add,
                    onPressed: _isLoading ? null : _save,
                    busy: _isLoading,
                    expand: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Crear: las pastillas de tipo, a la vista. Editar: el tipo, fijo.
  Widget _typeChooser(AppLocalizations l) {
    if (_isEdit) {
      return Row(
        children: [
          Icon(credentialTypeIcon(_type), color: context.palette.inkSoft),
          const SizedBox(width: AppSpace.sm),
          Flexible(
            child: Text(
              credentialTypeName(_type, l),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(l.formTypeLabel),
        const SizedBox(height: AppSpace.sm),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: [
            for (final t in _creatableTypes)
              FilterPill(
                label: credentialTypeName(t, l),
                icon: credentialTypeIcon(t),
                selected: _type == t,
                onTap: () => setState(() => _type = t),
              ),
          ],
        ),
      ],
    );
  }

  List<Widget> _typeFields(AppLocalizations l) {
    const gap = SizedBox(height: AppSpace.md);
    final reveal = l.detailRevealSecret;
    final hide = l.detailHideSecret;
    switch (_type) {
      case CredentialType.password:
        return [
          gap,
          TextFormField(
            controller: _usernameCtrl,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: l.formUserEmailLabel,
              hintText: l.formUserEmailHint,
            ),
          ),
          gap,
          SecretField(
            controller: _passwordCtrl,
            label: l.fieldPassword,
            revealTooltip: l.commonShowPassword,
            hideTooltip: l.commonHidePassword,
            generateTooltip: l.formGenerateTooltip,
            onGenerate: () => _generator.currentState?.generate(),
          ),
          PasswordGeneratorPanel(
            key: _generator,
            target: _passwordCtrl,
            showButton: false,
          ),
          gap,
          TextFormField(
            controller: _websiteCtrl,
            keyboardType: TextInputType.url,
            autocorrect: false,
            validator: _urlOptional,
            decoration: InputDecoration(
              labelText: l.formWebsiteLabel,
              hintText: l.formWebsiteHint,
            ),
          ),
        ];
      case CredentialType.apiKey:
        return [
          gap,
          TextFormField(
            controller: _serviceCtrl,
            validator: _required,
            decoration: InputDecoration(
              labelText: l.formServiceNameLabel,
              hintText: l.formServiceNameHint,
            ),
          ),
          gap,
          SecretField(
            controller: _apiKeyCtrl,
            label: l.formApiKeyLabel,
            revealTooltip: reveal,
            hideTooltip: hide,
            validator: (v) =>
                (v == null || v.isEmpty) ? l.formFieldRequired : null,
          ),
          gap,
          TextFormField(
            controller: _endpointCtrl,
            keyboardType: TextInputType.url,
            autocorrect: false,
            validator: _urlOptional,
            decoration: InputDecoration(
              labelText: l.formEndpointLabel,
              hintText: 'https://api.example.com/v1',
            ),
          ),
          gap,
          TextFormField(
            controller: _scopesCtrl,
            decoration: InputDecoration(
              labelText: l.formScopesLabel,
              hintText: 'read:user, write:repo',
            ),
          ),
        ];
      case CredentialType.totp:
        final camera = Platform.isAndroid || Platform.isIOS;
        return [
          gap,
          Text(
            l.formTotpDesc,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium!.copyWith(color: context.palette.inkSoft),
          ),
          gap,
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              if (camera)
                PaperButton.secondary(
                  label: l.formScanQr,
                  icon: Icons.qr_code_scanner,
                  onPressed: _scanCamera,
                ),
              if (ScreenQrScanner.isSupported)
                PaperButton.secondary(
                  label: l.formScanQrScreen,
                  icon: Icons.screenshot_monitor_outlined,
                  onPressed: _scanScreen,
                ),
              PaperButton.secondary(
                label: l.formPasteTotp,
                icon: Icons.content_paste,
                onPressed: _pasteLink,
              ),
            ],
          ),
          gap,
          TextFormField(
            controller: _totpIssuerCtrl,
            decoration: InputDecoration(
              labelText: l.formAccountIssuerLabel,
              hintText: l.formAccountIssuerHint,
            ),
          ),
          gap,
          SecretField(
            controller: _totpSecretCtrl,
            label: l.formTotpSecretLabel,
            revealTooltip: reveal,
            hideTooltip: hide,
            validator: _totpSecret,
          ),
        ];
      case CredentialType.secureNote:
        return [
          gap,
          TextFormField(
            controller: _notesCtrl,
            minLines: 6,
            maxLines: 16,
            decoration: InputDecoration(
              labelText: l.formSecureContentLabel,
              hintText: l.formSecureContentHint,
              alignLabelWithHint: true,
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? l.formContentRequired : null,
          ),
        ];
      case CredentialType.sshKey:
        return [
          gap,
          SectionLabel(l.fieldKeyType),
          const SizedBox(height: AppSpace.sm),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              for (final k in const ['Ed25519', 'RSA', 'ECDSA'])
                FilterPill(
                  label: k,
                  selected: _sshKeyType == k,
                  onTap: () => setState(() => _sshKeyType = k),
                ),
            ],
          ),
          if (_sshKeyType == 'Ed25519') ...[
            gap,
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: PaperButton.secondary(
                label: l.formGenerateSsh,
                icon: Icons.autorenew,
                busy: _isGeneratingSsh,
                onPressed: _isGeneratingSsh ? null : _generateSsh,
              ),
            ),
          ],
          gap,
          TextFormField(
            controller: _sshPrivateKeyCtrl,
            minLines: 3,
            maxLines: 8,
            autocorrect: false,
            enableSuggestions: false,
            style: AppTheme.mono(Theme.of(context).textTheme.bodyMedium),
            decoration: InputDecoration(
              labelText: l.fieldPrivateKey,
              alignLabelWithHint: true,
            ),
            validator: (v) => (v == null || v.trim().isEmpty)
                ? l.formPrivateKeyRequired
                : null,
          ),
          gap,
          TextFormField(
            controller: _sshPublicKeyCtrl,
            minLines: 1,
            maxLines: 4,
            autocorrect: false,
            style: AppTheme.mono(Theme.of(context).textTheme.bodyMedium),
            decoration: InputDecoration(labelText: l.formPublicKeyOptional),
          ),
          gap,
          SecretField(
            controller: _sshPassphraseCtrl,
            label: l.formKeyPassphraseOptional,
            revealTooltip: reveal,
            hideTooltip: hide,
          ),
        ];
      case CredentialType.passkey:
        return [
          gap,
          Notice(
            title: l.formPasskeyDesc,
            message: l.formPasskeyHint,
            tone: SafetyTone.neutral,
            icon: Icons.fingerprint,
          ),
        ];
    }
  }

  /// Carpeta (con su ruta) y favorita, como pastillas.
  Widget _organize(AppLocalizations l) {
    final folders = ref.watch(foldersNotifierProvider).value ?? const [];
    return PaperSection(
      title: l.formSectionOrganization,
      child: Wrap(
        spacing: AppSpace.sm,
        runSpacing: AppSpace.sm,
        children: [
          FilterPill(
            label: _folderPath(folders) ?? l.formMainVault,
            icon: Icons.folder_outlined,
            selected: false,
            onTap: _pickFolder,
          ),
          FilterPill(
            label: l.formFavorite,
            icon: _isFavorite ? Icons.star : Icons.star_border,
            selected: _isFavorite,
            onTap: () => setState(() => _isFavorite = !_isFavorite),
          ),
        ],
      ),
    );
  }

  /// "Trabajo › Bancos"; el tope evita un ciclo si llegara uno por sync.
  String? _folderPath(List<Folder> folders) {
    var f = folders.where((f) => f.id == _folderId).firstOrNull;
    if (f == null) return null;
    final names = <String>[f.name];
    while (f!.parentId != null && names.length < 32) {
      final parentId = f.parentId;
      f = folders.where((x) => x.id == parentId).firstOrNull;
      if (f == null) break;
      names.insert(0, f.name);
    }
    return names.join(' › ');
  }

  /// "Más opciones", plegado abajo y sin caja (PAN-17): una fila entre líneas
  /// finas que se abre; dentro, campos propios, cifrado doble y recordatorio
  /// de cambio.
  Widget _moreOptions(AppLocalizations l) {
    final t = Theme.of(context).textTheme;
    final p = context.palette;
    const gap = SizedBox(height: AppSpace.md);
    final line = Divider(
      height: 1,
      thickness: AppDepth.hairline,
      color: p.rule,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        line,
        Semantics(
          button: true,
          expanded: _moreOpen,
          child: InkWell(
            onTap: () => setState(() => _moreOpen = !_moreOpen),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.lg),
              child: Row(
                children: [
                  Icon(Icons.tune, color: p.inkSoft),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.formMoreOptions, style: t.titleMedium),
                        Text(
                          _hasRotation
                              ? l.formMoreOptionsHint
                              : l.formMoreOptionsHintNoRotation,
                          style: t.bodySmall!.copyWith(color: p.inkSoft),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _moreOpen ? Icons.expand_less : Icons.expand_more,
                    color: p.ink,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_moreOpen)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionLabel(l.formCustomFieldsTitle),
                for (var i = 0; i < _drafts.length; i++) _draftRow(l, i),
                const SizedBox(height: AppSpace.sm),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: PaperButton.quiet(
                    label: l.formAddField,
                    icon: Icons.add,
                    onPressed: () => setState(() => _drafts.add(_FieldDraft())),
                  ),
                ),
                gap,
                Divider(color: p.ruleSoft, height: 1),
                gap,
                ..._doubleEncryption(l),
                if (_hasRotation) ...[
                  gap,
                  Divider(color: p.ruleSoft, height: 1),
                  gap,
                  ..._rotation(l),
                ],
              ],
            ),
          ),
        line,
      ],
    );
  }

  Widget _draftRow(AppLocalizations l, int i) {
    final d = _drafts[i];
    final valueLabel = l.formFieldValueLabel;
    String? need(String? v, String msg) =>
        (v == null || v.trim().isEmpty) ? msg : null;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: d.label,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: l.formFieldNameLabel,
                    hintText: l.formFieldNameHint,
                  ),
                  validator: (v) => need(v, l.formNameRequired),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: l.formDeleteField,
                onPressed: () => setState(() => _drafts.removeAt(i).dispose()),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          if (d.secret)
            SecretField(
              key: ObjectKey(d),
              controller: d.value,
              label: valueLabel,
              revealTooltip: l.detailRevealSecret,
              hideTooltip: l.detailHideSecret,
              validator: (v) => need(v, l.formValueRequired),
            )
          else
            TextFormField(
              key: ObjectKey(d),
              controller: d.value,
              decoration: InputDecoration(
                labelText: valueLabel,
                hintText: l.formFieldValueHint,
              ),
              validator: (v) => need(v, l.formValueRequired),
            ),
          const SizedBox(height: AppSpace.sm),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilterPill(
              label: l.formSecretField,
              icon: d.secret ? Icons.lock : Icons.lock_open,
              selected: d.secret,
              onTap: () => setState(() => d.secret = !d.secret),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _doubleEncryption(AppLocalizations l) {
    return [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _isDoubleEncrypted,
        title: Text(l.formEnableDoubleEnc),
        subtitle: Text(l.formDoubleEncDesc),
        onChanged: (v) => setState(() {
          _isDoubleEncrypted = v;
          if (!v) _savePinBiometrically = false;
        }),
      ),
      // Al apagarlo en una que ya lo tenía, el PIN hace falta para descifrar.
      if (_isDoubleEncrypted || _existing?.isDoubleEncrypted == true) ...[
        const SizedBox(height: AppSpace.sm),
        SecretField(
          controller: _pinCtrl,
          label: _existing?.isDoubleEncrypted == true
              ? l.formPinSecondaryEditLabel
              : l.formPinSecondaryLabel,
          revealTooltip: l.detailRevealSecret,
          hideTooltip: l.detailHideSecret,
          validator: (v) {
            final s = v?.trim() ?? '';
            if (s.isEmpty) {
              return _isDoubleEncrypted && !_isEdit
                  ? l.formPinSecondaryRequired
                  : null;
            }
            return RegExp(r'^\d+$').hasMatch(s) ? null : l.formPinDigitsOnly;
          },
        ),
      ],
      if (_isDoubleEncrypted)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _savePinBiometrically,
          title: Text(l.formBiometricUnlock),
          subtitle: Text(l.formBiometricUnlockSub),
          onChanged: (v) => setState(() => _savePinBiometrically = v),
        ),
    ];
  }

  List<Widget> _rotation(AppLocalizations l) {
    final options = [
      ('none', l.formRotNone),
      ('monthly', l.formRotMonthly),
      ('quarterly', l.rotationQuarterly),
      ('semiAnnually', l.rotationSemiAnnually),
      ('custom', l.formRotCustom),
    ];
    return [
      SectionLabel(l.formRotationLabel),
      const SizedBox(height: AppSpace.sm),
      Wrap(
        spacing: AppSpace.sm,
        runSpacing: AppSpace.sm,
        children: [
          for (final (value, label) in options)
            FilterPill(
              label: label,
              selected: _rotationInterval == value,
              onTap: () => setState(() => _rotationInterval = value),
            ),
        ],
      ),
      if (_rotationInterval == 'custom') ...[
        const SizedBox(height: AppSpace.md),
        TextFormField(
          controller: _customDaysCtrl,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: l.formCustomDaysLabel,
            hintText: '45, 90',
          ),
          validator: (v) {
            if ((v ?? '').trim().isEmpty) return l.formCustomDaysRequired;
            final days = int.tryParse(v!.trim());
            return (days == null || days <= 0) ? l.formCustomDaysInvalid : null;
          },
        ),
      ],
    ];
  }
}

/// Un campo propio mientras se edita.
class _FieldDraft {
  _FieldDraft({String label = '', String value = '', this.secret = false})
    : label = TextEditingController(text: label),
      value = TextEditingController(text: value);

  final TextEditingController label;
  final TextEditingController value;
  bool secret;

  void dispose() {
    label.dispose();
    value.dispose();
  }
}
