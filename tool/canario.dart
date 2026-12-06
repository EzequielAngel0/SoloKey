// CAL-9: busca en los logs de una E2E los secretos que teclea la prueba. Si sale alguno, sale 1 y dice el
// archivo, la linea y el NOMBRE del secreto (nunca el valor: estos logs se publican en el CI).
//
//   dart tool/canario.dart <log> [<log>...]
//
// Los secretos salen de integration_test/support/secretos_e2e.dart y de test/vectores/v1/vectores.json (toda cadena
// bajo una clave que diga "password"), relativos a la raiz del repo (la carpeta padre de tool/). Se busca cada uno
// tal cual y escapado como JSON; si no es ASCII, tambien su tramo ASCII mas largo (la consola de Windows puede
// estropear la ñ o un emoji). Se ignoran los de menos de 8 caracteres: un PIN corto sale por azar en un log.
// Lee UTF-8 o UTF-16 (Tee-Object de PowerShell 5.1 escribe UTF-16), tambien mezclados. Salidas: 0 limpio, 1 hay secretos, 2 uso.
import 'dart:convert';
import 'dart:io';

const _minimo = 8;

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('uso: dart tool/canario.dart <log> [<log>...]');
    exit(2);
  }
  final raiz = File.fromUri(Platform.script).parent.parent.path;
  final secretos = <String, String>{..._deDart(raiz), ..._deVectores(raiz)};
  if (secretos.isEmpty) {
    stderr.writeln('canario: no encontre secretos que buscar (rutas mal?)');
    exit(2);
  }
  final patrones = <(String, String)>[];
  for (final MapEntry(key: nombre, value: valor) in secretos.entries) {
    for (final p in _formas(valor)) {
      if (p.length >= _minimo) patrones.add((nombre, p));
    }
  }

  var hallados = 0;
  for (final ruta in args) {
    final f = File(ruta);
    if (!f.existsSync()) {
      stderr.writeln('canario: no existe $ruta');
      exit(2);
    }
    final lineas = const LineSplitter().convert(_leer(f));
    for (var i = 0; i < lineas.length; i++) {
      for (final (nombre, p) in patrones) {
        if (lineas[i].contains(p)) {
          stdout.writeln('canario: $nombre aparece en $ruta:${i + 1}');
          hallados++;
          break;
        }
      }
    }
  }
  if (hallados > 0) {
    stdout.writeln('canario: $hallados lineas con secretos de la prueba en los logs (CAL-9). '
        'Busca el debugPrint, toString o error que los imprime.');
    exit(1);
  }
  stdout.writeln('canario: ${secretos.length} secretos buscados en ${args.length} logs, ninguno aparece');
}

Map<String, String> _deDart(String raiz) {
  final f = File('$raiz/integration_test/support/secretos_e2e.dart');
  final re = RegExp(r"^const\s+(\w+)\s*=\s*'([^'\\]*)';", multiLine: true);
  return {for (final m in re.allMatches(f.readAsStringSync())) m[1]!: m[2]!};
}

Map<String, String> _deVectores(String raiz) {
  final f = File('$raiz/test/vectores/v1/vectores.json');
  if (!f.existsSync()) return {};
  final r = <String, String>{};
  void recorrer(Object? n, String ruta) {
    if (n is Map) {
      n.forEach((k, v) {
        final aqui = '$ruta.$k';
        if (v is String && '$k'.toLowerCase().contains('password')) r['vectores$aqui'] = v;
        recorrer(v, aqui);
      });
    } else if (n is List) {
      for (var i = 0; i < n.length; i++) {
        recorrer(n[i], '$ruta[$i]');
      }
    }
  }

  recorrer(jsonDecode(f.readAsStringSync()), '');
  return r;
}

Set<String> _formas(String s) {
  final json = jsonEncode(s);
  final r = {s, json.substring(1, json.length - 1)};
  if (s.runes.any((c) => c > 127)) {
    final tramos = s.split(RegExp(r'[^\x20-\x7e]+'))..sort((a, b) => b.length - a.length);
    r.add(tramos.first);
  }
  return r;
}

String _leer(File f) {
  final b = f.readAsBytesSync();
  if (b.length >= 2 && b[0] == 0xFF && b[1] == 0xFE) {
    final u = <int>[for (var i = 2; i + 1 < b.length; i += 2) b[i] | (b[i + 1] << 8)];
    return String.fromCharCodes(u);
  }
  final sinBom = (b.length >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF) ? b.sublist(3) : b;
  // Un log que empieza en UTF-8 y sigue en UTF-16 (Tee-Object -Append sobre un archivo con BOM de UTF-8) deja un nulo entre
  // letra y letra: sin quitarlos, el secreto no casa y el canario dice limpio.
  return utf8.decode(sinBom, allowMalformed: true).replaceAll('\u0000', '');
}
