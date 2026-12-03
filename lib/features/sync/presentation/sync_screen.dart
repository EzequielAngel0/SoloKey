import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../app/di/injection.dart';
import '../../../core/services/biometric_auth_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/kit/kit.dart';
import '../../credentials/presentation/qr_scanner_screen.dart';
import '../application/pairing_notifier.dart';
import '../application/sync_status_provider.dart';
import '../domain/connected_device.dart';
import '../domain/i_sync_service.dart';
import '../domain/pairing_payload.dart';
import '../domain/sync_summary.dart';

/// Sincronizacion (PAN-7), con lo que decidio el dueno: el estado arriba (con quien, la ultima vez y "Sincronizar
/// ahora"), los dispositivos y lo ultimo que se sincronizo (el historial en una hoja), y al final vincular. Sin
/// vinculo, la pantalla es vincular. La computadora muestra el QR (un uso, con cuenta atras y "QR nuevo"); el
/// celular lo escanea o, para otro celular, muestra el suyo (PAN-19): hace de anfitrion solo mientras esta
/// pantalla esta abierta. El papel lo decide el sistema, no el ancho.
class SyncScreen extends ConsumerStatefulWidget {
  const SyncScreen({super.key, this.embedded = false});

  /// En la barra lateral del escritorio: sin flecha de volver.
  final bool embedded;

  @override
  ConsumerState<SyncScreen> createState() => _SyncScreenState();
}

/// La computadora siempre hace de anfitrion; el celular escanea o, si lo pide, muestra su QR (PAN-19).
bool get _isComputer =>
    !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

class _SyncScreenState extends ConsumerState<SyncScreen> {
  final _sync = getIt<ISyncService>();
  final List<StreamSubscription<String>> _events = [];
  late final PairingNotifier _pairing;

  /// El equipo al que este se unio con su QR (la computadora u otro celular).
  ({String name, bool computer})? _host;

  bool _paired = false;
  bool _hadV1 = false;
  bool _qrOpen = false;

  /// Lo que acaba de pasar (resultado de una accion o un aviso del otro equipo).
  ({String text, SafetyTone tone})? _note;

  bool _syncing = false;
  bool _unlocking = false;

