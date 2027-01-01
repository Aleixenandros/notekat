/// Evento propio del calendario de Notekat, sincronizable con Google Calendar.
class EventoCalendario {
  const EventoCalendario({
    required this.id,
    required this.titulo,
    required this.inicio,
    required this.fin,
    required this.modificadoEl,
    this.descripcion = '',
    this.todoElDia = false,
    this.espacio = '',
    this.eliminado = false,
    this.googleId,
    this.googleEtag,
    this.googleCalendarioId,
    this.recurrente = false,
    this.aviso,
  });

  final String id;
  final String titulo;
  final String descripcion;
  final DateTime inicio;
  final DateTime fin;
  final bool todoElDia;

  /// Identificador del espacio al que pertenece; vacío en el principal.
  final String espacio;

  /// Marca de borrado para propagarlo a Google Calendar en la próxima sincronización.
  final bool eliminado;
  final DateTime modificadoEl;
  final String? googleId;
  final String? googleEtag;
  final String? googleCalendarioId;

  /// Serie periódica de Google Calendar (con `recurrence`). Notekat la muestra
  /// en su primera fecha y no envía cambios ni borrados, que afectarían a toda
  /// la serie.
  final bool recurrente;

  /// Cuántos minutos antes del inicio hay que avisar; nulo si no se avisa. En
  /// un evento de todo el día, que empieza a medianoche, puede ser negativo:
  /// las nueve de ese día son -540. No se envía a Google Calendar.
  final int? aviso;

  /// Para los de todo el día: a las nueve de esa mañana o de la anterior.
  static const avisoMismoDia = -9 * 60;
  static const avisoDiaAntes = 15 * 60;

  /// Cuándo hay que avisar, en hora local.
  DateTime? get avisoEl {
    final minutos = aviso;
    if (minutos == null) return null;
    final local = inicio.toLocal();
    // Por el reloj: con el cambio de hora, las nueve siguen siendo las nueve.
    return DateTime(
      local.year,
      local.month,
      local.day,
      local.hour,
      local.minute - minutos,
    );
  }

  /// Comprueba si el evento coincide con la fecha local [dia].
  bool ocupaDia(DateTime dia) {
    final inicioDia = DateTime(dia.year, dia.month, dia.day);
    final siguienteDia = DateTime(dia.year, dia.month, dia.day + 1);
    final localInicio = inicio.toLocal();
    final localFin = fin.toLocal();
    if (todoElDia) {
      final dInicio = DateTime(
        localInicio.year,
        localInicio.month,
        localInicio.day,
      );
      final dFin = DateTime(localFin.year, localFin.month, localFin.day);
      final finInclusivo = dFin.isBefore(dInicio) ? dInicio : dFin;
      return !inicioDia.isBefore(dInicio) && !inicioDia.isAfter(finInclusivo);
    }
    if (!localFin.isAfter(localInicio)) {
      return !localInicio.isBefore(inicioDia) &&
          localInicio.isBefore(siguienteDia);
    }
    return localInicio.isBefore(siguienteDia) && localFin.isAfter(inicioDia);
  }

  EventoCalendario copiar({
    String? titulo,
    String? descripcion,
    DateTime? inicio,
    DateTime? fin,
    bool? todoElDia,
    String? espacio,
    bool? eliminado,
    DateTime? modificadoEl,
    String? googleId,
    bool limpiarGoogle = false,
    String? googleEtag,
    String? googleCalendarioId,
    bool? recurrente,
    int? aviso,
    bool quitarAviso = false,
  }) => EventoCalendario(
    id: id,
    titulo: titulo ?? this.titulo,
    descripcion: descripcion ?? this.descripcion,
    inicio: inicio ?? this.inicio,
    fin: fin ?? this.fin,
    todoElDia: todoElDia ?? this.todoElDia,
    espacio: espacio ?? this.espacio,
    eliminado: eliminado ?? this.eliminado,
    modificadoEl: modificadoEl ?? this.modificadoEl,
    googleId: limpiarGoogle ? null : (googleId ?? this.googleId),
    googleEtag: limpiarGoogle ? null : (googleEtag ?? this.googleEtag),
    googleCalendarioId: limpiarGoogle
        ? null
        : (googleCalendarioId ?? this.googleCalendarioId),
    recurrente: limpiarGoogle ? false : (recurrente ?? this.recurrente),
    aviso: quitarAviso ? null : (aviso ?? this.aviso),
  );

  Map<String, Object?> aJson() => {
    'id': id,
    'titulo': titulo,
    if (descripcion.isNotEmpty) 'descripcion': descripcion,
    'inicio': inicio.toIso8601String(),
    'fin': fin.toIso8601String(),
    'todoElDia': todoElDia,
    if (espacio.isNotEmpty) 'espacio': espacio,
    if (eliminado) 'eliminado': true,
    'modificadoEl': modificadoEl.toIso8601String(),
    if (googleId != null) 'googleId': googleId,
    if (googleEtag != null) 'googleEtag': googleEtag,
    if (googleCalendarioId != null) 'googleCalendarioId': googleCalendarioId,
    if (recurrente) 'recurrente': true,
    if (aviso != null) 'aviso': aviso,
  };

  factory EventoCalendario.desdeJson(Map<String, dynamic> datos) {
    final id = datos['id'] as String;
    if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id)) {
      throw const FormatException('Identificador de evento no válido.');
    }
    final inicio = DateTime.parse(datos['inicio'] as String);
    final fin = DateTime.parse(datos['fin'] as String);
    return EventoCalendario(
      id: id,
      titulo: datos['titulo'] as String? ?? '',
      descripcion: datos['descripcion'] as String? ?? '',
      inicio: inicio,
      fin: fin.isBefore(inicio) ? inicio : fin,
      todoElDia: datos['todoElDia'] as bool? ?? false,
      espacio: datos['espacio'] as String? ?? '',
      eliminado: datos['eliminado'] as bool? ?? false,
      modificadoEl: datos['modificadoEl'] is String
          ? DateTime.parse(datos['modificadoEl'] as String)
          : inicio,
      googleId: datos['googleId'] as String?,
      googleEtag: datos['googleEtag'] as String?,
      googleCalendarioId: datos['googleCalendarioId'] as String?,
      recurrente: datos['recurrente'] as bool? ?? false,
      aviso: (datos['aviso'] as num?)?.toInt(),
    );
  }
}
