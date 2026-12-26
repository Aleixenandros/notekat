import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pasteboard/pasteboard.dart';

import '../../dominio/adjunto.dart';
import '../../idiomas/gestor_idiomas.dart';

export 'pegado_navegador_nativo.dart'
    if (dart.library.js_interop) 'pegado_navegador_web.dart';

/// Archivo que llega al editor sin pasar por el selector: pegado o soltado.
typedef ArchivoEntrante = ({String nombre, Uint8List bytes});

/// Archivos que llegan juntos al editor. Aplica los mismos límites que el
/// selector de adjuntos: 100 MB por archivo y 512 MB en toda la bóveda.
class LoteAdjuntos {
  LoteAdjuntos(Iterable<Adjunto> existentes) : _existentes = [...existentes] {
    for (final adjunto in _existentes) {
      if (_ids.add(adjunto.id)) _total += adjunto.bytes.length;
    }
  }

  final List<Adjunto> _existentes;
  final _ids = <String>{};
  var _total = 0;
  final nuevos = <Adjunto>[];

  /// Antes de leer un archivo, con el tamaño que anuncia.
  static void comprobarTamano(int bytes) {
    if (bytes > Adjunto.maximoBytes) {
      throw FormatException(t('El archivo supera el límite de 100 MB.'));
    }
  }

  /// Con [reutilizarIgual], una imagen idéntica a otra ya guardada usa la
  /// misma copia aunque llegue con otro nombre, como dos capturas iguales.
  void anadir(String nombre, Uint8List bytes, {bool reutilizarIgual = false}) {
    comprobarTamano(bytes.length);
    if (reutilizarIgual) {
      for (final adjunto in [..._existentes, ...nuevos]) {
        if (adjunto.esImagen &&
            adjunto.bytes.length == bytes.length &&
            listEquals(adjunto.bytes, bytes)) {
          nuevos.add(adjunto);
          return;
        }
      }
    }
    final adjunto = Adjunto.crear(nombre, bytes);
    if (_ids.add(adjunto.id)) _total += adjunto.bytes.length;
    if (_total > Adjunto.maximoBovedaBytes) {
      throw FormatException(
        t('La bóveda supera el límite de 512 MB de adjuntos.'),
      );
    }
    nuevos.add(adjunto);
  }
}

/// Formato de una imagen según sus primeros bytes, sin el punto.
String? extensionImagen(Uint8List bytes) {
  bool empieza(List<int> firma, [int desde = 0]) {
    if (bytes.length < desde + firma.length) return false;
    for (var i = 0; i < firma.length; i++) {
      if (bytes[desde + i] != firma[i]) return false;
    }
    return true;
  }

  if (empieza([0x89, 0x50, 0x4E, 0x47])) return 'png';
  if (empieza([0xFF, 0xD8, 0xFF])) return 'jpg';
  if (empieza([0x47, 0x49, 0x46, 0x38])) return 'gif';
  if (empieza([0x52, 0x49, 0x46, 0x46]) &&
      empieza([0x57, 0x45, 0x42, 0x50], 8)) {
    return 'webp';
  }
  if (empieza([0x42, 0x4D])) return 'bmp';
  if (empieza([0x49, 0x49, 0x2A, 0x00]) || empieza([0x4D, 0x4D, 0x00, 0x2A])) {
    return 'tiff';
  }
  return null;
}

/// Nombre de una imagen pegada, con la fecha para distinguirla en la nota.
String nombreCaptura(DateTime fecha, String extension) =>
    _nombreConFecha(t('Captura'), fecha, extension);

/// Nombre de una foto. La cámara y algunas galerías no dan más que un
/// identificador: entonces se le pone la fecha.
String nombreFoto(String original, DateTime fecha) {
  final punto = original.lastIndexOf('.');
  final base = punto < 0 ? original : original.substring(0, punto);
  final generado =
      base.isEmpty ||
      base.startsWith('image_picker') ||
      base.startsWith('scaled_') ||
      RegExp(r'^[0-9a-fA-F-]{30,}$').hasMatch(base) ||
      RegExp(r'^\d+$').hasMatch(base);
  if (!generado) return original;
  final extension = punto < 0 ? 'jpg' : original.substring(punto + 1);
  return _nombreConFecha(t('Foto'), fecha, extension.toLowerCase());
}

String _nombreConFecha(String palabra, DateTime fecha, String extension) {
  String dos(int valor) => valor.toString().padLeft(2, '0');
  return '$palabra ${fecha.year}-${dos(fecha.month)}-${dos(fecha.day)} '
      '${dos(fecha.hour)}.${dos(fecha.minute)}.${dos(fecha.second)}.$extension';
}

/// Una imagen pegada lista para guardarse. Windows entrega mapas de bits sin
/// comprimir: se guardan como PNG, que ocupa mucho menos y se ve en todas
/// partes. Devuelve nulo si los bytes no son una imagen reconocible.
Future<ArchivoEntrante?> imagenPegada(Uint8List bytes, DateTime fecha) async {
  var extension = extensionImagen(bytes);
  if (extension == null) return null;
  if (extension == 'bmp') {
    final png = await _comoPng(bytes);
    if (png != null) {
      bytes = png;
      extension = 'png';
    }
  }
  return (nombre: nombreCaptura(fecha, extension), bytes: bytes);
}

Future<Uint8List?> _comoPng(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    final cuadro = await codec.getNextFrame();
    final datos = await cuadro.image.toByteData(format: ui.ImageByteFormat.png);
    cuadro.image.dispose();
    codec.dispose();
    return datos?.buffer.asUint8List();
  } catch (_) {
    return null;
  }
}

/// Lee una imagen del portapapeles del sistema. Se sustituye en las pruebas.
@visibleForTesting
Future<Uint8List?> Function() lectorImagenPortapapeles = () => Pasteboard.image;

/// La imagen del portapapeles, solo si no hay texto que pegar: hojas de
/// cálculo y procesadores de texto copian también una imagen de lo elegido, y
/// lo esperado entonces es el texto.
Future<Uint8List?> imagenPortapapeles() async {
  try {
    final texto = await Clipboard.getData(Clipboard.kTextPlain);
    if (texto?.text?.isNotEmpty ?? false) return null;
  } catch (_) {
    // Sin texto legible se intenta igualmente con la imagen.
  }
  try {
    final imagen = await lectorImagenPortapapeles();
    return imagen == null || imagen.isEmpty ? null : imagen;
  } catch (_) {
    return null;
  }
}
