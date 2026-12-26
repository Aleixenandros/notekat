import 'dart:typed_data';

import 'archivo_externo_nativo.dart'
    if (dart.library.js_interop) 'archivo_externo_web.dart'
    as plataforma;

/// Un archivo que ha dado otro programa.
class ArchivoExterno {
  ArchivoExterno(this.ruta, {String? nombre, this.temporal = false})
    : nombre = nombre ?? ruta.split(RegExp(r'[/\\]')).last;

  final String ruta;
  final String nombre;

  /// Es una copia hecha para Notekat, que se borra al terminar.
  final bool temporal;

  /// Una ruta o un enlace `file:` de la orden de apertura.
  static ArchivoExterno? deArgumento(String argumento) {
    final ruta = plataforma.rutaDeArgumento(argumento);
    return ruta == null ? null : ArchivoExterno(ruta);
  }

  Future<bool> existe() => plataforma.existe(ruta);
  Future<int> tamano() => plataforma.tamano(ruta);
  Future<Uint8List> leer() => plataforma.leer(ruta);

  Future<void> descartar() async {
    if (temporal) await plataforma.borrar(ruta);
  }

  /// Si es el mismo archivo que [otra], aunque se llegue por otro camino.
  Future<bool> esEl(String otra) => plataforma.mismoArchivo(ruta, otra);
}