  @override
  void initState() {
    super.initState();
    _pairing = ref.read(pairingNotifierProvider.notifier);
    // Un celular puede ser las dos cosas: cliente de su anfitrion y anfitrion de otro celular.
    _events
      ..add(_sync.serverEvents.listen(_onEvent))
      ..add(_sync.clientEvents.listen(_onEvent));
    _refreshLink();
    Future.microtask(() async {
      if (_isComputer) {
        // Sin servidor, los celulares no se conectan: se abre al entrar.
        if (!_sync.isServerRunning) await _pairing.startDesktopServer();
        return;
      }
      // Celular que ya vinculo otro celular: lo espera mientras esta pantalla siga abierta.
      if (!_sync.isServerRunning && await _sync.hasHostedPeers()) {
        await _pairing.startDesktopServer();
      }
      if (!_sync.isClientConnected && await _sync.canResume()) {
        // Ya vinculado: se reconecta solo, sin QR.
        await _sync.resumeWithDesktop();
      }
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    for (final e in _events) {
      e.cancel();
    }
    // El celular deja de ser anfitrion al salir (sin puerto abierto ni la CPU despierta).
    if (!_isComputer && _sync.isServerRunning) {
      unawaited(_pairing.stopDesktopServer());
    }
    super.dispose();
  }

  Future<void> _refreshLink() async {
    final paired = await _sync.hasPairingKey();
    final v1 = await _sync.hasV1Pairing();
    final host = await _sync.joinedHost();
    if (mounted) {
      setState(() {
        _paired = paired;
        _hadV1 = v1;
        _host = host;
      });
    }
  }

  void _say(String text, [SafetyTone tone = SafetyTone.neutral]) =>
      setState(() => _note = (text: text, tone: tone));

  void _onEvent(String event) {
    if (!mounted) return;
    final l = AppLocalizations.of(context);
    if (event == 'paired' || event == 'pairing_token_used') {
      _refreshLink();
    } else if (event == 'client_connecting') {
      _say(l.syncClientConnecting);
    } else if (event == 'sync_started') {
      setState(() => _syncing = true);
    } else if (event == 'sync_completed' ||
        event.startsWith('sync_completed:')) {
      setState(() => _syncing = false);
      _say(l.syncDone, SafetyTone.sound);
    } else if (event == 'sync_error') {
      _say(l.syncErrorGeneric, SafetyTone.breach);
    } else if (event == 'wifi_unlock_sent') {
      _say(l.syncUnlockSent, SafetyTone.sound);
    } else if (event.startsWith('wifi_unlock_failed:')) {
      // not_registered: la computadora ya no guarda con que abrir para este
      // celular (emparejado antes de SEC-013); hay que volver a vincular.
      final relink = event.endsWith(':not_registered');
      _say(
        relink ? l.syncUnlockRelink : l.syncUnlockFailed,
        relink ? SafetyTone.weak : SafetyTone.breach,
      );
    } else if (event.startsWith('remote_unlock')) {
      _say(l.syncRemoteUnlockReceived);
    } else if (event.startsWith('error:')) {
      setState(() => _syncing = false);
      _say(
        _errorText(l, event.substring('error:'.length).trim()),
        SafetyTone.breach,
      );
    } else if (event == 'disconnected') {
      setState(() => _syncing = false);
    } else if (event == 'devices_changed' ||
        event == 'connected' ||
        event == 'client_resumed') {
      setState(() {});
    }
  }

  // ── Acciones ────────────────────────────────────────────────────────────

  Future<void> _syncNow() async {
    final l = AppLocalizations.of(context);
    if (_isComputer || _host == null) {
      // Anfitrion: pide la ronda a los equipos conectados.
      final sent = await _sync.requestSyncFromDevices();
      if (!mounted) return;
      _say(
        sent > 0 ? l.syncNowRequested(sent) : l.syncNowNoDevices,
        sent > 0 ? SafetyTone.neutral : SafetyTone.weak,
      );
      return;
    }
    setState(() {
      _syncing = true;
      _note = null;
    });
    if (!_sync.isClientConnected) {
      if (!await _sync.canResume()) {
        if (!mounted) return;
        setState(() => _syncing = false);
        return _say(l.syncNotPairedYet, SafetyTone.weak);
      }
      final ok = await _sync.resumeWithDesktop();
      if (!mounted) return;
      if (!ok) {
        setState(() => _syncing = false);
        return _say(l.syncCouldNotConnect, SafetyTone.breach);
      }
    }
    final ok = await _sync.requestSync();
    if (!ok && mounted) setState(() => _syncing = false);
    // Si ademas hace de anfitrion, tambien los celulares que se unieron a el.
    if (_sync.connectedDevices.isNotEmpty) await _sync.requestSyncFromDevices();
  }

  Future<void> _scan() async {
    setState(() => _qrOpen = false);
    final result = await Navigator.of(
      context,
    ).push<String>(MaterialPageRoute(builder: (_) => const QrScannerScreen()));
    if (result == null || result.isEmpty) return;
    await _pairing.pairWithPc(result);
    await _refreshLink();
  }

  /// Desbloquea la computadora con la huella: la contrasena maestra nunca sale del celular (manda el token DUK).
  Future<void> _unlockComputer() async {
    final l = AppLocalizations.of(context);
    setState(() {
      _unlocking = true;
      _note = null;
    });
    try {
      if (!await _sync.hasRemoteUnlockToken()) {
        return _say(l.syncNoToken, SafetyTone.weak);
      }
      final ok = await getIt<BiometricAuthService>().authenticate(
        reason: l.syncBiometricReason,
      );
      if (!ok) return _say(l.syncAuthCancelled);
      if (!await _sync.sendRemoteUnlockRequest()) {
        _say(l.syncCouldNotConnect, SafetyTone.breach);
      }
    } catch (_) {
      _say(l.syncCouldNotConnect, SafetyTone.breach);
    } finally {
      if (mounted) setState(() => _unlocking = false);
    }
  }

  Future<void> _removeLink() async {
    final l = AppLocalizations.of(context);
    final ok = await showPaperConfirm(
      context,
      title: l.syncRemoveConfirmTitle,
      message: l.syncRemoveConfirmMessage,
      confirmLabel: l.syncRemove,
      cancelLabel: l.commonCancel,
      destructive: true,
      icon: Icons.link_off,
    );
    if (!ok) return;
    await _sync.removePairingKey();
    if (_isComputer) {
      await _pairing.startDesktopServer(); // QR nuevo para volver a vincular
    } else if (_sync.isServerRunning) {
      await _pairing.stopDesktopServer();
    } else {
      _pairing.reset();
    }
    if (!mounted) return;
    setState(() {
      _note = null;
      _qrOpen = false;
    });
    await _refreshLink();
  }

  // ── Pantalla ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final status = ref.watch(syncStatusProvider);
    final pairing = ref.watch(pairingNotifierProvider);
    final paired = _paired || pairing.status == PairingStatus.paired;
    final last =
        status.lastSummary ??
        (status.history.isNotEmpty ? status.history.first : null);

    final children = <Widget>[
      if (_hadV1 && !paired) ...[
        Notice(
          title: l.syncV1Title,
          message: l.syncV1Message,
          tone: SafetyTone.weak,
        ),
        const SizedBox(height: AppSpace.lg),
      ],
      if (paired) ...[
        _StatusCard(last: last, busy: _syncing, onSync: _syncNow),
        if (_note != null) ...[
          const SizedBox(height: AppSpace.md),
          Notice(title: _note!.text, tone: _note!.tone),
        ],
        SectionLabel(l.syncDevicesTitle),
        _Devices(computer: _isComputer, host: _host, sync: _sync),
        if (last != null) ...[
          SectionLabel(l.syncLastRoundTitle),
          _LastRoundRow(
            summary: last,
            onTap: () =>
                _openHistory(status.history.isEmpty ? [last] : status.history),
          ),
        ],
        // Desbloquear por WiFi: solo una computadora a la que este celular se unio.
        if (!_isComputer && (_host?.computer ?? false)) ...[
          SectionLabel(l.syncUnlockTitle),
          SettingGroup(
            children: [
              SettingLink(
                label: l.syncUnlockTitle,
                detail: l.syncUnlockDetail,
                icon: Icons.fingerprint,
                value: _unlocking ? l.syncConnecting : null,
                onTap: _unlocking ? () {} : _unlockComputer,
              ),
            ],
          ),
        ],
      ],
      ..._linkSection(l, pairing, paired),
      if (paired) ...[
        SectionLabel(l.syncLinkSection),
        SettingGroup(
          children: [
            SettingLink(
              label: l.syncRemoveLink,
              detail: l.syncRemoveLinkDetail,
              icon: Icons.link_off,
              destructive: true,
              onTap: _removeLink,
            ),
          ],
        ),
      ],
    ];

    return Scaffold(
      appBar: PaperTopBar(
        title: l.syncTitle,
        automaticallyImplyLeading: !widget.embedded,
        textScale: MediaQuery.textScalerOf(context).scale(1),
      ),
      body: Align(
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
            children: children,
          ),
        ),
      ),
    );
  }

  List<Widget> _linkSection(
    AppLocalizations l,
    PairingState pairing,
    bool paired,
  ) {
    final qrPanel = _QrPanel(
      state: pairing,
      help: _isComputer ? l.syncQrHelp : l.syncQrHelpPhone,
      // Ya vinculado, el QR espera a que lo pidan (nada se renueva solo). El celular solo lo muestra si lo pide.
      collapsed: _isComputer
          ? paired && !_qrOpen && pairing.status != PairingStatus.paired
          : !_qrOpen,
      onShow: _showQr,
      onNew: () {
        setState(() => _qrOpen = true);
        _pairing.startDesktopServer();
      },
    );
    if (_isComputer) {
      return [
        SectionLabel(paired ? l.syncLinkAnotherPhone : l.syncLinkPhoneTitle),
        qrPanel,
      ];
    }
    final connecting = pairing.status == PairingStatus.connecting;
    final scanLabel = connecting ? l.syncConnecting : l.syncScanQr;
    final scan = connecting ? null : _scan;
    return [
      SectionLabel(paired ? l.syncLinkAnotherDevice : l.syncLinkDeviceTitle),
      if (!paired) ...[
        Text(
          l.syncLinkDeviceHelp,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium!.copyWith(color: context.palette.inkSoft),
        ),
        const SizedBox(height: AppSpace.md),
      ],
      if (pairing.status == PairingStatus.failed && !_qrOpen) ...[
        Notice(
          title: l.syncPairFailed,
          message: _pairingErrorText(l, pairing.error),
          tone: SafetyTone.breach,
        ),
        const SizedBox(height: AppSpace.md),
      ],
      Wrap(
        spacing: AppSpace.md,
        runSpacing: AppSpace.md,
        children: [
          if (paired)
            PaperButton.secondary(
              label: scanLabel,
              icon: Icons.qr_code_scanner,
              busy: connecting,
              onPressed: scan,
            )
          else
            PaperButton(
              label: scanLabel,
              icon: Icons.qr_code_scanner,
              busy: connecting,
              onPressed: scan,
            ),
          if (!_qrOpen)
            PaperButton.secondary(
              label: l.syncShowMyQr,
              icon: Icons.qr_code,
              onPressed: connecting ? null : _showQr,
            ),
        ],
      ),
      if (_qrOpen) ...[const SizedBox(height: AppSpace.lg), qrPanel],
    ];
  }

  /// Muestra el QR de este equipo (abre el anfitrion si no hay uno vigente).
  void _showQr() {
    setState(() => _qrOpen = true);
    final s = ref.read(pairingNotifierProvider);
    final valid =
        s.status == PairingStatus.serverReady &&
        (s.expiresAt?.isAfter(DateTime.now()) ?? false);
    if (!valid) _pairing.startDesktopServer();
  }

  Future<void> _openHistory(List<SyncSummary> history) {
    final l = AppLocalizations.of(context);
    return showPaperSheet<void>(
      context,
      title: l.syncHistoryTitle,
      builder: (sheet) => _HistoryList(history: history),
    );
  }
}

