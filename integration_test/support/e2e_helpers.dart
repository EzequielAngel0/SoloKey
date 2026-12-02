import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solokey/core/infrastructure/vault/data_location.dart';

import 'accesibilidad.dart';

/// Shared engine for SoloKey E2E flows. See docs/proceso/PRUEBAS_INTEGRACION.md.
///
/// Golden rules baked in here:
///  - **Never** `pumpAndSettle` (TOTP `Timer.periodic`, auto-lock ticker and the
///    desktop sync daemon never "settle"). Wait by CONDITION instead.
///  - Clean state = a BRAND-NEW vault: wipe the isolated data dir (NUC-6) before
///    launching the app.
///  - Zero-Print: never log a revealed secret; assert against known values.

/// Pumps frames until [finder] matches or [timeout] elapses. On timeout it fails
/// with the currently visible texts — a cheap snapshot of where the flow stuck.
Future<void> waitFor(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 25),
  Duration step = const Duration(milliseconds: 100),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(step);
    if (finder.evaluate().isNotEmpty) return;
  }
  fail(
    'Did not appear within $timeout: $finder\n'
    'Visible texts: ${_visibleTexts(tester)}',
  );
}

/// Waits for ANY of [finders] and returns the index of the first that appears.
/// Handy for branching flows (Setup vs Unlock, biometric vs password).
Future<int> waitForAny(
  WidgetTester tester,
  List<Finder> finders, {
  Duration timeout = const Duration(seconds: 25),
  Duration step = const Duration(milliseconds: 100),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(step);
    for (var i = 0; i < finders.length; i++) {
      if (finders[i].evaluate().isNotEmpty) return i;
    }
  }
  fail(
    'None of the finders appeared within $timeout: $finders\n'
    'Visible texts: ${_visibleTexts(tester)}',
  );
}

/// Scrolls [finder] into view (best-effort) then taps it — guards against a tap
/// silently landing off the visible area on scrollable sheets/lists.
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  try {
    await tester.ensureVisible(finder);
  } catch (_) {
    // Not inside a scrollable, or already visible — fall through and tap.
  }
  await tester.pump(const Duration(milliseconds: 120));
  await tester.tap(finder);
  await tester.pump();
}

/// Enters [text] into the field whose [InputDecoration.labelText] equals [label]
/// — more stable than positional finders across layout tweaks. Goes through
/// [escribir] (CAL-6): waits for the screen, forces the keyboard and checks it.
Future<void> enterByLabel(
        WidgetTester tester, String label, String text) =>
    escribir(tester, fieldByLabel(label), text, nombre: '"$label"');

/// Escribe [texto] en [campo] como una persona y comprueba que quedo (CAL-6). Todas las E2E escriben por aqui.
///
/// Por que no basta `tester.enterText` (rojo de `e2e-android` del 2026-11-30, run 46504392776):
/// - Escribia con la pantalla del campo aun entrando o saliendo: una ruta que se anima hacia atras no acepta
///   toques ni foco (`IgnorePointer` y `canRequestFocus` en falso), y el toque cae en la pantalla de abajo.
/// - En `integration_test` no hay teclado de prueba registrado: `testTextInput.enterText` manda el texto con el
///   cliente `-1`, que el framework (en debug) entrega a la conexion de teclado abierta, sea del campo que sea; sin
///   conexion, se pierde. Y `showKeyboard` solo la abre si el probador cree que el campo cambio
///   (`binding.focusedEditable`): si el foco se fue y vuelve al mismo campo, no hay conexion y el texto se pierde.
/// Aqui se espera a que la ruta del campo este quieta y arriba, se olvida el campo anterior para forzar la
/// conexion, se espera a que el campo tenga el foco y el teclado, y se lee lo que quedo; hasta tres intentos.
/// Al fallar dice el largo y el estado del teclado, nunca el valor (puede ser una maestra).
Future<void> escribir(
  WidgetTester tester,
  Finder campo,
  String texto, {
  String nombre = 'el campo',
}) async {
  final uno = campo.first;
  final editable = find
      .descendant(of: uno, matching: find.byType(EditableText), matchRoot: true)
      .first;
  String leido() => tester.state<EditableTextState>(editable).textEditingValue.text;
  for (var intento = 1; intento <= 3; intento++) {
    await reanudarSiFuera(tester);
    await _esperarQuieto(tester, uno, nombre);
    if (uno.hitTestable().evaluate().isNotEmpty) {
      await tester.tap(uno);
      await tester.pump(const Duration(milliseconds: 100));
    }
    tester.binding.focusedEditable = null;
    await tester.showKeyboard(uno);
    await _esperarTeclado(tester, editable);
    tester.testTextInput.enterText(texto);
    await tester.pump();
    if (leido() == texto) return;
    debugPrint('e2e: $nombre no tomo lo escrito (intento $intento; '
        '${_estadoTeclado(tester, editable)}); otra vez desde cero');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 300));
  }
  fail('$nombre no tiene lo escrito tras 3 intentos (largo ${leido().length}, se esperaba '
      '${texto.length}; ${_estadoTeclado(tester, editable)})\n'
      'Visible: ${_visibleTexts(tester)}');
}

