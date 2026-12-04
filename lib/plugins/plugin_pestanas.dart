import 'plugin_notekat.dart';

/// Organización avanzada de las pestañas: grupos con nombre y color,
/// pestañas fijadas, fila vertical y el módulo Pestañas. Sin él, la fila es
/// la sencilla: abrir, cerrar, reordenar y reabrir.
///
/// Lo que se organiza se guarda en la sesión de cada espacio aunque el
/// plugin esté desactivado, para encontrarlo igual al volver a activarlo.
/// Las mejoras de las pestañas que vayan más allá de la fila sencilla
/// crecen aquí.
class PluginPestanas extends PluginNotekat {
  const PluginPestanas();

  @override
  String get identificador => 'pestanas';

  @override
  String get nombre => 'Pestañas avanzadas';

  @override
  String get descripcion =>
      'Grupos de pestañas con nombre y color, pestañas fijadas, fila vertical y un módulo para organizarlas.';

  @override
  String get ayudaActivacion =>
      'Al activarlo aparece el módulo Pestañas en la barra lateral y el menú de cada pestaña permite fijarla o moverla a un grupo. Si lo desactivas, la fila vuelve a ser sencilla y tus grupos se guardan para cuando lo actives.';
}