// ── Piezas ────────────────────────────────────────────────────────────────

String _errorText(AppLocalizations l, String code) => switch (code) {
  kPeerV1Error => l.syncPeerV1,
  kPeerOtherError => l.syncPeerOther,
  'not_paired' => l.syncNotPairedYet,
  'locked' => l.syncLocked,
  'no_token' => l.syncNoToken,
  'discovery_unavailable' => l.syncCouldNotConnect,
  _ => l.syncErrorGeneric,
};

String _pairingErrorText(AppLocalizations l, PairingError? e) => switch (e) {
  PairingError.serverFailed => l.syncServerFailed,
  PairingError.pairingFailed => l.syncPairFailedToken,
  PairingError.badQr => l.syncBadQr,
  PairingError.peerV1 => l.syncPeerV1,
  PairingError.peerOther => l.syncPeerOther,
  PairingError.connect || null => l.syncCouldNotConnect,
};

String _relative(AppLocalizations l, DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return l.syncRelativeNow;
  if (d.inHours < 1) return l.syncRelativeMinutes(d.inMinutes);
  if (d.inDays < 1) return l.syncRelativeHours(d.inHours);
  return l.syncRelativeDays(d.inDays);
}

String _capital(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// "2 nuevas · 1 cambiada" o "Sin cambios".
String _counts(AppLocalizations l, SyncSummary s) {
  int n(SyncChangeAction a) => s.changes.where((c) => c.action == a).length;
  final parts = [
    if (n(SyncChangeAction.added) > 0)
      l.syncCountAdded(n(SyncChangeAction.added)),
    if (n(SyncChangeAction.updated) > 0)
      l.syncCountUpdated(n(SyncChangeAction.updated)),
    if (n(SyncChangeAction.deleted) > 0)
      l.syncCountRemoved(n(SyncChangeAction.deleted)),
  ];
  return parts.isEmpty ? l.syncNoChanges : parts.join(' · ');
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.last,
    required this.busy,
    required this.onSync,
  });

  final SyncSummary? last;
  final bool busy;
  final VoidCallback onSync;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.link, color: p.ink),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(l.syncLinkedTitle, style: t.titleMedium),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.xs),
        Text(
          last == null
              ? l.syncNeverSynced
              : l.syncLastSync(_relative(l, last!.timestamp)),
          style: t.bodyMedium!.copyWith(color: p.inkSoft),
        ),
        const SizedBox(height: AppSpace.md),
        PaperButton(
          label: busy ? l.syncSyncing : l.syncNow,
          icon: Icons.sync,
          busy: busy,
          onPressed: busy ? null : onSync,
        ),
      ],
    );
  }
}

