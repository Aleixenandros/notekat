import 'plugin_notekat.dart';

/// Activa la sincronización en Opciones y al pie de la columna de notas.
class PluginSincronizacion extends PluginNotekat {
  const PluginSincronizacion();

  @override
  String get identificador => 'sincronizacion';
  @override
  String get nombre => 'Sincronización';
  @override
  String get descripcion =>
      'Mantén una copia en Google Drive, WebDAV o una carpeta de tu NAS.';
  @override
  String get ayudaActivacion =>
      'Al activarla aparece en el menú de Opciones y al pie de la lista de notas. Al desactivarla no se borra ninguna copia.';
  @override
  bool get tieneAjustes => true;
  @override
  String get tituloAjustes => 'Sincronización';

  /// Desactivada de fábrica; quien ya la usaba la conserva.
  @override
  bool estaHabilitado(Map<String, dynamic> preferencias) =>
      preferencias[clavePreferencia] as bool? ??
      (preferencias['ultima_sincronizacion'] != null ||
          preferencias['tipo_sincronizacion'] != null);
}