/// Si la ventana de la prueba perdio el foco del sistema (otra ventana encima), Flutter deja el foco en la
/// raiz y lo tecleado no llega a nadie. Una persona no escribe en una ventana sin foco: se lo devuelve.
Future<void> reanudarSiFuera(WidgetTester tester) async {
  final estado = tester.binding.lifecycleState;
  // null: el embebedor nunca informo uno (lo normal en estas corridas).
  if (estado == null || estado == AppLifecycleState.resumed) return;
  debugPrint('e2e: la ventana estaba en $estado; se le devuelve el foco');
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pump(const Duration(milliseconds: 100));
}

/// Espera a que la ruta del campo sea la de arriba y haya terminado de entrar (falla a los 10 s diciendo
/// que la bloquea), y despues hasta 3 s a que nada tape el campo (si sigue tapado, `showKeyboard` lo enfoca
/// sin tocarlo, como hacia `enterText`).
Future<void> _esperarQuieto(WidgetTester tester, Finder campo, String nombre) async {
  String? porQue() {
    if (campo.evaluate().isEmpty) return 'ya no esta en pantalla';
    final ruta = ModalRoute.of(tester.element(campo));
    if (ruta == null) return null;
    if (!ruta.isCurrent) return 'su pantalla no es la de arriba (${ruta.settings.name})';
    final anim = ruta.animation?.status;
    if (anim != null && anim != AnimationStatus.completed) {
      return 'su pantalla se esta animando ($anim)';
    }
    return null;
  }

  final fin = DateTime.now().add(const Duration(seconds: 10));
  var motivo = porQue();
  while (motivo != null && DateTime.now().isBefore(fin)) {
    await tester.pump(const Duration(milliseconds: 100));
    motivo = porQue();
  }
  if (motivo != null) {
    fail('No se puede escribir en $nombre: $motivo\nVisible: ${_visibleTexts(tester)}');
  }
  try {
    await tester.ensureVisible(campo);
  } catch (_) {
    // Fuera de un desplazable: ya esta donde esta.
  }
  final tapado = DateTime.now().add(const Duration(seconds: 3));
  while (campo.hitTestable().evaluate().isEmpty && DateTime.now().isBefore(tapado)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Hasta 2 s a que el campo tenga el foco. Con el foco y tras `requestKeyboard` (lo llama `showKeyboard`), la
/// conexion de teclado abierta es la suya: es la que recibe lo que manda `testTextInput` (ver [escribir]).
Future<void> _esperarTeclado(WidgetTester tester, Finder editable) async {
  final fin = DateTime.now().add(const Duration(seconds: 2));
  while (DateTime.now().isBefore(fin)) {
    if (tester.state<EditableTextState>(editable).widget.focusNode.hasFocus) return;
    await tester.pump(const Duration(milliseconds: 50));
  }
}

String _estadoTeclado(WidgetTester tester, Finder editable) {
  final e = tester.state<EditableTextState>(editable);
  return 'foco ${e.widget.focusNode.hasFocus}, foco en ${FocusManager.instance.primaryFocus}';
}

Finder fieldByLabel(String label) => find.byWidgetPredicate(
  (w) =>
      w is TextField &&
      (w.decoration?.labelText == label || w.decoration?.hintText == label),
);

/// Borra la carpeta de datos AISLADA (NUC-6) para empezar con una boveda nueva. Solo actua con las dos banderas:
/// `--dart-define=E2E_ALLOW_WIPE=1` y `--dart-define=SOLOKEY_DATA_DIR=<carpeta>` (que un release ignora). Nunca toca
/// la boveda real del equipo ni el almacen seguro del sistema: con datos aislados la app usa un almacen en archivo
/// dentro de esa carpeta. `bool.fromEnvironment` solo acepta "true", asi que se aceptan `=1` y `=true`.
const bool e2eWipeAllowed =
    String.fromEnvironment('E2E_ALLOW_WIPE') == '1' ||
    String.fromEnvironment('E2E_ALLOW_WIPE') == 'true';

/// Las E2E que borran solo corren con las dos banderas.
bool get e2eCanWipe => e2eWipeAllowed && isIsolatedDataDir;

Future<void> resetVault() async {
  if (!e2eCanWipe) return;
  final dir = Directory((await resolveDataLocation()).dataDir);
  for (final e in dir.listSync()) {
    e.deleteSync(recursive: true);
  }
}

/// CAL-1: revisa pantallas con la letra al 200 %, en los dos temas y en los dos idiomas, sin desbordes.
///
/// Uso, en una E2E que arranca la app (una por archivo):
/// ```dart
/// RevisionLetraYTemas.prepararAntesDeArrancar(tester);
/// final delTest = FlutterError.onError;
/// app.main(const <String>[]);                      // sin await
/// final rev = RevisionLetraYTemas.instalar(delTest); // justo despues: antes del primer cuadro
/// await waitFor(tester, find.byType(MiPantalla));
/// await rev.revisar(tester, 'Mi pantalla');
/// ```
/// La letra, el brillo y el idioma son los del sistema simulados (`TestPlatformDispatcher`): lo mismo que
/// `font_scale 2.0` en Android o la escala de texto de Windows, y la app los sigue (tema e idioma en "sistema").
/// Un desborde ("A RenderFlex overflowed...") no hace caer la prueba en el acto: se junta y [revisar] falla
/// con la pantalla, el tema y el idioma en los que salio. Cualquier otro error va al manejador de la prueba.
class RevisionLetraYTemas {
  RevisionLetraYTemas._(this._delTest);

  final void Function(FlutterErrorDetails)? _delTest;
  final List<String> _desbordes = [];
  final List<String> _accesibilidad = [];

  static const escala = 2.0;
  static const idiomas = [Locale('es'), Locale('en')];

  /// Letra al 200 %, tema claro y español, antes de `app.main` (el primer cuadro ya sale asi).
  static void prepararAntesDeArrancar(WidgetTester tester) {
    final d = tester.platformDispatcher;
    d.textScaleFactorTestValue = escala;
    d.platformBrightnessTestValue = Brightness.light;
    d.localeTestValue = idiomas.first;
    d.localesTestValue = [idiomas.first];
    addTearDown(d.clearAllTestValues);
  }

  /// Toma `FlutterError.onError` (la app pone el suyo al arrancar). Llamar justo despues de `app.main`.
  static RevisionLetraYTemas instalar(
    void Function(FlutterErrorDetails)? delTest,
  ) {
    final r = RevisionLetraYTemas._(delTest);
    FlutterError.onError = r._manejar;
    // Al terminar (verde o rojo) el probador exige su manejador de vuelta.
    addTearDown(r.quitar);
    return r;
  }

  void _manejar(FlutterErrorDetails d) {
    final texto = d.exceptionAsString();
    // Solo los desbordes que pinta el render; el fallo de la prueba (que los cita) sigue su camino.
    if (d.library == 'rendering library' && texto.contains('overflowed')) {
      _desbordes.add(texto.split('\n').first);
      return;
    }
    _delTest?.call(d);
  }

  /// Al final del recorrido: falla con todo lo de accesibilidad (PAN-13) que alguna pantalla no cumplio.
  void terminar() {
    if (_accesibilidad.isEmpty) return;
    final lista = _accesibilidad.join('\n');
    _accesibilidad.clear();
    fail('Accesibilidad (PAN-13):\n$lista');
  }

  /// Devuelve `FlutterError.onError` a la prueba (lo hace solo al terminar).
  void quitar() => FlutterError.onError = _delTest;

  /// Olvida los desbordes juntados hasta aqui: para pasar por pantallas de la v1 que su PAN aun no rehizo.
  void descartar() => _desbordes.clear();

  /// Pinta la pantalla actual en claro y oscuro, en español e inglés, con la letra al 200 %, y falla si algo
  /// se desbordo (lo de accesibilidad lo junta para [terminar]). Comprueba que el tema, el idioma y la letra de verdad cambiaron. Deja claro y español.
  Future<void> revisar(WidgetTester tester, String pantalla) async {
    final d = tester.platformDispatcher;
    for (final idioma in idiomas) {
      for (final brillo in Brightness.values) {
        d.localeTestValue = idioma;
        d.localesTestValue = [idioma];
        d.platformBrightnessTestValue = brillo;
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        final donde =
            '$pantalla (${brillo.name}, ${idioma.languageCode}, letra x$escala)';
        final ctx = tester.element(find.byType(Scaffold).last);
        expect(
          Theme.of(ctx).brightness,
          brillo,
          reason: '$donde: la app no cambio de tema',
        );
        expect(
          Localizations.localeOf(ctx).languageCode,
          idioma.languageCode,
          reason: '$donde: la app no cambio de idioma',
        );
        expect(
          MediaQuery.textScalerOf(ctx).scale(10),
          closeTo(10 * escala, 0.01),
          reason: '$donde: la letra no esta al 200 %',
        );
        if (_desbordes.isNotEmpty) {
          final lista = _desbordes.join('\n  ');
          _desbordes.clear();
          quitar();
          fail(
            '$donde se desborda:\n  $lista\nVisible: ${_visibleTexts(tester)}',
          );
        }
        // PAN-13: las guias de accesibilidad, en claro y en oscuro (el idioma no cambia lo que miden). Se juntan
        // y [terminar] falla con todas, para ver el recorrido entero en una corrida.
        if (idioma == idiomas.first) {
          _accesibilidad.addAll(await fallasDeAccesibilidad(tester, donde));
        }
      }
    }
    d.localeTestValue = idiomas.first;
    d.localesTestValue = [idiomas.first];
    d.platformBrightnessTestValue = Brightness.light;
    await tester.pump(const Duration(milliseconds: 300));
  }
}

List<String> _visibleTexts(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((t) => t.data)
    .whereType<String>()
    .where((s) => s.trim().isNotEmpty)
    .take(30)
    .toList();
