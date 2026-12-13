import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// Abre el selector de carpetas del sistema y devuelve la ruta elegida, o
/// `null` si se cancela. La web no tiene selector de carpetas.
Future<String?> seleccionarCarpeta({String? titulo}) async {
  // En Android `pickDirectory()` devuelve el árbol `content://` de la carpeta,
  // que `dart:io` no sabe leer: allí se sigue pidiendo la ruta de archivos.
  if (defaultTargetPlatform == TargetPlatform.android) {
    // ignore: deprecated_member_use
    return FilePicker.getDirectoryPath(dialogTitle: titulo);
  }
  final uri = await FilePicker.pickDirectory(dialogTitle: titulo);
  if (uri == null) return null;
  final windows = defaultTargetPlatform == TargetPlatform.windows;
  // El URI de una carpeta acaba en barra y la ruta se guarda sin ella.
  return (windows ? p.windows : p.posix).normalize(
    uri.toFilePath(windows: windows),
  );
}
