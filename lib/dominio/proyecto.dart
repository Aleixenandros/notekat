/// Conjunto de tareas e hitos con un mismo objetivo, dentro de un espacio.
class Proyecto {
  const Proyecto({
    required this.id,
    required this.nombre,
    this.descripcion = '',
    this.color = 0,
    this.inicio,
    this.fin,
    this.archivado = false,
    this.espacio = '',
    this.modificadoEl,
  });

  final String id;
  final String nombre;
  final String descripcion;

  /// Posición en la paleta de proyectos.
  final int color;

  /// Plazo previsto; las tareas pueden quedar fuera y se avisa de ello.
  final DateTime? inicio;
  final DateTime? fin;
  final bool archivado;
  final String espacio;

  /// Último cambio, para mezclarlo con el de otros dispositivos.
  final DateTime? modificadoEl;

  Proyecto copiar({bool? archivado, String? espacio, DateTime? modificadoEl}) =>
      Proyecto(
        id: id,
        nombre: nombre,
        descripcion: descripcion,
        color: color,
        inicio: inicio,
        fin: fin,
        archivado: archivado ?? this.archivado,
        espacio: espacio ?? this.espacio,
        modificadoEl: modificadoEl ?? this.modificadoEl,
      );

  Map<String, dynamic> aJson() => {
    'id': id,
    'nombre': nombre,
    if (descripcion.isNotEmpty) 'descripcion': descripcion,
    'color': color,
    if (inicio != null) 'inicio': inicio!.toIso8601String(),
    if (fin != null) 'fin': fin!.toIso8601String(),
    if (archivado) 'archivado': true,
    if (espacio.isNotEmpty) 'espacio': espacio,
    if (modificadoEl != null)
      'modificadaEl': modificadoEl!.toUtc().toIso8601String(),
  };

  factory Proyecto.desdeJson(Map<String, dynamic> datos) => Proyecto(
    id: datos['id'] as String,
    nombre: datos['nombre'] as String,
    descripcion: datos['descripcion'] as String? ?? '',
    color: datos['color'] as int? ?? 0,
    inicio: DateTime.tryParse(datos['inicio'] as String? ?? ''),
    fin: DateTime.tryParse(datos['fin'] as String? ?? ''),
    archivado: datos['archivado'] as bool? ?? false,
    espacio: datos['espacio'] as String? ?? '',
    modificadoEl: DateTime.tryParse(datos['modificadaEl'] as String? ?? ''),
  );
}

/// Fecha clave de un proyecto.
class Hito {
  const Hito({
    required this.id,
    required this.titulo,
    required this.fecha,
    this.descripcion = '',
    this.proyecto = '',
    this.alcanzado = false,
    this.espacio = '',
    this.modificadoEl,
  });

  final String id;
  final String titulo;
  final DateTime fecha;
  final String descripcion;
  final String proyecto;
  final bool alcanzado;
  final String espacio;

  /// Último cambio, para mezclarlo con el de otros dispositivos.
  final DateTime? modificadoEl;

  Hito copiar({
    DateTime? fecha,
    String? proyecto,
    bool? alcanzado,
    String? espacio,
    DateTime? modificadoEl,
  }) => Hito(
    id: id,
    titulo: titulo,
    fecha: fecha ?? this.fecha,
    descripcion: descripcion,
    proyecto: proyecto ?? this.proyecto,
    alcanzado: alcanzado ?? this.alcanzado,
    espacio: espacio ?? this.espacio,
    modificadoEl: modificadoEl ?? this.modificadoEl,
  );

  Map<String, dynamic> aJson() => {
    'id': id,
    'titulo': titulo,
    'fecha': fecha.toIso8601String(),
    if (descripcion.isNotEmpty) 'descripcion': descripcion,
    if (proyecto.isNotEmpty) 'proyecto': proyecto,
    if (alcanzado) 'alcanzado': true,
    if (espacio.isNotEmpty) 'espacio': espacio,
    if (modificadoEl != null)
      'modificadaEl': modificadoEl!.toUtc().toIso8601String(),
  };

  factory Hito.desdeJson(Map<String, dynamic> datos) => Hito(
    id: datos['id'] as String,
    titulo: datos['titulo'] as String,
    fecha: DateTime.parse(datos['fecha'] as String),
    descripcion: datos['descripcion'] as String? ?? '',
    proyecto: datos['proyecto'] as String? ?? '',
    alcanzado: datos['alcanzado'] as bool? ?? false,
    espacio: datos['espacio'] as String? ?? '',
    modificadoEl: DateTime.tryParse(datos['modificadaEl'] as String? ?? ''),
  );
}
