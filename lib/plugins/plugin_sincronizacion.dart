import 'plugin_exportacion.dart';

/// Activa la sincronización en Opciones y al pie de la columna de notas.
class PluginSincronizacion implements PluginNotekat {
  @override
  String get identificador => 'sincronizacion';
  @override
  String get nombre => 'Sincronización';
  @override
  String get descripcion =>
      'Mantén una copia en Google Drive, WebDAV o una carpeta de tu NAS.';
}
