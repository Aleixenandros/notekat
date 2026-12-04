/// Organización de la sesión local de un espacio: grupos con nombre y color,
/// pestañas fijadas y la disposición de la fila.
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
}

class GrupoPestanas {
  const GrupoPestanas(this.id, this.nombre, this.color, {this.plegado = false});
  final String id;
  final String nombre;
  final ColorGrupo color;

  /// Plegado, la fila solo enseña su etiqueta (y la pestaña a la vista, si
  /// es suya).
  final bool plegado;

  GrupoPestanas copiar({String? nombre, ColorGrupo? color, bool? plegado}) =>
      GrupoPestanas(
        id,
        nombre ?? this.nombre,
        color ?? this.color,
        plegado: plegado ?? this.plegado,
      );
}

class OrganizacionPestanas {
  bool vertical = false;

  /// En el orden en que se enseñan.
  final grupos = <String, GrupoPestanas>{};
  final asignaciones = <String, String>{};

  /// Van siempre delante, no pertenecen a ningún grupo y no se cierran con
  /// «Cerrar las demás».
  final fijadas = <String>{};

  bool get personalizada => vertical || grupos.isNotEmpty || fijadas.isNotEmpty;

  /// Una nota deja de tener pestaña: se olvida su sitio.
  void olvidar(Iterable<String> notas) {
    for (final nota in notas) {
      asignaciones.remove(nota);
      fijadas.remove(nota);
    }
  }

  Map<String, Object?> aJson() => {
    if (vertical) 'vertical': true,
    if (grupos.isNotEmpty)
      'grupos': [
        for (final grupo in grupos.values)
          {
            'id': grupo.id,
            'nombre': grupo.nombre,
            'color': grupo.color.name,
            if (grupo.plegado) 'plegado': true,
          },
      ],
    if (asignaciones.isNotEmpty) 'asignaciones': Map.of(asignaciones),
    if (fijadas.isNotEmpty) 'fijadas': fijadas.toList(),
  };

  OrganizacionPestanas();

  OrganizacionPestanas.desdeJson(Map sesion, bool Function(String) pertenece) {
    vertical = sesion['vertical'] == true;
    final fijas = sesion['fijadas'];
    if (fijas is List) {
      fijadas.addAll(fijas.whereType<String>().where(pertenece));
    }
    final lista = sesion['grupos'];
    if (lista is! List) return;
    for (final dato in lista.whereType<Map>()) {
      final id = dato['id'];
      final nombre = dato['nombre'];
      if (id is! String ||
          id.isEmpty ||
          nombre is! String ||
          nombre.trim().isEmpty) {
        continue;
      }
      final color = ColorGrupo.values
          .where((c) => c.name == dato['color'])
          .firstOrNull;
      grupos[id] = GrupoPestanas(
        id,
        nombre.trim(),
        color ?? ColorGrupo.zafiro,
        plegado: dato['plegado'] == true,
      );
    }
    final miembros = sesion['asignaciones'];
    if (miembros is! Map) return;
    for (final entrada in miembros.entries) {
      final nota = entrada.key;
      final grupo = entrada.value;
      if (nota is String &&
          grupo is String &&
          grupos.containsKey(grupo) &&
          !fijadas.contains(nota) &&
          pertenece(nota)) {
        asignaciones[nota] = grupo;
      }
    }
  }
}
