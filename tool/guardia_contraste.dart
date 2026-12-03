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
/// Daltonismo (DIS-23): el rojo, el ámbar y el verde del estado (`breach`,
/// `weak`, `sound`) tienen que seguir distinguiéndose entre sí con
/// protanopia, deuteranopia y tritanopia, en las cuatro paletas. Se simula cada
/// tipo con las matrices de Machado, Oliveira y Fernandes (2009), severidad
/// total (el peor caso), y se mide la diferencia con CIEDE2000: al menos
/// [_minCvd]. Es la red; el icono del estado va siempre.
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

/// Diferencia mínima (CIEDE2000) entre dos estados con daltonismo. Desde 10 se
/// distinguen de un vistazo; con los tonos de antes de DIS-23, rojo y ámbar
/// claros daban 3,3 con deuteranopia.
const double _minCvd = 10;

/// Los colores del estado que no se pueden confundir.
const _states = ['breach', 'weak', 'sound'];

/// Machado 2009, severidad 1, sobre RGB lineal.
const _cvd = <String, List<List<double>>>{
  'protanopia': [
    [0.152286, 1.052583, -0.204868],
    [0.114503, 0.786281, 0.099216],
    [-0.003882, -0.048116, 1.051998],
  ],
  'deuteranopia': [
    [0.367322, 0.860646, -0.227968],
    [0.280085, 0.672501, 0.047413],
    [-0.011820, 0.042940, 0.968881],
  ],
  'tritanopia': [
    [1.255528, -0.076749, -0.178779],
    [-0.078411, 0.930809, 0.147602],
    [0.004733, 0.691367, 0.303900],
  ],
};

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
    for (final MapEntry(key: kind, value: m) in _cvd.entries) {
      for (var i = 0; i < _states.length; i++) {
        for (var j = i + 1; j < _states.length; j++) {
          final a = _states[i];
          final b = _states[j];
          checked++;
          final d = _deltaE2000(
            _lab(_simulate(colors[a]!, m)),
            _lab(_simulate(colors[b]!, m)),
          );
          final ok = d >= _minCvd;
          if (!ok) failures++;
          if (!ok || table) {
            final mark = ok ? 'ok  ' : 'BAJO';
            stdout.writeln(
              '[contraste] $mark $theme  $a contra $b con $kind: '
              'diferencia ${d.toStringAsFixed(1)} (mínimo '
              '${_minCvd.toStringAsFixed(0)})',
            );
          }
        }
      }
    }
  }
  if (failures > 0) {
    stderr.writeln(
      '[contraste] ROJO: $failures de $checked pares bajan del mínimo. '
      'Ajusta el tono en lib/theme/app_palette.dart (con daltonismo, '
      'separar la luz de dos estados ayuda más que moverles el tono).',
    );
    exit(1);
  }
  stdout.writeln(
    '[contraste] VERDE: $checked pares en claro y oscuro, normal y con más '
    'contraste, pasan su mínimo; rojo, ámbar y verde se distinguen con los '
    'tres tipos de daltonismo.',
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
    // Con transparencia: no es un fondo fijo.
    if ((argb >> 24) != 0xFF) continue;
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

/// sRGB a lineal (IEC 61966-2-1).
double _linear(int v) {
  final c = v / 255;
  return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4).toDouble();
}

/// Cómo ve [rgb] alguien con ese daltonismo: RGB lineal, recortado a 0..1.
List<double> _simulate(int rgb, List<List<double>> m) {
  final l = [
    _linear((rgb >> 16) & 0xFF),
    _linear((rgb >> 8) & 0xFF),
    _linear(rgb & 0xFF),
  ];
  return [
    for (final row in m)
      (row[0] * l[0] + row[1] * l[1] + row[2] * l[2]).clamp(0.0, 1.0),
  ];
}

/// RGB lineal a CIELAB (D65).
(double, double, double) _lab(List<double> l) {
  final x = (0.4124564 * l[0] + 0.3575761 * l[1] + 0.1804375 * l[2]) / 0.95047;
  final y = 0.2126729 * l[0] + 0.7151522 * l[1] + 0.0721750 * l[2];
  final z = (0.0193339 * l[0] + 0.1191920 * l[1] + 0.9503041 * l[2]) / 1.08883;
  double f(double t) =>
      t > 216 / 24389 ? pow(t, 1 / 3).toDouble() : (24389 / 27 * t + 16) / 116;
  final fx = f(x), fy = f(y), fz = f(z);
  return (116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz));
}

/// Diferencia de color CIEDE2000 (Sharma, Wu y Dalal, 2005).
double _deltaE2000((double, double, double) p, (double, double, double) q) {
  double rad(double d) => d * pi / 180;
  double deg(double r) => r * 180 / pi;
  final (l1, a1, b1) = p;
  final (l2, a2, b2) = q;
  final cBar = (sqrt(a1 * a1 + b1 * b1) + sqrt(a2 * a2 + b2 * b2)) / 2;
  final c7 = pow(cBar, 7);
  final g = 0.5 * (1 - sqrt(c7 / (c7 + pow(25, 7))));
  final a1p = (1 + g) * a1, a2p = (1 + g) * a2;
  final c1p = sqrt(a1p * a1p + b1 * b1), c2p = sqrt(a2p * a2p + b2 * b2);
  double hue(double b, double a) =>
      (b == 0 && a == 0) ? 0 : (deg(atan2(b, a)) + 360) % 360;
  final h1p = hue(b1, a1p), h2p = hue(b2, a2p);
  final dL = l2 - l1;
  final dC = c2p - c1p;
  var dh = 0.0;
  if (c1p * c2p != 0) {
    dh = h2p - h1p;
    if (dh > 180) {
      dh -= 360;
    } else if (dh < -180) {
      dh += 360;
    }
  }
  final dH = 2 * sqrt(c1p * c2p) * sin(rad(dh / 2));
  final lBar = (l1 + l2) / 2;
  final cBarP = (c1p + c2p) / 2;
  double hBar;
  if (c1p * c2p == 0) {
    hBar = h1p + h2p;
  } else if ((h1p - h2p).abs() <= 180) {
    hBar = (h1p + h2p) / 2;
  } else {
    hBar = (h1p + h2p + (h1p + h2p < 360 ? 360 : -360)) / 2;
  }
  final t =
      1 -
      0.17 * cos(rad(hBar - 30)) +
      0.24 * cos(rad(2 * hBar)) +
      0.32 * cos(rad(3 * hBar + 6)) -
      0.20 * cos(rad(4 * hBar - 63));
  final dTheta = 30 * exp(-pow((hBar - 275) / 25, 2));
  final cp7 = pow(cBarP, 7);
  final rC = 2 * sqrt(cp7 / (cp7 + pow(25, 7)));
  final sL = 1 + 0.015 * pow(lBar - 50, 2) / sqrt(20 + pow(lBar - 50, 2));
  final sC = 1 + 0.045 * cBarP;
  final sH = 1 + 0.015 * cBarP * t;
  final rT = -sin(rad(2 * dTheta)) * rC;
  final kl = dL / sL, kc = dC / sC, kh = dH / sH;
  return sqrt(kl * kl + kc * kc + kh * kh + rT * kc * kh);
}
