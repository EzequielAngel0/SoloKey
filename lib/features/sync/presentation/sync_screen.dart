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
/// celular lo escanea. El papel lo decide el sistema, no el ancho: un celular nunca hace de servidor.
class SyncScreen extends ConsumerStatefulWidget {
  const SyncScreen({super.key, this.embedded = false});

  /// En la barra lateral del escritorio: sin flecha de volver.
  final bool embedded;

  @override
  ConsumerState<SyncScreen> createState() => _SyncScreenState();
}

/// La computadora hace de servidor; el celular, de cliente.
bool get _isServer =>
    !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

class _SyncScreenState extends ConsumerState<SyncScreen> {
  final _sync = getIt<ISyncService>();
  StreamSubscription<String>? _events;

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
    _events = (_isServer ? _sync.serverEvents : _sync.clientEvents)
        .listen(_onEvent);
    _refreshLink();
    Future.microtask(() async {
      if (_isServer) {
        // Sin servidor, los celulares no se conectan: se abre al entrar.
        if (!_sync.isServerRunning) {
          await ref.read(pairingNotifierProvider.notifier).startDesktopServer();
        }
      } else if (!_sync.isClientConnected && await _sync.canResume()) {
        // Celular ya vinculado: se reconecta solo, sin QR.
        await _sync.resumeWithDesktop();
        if (mounted) setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _events?.cancel();
    super.dispose();
  }

  Future<void> _refreshLink() async {
    final paired = await _sync.hasPairingKey();
    final v1 = await _sync.hasV1Pairing();
    if (mounted) {
      setState(() {
        _paired = paired;
        _hadV1 = v1;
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
    } else if (event.startsWith('remote_unlock')) {
      _say(l.syncRemoteUnlockReceived);
    } else if (event.startsWith('error:')) {
      setState(() => _syncing = false);
      _say(_errorText(l, event.substring('error:'.length).trim()),
          SafetyTone.breach);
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
    if (_isServer) {
      final sent = await _sync.requestSyncFromDevices();
      if (!mounted) return;
      _say(sent > 0 ? l.syncNowRequested(sent) : l.syncNowNoDevices,
          sent > 0 ? SafetyTone.neutral : SafetyTone.weak);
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
  }

  Future<void> _scan() async {
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const QrScannerScreen()),
    );
    if (result == null || result.isEmpty) return;
    await ref.read(pairingNotifierProvider.notifier).pairWithPc(result);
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
      final ok = await getIt<BiometricAuthService>()
          .authenticate(reason: l.syncBiometricReason);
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
    final pairing = ref.read(pairingNotifierProvider.notifier);
    if (_isServer) {
      await pairing.startDesktopServer(); // QR nuevo para volver a vincular
    } else {
      pairing.reset();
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
    final last = status.lastSummary ??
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
        _StatusCard(
          last: last,
          busy: _syncing,
          onSync: _syncNow,
        ),
        if (_note != null) ...[
          const SizedBox(height: AppSpace.md),
          Notice(title: _note!.text, tone: _note!.tone),
        ],
        SectionLabel(l.syncDevicesTitle),
        _Devices(server: _isServer, sync: _sync),
        if (last != null) ...[
          SectionLabel(l.syncLastRoundTitle),
          _LastRoundRow(
            summary: last,
            onTap: () => _openHistory(status.history.isEmpty
                ? [last]
                : status.history),
          ),
        ],
        if (!_isServer) ...[
          SectionLabel(l.syncUnlockTitle),
          SettingGroup(children: [
            SettingLink(
              label: l.syncUnlockTitle,
              detail: l.syncUnlockDetail,
              icon: Icons.fingerprint,
              value: _unlocking ? l.syncConnecting : null,
              onTap: _unlocking ? () {} : _unlockComputer,
            ),
          ]),
        ],
      ],
      ..._linkSection(l, pairing, paired),
      if (paired) ...[
        SectionLabel(l.syncLinkSection),
        SettingGroup(children: [
          SettingLink(
            label: l.syncRemoveLink,
            detail: l.syncRemoveLinkDetail,
            icon: Icons.link_off,
            destructive: true,
            onTap: _removeLink,
          ),
        ]),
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
                AppSpace.lg, AppSpace.md, AppSpace.lg, AppSpace.xxl),
            children: children,
          ),
        ),
      ),
    );
  }

  List<Widget> _linkSection(
      AppLocalizations l, PairingState pairing, bool paired) {
    if (_isServer) {
      return [
        SectionLabel(paired ? l.syncLinkAnotherPhone : l.syncLinkPhoneTitle),
        _QrPanel(
          state: pairing,
          // Ya vinculado, el QR espera a que lo pidan (nada se renueva solo).
          collapsed: paired && !_qrOpen &&
              pairing.status != PairingStatus.paired,
          onShow: () {
            setState(() => _qrOpen = true);
            final s = ref.read(pairingNotifierProvider);
            final valid = s.status == PairingStatus.serverReady &&
                (s.expiresAt?.isAfter(DateTime.now()) ?? false);
            if (!valid) {
              ref.read(pairingNotifierProvider.notifier).startDesktopServer();
            }
          },
          onNew: () {
            setState(() => _qrOpen = true);
            ref.read(pairingNotifierProvider.notifier).startDesktopServer();
          },
        ),
      ];
    }
    final connecting = pairing.status == PairingStatus.connecting;
    return [
      SectionLabel(l.syncLinkComputerTitle),
      if (!paired) ...[
        Text(l.syncLinkComputerHelp,
            style: Theme.of(context)
                .textTheme
                .bodyMedium!
                .copyWith(color: context.palette.inkSoft)),
        const SizedBox(height: AppSpace.md),
      ],
      if (pairing.status == PairingStatus.failed) ...[
        Notice(
          title: l.syncPairFailed,
          message: _pairingErrorText(l, pairing.error),
          tone: SafetyTone.breach,
        ),
        const SizedBox(height: AppSpace.md),
      ],
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: paired
            ? PaperButton.secondary(
                label: connecting ? l.syncConnecting : l.syncLinkComputerAgain,
                icon: Icons.qr_code_scanner,
                busy: connecting,
                onPressed: connecting ? null : _scan,
              )
            : PaperButton(
                label: connecting ? l.syncConnecting : l.syncScanQr,
                icon: Icons.qr_code_scanner,
                busy: connecting,
                onPressed: connecting ? null : _scan,
              ),
      ),
    ];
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
    return PaperCard(
      child: Column(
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
      ),
    );
  }
}

class _Devices extends StatelessWidget {
  const _Devices({required this.server, required this.sync});

  final bool server;
  final ISyncService sync;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (!server) {
      final on = sync.isClientConnected;
      return CredentialRow(
        icon: Icons.computer,
        title: l.syncMyComputer,
        status: StatePill(
          label: on ? l.syncDeviceConnected : l.syncDeviceOffline,
          tone: on ? SafetyTone.sound : SafetyTone.neutral,
        ),
      );
    }
    final devices = sync.connectedDevices;
    if (devices.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
        child: Text(
          l.syncNoDevices,
          style: Theme.of(context)
              .textTheme
              .bodyMedium!
              .copyWith(color: context.palette.inkSoft),
        ),
      );
    }
    return Column(
      children: [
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
    required this.collapsed,
    required this.onShow,
    required this.onNew,
  });

  final PairingState state;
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
        return PaperCard(
          child: Column(
            children: [
              Text(
                l.syncQrHelp,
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
          ),
        );
    }
  }
}
