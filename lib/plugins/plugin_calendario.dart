import 'plugin_notekat.dart';

/// Plugin de calendario mensual de eventos y tareas con sincronización en Google Calendar.
class PluginCalendario extends PluginNotekat {
  const PluginCalendario();

  @override
  String get identificador => 'calendario';

  @override
  String get nombre => 'Calendario y Google Calendar';

  @override
  String get descripcion =>
      'Vista mensual de eventos y tareas con fecha, sincronizable con Google Calendar.';

  @override
  String get ayudaActivacion =>
      'Al activarlo aparece en la barra lateral y en Opciones. Conecta Google Calendar para sincronizar tus eventos.';

  @override
  bool get tieneAjustes => true;

  /// Sin el calendario elegido: suele ser una dirección de correo.
  @override
  Map<String, Object> get ajustesExportables => const {
    'cal_mostrar_tareas': true,
    'cal_lunes': true,
  };

  @override
  String get tituloAjustes => 'Calendario';
}
