import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Imagen de la marca de agua. Se guarda en las preferencias, así que se
/// reduce a un PNG pequeño.
abstract final class ImagenMarca {
  static const maximoOrigen = 20 * 1024 * 1024;
  static const maximoGuardado = 400 * 1024;

  /// PNG reducido. Lanza [FormatException] si no es una imagen legible.
  static Future<Uint8List> preparar(Uint8List original) async {
    if (original.length > maximoOrigen) {
      throw const FormatException('La imagen supera los 20 MB.');
    }
    for (final lado in const [800, 500, 320, 200]) {
      final Uint8List png;
      try {
        png = await _reducir(original, lado);
      } catch (_) {
        throw const FormatException('No se ha podido leer la imagen.');
      }
      if (png.length <= maximoGuardado) return png;
    }
    throw const FormatException('No se ha podido leer la imagen.');
  }

  static Future<Uint8List> _reducir(Uint8List original, int lado) async {
    final memoria = await ui.ImmutableBuffer.fromUint8List(original);
    final codec = await ui.instantiateImageCodecWithSize(
      memoria,
      getTargetSize: (ancho, alto) {
        final mayor = ancho > alto ? ancho : alto;
        if (mayor <= lado) return ui.TargetImageSize(width: ancho);
        return ancho >= alto
            ? ui.TargetImageSize(width: lado)
            : ui.TargetImageSize(height: lado);
      },
    );
    try {
      final imagen = (await codec.getNextFrame()).image;
      try {
        final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
        return datos!.buffer.asUint8List();
      } finally {
        imagen.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  static const _firma = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

  /// Bytes guardados, o nulo si faltan o no son un PNG.
  static Uint8List? leer(String guardada) {
    if (guardada.isEmpty || guardada.length > maximoGuardado * 2) return null;
    try {
      final bytes = base64Decode(guardada);
      if (bytes.length < 24) return null;
      for (var i = 0; i < _firma.length; i++) {
        if (bytes[i] != _firma[i]) return null;
      }
      return bytes;
    } on FormatException {
      return null;
    }
  }
}
