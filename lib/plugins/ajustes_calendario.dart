/// Preferencias locales del plugin de Calendario y Google Calendar.
class AjustesCalendario {
  const AjustesCalendario({
    this.calendarioGoogleId = 'primary',
    this.calendarioGoogleNombre = '',
    this.recordarAcceso = true,
    this.mostrarTareas = true,
    this.primerDiaLunes = true,
  });

  final String calendarioGoogleId;
  final String calendarioGoogleNombre;
  final bool recordarAcceso;
  final bool mostrarTareas;
  final bool primerDiaLunes;

  static const predeterminados = <String, Object>{
    'cal_google_id': 'primary',
    'cal_google_nombre': '',
    'cal_recordar': true,
    'cal_mostrar_tareas': true,
    'cal_lunes': true,
  };

  factory AjustesCalendario.desde(Map<String, dynamic> preferencias) {
    T valor<T>(String clave) {
      final guardado = preferencias[clave];
      return guardado is T ? guardado : predeterminados[clave] as T;
    }

    final id = valor<String>('cal_google_id').trim();
    return AjustesCalendario(
      calendarioGoogleId: id.isEmpty ? 'primary' : id,
      calendarioGoogleNombre: valor<String>('cal_google_nombre'),
      recordarAcceso: valor<bool>('cal_recordar'),
      mostrarTareas: valor<bool>('cal_mostrar_tareas'),
      primerDiaLunes: valor<bool>('cal_lunes'),
    );
  }
}
