import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/kit/kit.dart';

/// Marco de las pantallas de acceso (primer uso, desbloqueo, recuperación).
///
/// Directo sobre el papel, sin tarjeta (PAN-16). Celular: el contenido a lo
/// ancho. Escritorio o tableta (ancho de 600 o más): centrado, con más margen
/// y un ancho de lectura. Siempre desplazable, para que aguante la letra al 200 %.
class AccessLayout extends StatelessWidget {
  const AccessLayout({super.key, required this.children, this.appBar});

  final List<Widget> children;
  final PreferredSizeWidget? appBar;

  static const double _maxWidth = 460;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: appBar,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 600;
            final column = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            );
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: wide ? AppSpace.xl : AppSpace.lg,
                      vertical: AppSpace.xl,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: _maxWidth),
                      // Directo sobre el papel, sin tarjeta (PAN-16, ADR-0014). Nada de contenedor de
                      // semántica aquí: juntaría los textos en un bloque y el lector los leería
                      // fuera de orden (PAN-13).
                      child: column,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Encabezado de una pantalla de acceso: la marca, el paso (si hay) y el
/// título con su explicación.
class AccessHeader extends StatelessWidget {
  const AccessHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.step,
    this.showMark = true,
  });

  final String title;
  final String? subtitle;

  /// "Paso 1 de 3 · ...", ya traducido.
  final String? step;
  final bool showMark;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showMark) ...[
          const Center(child: SoloKeyMark(size: 64)),
          const SizedBox(height: AppSpace.xl),
        ],
        if (step != null) ...[
          Text(step!, style: t.labelLarge?.copyWith(color: p.inkSoft)),
          const SizedBox(height: AppSpace.sm),
        ],
        Semantics(
          header: true,
          child: Text(title, style: t.headlineLarge),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: AppSpace.sm),
          Text(subtitle!, style: t.bodyLarge?.copyWith(color: p.inkSoft)),
        ],
      ],
    );
  }
}
