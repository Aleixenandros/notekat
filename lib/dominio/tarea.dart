class Tarea {
  const Tarea({
    required this.id,
    required this.titulo,
    this.completada = false,
    this.subtareas = const [],
    this.espacio = '',
    this.vencimiento,
  });
  final String id;
  final String titulo;
  final bool completada;
  final List<Tarea> subtareas;

  /// Espacio de la tarea raíz; las subtareas pertenecen al de su raíz.
  final String espacio;

  /// Fecha de vencimiento opcional, mostrada también en el calendario.
  final DateTime? vencimiento;

  Tarea copiar({
    String? titulo,
    bool? completada,
    List<Tarea>? subtareas,
    String? espacio,
    DateTime? vencimiento,
    bool quitarVencimiento = false,
  }) => Tarea(
    id: id,
    titulo: titulo ?? this.titulo,
    completada: completada ?? this.completada,
    subtareas: subtareas ?? this.subtareas,
    espacio: espacio ?? this.espacio,
    vencimiento: quitarVencimiento ? null : (vencimiento ?? this.vencimiento),
  );

  Map<String, dynamic> aJson() => {
    'id': id,
    'titulo': titulo,
    'completada': completada,
    'subtareas': subtareas.map((tarea) => tarea.aJson()).toList(),
    if (espacio.isNotEmpty) 'espacio': espacio,
    if (vencimiento != null) 'vencimiento': vencimiento!.toIso8601String(),
  };

  factory Tarea.desdeJson(Map<String, dynamic> datos) => Tarea(
    id: datos['id'] as String,
    titulo: datos['titulo'] as String,
    completada: datos['completada'] as bool? ?? false,
    espacio: datos['espacio'] as String? ?? '',
    vencimiento: datos['vencimiento'] is String
        ? DateTime.tryParse(datos['vencimiento'] as String)
        : null,
    subtareas: (datos['subtareas'] as List? ?? [])
        .map((dato) => Tarea.desdeJson(Map<String, dynamic>.from(dato as Map)))
        .toList(),
  );
}
