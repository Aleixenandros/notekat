import 'dart:io';
import 'dart:typed_data';

String? rutaDeArgumento(String argumento) {
  if (argumento.toLowerCase().startsWith('file:')) {
    try {
      return Uri.parse(argumento).toFilePath();
    } on Object {
      return null;
    }
  }
  // Otro esquema (`smb://`, `http://`) no es un archivo que se pueda leer.
  if (RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]+://').hasMatch(argumento)) return null;
  return argumento;
}

Future<bool> existe(String ruta) => File(ruta).exists();
Future<int> tamano(String ruta) => File(ruta).length();
Future<Uint8List> leer(String ruta) => File(ruta).readAsBytes();

/// Borra la copia y la carpeta que se hizo para ella, si queda vacía.
Future<void> borrar(String ruta) async {
  try {
    final archivo = File(ruta);
    await archivo.delete();
    if (archivo.parent.parent.path.endsWith('entrada')) {
      await archivo.parent.delete();
    }
  } on FileSystemException {
    // Es una copia en una carpeta temporal: el sistema acaba limpiándola.
  }
}

Future<bool> mismoArchivo(String una, String otra) async {
  if (una == otra) return true;
  try {
    return await FileSystemEntity.identical(una, otra);
  } on FileSystemException {
    return false;
  }
}
