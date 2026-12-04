import 'plugin_calendario.dart';
import 'plugin_casillas.dart';
import 'plugin_exportacion.dart';
import 'plugin_pestanas.dart';
import 'plugin_planificacion.dart';
import 'plugin_sincronizacion.dart';

/// Catálogo central de plugins integrados en Notekat.
abstract final class RegistroPlugins {
  static const sincronizacion = PluginSincronizacion();
  static const exportacion = PluginExportacion();
  static const casillas = PluginCasillas();
  static const calendario = PluginCalendario();
  static const planificacion = PluginPlanificacion();
  static const pestanas = PluginPestanas();

  /// Orden en que se muestran en Opciones → Plugins.
  static const List<PluginNotekat> integrados = [
    sincronizacion,
    exportacion,
    casillas,
    calendario,
    planificacion,
    pestanas,
  ];

  static PluginNotekat? porId(String identificador) {
    for (final plugin in integrados) {
      if (plugin.identificador == identificador) return plugin;
    }
    return null;
  }

  static bool habilitado(
    String identificador,
    Map<String, dynamic> preferencias,
  ) => porId(identificador)?.estaHabilitado(preferencias) ?? false;
}
