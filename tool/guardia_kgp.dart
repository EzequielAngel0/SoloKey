// PLA-22: guardia del plugin de Kotlin (KGP). Flutter avisa en cada build de Android con los plugins que aun aplican
// KGP ("Your app uses the following plugins that apply Kotlin Gradle Plugin (KGP): a, b") y avisa que una version
// futura no compilara con ellos. Esta guardia lee la salida de `flutter build apk` y falla si aparece uno que no esta
// en la lista permitida: un plugin nuevo (o una subida) no mete otro sin que alguien lo decida.
//
//   dart tool/guardia_kgp.dart <salida de flutter build apk>
//
// La lista permitida es [_permitidos]: los que hoy no tienen arreglo en nuestras manos (D.md, PLA-18). Al quitar uno
// (PLA-11 sube desktop_drop, PLA-21 quita workmanager) se borra de aqui. Si uno permitido deja de salir, solo lo dice.
// Salidas: 0 bien, 1 hay un plugin de mas, 2 uso o no encontre la salida del build.
import 'dart:io';

const _permitidos = {'desktop_drop', 'workmanager_android'};

final _aviso = RegExp(r'plugins that apply Kotlin Gradle Plugin \(KGP\):\s*([^\r\n]+)');

void main(List<String> args) {
  if (args.length != 1) {
    stderr.writeln('uso: dart tool/guardia_kgp.dart <salida de flutter build apk>');
    exit(2);
  }
  final f = File(args.single);
  if (!f.existsSync()) {
    stderr.writeln('guardia_kgp: no existe ${args.single}');
    exit(2);
  }
  final salida = f.readAsStringSync();
  if (!salida.contains('Built build')) {
    stderr.writeln('guardia_kgp: ${args.single} no parece la salida de un build terminado');
    exit(2);
  }
  final hallados = <String>{
    for (final m in _aviso.allMatches(salida))
      ...m.group(1)!.split(',').map((p) => p.trim()).where((p) => p.isNotEmpty),
  };
  final deMas = hallados.difference(_permitidos);
  final yaNo = _permitidos.difference(hallados);
  if (yaNo.isNotEmpty) {
    stdout.writeln('guardia_kgp: ya no aplican KGP: ${yaNo.join(', ')}; quitalos de _permitidos');
  }
  if (deMas.isNotEmpty) {
    stderr.writeln('guardia_kgp: plugins nuevos que aplican KGP: ${deMas.join(', ')}. '
        'Una version futura de Flutter no compilara con ellos: busca una version con Kotlin integrado o '
        'decide con el dueno si entra a la lista (tool/guardia_kgp.dart).');
    exit(1);
  }
  stdout.writeln('guardia_kgp: bien (${hallados.isEmpty ? 'ninguno aplica KGP' : hallados.join(', ')})');
}
