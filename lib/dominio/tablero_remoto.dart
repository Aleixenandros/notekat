import 'espacio.dart';
import 'tarea.dart';

/// Un tablero ajeno que se consulta en directo, servido con el formato de
/// `documentacion/origen_de_tareas.md`. La contraseña no está aquí: vive en el
/// almacén seguro del sistema.
class OrigenTareas {
  const OrigenTareas({
    required this.id,
    required this.nombre,
    required this.direccion,
    required this.usuario,
    this.espacio = Espacio.idPrincipal,
  });

  final String id;
  final String nombre;

  /// La del tablero, o solo la del sitio.
  final String direccion;
  final String usuario;

  /// El único espacio en el que se ve, como las tareas propias.
  final String espacio;

  /// Donde se piden las tareas: con solo el sitio, en `/api/tareas`.
  String get direccionTablero {
    final uri = Uri.tryParse(direccion);
    return uri == null || !{'', '/'}.contains(uri.path)
        ? direccion
        : '${uri.replace(path: '/api/tareas')}';
  }

  OrigenTareas conNombre(String nombre) => OrigenTareas(
    id: id,
    nombre: nombre,
    direccion: direccion,
    usuario: usuario,
    espacio: espacio,
  );

  Map<String, dynamic> aJson() => {
    'id': id,
    'nombre': nombre,
    'direccion': direccion,
    'usuario': usuario,
    'espacio': espacio,
  };

  /// `null` si no se entiende: una preferencia dañada no impide abrir Notekat.
  static OrigenTareas? desdeJson(Object? dato) {
    if (dato is! Map) return null;
    String texto(String clave) =>
        dato[clave] is String ? dato[clave] as String : '';
    final id = texto('id'), direccion = texto('direccion');
    if (id.isEmpty || direccion.isEmpty) return null;
    final nombre = texto('nombre');
    return OrigenTareas(
      id: id,
      nombre: nombre.isEmpty ? direccion : nombre,
      direccion: direccion,
      usuario: texto('usuario'),
      espacio: texto('espacio'),
    );
  }

  /// Deja la dirección lista para usarse: sin el `https://`, lo añade.
  static String normalizar(String direccion) {
    final limpia = direccion.trim();
    return limpia.isEmpty || limpia.contains('://')
        ? limpia
        : 'https://$limpia';
  }
}

class ColumnaRemota {
  const ColumnaRemota({
    required this.id,
    required this.nombre,
    this.estado = EstadoTarea.pendiente,
  });
  final String id;
  final String nombre;

  /// El estado de Notekat que más se le parece: pone el icono y el color.
  final EstadoTarea estado;
}

class TareaRemota {
  const TareaRemota({
    required this.id,
    required this.titulo,
    required this.columna,
    this.descripcion = '',
    this.prioridad = PrioridadTarea.ninguna,
    this.vencimiento,
    this.responsable = '',
    this.grupo = '',
    this.etiquetas = const [],
    this.subtareas = const [],
  });
  final String id;
  final String titulo;
  final String columna;
  final String descripcion;
  final PrioridadTarea prioridad;

  /// Día sin hora, tal como lo da el origen.
  final DateTime? vencimiento;
  final String responsable;

  /// De quién o de qué es la tarea dentro del tablero.
  final String grupo;
  final List<String> etiquetas;
  final List<({String titulo, bool hecha})> subtareas;

  TareaRemota en(String columna) => TareaRemota(
    id: id,
    titulo: titulo,
    columna: columna,
    descripcion: descripcion,
    prioridad: prioridad,
    vencimiento: vencimiento,
    responsable: responsable,
    grupo: grupo,
    etiquetas: etiquetas,
    subtareas: subtareas,
  );
}

class TableroRemoto {
  const TableroRemoto({
    required this.nombre,
    required this.columnas,
    required this.tareas,
    this.editable = false,
  });
  final String nombre;
  final List<ColumnaRemota> columnas;
  final List<TareaRemota> tareas;

  /// Si la cuenta puede mover tarjetas, o solo consultarlas.
  final bool editable;

  List<String> get grupos => {
    for (final t in tareas)
      if (t.grupo.isNotEmpty) t.grupo,
  }.toList()..sort();

  TableroRemoto conTarea(TareaRemota nueva) => TableroRemoto(
    nombre: nombre,
    columnas: columnas,
    editable: editable,
    tareas: [for (final t in tareas) t.id == nueva.id ? nueva : t],
  );

  TableroRemoto sinTarea(String id) => TableroRemoto(
    nombre: nombre,
    columnas: columnas,
    editable: editable,
    tareas: [
      for (final t in tareas)
        if (t.id != id) t,
    ],
  );
}
