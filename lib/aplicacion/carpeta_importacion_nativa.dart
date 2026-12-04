import 'dart:io';

import 'package:path/path.dart' as p;

import 'importacion.dart';

bool get puedeImportarCarpeta => true;

Future<List<ArchivoOrigen>> archivosDeCarpeta(String ruta) async {
  final raiz = Directory(ruta);
  final archivos = <ArchivoOrigen>[];
  // Los enlaces simbólicos no se siguen: podrían dar vueltas o salir de ella.
  Future<void> recorrer(Directory carpeta, String prefijo) async {
    await for (final entrada in carpeta.list(followLinks: false)) {
      final nombre = p.basename(entrada.path);
      if (esOculto(nombre)) continue;
      final relativa = prefijo.isEmpty ? nombre : '$prefijo/$nombre';
      if (entrada is Directory) {
        await recorrer(entrada, relativa);
      } else if (entrada is File) {
        if (archivos.length >= maximoArchivosCarpeta) {
          throw const CarpetaDemasiadoGrande();
        }
        int? tamano;
        try {
          tamano = await entrada.length();
        } on FileSystemException {
          // Se intentará leer igualmente y, si falla, se omitirá.
        }
        archivos.add((
          ruta: relativa,
          tamano: tamano,
          leer: entrada.readAsBytes,
        ));
      }
    }
  }

  await recorrer(raiz, p.basename(p.normalize(raiz.absolute.path)));
  return archivos;
}
