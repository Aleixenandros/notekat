import 'ajustes_planificacion.dart';
import 'plugin_notekat.dart';

/// Tareas con proyectos, hitos, tablero, diagrama de Gantt y hoja de ruta.
class PluginPlanificacion extends PluginNotekat {
  const PluginPlanificacion();

  @override
  String get identificador => 'planificacion';

  @override
  String get nombre => 'Tareas avanzadas';

  @override
  String get descripcion =>
      'Proyectos, hitos, dependencias, tablero, diagrama de Gantt y hoja de ruta para tus tareas.';

  @override
  String get ayudaActivacion =>
      'Al activarlo, el módulo Tareas muestra las vistas avanzadas con tus mismas tareas. Si lo desactivas vuelve la lista sencilla y no se pierde nada.';

  @override
  bool get tieneAjustes => true;

  @override
  Map<String, Object> get ajustesExportables =>
      AjustesPlanificacion.predeterminados;
}
