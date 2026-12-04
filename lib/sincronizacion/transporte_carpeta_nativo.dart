import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show Uint8List, visibleForTesting;
import 'package:path/path.dart' as p;

import 'transporte.dart';

TransporteSincronizacion crearTransporteCarpeta(String ruta) =>
    TransporteCarpeta(ruta);

/// Huella ya calculada de una copia, válida mientras el archivo conserve
/// tamaño y fecha de modificación.
class _HuellaConocida {
  const _HuellaConocida(this.tamano, this.modificado, this.huella, this.vista);
  final int tamano;
  final DateTime modificado;
  final String huella;

  /// Cuándo se calculó, con el reloj de este equipo.
  final DateTime vista;
}

class TransporteCarpeta
    implements TransporteSincronizacion, ObjetosSincronizacion {
  TransporteCarpeta(this.ruta);
  final String ruta;
  File get _archivo => File(p.join(ruta, 'notekat-boveda.json'));

  /// Se crea un transporte en cada sincronización: la caché es de la ruta.
  static final _conocidas = <String, _HuellaConocida>{};

  /// Si la fecha del archivo está tan cerca del cálculo, otra escritura en el
  /// mismo instante podría no cambiarla: se vuelve a leer. Cubre sistemas de
  /// archivos con resolución de dos segundos, como FAT o algunos SMB.
  static const _margenFecha = Duration(seconds: 3);

  /// Como respaldo, la huella se recalcula leyendo el archivo de vez en cuando
  /// aunque tamaño y fecha no cambien.
  static const caducidadHuella = Duration(minutes: 30);

  /// Lecturas completas de la copia.
  @visibleForTesting
  static int lecturas = 0;

  static String _huella(String contenido) =>
      sha256.convert(utf8.encode(contenido)).toString();

  Future<void> _recordar(String huella) async {
    try {
      final datos = await _archivo.stat();
      _conocidas[_archivo.path] = _HuellaConocida(
        datos.size,
        datos.modified,
        huella,
        DateTime.now(),
      );
    } on FileSystemException {
      _conocidas.remove(_archivo.path);
    }
  }

  @override
  Future<DocumentoRemoto> leer() async {
    if (!await Directory(ruta).exists()) {
      throw const FileSystemException(
        'La carpeta de sincronización no está disponible.',
      );
    }
    if (!await _archivo.exists()) {
      _conocidas.remove(_archivo.path);
      return const DocumentoRemoto(null, null);
    }
    lecturas++;
    final contenido = await _archivo.readAsString();
    final huella = _huella(contenido);
    await _recordar(huella);
    return DocumentoRemoto(contenido, huella);
  }

  /// La versión sigue siendo la huella del contenido, pero no se vuelve a leer
  /// el archivo si su tamaño y su fecha coinciden con los de la última lectura
  /// o escritura, salvo que esa fecha fuera demasiado reciente para fiarse de
  /// ella o que haya pasado [caducidadHuella].
  @override
  Future<String?> version() async {
    if (!await Directory(ruta).exists()) {
      throw const FileSystemException(
        'La carpeta de sincronización no está disponible.',
      );
    }
    final datos = await _archivo.stat();
    if (datos.type == FileSystemEntityType.notFound) {
      _conocidas.remove(_archivo.path);
      return null;
    }
    final conocida = _conocidas[_archivo.path];
    if (conocida != null &&
        conocida.tamano == datos.size &&
        conocida.modificado == datos.modified &&
        conocida.vista.difference(datos.modified) > _margenFecha &&
        DateTime.now().difference(conocida.vista) < caducidadHuella) {
      return conocida.huella;
    }
    return (await leer()).version;
  }

  @override
  Future<String?> escribir(String contenido, String? versionAnterior) async {
    final bloqueo = await File(p.join(ruta, '.notekat-bloqueo'))
        .open(mode: FileMode.append);
    var bloqueado = false;
    try {
      await bloqueo.lock(FileLock.exclusive);
      bloqueado = true;
      // Con el bloqueo tomado se lee siempre: aquí no vale la caché.
      final actual = await leer();
      if (actual.version != versionAnterior) {
        throw CambioRemoto();
      }
      final temporal = File('${_archivo.path}.tmp');
      await temporal.writeAsString(contenido, flush: true);
      await temporal.rename(_archivo.path);
      final huella = _huella(contenido);
      await _recordar(huella);
      return huella;
    } finally {
      if (bloqueado) await bloqueo.unlock();
      await bloqueo.close();
    }
  }

  /// Notas y adjuntos, cada uno en su archivo, junto a la copia.
  File _objeto(String nombre) {
    if (!nombreObjetoValido(nombre)) {
      throw ArgumentError.value(nombre, 'nombre', 'Objeto no válido');
    }
    return File(p.join(ruta, 'notekat-objetos', nombre));
  }

  @override
  Future<Uint8List?> leerObjeto(String nombre) async {
    final archivo = _objeto(nombre);
    if (!await archivo.exists()) return null;
    return archivo.readAsBytes();
  }

  @override
  Future<void> escribirObjeto(String nombre, Uint8List datos) async {
    final archivo = _objeto(nombre);
    // Su nombre es la huella del contenido: si ya está completo, es el mismo.
    if (await archivo.exists() && await archivo.length() == datos.length) {
      return;
    }
    await archivo.parent.create(recursive: true);
    final temporal = File('${archivo.path}.tmp');
    await temporal.writeAsBytes(datos, flush: true);
    await temporal.rename(archivo.path);
  }

  @override
  Future<void> borrarObjeto(String nombre) async {
    final archivo = _objeto(nombre);
    if (await archivo.exists()) await archivo.delete();
  }

  @override
  Future<Set<String>?> listarObjetos() async {
    final carpeta = Directory(p.join(ruta, 'notekat-objetos'));
    if (!await carpeta.exists()) return {};
    return {
      await for (final elemento in carpeta.list())
        if (elemento is File && nombreObjetoValido(p.basename(elemento.path)))
          p.basename(elemento.path),
    };
  }

  @override
  void cerrar() {}
}
