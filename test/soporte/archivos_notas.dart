import 'dart:io';

import 'package:path/path.dart' as p;

/// El archivo de una nota en una bóveda de disco, por el identificador de su
/// cabecera: el nombre sigue al título y la carpeta.
File? archivoNota(String boveda, String id) {
  final notas = Directory(p.join(boveda, 'notes'));
  if (!notas.existsSync()) return null;
  for (final entrada in notas.listSync(recursive: true)) {
    if (entrada is! File || p.extension(entrada.path) != '.md') continue;
    final String texto;
    try {
      texto = entrada.readAsStringSync();
    } on FileSystemException {
      continue;
    }
    final cabecera = RegExp(r'^---\n([\s\S]*?)\n---\n').firstMatch(texto);
    if (cabecera != null && cabecera[1]!.split('\n').contains('id: "$id"')) {
      return entrada;
    }
  }
  return null;
}

/// Rutas de los `.md` de una bóveda, relativas a ella y con `/`.
List<String> archivosNotas(String boveda) {
  final notas = Directory(p.join(boveda, 'notes'));
  if (!notas.existsSync()) return const [];
  return [
    for (final entrada in notas.listSync(recursive: true))
      if (entrada is File && p.extension(entrada.path) == '.md')
        p.relative(entrada.path, from: boveda).replaceAll(r'\', '/'),
  ]..sort();
}
