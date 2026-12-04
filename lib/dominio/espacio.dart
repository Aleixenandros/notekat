/// Proyecto independiente dentro de Notekat: sus notas, carpetas, etiquetas,
/// tareas y papelera no se mezclan con las de otros espacios.
class Espacio {
  const Espacio({
    required this.id,
    required this.nombre,
    this.carpetas = const [],
    this.icono = '',
    this.color = '',
    this.coloresCarpetas = const {},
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

  /// Nombre de un [ColorGrupo], o [sinColor] si se ha quitado. Vacío es que
  /// nunca se eligió: así una copia de una versión anterior, que no lo trae,
  /// no borra el de los demás dispositivos al sincronizar.
  final String color;

  /// Color de cada carpeta que lo tiene, por su ruta, con los mismos valores.
  final Map<String, String> coloresCarpetas;

  /// Color quitado a propósito.
  static const sinColor = 'ninguno';

  /// El principal solo se guarda si tiene algo propio.
  bool get tieneFicha =>
      id != idPrincipal ||
      nombre.isNotEmpty ||
      icono.isNotEmpty ||
      color.isNotEmpty ||
      coloresCarpetas.isNotEmpty;

  Map<String, Object?> aJson() => {
    'id': id,
    'name': nombre,
    if (icono.isNotEmpty) 'icon': icono,
    if (color.isNotEmpty) 'color': color,
    if (coloresCarpetas.isNotEmpty) 'folderColors': coloresCarpetas,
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
      color: _color(json['color']) ?? '',
      coloresCarpetas: {
        if (json['folderColors'] case final Map colores)
          for (final MapEntry(:key, :value) in colores.entries)
            if (key is String && _color(value) != null) key: value as String,
      },
    );
  }

  /// Un color desconocido, de una versión posterior, se queda sin color.
  static String? _color(Object? valor) =>
      valor == sinColor || ColorGrupo.values.any((c) => c.name == valor)
      ? valor as String
      : null;

  Espacio copiar({
    String? nombre,
    List<String>? carpetas,
    String? icono,
    String? color,
    Map<String, String>? coloresCarpetas,
  }) => Espacio(
    id: id,
    nombre: nombre ?? this.nombre,
    carpetas: carpetas ?? this.carpetas,
    icono: icono ?? this.icono,
    color: color ?? this.color,
    coloresCarpetas: coloresCarpetas ?? this.coloresCarpetas,
  );
}

/// Ocho colores con nombre para grupos de pestañas, espacios y carpetas.
enum ColorGrupo {
  zafiro('Zafiro'),
  esmeralda('Esmeralda'),
  amatista('Amatista'),
  ambar('Ámbar'),
  coral('Coral'),
  turquesa('Turquesa'),
  rosa('Rosa'),
  grafito('Grafito');

  const ColorGrupo(this.etiqueta);
  final String etiqueta;

  static ColorGrupo? porNombre(String nombre) =>
      values.where((c) => c.name == nombre).firstOrNull;
}
