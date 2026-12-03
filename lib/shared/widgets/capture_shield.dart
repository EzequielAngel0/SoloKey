import 'package:flutter/widgets.dart';

import '../../app/capture_guard.dart';

/// SEC-018: mientras [active] y el widget siga en pantalla, la ventana de
/// Windows sale de las capturas ([CaptureGuard]). Suelta al ocultarse
/// ([active] pasa a false) y al cerrarse (`dispose`), así ninguna pantalla
/// olvida el `release`.
class CaptureShield extends StatefulWidget {
  const CaptureShield({super.key, required this.active, required this.child});

  /// Hay un secreto en claro a la vista.
  final bool active;
  final Widget child;

  @override
  State<CaptureShield> createState() => _CaptureShieldState();
}

class _CaptureShieldState extends State<CaptureShield> {
  bool _holding = false;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant CaptureShield old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.active == _holding) return;
    _holding = widget.active;
    _holding ? CaptureGuard.hold() : CaptureGuard.release();
  }

  @override
  void dispose() {
    if (_holding) CaptureGuard.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
