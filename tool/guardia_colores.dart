import 'dart:io';

/// Guardia de colores fijos (DIS-8): en Tinta y papel todo color sale del tema
/// (`context.palette`), porque un color fijo es lo que rompe el modo oscuro.
///
/// Cuenta, por archivo de `lib/` (fuera de `lib/theme/` y lo generado):
///   - `Colors.x` (menos `Colors.transparent`),
///   - `Color(0x...)`, `Color.fromARGB(...)` y `Color.fromRGBO(...)`,
///   - los alias de la v1 de `AppPalette` (`palette.accent`, `p.textMuted`...),
///     leídos de la sección "Alias de la v1" de `lib/theme/app_palette.dart`,
///   - los radios viejos `AppTheme.rCard`, `rInput` y `rPill`.
///
/// La base (`tool/guardia_colores_base.txt`) guarda lo que ya había cuando
/// nació la guardia, como el trinquete de cobertura pero al revés: **solo
/// baja**. Falla (salida 1) si un archivo tiene más que su base o si uno nuevo
/// trae alguno. Una línea con `// color-fijo: <motivo>` no cuenta (por ejemplo,
/// el fondo blanco que un QR necesita para leerse).
///
/// Uso:
///   dart run tool/guardia_colores.dart              # revisar
///   dart run tool/guardia_colores.dart --actualizar # bajar la base (nunca sube)
void main(List<String> args) {
  final update = args.contains('--actualizar');
  final root = Directory.current.path;
  final aliases = _aliases(File('$root/lib/theme/app_palette.dart'));
  if (aliases.isEmpty) {
    stderr.writeln('[guardia] no encontré la sección "Alias de la v1" de '
        'lib/theme/app_palette.dart');
    exit(2);
  }

  final patterns = <RegExp>[
    RegExp(r'\bColors\.(?!transparent\b)[a-zA-Z]\w*'),
    RegExp(r'\bColor\(\s*0x[0-9A-Fa-f]+\s*\)'),
    RegExp(r'\bColor\.from(ARGB|RGBO)\('),
    RegExp('\\b(palette|p)\\.(${aliases.join('|')})\\b'),
    RegExp(r'\bAppTheme\.r(Card|Input|Pill)\b'),
  ];

  final found = <String, List<String>>{};
  for (final f in Directory('$root/lib').listSync(recursive: true)) {
    if (f is! File || !f.path.endsWith('.dart')) continue;
    final rel = f.path.substring(root.length + 1).replaceAll('\\', '/');
    if (_skip(rel)) continue;
    final lines = f.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final code = line.trimLeft();
      if (code.startsWith('//')) continue;
      if (line.contains('// color-fijo:')) continue;
      for (final re in patterns) {
        for (final m in re.allMatches(line)) {
          found.putIfAbsent(rel, () => []).add('$rel:${i + 1}: ${m[0]}');
        }
      }
    }
  }

  final baseFile = File('$root/tool/guardia_colores_base.txt');
  // Sin base, --actualizar la crea con lo que hay (solo la primera vez).
  final base = update && !baseFile.existsSync()
      ? {for (final e in found.entries) e.key: e.value.length}
      : _readBase(baseFile);

  var over = 0;
  for (final e in found.entries) {
    final allowed = base[e.key] ?? 0;
    if (e.value.length > allowed) {
      over++;
      stderr.writeln('[guardia] ${e.key}: ${e.value.length} colores fijos o '
          'alias de la v1 (la base permite $allowed):');
      for (final hit in e.value) {
        stderr.writeln('  $hit');
      }
    }
  }
  if (over > 0) {
    stderr.writeln('[guardia] ROJO: usa los tokens de context.palette (ver '
        'lib/theme/app_palette.dart y el kit en lib/shared/widgets/kit/). Si un '
        'color fijo es necesario, márcalo con // color-fijo: <motivo>.');
    exit(1);
  }

  final lowered = <String>[
    for (final e in base.entries)
      if ((found[e.key]?.length ?? 0) < e.value) e.key,
  ];
  final total = found.values.fold<int>(0, (a, l) => a + l.length);

  if (update) {
    final out = StringBuffer()
      ..writeln('# Base de tool/guardia_colores.dart (DIS-8). Solo baja: '
          'dart run tool/guardia_colores.dart --actualizar')
      ..writeln('# <archivo> <cuantos>');
    final keys = found.keys.toList()..sort();
    for (final k in keys) {
      out.writeln('$k ${found[k]!.length}');
    }
    baseFile.writeAsStringSync(out.toString());
    stdout.writeln('[guardia] base actualizada: $total en ${keys.length} '
        'archivos.');
    return;
  }

  if (lowered.isNotEmpty) {
    stdout.writeln('[guardia] bajaron ${lowered.length} archivos; fija la base '
        'con --actualizar: ${lowered.join(', ')}');
  }
  stdout.writeln('[guardia] VERDE: $total pendientes de la v1 en '
      '${found.length} archivos, ninguno nuevo.');
}

bool _skip(String rel) =>
    rel.startsWith('lib/theme/') ||
    rel.startsWith('lib/l10n/') ||
    rel.startsWith('lib/core/infrastructure/rust/') ||
    rel.endsWith('.g.dart') ||
    rel.endsWith('.freezed.dart') ||
    rel.endsWith('.config.dart');

/// Los nombres de `Color get <alias> =>` después del rótulo de la v1.
List<String> _aliases(File palette) {
  final names = <String>[];
  var inAliases = false;
  final getter = RegExp(r'Color get (\w+) =>');
  for (final line in palette.readAsLinesSync()) {
    if (line.contains('Alias de la v1')) inAliases = true;
    if (!inAliases) continue;
    final m = getter.firstMatch(line);
    if (m != null) names.add(m[1]!);
  }
  return names;
}

Map<String, int> _readBase(File f) {
  if (!f.existsSync()) return {};
  final base = <String, int>{};
  for (final raw in f.readAsLinesSync()) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final i = line.lastIndexOf(' ');
    base[line.substring(0, i)] = int.parse(line.substring(i + 1));
  }
  return base;
}
