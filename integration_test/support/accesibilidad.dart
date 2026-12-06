import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// PAN-13: las guías de accesibilidad de Flutter sobre lo que está en pantalla, para TalkBack y Narrador:
///
/// - cada cosa que se toca tiene una etiqueta que el lector de pantalla pueda decir (`labeledTapTargetGuideline`;
///   un botón de solo icono sin `tooltip` falla aquí);
/// - en Android, se toca en al menos 48 × 48 (`androidTapTargetGuideline`; en Windows manda el ratón y la densidad
///   compacta del escritorio, así que ahí no se exige);
/// - el texto contrasta con su fondo (`textContrastGuideline`, WCAG AA), en Android: en Windows su captura sale sin
///   el texto y compara dos tonos del fondo.
///
/// La llama `RevisionLetraYTemas.revisar` en cada pantalla del recorrido, en claro y en oscuro. Devuelve lo que no
/// cumple, con la pantalla y la guía. Zero-Print: solo nombres de pantalla y lo que da la guía.
Future<List<String>> fallasDeAccesibilidad(
  WidgetTester tester,
  String pantalla,
) async {
  final semantica = tester.ensureSemantics();
  try {
    await tester.pump();
    final guias = <(AccessibilityGuideline, String)>[
      (labeledTapTargetGuideline, 'toque sin etiqueta'),
      if (Platform.isAndroid) (const _ToqueMinimo(), 'toque menor de 48 x 48'),
      // En Windows la captura de la guía sale sin el texto (mide dos tonos del fondo): solo en Android.
      if (Platform.isAndroid) (textContrastGuideline, 'contraste'),
    ];
    final fallas = <String>[];
    for (final (guia, nombre) in guias) {
      final r = await guia.evaluate(tester);
      if (!r.passed) {
        fallas.add('$pantalla, $nombre: ${(r.reason ?? '').trim()}');
      }
    }
    return fallas;
  } finally {
    semantica.dispose();
  }
}

/// PAN-13: el lector de pantalla recorre [enOrden] en ese orden (cada uno, parte de la etiqueta de un nodo).
Future<void> revisarOrdenDeLectura(
  WidgetTester tester,
  String pantalla,
  List<String> enOrden,
) async {
  final semantica = tester.ensureSemantics();
  try {
    await tester.pump();
    final etiquetas = tester.semantics
        .simulatedAccessibilityTraversal()
        .map((n) => n.label)
        .where((e) => e.isNotEmpty)
        .toList();
    var desde = 0;
    for (final e in enOrden) {
      final i = etiquetas.indexWhere((x) => x.contains(e), desde);
      if (i < 0) {
        fail(
          'Orden de lectura en "$pantalla": "$e" no llega despues de lo anterior.\nLeido: $etiquetas',
        );
      }
      desde = i + 1;
    }
  } finally {
    semantica.dispose();
  }
}

/// `androidTapTargetGuideline` (48 × 48) sin lo que el desplazamiento deja a medias: un campo cortado arriba
/// de la lista mide menos de 48 solo hasta que se desliza (la guía de Flutter solo lo salta en las listas con
/// desplazamiento implícito). Lo que se ve entero se mide igual.
class _ToqueMinimo extends MinimumTapTargetGuideline {
  const _ToqueMinimo()
    : super(
        size: const Size(48, 48),
        link: 'https://support.google.com/accessibility/android/answer/7101858',
      );

  @override
  bool shouldSkipNode(SemanticsNode node) {
    if (super.shouldSkipNode(node)) return true;
    final clip = node.parentPaintClipRect;
    if (clip == null) return false;
    final r = node.rect;
    const e = 0.01;
    // Pegado al borde del recorte: cortado por la lista que lo contiene.
    return r.top <= clip.top + e ||
        r.bottom >= clip.bottom - e ||
        r.left <= clip.left + e ||
        r.right >= clip.right - e;
  }
}