class _Devices extends StatelessWidget {
  const _Devices({
    required this.computer,
    required this.host,
    required this.sync,
  });

  /// Este equipo es una computadora (siempre anfitrion).
  final bool computer;

  /// El anfitrion al que este celular se unio, si hay.
  final ({String name, bool computer})? host;
  final ISyncService sync;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final devices = sync.connectedDevices;
    final h = host;
    final on = sync.isClientConnected;
    final hostRow = h == null
        ? null
        : CredentialRow(
            icon: h.computer ? Icons.computer : Icons.smartphone,
            title: h.name,
            status: StatePill(
              label: on ? l.syncDeviceConnected : l.syncDeviceOffline,
              tone: on ? SafetyTone.sound : SafetyTone.neutral,
            ),
          );
    if (devices.isEmpty && hostRow != null) return hostRow;
    if (devices.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
        child: Text(
          computer ? l.syncNoDevices : l.syncNoDevicesPhone,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium!.copyWith(color: context.palette.inkSoft),
        ),
      );
    }
    return Column(
      children: [
        ?hostRow,
        for (final d in devices)
          CredentialRow(
            icon: Icons.smartphone,
            title: d.name,
            status: StatePill(
              label: switch (d.status) {
                DeviceSyncStatus.syncing => l.syncDeviceSyncing,
                DeviceSyncStatus.synced => l.syncDeviceSynced,
                DeviceSyncStatus.connected => l.syncDeviceConnected,
              },
              tone: d.status == DeviceSyncStatus.synced
                  ? SafetyTone.sound
                  : SafetyTone.neutral,
            ),
          ),
      ],
    );
  }
}

