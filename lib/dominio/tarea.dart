/// Situación de una tarea. [completada] se deduce siempre de
/// [Tarea.completada]; las demás solo tienen sentido mientras está abierta.
enum EstadoTarea { pendiente, enCurso, enRevision, bloqueada, completada }

enum PrioridadTarea { ninguna, baja, media, alta, urgente }

enum RepeticionTarea { ninguna, diaria, semanal, mensual, anual }

T _porNombre<T extends Enum>(List<T> valores, Object? nombre) {
  for (final valor in valores) {
    if (valor.name == nombre) return valor;
  }
  return valores.first;
}

DateTime? _fecha(Object? valor) =>
    valor is String ? DateTime.tryParse(valor) : null;

double _positivo(Object? valor) =>
    valor is num && valor.isFinite && valor > 0 ? valor.toDouble() : 0;

/// Igual en la web y en nativo, que escriben «2» y «2.0».
num _numero(double valor) =>
    valor == valor.roundToDouble() && valor.abs() < 1e15
    ? valor.toInt()
    : valor;

List<String> _textos(Object? valor) =>
    valor is List ? valor.whereType<String>().toList() : const [];

class Tarea {
  const Tarea({
    required this.id,
    required this.titulo,
    this.completada = false,
    this.subtareas = const [],
    this.espacio = '',
    this.vencimiento,
    this.recordatorio,
    this.inicio,
    this.descripcion = '',
    this.estado = EstadoTarea.pendiente,
    this.prioridad = PrioridadTarea.ninguna,
    this.etiquetas = const [],
    this.responsable = '',
    this.estimacion = 0,
    this.dedicado = 0,
    this.avance = 0,
    this.dependencias = const [],
    this.proyecto = '',
    this.hito = '',
    this.notas = const [],
    this.repeticion = RepeticionTarea.ninguna,
    this.completadaEl,
    this.inicioBase,
    this.finBase,
    this.modificadaEl,
  });
  final String id;
  final String titulo;
  final bool completada;
  final List<Tarea> subtareas;

  /// Espacio de la tarea raíz; las subtareas pertenecen al de su raíz.
  final String espacio;

  /// Fecha de vencimiento opcional, mostrada también en el calendario.
  final DateTime? vencimiento;

  /// Día y hora en que hay que avisar, en la hora local de cada dispositivo.
  final DateTime? recordatorio;

  // Lo que sigue lo usa el plugin de tareas avanzadas. Desactivarlo no lo borra.

  final DateTime? inicio;
  final String descripcion;

  /// Estado guardado; para mostrarlo se usa [estadoActual].
  final EstadoTarea estado;
  final PrioridadTarea prioridad;
  final List<String> etiquetas;
  final String responsable;

  /// Horas previstas y dedicadas; cero si no se indican.
  final double estimacion;
  final double dedicado;

  /// Porcentaje de una tarea abierta sin subtareas.
  final int avance;

  /// Tareas que deben terminar antes de que empiece esta.
  final List<String> dependencias;

  /// Proyecto de la tarea raíz; las subtareas pertenecen al de su raíz.
  final String proyecto;

  /// Hito propio; vacío si se hereda el de la tarea que la contiene.
  final String hito;

  /// Identificadores de las notas vinculadas.
  final List<String> notas;
  final RepeticionTarea repeticion;
  final DateTime? completadaEl;

  /// Fechas de la línea base con la que se compara el plan.
  final DateTime? inicioBase;
  final DateTime? finBase;

  /// Último cambio, para mezclarla con la de otros dispositivos.
  final DateTime? modificadaEl;

  EstadoTarea get estadoActual => completada
      ? EstadoTarea.completada
      : estado == EstadoTarea.completada
      ? EstadoTarea.pendiente
      : estado;

