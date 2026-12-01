/// Contrato común de los plugins integrados en Notekat.
abstract class PluginNotekat {
  const PluginNotekat();

  String get identificador;
  String get nombre;
  String get descripcion;

  /// Explicación breve de dónde aparecen las capacidades al activar el plugin.
  String get ayudaActivacion => '';

  /// Clave en `ControladorBoveda.preferencias` donde se guarda su estado.
  String get clavePreferencia => 'plugin_$identificador';

  /// Si el plugin aporta una sección propia de configuración dentro de Opciones.
  bool get tieneAjustes => false;

  /// Título de su sección en Opciones cuando [tieneAjustes] es cierto.
  String get tituloAjustes => nombre;

  /// Preferencias que se incluyen al exportar el plugin, con su valor de
  /// fábrica. Nunca cuentas, direcciones ni credenciales.
  Map<String, Object> get ajustesExportables => const {};

  /// Indica si el plugin está activo según las preferencias actuales.
  bool estaHabilitado(Map<String, dynamic> preferencias) =>
      preferencias[clavePreferencia] as bool? ?? false;
}