class _LastRoundRow extends StatelessWidget {
  const _LastRoundRow({required this.summary, required this.onTap});

  final SyncSummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final when = _capital(_relative(l, summary.timestamp));
    return CredentialRow(
      icon: Icons.history,
      title: summary.deviceName == null
          ? when
          : l.syncFrom(when, summary.deviceName!),
      subtitle: _counts(l, summary),
      onTap: onTap,
    );
  }
}

class _HistoryList extends StatelessWidget {
  const _HistoryList({required this.history});

  final List<SyncSummary> history;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final s in history) ...[
          SectionLabel(
            '${_capital(_relative(l, s.timestamp))} · ${_counts(l, s)}',
          ),
          for (final c in s.changes)
            CredentialRow(
              icon: switch (c.kind) {
                SyncEntityKind.credential => Icons.key_outlined,
                SyncEntityKind.folder => Icons.folder_outlined,
                SyncEntityKind.file => Icons.insert_drive_file_outlined,
              },
              title: c.name.isEmpty ? '…' : c.name,
              subtitle: switch (c.kind) {
                SyncEntityKind.credential => l.syncKindCredential,
                SyncEntityKind.folder => l.syncKindFolder,
                SyncEntityKind.file => l.syncKindFile,
              },
              status: StatePill(
                label: switch (c.action) {
                  SyncChangeAction.added => l.syncActionAdded,
                  SyncChangeAction.updated => l.syncActionUpdated,
                  SyncChangeAction.deleted => l.syncActionRemoved,
                },
              ),
            ),
        ],
      ],
    );
  }
}