  Tarea copiar({
    String? id,
    String? titulo,
    bool? completada,
    List<Tarea>? subtareas,
    String? espacio,
    DateTime? vencimiento,
    bool quitarVencimiento = false,
    DateTime? recordatorio,
    bool quitarRecordatorio = false,
    DateTime? inicio,
    bool quitarInicio = false,
    String? descripcion,
    EstadoTarea? estado,
    PrioridadTarea? prioridad,
    List<String>? etiquetas,
    String? responsable,
    double? estimacion,
    double? dedicado,
    int? avance,
    List<String>? dependencias,
    String? proyecto,
    String? hito,
    List<String>? notas,
    RepeticionTarea? repeticion,
    DateTime? completadaEl,
    DateTime? inicioBase,
    DateTime? finBase,
    bool quitarBase = false,
    DateTime? modificadaEl,
  }) {
    final hecha = completada ?? this.completada;
    return Tarea(
      id: id ?? this.id,
      titulo: titulo ?? this.titulo,
      completada: hecha,
      subtareas: subtareas ?? this.subtareas,
      espacio: espacio ?? this.espacio,
      vencimiento: quitarVencimiento ? null : (vencimiento ?? this.vencimiento),
      recordatorio: quitarRecordatorio
          ? null
          : (recordatorio ?? this.recordatorio),
      inicio: quitarInicio ? null : (inicio ?? this.inicio),
      descripcion: descripcion ?? this.descripcion,
      estado: estado ?? this.estado,
      prioridad: prioridad ?? this.prioridad,
      etiquetas: etiquetas ?? this.etiquetas,
      responsable: responsable ?? this.responsable,
      estimacion: estimacion ?? this.estimacion,
      dedicado: dedicado ?? this.dedicado,
      avance: avance ?? this.avance,
      dependencias: dependencias ?? this.dependencias,
      proyecto: proyecto ?? this.proyecto,
      hito: hito ?? this.hito,
      notas: notas ?? this.notas,
      repeticion: repeticion ?? this.repeticion,
      // Al reabrirla deja de tener fecha de finalización.
      completadaEl: hecha ? (completadaEl ?? this.completadaEl) : null,
      inicioBase: quitarBase ? null : (inicioBase ?? this.inicioBase),
      finBase: quitarBase ? null : (finBase ?? this.finBase),
      modificadaEl: modificadaEl ?? this.modificadaEl,
    );
  }

  Map<String, dynamic> aJson() => {
    'id': id,
    'titulo': titulo,
    'completada': completada,
    'subtareas': subtareas.map((tarea) => tarea.aJson()).toList(),
    if (espacio.isNotEmpty) 'espacio': espacio,
    if (vencimiento != null) 'vencimiento': vencimiento!.toIso8601String(),
    if (recordatorio != null) 'recordatorio': recordatorio!.toIso8601String(),
    if (inicio != null) 'inicio': inicio!.toIso8601String(),
    if (descripcion.isNotEmpty) 'descripcion': descripcion,
    if (estado != EstadoTarea.pendiente) 'estado': estado.name,
    if (prioridad != PrioridadTarea.ninguna) 'prioridad': prioridad.name,
    if (etiquetas.isNotEmpty) 'etiquetas': etiquetas,
    if (responsable.isNotEmpty) 'responsable': responsable,
    if (estimacion > 0) 'estimacion': _numero(estimacion),
    if (dedicado > 0) 'dedicado': _numero(dedicado),
    if (avance > 0) 'avance': avance,
    if (dependencias.isNotEmpty) 'dependencias': dependencias,
    if (proyecto.isNotEmpty) 'proyecto': proyecto,
    if (hito.isNotEmpty) 'hito': hito,
    if (notas.isNotEmpty) 'notas': notas,
    if (repeticion != RepeticionTarea.ninguna) 'repeticion': repeticion.name,
    if (completadaEl != null) 'completadaEl': completadaEl!.toIso8601String(),
    if (inicioBase != null) 'inicioBase': inicioBase!.toIso8601String(),
    if (finBase != null) 'finBase': finBase!.toIso8601String(),
    if (modificadaEl != null)
      'modificadaEl': modificadaEl!.toUtc().toIso8601String(),
  };

  factory Tarea.desdeJson(Map<String, dynamic> datos) {
    String texto(String clave) {
      final valor = datos[clave];
      return valor is String ? valor : '';
    }

    final avance = datos['avance'];
    return Tarea(
      id: datos['id'] as String,
      titulo: datos['titulo'] as String,
      completada: datos['completada'] as bool? ?? false,
      espacio: datos['espacio'] as String? ?? '',
      vencimiento: _fecha(datos['vencimiento']),
      recordatorio: _fecha(datos['recordatorio'])?.toLocal(),
      inicio: _fecha(datos['inicio']),
      descripcion: texto('descripcion'),
      estado: _porNombre(EstadoTarea.values, datos['estado']),
      prioridad: _porNombre(PrioridadTarea.values, datos['prioridad']),
      etiquetas: _textos(datos['etiquetas']),
      responsable: texto('responsable'),
      estimacion: _positivo(datos['estimacion']),
      dedicado: _positivo(datos['dedicado']),
      avance: avance is num && avance.isFinite
          ? avance.round().clamp(0, 100)
          : 0,
      dependencias: _textos(datos['dependencias']),
      proyecto: texto('proyecto'),
      hito: texto('hito'),
      notas: _textos(datos['notas']),
      repeticion: _porNombre(RepeticionTarea.values, datos['repeticion']),
      completadaEl: _fecha(datos['completadaEl']),
      inicioBase: _fecha(datos['inicioBase']),
      finBase: _fecha(datos['finBase']),
      modificadaEl: _fecha(datos['modificadaEl']),
      subtareas: (datos['subtareas'] as List? ?? [])
          .map(
            (dato) => Tarea.desdeJson(Map<String, dynamic>.from(dato as Map)),
          )
          .toList(),
    );
  }
}
