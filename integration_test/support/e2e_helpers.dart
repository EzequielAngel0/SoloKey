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
/// — more stable than positional finders across layout tweaks.
Future<void> enterByLabel(
  WidgetTester tester,
  String label,
  String text,
) async {
  final field = fieldByLabel(label);
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  await tester.pump();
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