/// El QR de la computadora: un uso y caduca ([kPairingTokenLife]). Bajo el QR, la cuenta atras; al caducar o
/// usarse se apaga y queda "QR nuevo" a la vista. Siempre oscuro sobre claro (la camara no lee el invertido).
class _QrPanel extends StatefulWidget {
  const _QrPanel({
    required this.state,
    required this.help,
    required this.collapsed,
    required this.onShow,
    required this.onNew,
  });

  final PairingState state;

  /// Que hacer en el otro equipo.
  final String help;
  final bool collapsed;
  final VoidCallback onShow;
  final VoidCallback onNew;

  @override
  State<_QrPanel> createState() => _QrPanelState();
}

class _QrPanelState extends State<_QrPanel> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && widget.state.status == PairingStatus.serverReady) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    final s = widget.state;
    final newButton = PaperButton(
      label: l.syncQrNew,
      icon: Icons.qr_code,
      onPressed: widget.onNew,
    );

    if (widget.collapsed) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: PaperButton.secondary(
          label: l.syncQrShow,
          icon: Icons.qr_code,
          onPressed: widget.onShow,
        ),
      );
    }

    switch (s.status) {
      case PairingStatus.idle:
      case PairingStatus.loading:
      case PairingStatus.connecting:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.lg),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: p.ink),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(child: Text(l.syncQrPreparing, style: t.bodyMedium)),
            ],
          ),
        );
      case PairingStatus.failed:
        return Notice(
          title: l.syncPairFailed,
          message: _pairingErrorText(l, s.error),
          tone: SafetyTone.breach,
          action: newButton,
        );
      case PairingStatus.paired:
        return Notice(
          title: l.syncQrUsed,
          message: l.syncQrUsedDetail,
          tone: SafetyTone.sound,
          action: newButton,
        );
      case PairingStatus.serverReady:
        final left = s.expiresAt == null
            ? Duration.zero
            : s.expiresAt!.difference(DateTime.now());
        if (left <= Duration.zero || s.payload == null) {
          return Notice(
            title: l.syncQrExpired,
            message: l.syncQrExpiredDetail,
            tone: SafetyTone.weak,
            action: newButton,
          );
        }
        const qr = AppPalette.light;
        final mm = left.inMinutes;
        final ss = (left.inSeconds % 60).toString().padLeft(2, '0');
        return Column(
          children: [
            Text(
              widget.help,
              textAlign: TextAlign.center,
              style: t.bodyMedium!.copyWith(color: p.inkSoft),
            ),
            const SizedBox(height: AppSpace.lg),
            DecoratedBox(
              decoration: BoxDecoration(
                color: qr.sheet,
                borderRadius: AppRadius.cardAll,
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.lg),
                child: QrImageView(
                  data: s.payload!.toQrString(),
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
            const SizedBox(height: AppSpace.md),
            Text(
              l.syncQrExpiresIn('$mm:$ss'),
              style: AppTheme.mono(t.titleMedium).copyWith(color: p.ink),
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              l.syncQrAddress(s.payload!.ip, s.payload!.port),
              style: t.bodySmall!.copyWith(color: p.inkSoft),
            ),
            const SizedBox(height: AppSpace.md),
            PaperButton.quiet(
              label: l.syncQrNew,
              icon: Icons.refresh,
              onPressed: widget.onNew,
            ),
            Text(
              l.syncQrReconnectNote,
              textAlign: TextAlign.center,
              style: t.bodySmall!.copyWith(color: p.inkSoft),
            ),
          ],
        );
    }
  }
}
