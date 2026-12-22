import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pasteboard/pasteboard.dart';

/// Lo atiende el código de Linux, macOS e iOS: `pasteboard` lee HTML en las
/// demás plataformas, pero no en estas.
const _canal = MethodChannel('notekat/portapapeles');

/// Lee el HTML del portapapeles del sistema. Se sustituye en las pruebas.
@visibleForTesting
Future<String?> Function() lectorHtmlPortapapeles = _leer;

/// Lo copiado con su formato, si la otra aplicación lo ofrece.
Future<String?> htmlPortapapeles() async {
  try {
    return await lectorHtmlPortapapeles();
  } catch (_) {
    // Sin él se pega el texto, como siempre.
    return null;
  }
}

Future<String?> _leer() async {
  if (kIsWeb ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.android) {
    return Pasteboard.html;
  }
  final lectura = _canal.invokeMethod<Object>('html');
  final datos = await (defaultTargetPlatform == TargetPlatform.linux
      // En Linux responde la aplicación de la que se copió, que puede estar
      // ocupada.
      ? lectura.timeout(const Duration(seconds: 1), onTimeout: () => null)
      : lectura);
  return switch (datos) {
    final Uint8List bytes => decodificarHtml(bytes),
    final String texto => texto,
    _ => null,
  };
}

/// El HTML del portapapeles va en UTF-8, pero algunos programas lo dejan en
/// UTF-16, con marca de orden o sin ella.
@visibleForTesting
String decodificarHtml(Uint8List bytes) {
  bool empieza(List<int> marca) =>
      bytes.length >= marca.length &&
      Iterable<int>.generate(marca.length).every((i) => bytes[i] == marca[i]);
  final alReves = empieza(const [0xfe, 0xff]);
  final conMarca = alReves || empieza(const [0xff, 0xfe]);
  if (conMarca || bytes.length > 3 && bytes[1] == 0 && bytes[3] == 0) {
    final datos = ByteData.sublistView(bytes);
    return String.fromCharCodes([
      for (var i = conMarca ? 2 : 0; i + 1 < bytes.length; i += 2)
        datos.getUint16(i, alReves ? Endian.big : Endian.little),
    ]);
  }
  return utf8.decode(bytes, allowMalformed: true);
}
