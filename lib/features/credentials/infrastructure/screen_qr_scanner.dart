import 'dart:io';

import 'package:flutter/services.dart';

import 'qr_image_decoder.dart';

/// Outcome of a desktop screen-region QR scan.
enum ScreenQrStatus {
  /// A QR code was found and decoded; [ScreenQrResult.payload] is set.
  ok,

  /// The user dismissed the region selector without capturing.
  cancelled,

  /// A screenshot was taken but it contained no decodable QR code.
  noQr,

  /// Screen capture is not available on this platform (mobile).
  unsupported,

  /// The capture failed unexpectedly (permission denied, tool missing…).
  error,
}

/// Result of [ScreenQrScanner.captureAndDecode].
class ScreenQrResult {
  const ScreenQrResult(this.status, [this.payload]);

  final ScreenQrStatus status;

  /// Decoded QR payload when [status] is [ScreenQrStatus.ok]. May be a secret
  /// (e.g. an `otpauth://` URI) — never log it.
  final String? payload;
}

/// Signature for a function that captures a user-selected screen region and
/// returns its raw image bytes (PNG), or `null` when the user cancelled.
typedef ScreenRegionCapturer = Future<Uint8List?> Function();

/// Captures a user-selected region of the desktop screen and decodes any QR
/// code inside it — the Windows counterpart to the mobile camera scanner. The
/// clip only lives in memory: it is never written to disk, logged or left on the
/// clipboard.
///
/// Both the capture step and the decode step are injectable so the pure-Dart
/// decode pipeline can be unit-tested without a real screen or platform channel.
class ScreenQrScanner {
  ScreenQrScanner({ScreenRegionCapturer? capture, QrImageDecoder? decode})
    : _capture = capture,
      _decode = decode ?? decodeQrFromImageBytes;

  final ScreenRegionCapturer? _capture;
  final QrImageDecoder _decode;

  /// Only Windows has the screen-clip channel (the app ships for Android and Windows).
  static bool get isSupported => Platform.isWindows;

  /// Prompts the user to select a screen region, then decodes a QR from it.
  Future<ScreenQrResult> captureAndDecode() async {
    // La plataforma solo cuenta para la captura real: con una inyectada (pruebas) se decodifica igual.
    if (_capture == null && !isSupported) {
      return const ScreenQrResult(ScreenQrStatus.unsupported);
    }

    final Uint8List? bytes;
    try {
      bytes = await (_capture ?? _captureRegion)();
    } catch (_) {
      return const ScreenQrResult(ScreenQrStatus.error);
    }
    if (bytes == null || bytes.isEmpty) {
      return const ScreenQrResult(ScreenQrStatus.cancelled);
    }

    final payload = _decode(bytes);
    if (payload == null || payload.isEmpty) {
      return const ScreenQrResult(ScreenQrStatus.noQr);
    }
    return ScreenQrResult(ScreenQrStatus.ok, payload);
  }

  static const _channel = MethodChannel('solokey/screen_clip');

  /// Default capture on Windows: the system snipping tool (`ms-screenclip`) through the runner's
  /// `solokey/screen_clip` channel (`windows/runner/screen_clip.cpp`). The runner hands back the
  /// clip as BMP bytes and empties the clipboard right away (the clip may hold a secret); nothing
  /// touches the disk. `null` when the user closes the tool without a clip.
  Future<Uint8List?> _captureRegion() async {
    if (!Platform.isWindows) throw UnsupportedError('screen clip');
    final seq = await _channel.invokeMethod<int>('begin');
    // The tool takes a moment to come to the foreground.
    await Future<void>.delayed(const Duration(seconds: 1));
    final start = DateTime.now();
    var seen = false;
    var closedPolls = 0;
    while (DateTime.now().difference(start) < const Duration(minutes: 2)) {
      final r = await _channel.invokeMethod<Object>('poll', seq);
      if (r is Uint8List) return r;
      if (r == true) {
        seen = true;
        closedPolls = 0;
      } else if (seen || DateTime.now().difference(start) > const Duration(seconds: 5)) {
        // Closed: a few more polls let the clipboard catch up before calling it a cancel.
        if (++closedPolls > 3) return null;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    return null;
  }
}
