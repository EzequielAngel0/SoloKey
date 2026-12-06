import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/kit/kit.dart';

/// Cámara para leer un QR (PAN-4): el del autenticador (`otpauth://`) o el de
/// emparejar la sync (JSON). Devuelve el texto leído con `pop`. Sobre la cámara
/// va un velo oscuro fijo, igual en los dos temas, para que el recuadro se vea.
class QrScannerScreen extends StatefulWidget {
  const QrScannerScreen({super.key});

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> {
  final MobileScannerController _controller = MobileScannerController();
  bool _found = false;
  DateTime? _lastError;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_found || capture.barcodes.isEmpty) return;
    final raw = capture.barcodes.first.rawValue;
    if (raw == null) return;
    if (raw.toLowerCase().startsWith('otpauth') || raw.startsWith('{')) {
      _found = true;
      Navigator.of(context).pop(raw);
      return;
    }
    // Un QR que no sirve: se avisa, sin repetir el aviso a cada cuadro.
    final now = DateTime.now();
    if (_lastError != null && now.difference(_lastError!).inSeconds <= 2) {
      return;
    }
    _lastError = now;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).qrScanInvalid)),
      );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final p = context.palette;
    // El velo y el recuadro van fijos en oscuro: la cámara no cambia de tema.
    const scrim = AppPalette.dark;
    return Scaffold(
      appBar: PaperTopBar(
        title: l.formScanQr,
        textScale: MediaQuery.textScalerOf(context).scale(1),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(controller: _controller, onDetect: _onDetect),
          DecoratedBox(
            decoration: ShapeDecoration(
              shape: QrScannerOverlayShape(
                borderColor: scrim.ink,
                overlayColor: scrim.paper.withValues(alpha: 0.6),
                borderRadius: 12,
                borderLength: 30,
                borderWidth: 6,
                cutOutSize: MediaQuery.sizeOf(context).shortestSide * 0.7,
              ),
            ),
          ),
          Positioned(
            left: AppSpace.lg,
            right: AppSpace.lg,
            bottom: AppSpace.xl,
            child: SafeArea(
              top: false,
              // Sobre la cámara: superficie lisa para que se lea (lo que se superpone sí la lleva, ADR-0014).
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: p.sheet,
                  borderRadius: AppRadius.cardAll,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.lg),
                  child: Text(
                    l.qrScanHint,
                    textAlign: TextAlign.center,
                    style: Theme.of(
                      context,
                    ).textTheme.bodyLarge!.copyWith(color: p.ink),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class QrScannerOverlayShape extends ShapeBorder {
  const QrScannerOverlayShape({
    required this.borderColor,
    this.borderWidth = 3.0,
    required this.overlayColor,
    this.borderRadius = 0,
    this.borderLength = 40,
    this.cutOutSize = 250,
  });

  final Color borderColor;
  final double borderWidth;
  final Color overlayColor;
  final double borderRadius;
  final double borderLength;
  final double cutOutSize;

  @override
  EdgeInsetsGeometry get dimensions => const EdgeInsets.all(10.0);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) {
    return Path()
      ..fillType = PathFillType.evenOdd
      ..addPath(getOuterPath(rect), Offset.zero);
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    Path getLeftTopPath(Rect rect) {
      return Path()
        ..moveTo(rect.left, rect.bottom)
        ..lineTo(rect.left, rect.top)
        ..lineTo(rect.right, rect.top);
    }

    return getLeftTopPath(rect)
      ..lineTo(rect.right, rect.bottom)
      ..lineTo(rect.left, rect.bottom)
      ..lineTo(rect.left, rect.top);
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final width = rect.width;
    final borderWidthSize = width / 2;
    final height = rect.height;
    final borderOffset = borderWidth / 2;
    final cutOutSize = this.cutOutSize < width
        ? this.cutOutSize
        : width - borderOffset;
    final borderLength = this.borderLength > cutOutSize / 2 + borderWidth * 2
        ? borderWidthSize / 2
        : this.borderLength;

    final backgroundPaint = Paint()
      ..color = overlayColor
      ..style = PaintingStyle.fill;

    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = borderWidth;

    final boxPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.fill
      ..blendMode = BlendMode.dstOut;

    final cutOutRect = Rect.fromLTWH(
      rect.left + width / 2 - cutOutSize / 2 + borderOffset,
      rect.top + height / 2 - cutOutSize / 2 + borderOffset,
      cutOutSize - borderOffset * 2,
      cutOutSize - borderOffset * 2,
    );

    canvas.saveLayer(rect, backgroundPaint);

    canvas.drawRect(rect, backgroundPaint);

    // Draw top right corner
    canvas.drawRRect(
      RRect.fromLTRBAndCorners(
        cutOutRect.right - borderLength,
        cutOutRect.top,
        cutOutRect.right,
        cutOutRect.top + borderLength,
        topRight: Radius.circular(borderRadius),
      ),
      borderPaint,
    );
    // Draw top left corner
    canvas.drawRRect(
      RRect.fromLTRBAndCorners(
        cutOutRect.left,
        cutOutRect.top,
        cutOutRect.left + borderLength,
        cutOutRect.top + borderLength,
        topLeft: Radius.circular(borderRadius),
      ),
      borderPaint,
    );
    // Draw bottom right corner
    canvas.drawRRect(
      RRect.fromLTRBAndCorners(
        cutOutRect.right - borderLength,
        cutOutRect.bottom - borderLength,
        cutOutRect.right,
        cutOutRect.bottom,
        bottomRight: Radius.circular(borderRadius),
      ),
      borderPaint,
    );
    // Draw bottom left corner
    canvas.drawRRect(
      RRect.fromLTRBAndCorners(
        cutOutRect.left,
        cutOutRect.bottom - borderLength,
        cutOutRect.left + borderLength,
        cutOutRect.bottom,
        bottomLeft: Radius.circular(borderRadius),
      ),
      borderPaint,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(cutOutRect, Radius.circular(borderRadius)),
      boxPaint,
    );

    canvas.restore();
  }

  @override
  ShapeBorder scale(double t) {
    return QrScannerOverlayShape(
      borderColor: borderColor,
      borderWidth: borderWidth,
      overlayColor: overlayColor,
    );
  }
}
