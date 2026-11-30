/// Proyecto independiente dentro de Notekat: sus notas, carpetas, etiquetas,
/// tareas y papelera no se mezclan con las de otros espacios.
class Espacio {
  const Espacio({
    required this.id,
    required this.nombre,
    this.carpetas = const [],
    this.icono = '',
  });

  /// El espacio principal existe siempre. Su identificador vacío hace que las
  /// notas anteriores a los espacios le pertenezcan sin modificarlas.
  static const idPrincipal = '';

  final String id;

  /// Vacío en el principal mientras no se renombre: se muestra traducido.
  final String nombre;
  final List<String> carpetas;

  /// Clave del icono elegido; vacía hasta que se elige uno.
  final String icono;

  /// El principal solo se guarda si tiene algo propio.
  bool get tieneFicha =>
      id != idPrincipal || nombre.isNotEmpty || icono.isNotEmpty;

  Map<String, Object?> aJson() => {
    'id': id,
    'name': nombre,
    if (icono.isNotEmpty) 'icon': icono,
    if (id != idPrincipal) 'folders': carpetas,
  };

  static void validarId(String id) {
    if (!RegExp(r'^[a-zA-Z0-9_-]*$').hasMatch(id)) {
      throw const FormatException('Identificador de espacio no válido.');
    }
  }

  factory Espacio.desdeJson(Map<String, dynamic> json) {
    final id = json['id'] as String;
    validarId(id);
    return Espacio(
      id: id,
      nombre: json['name'] as String? ?? '',
      carpetas: (json['folders'] as List? ?? []).cast<String>(),
      icono: json['icon'] as String? ?? '',
    );
  }
}
