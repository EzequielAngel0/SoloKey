import 'dart:ffi';
import 'dart:io';

import 'package:flutter/widgets.dart';

/// "Reducir movimiento" del sistema (DIS-9), en Android y en Windows.
///
/// Android ya lo entrega a Flutter ("Quitar animaciones" en Accesibilidad):
/// llega como `MediaQuery.disableAnimationsOf`. **Windows no**: su motor solo
/// pasa el alto contraste, así que aquí se lee "Mostrar animaciones en Windows"
/// (Accesibilidad > Efectos visuales) y, si está apagado, se pone
/// `disableAnimations` en el `MediaQuery` de toda la app. A partir de ahí, el
/// kit y las transiciones de pantalla ([AppMotion.of]) van sin animación.
///
/// Se vuelve a leer al regresar a la app, por si el ajuste cambió.
class ReduceMotion extends StatefulWidget {
  const ReduceMotion({super.key, required this.child});

  final Widget child;

  /// El sistema pide menos movimiento (lo que diga Windows o el motor).
  static bool systemAsks() =>
      WidgetsBinding
          .instance
          .platformDispatcher
          .accessibilityFeatures
          .disableAnimations ||
      _windowsAnimationsOff();

  @override
  State<ReduceMotion> createState() => _ReduceMotionState();
}

class _ReduceMotionState extends State<ReduceMotion>
    with WidgetsBindingObserver {
  bool _windowsOff = _windowsAnimationsOff();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reread();
  }

  @override
  void didChangeAccessibilityFeatures() => _reread();

  void _reread() {
    final off = _windowsAnimationsOff();
    if (off != _windowsOff) setState(() => _windowsOff = off);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (!_windowsOff || mq.disableAnimations) return widget.child;
    return MediaQuery(
      data: mq.copyWith(disableAnimations: true),
      child: widget.child,
    );
  }
}

// ── Windows: SystemParametersInfoW(SPI_GETCLIENTAREAANIMATION) ──────────────

const int _spiGetClientAreaAnimation = 0x1042;

typedef _SpiNative = Int32 Function(Uint32, Uint32, Pointer<Int32>, Uint32);
typedef _SpiDart = int Function(int, int, Pointer<Int32>, int);
typedef _AllocNative = Pointer<Void> Function(IntPtr);
typedef _AllocDart = Pointer<Void> Function(int);
typedef _FreeNative = Void Function(Pointer<Void>);
typedef _FreeDart = void Function(Pointer<Void>);

/// `true` si "Mostrar animaciones en Windows" está apagado. Fuera de Windows,
/// o si la llamada falla, `false` (se anima como siempre).
bool _windowsAnimationsOff() {
  if (!Platform.isWindows) return false;
  try {
    final user32 = DynamicLibrary.open('user32.dll');
    final ole32 = DynamicLibrary.open('ole32.dll');
    final spi = user32.lookupFunction<_SpiNative, _SpiDart>(
      'SystemParametersInfoW',
    );
    final alloc = ole32.lookupFunction<_AllocNative, _AllocDart>(
      'CoTaskMemAlloc',
    );
    final free = ole32.lookupFunction<_FreeNative, _FreeDart>('CoTaskMemFree');

    final out = alloc(sizeOf<Int32>()).cast<Int32>();
    if (out == nullptr) return false;
    try {
      out.value = 1;
      final ok = spi(_spiGetClientAreaAnimation, 0, out, 0);
      return ok != 0 && out.value == 0;
    } finally {
      free(out.cast());
    }
  } catch (_) {
    return false;
  }
}
