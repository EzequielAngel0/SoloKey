import 'dart:io';
import 'dart:math';

/// Guardia de contraste (DIS-14): que cada texto de Tinta y papel se lea sobre
/// cada fondo donde va, en los dos temas, con el contraste WCAG AA (4.5:1).
///
/// Lee los tonos de `lib/theme/app_palette.dart` (las constantes `light` y
/// `dark`, y sus gemelas de más contraste de DIS-19, `lightHighContrast` y
/// `darkHighContrast`, que piden además tinta suave y tenue a 7:1 y el
/// contorno de los controles a 3:1) y calcula el contraste de los pares de
/// abajo. Sale con 1 si alguno
/// baja de su mínimo; con 2 si no encuentra la paleta o le falta un rol.
/// `inkGhost` queda fuera a propósito: es solo para deshabilitado y
/// marcadores (no tiene que pasar AA). Los colores con transparencia (velo,
/// sombra) tampoco cuentan.
///
/// Uso: `dart run tool/guardia_contraste.dart` (en el pre-commit y el CI, junto
/// a la guardia de colores). Con `--tabla` imprime todos los pares.

/// Fondos donde va texto.
const _grounds = ['paper', 'sheet', 'raised', 'inset'];

/// Cada par: texto, fondo y mínimo. Se lee "este texto se pinta sobre este
/// fondo en algún componente del kit".
List<(String, String, double)> _pairs() => [
  // Los tres niveles de texto, sobre todas las superficies.
  for (final ink in ['ink', 'inkSoft', 'inkFaint'])
    for (final g in _grounds) (ink, g, 4.5),
  // El estado como texto (pastilla, fila destructiva, aviso), sobre las
  // superficies y sobre su propio fondo liso.
  for (final s in ['breach', 'weak', 'sound']) ...[
    for (final g in _grounds) (s, g, 4.5),
    (s, '${s}Wash', 4.5),
  ],
  // Texto de tinta sobre los fondos de aviso (título y mensaje del aviso,
  // número del resumen de salud).
  for (final s in ['breach', 'weak', 'sound']) ('ink', '${s}Wash', 4.5),
  for (final s in ['breach', 'weak', 'sound']) ('inkSoft', '${s}Wash', 4.5),
  // Letra sobre un color lleno: botón principal, destructivo y los estados.
  ('onInk', 'ink', 4.5),
  ('onBreach', 'breach', 4.5),
  ('onWeak', 'weak', 4.5),
  ('onSound', 'sound', 4.5),
  // Anillo de foco: no es texto, pide 3:1 (WCAG 1.4.11).
  for (final g in _grounds) ('focus', g, 3),
];

/// Lo que suma la paleta de más contraste (DIS-19): tinta suave y tenue a 7:1
/// (AAA) y el contorno de los controles a 3:1 (WCAG 1.4.11).
List<(String, String, double)> _highContrastPairs() => [
  for (final ink in ['inkSoft', 'inkFaint'])
    for (final g in _grounds) (ink, g, 7),
  for (final g in _grounds) ('ruleStrong', g, 3),
];

/// Las paletas que se revisan; las de más contraste suman sus pares.
const _themes = ['light', 'dark', 'lightHighContrast', 'darkHighContrast'];

void main(List<String> args) {
  final table = args.contains('--tabla');
  final file = File('lib/theme/app_palette.dart');
  if (!file.existsSync()) {
    stderr.writeln('[contraste] no encuentro lib/theme/app_palette.dart');
    exit(2);
  }
  final src = file.readAsStringSync();
  var failures = 0;
  var checked = 0;
  for (final theme in _themes) {
    final colors = _palette(src, theme);
    if (colors.isEmpty) {
      stderr.writeln('[contraste] no encuentro la paleta "$theme"');
      exit(2);
    }
    final pairs = [
      ..._pairs(),
      if (theme.endsWith('HighContrast')) ..._highContrastPairs(),
    ];
    for (final (fg, bg, min) in pairs) {
      final a = colors[fg];
      final b = colors[bg];
      if (a == null || b == null) {
        stderr.writeln(
          '[contraste] a "$theme" le falta ${a == null ? fg : bg}',
        );
        exit(2);
      }
      checked++;
      final r = _ratio(a, b);
      final ok = r >= min;
      if (!ok) failures++;
      if (!ok || table) {
        final mark = ok ? 'ok  ' : 'BAJO';
        stdout.writeln(
          '[contraste] $mark $theme  $fg sobre $bg: '
          '${r.toStringAsFixed(2)}:1 (mínimo ${min.toStringAsFixed(1)})',
        );
      }
    }
  }
  if (failures > 0) {
    stderr.writeln(
      '[contraste] ROJO: $failures de $checked pares bajan del mínimo. '
      'Ajusta el tono en lib/theme/app_palette.dart.',
    );
    exit(1);
  }
  stdout.writeln(
    '[contraste] VERDE: $checked pares en claro y oscuro, normal y con más '
    'contraste, pasan su mínimo.',
  );
}

/// Los roles opacos de `static const AppPalette <name> = AppPalette(...)`.
Map<String, int> _palette(String src, String name) {
  final start = RegExp(
    'static const AppPalette $name = AppPalette\\(',
  ).firstMatch(src);
  if (start == null) return const {};
  final end = src.indexOf(');', start.end);
  final body = src.substring(start.end, end);
  final out = <String, int>{};
  for (final m in RegExp(
    r'(\w+):\s*Color\(0x([0-9A-Fa-f]{8})\)',
  ).allMatches(body)) {
    final argb = int.parse(m.group(2)!, radix: 16);
    if ((argb >> 24) != 0xFF) continue; // con transparencia: no es un fondo fijo
    out[m.group(1)!] = argb & 0xFFFFFF;
  }
  return out;
}

/// Contraste WCAG 2 entre dos colores RGB.
double _ratio(int a, int b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (max(la, lb) + 0.05) / (min(la, lb) + 0.05);
}

double _luminance(int rgb) {
  double ch(int v) {
    final c = v / 255;
    return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * ch((rgb >> 16) & 0xFF) +
      0.7152 * ch((rgb >> 8) & 0xFF) +
      0.0722 * ch(rgb & 0xFF);
}
