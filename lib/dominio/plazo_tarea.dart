/// Cuándo toca una tarea, mirada desde hoy. El orden es el de la lista.
enum PlazoTarea {
  atrasada('Atrasadas'),
  hoy('Hoy'),
  manana('Mañana'),
  masTarde('Más tarde'),
  sinFecha('Sin fecha'),
  completada('Completadas');

  const PlazoTarea(this.nombre);

  /// Rótulo de su grupo; se traduce al mostrarlo.
  final String nombre;

  /// [inicio] y [fin] son días sueltos; basta con uno de los dos. Una tarea
  /// de varios días es de hoy mientras duran.
  static PlazoTarea de({
    required DateTime hoy,
    DateTime? inicio,
    DateTime? fin,
    bool completada = false,
  }) {
    if (completada) return PlazoTarea.completada;
    final desde = _dia(inicio ?? fin);
    final hasta = _dia(fin ?? inicio);
    if (desde == null || hasta == null) return PlazoTarea.sinFecha;
    final dia = DateTime(hoy.year, hoy.month, hoy.day);
    if (hasta.isBefore(dia)) return PlazoTarea.atrasada;
    if (!desde.isAfter(dia)) return PlazoTarea.hoy;
    return desde.isAfter(DateTime(hoy.year, hoy.month, hoy.day + 1))
        ? PlazoTarea.masTarde
        : PlazoTarea.manana;
  }

  static DateTime? _dia(DateTime? fecha) {
    final local = fecha?.toLocal();
    return local == null ? null : DateTime(local.year, local.month, local.day);
  }
}
