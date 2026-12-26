import 'dart:typed_data';

String? rutaDeArgumento(String argumento) => null;
Future<bool> existe(String ruta) async => false;
Future<int> tamano(String ruta) => throw UnsupportedError(ruta);
Future<Uint8List> leer(String ruta) => throw UnsupportedError(ruta);
Future<void> borrar(String ruta) async {}
Future<bool> mismoArchivo(String una, String otra) async => false;
