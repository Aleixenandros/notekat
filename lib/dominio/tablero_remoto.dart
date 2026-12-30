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

/// Lo que un origen puede dejar cambiar de una tarea, además de su columna.
enum CampoTarea {
  titulo('titulo'),
  descripcion('descripcion'),
  prioridad('prioridad'),
  vencimiento('fecha_limite'),
  responsable('responsable'),
  etiquetas('etiquetas'),
  subtareas('subtareas');

  const CampoTarea(this.clave);

  /// Como lo escribe el origen.
  final String clave;
}

/// Alguien a quien se le puede asignar una tarea del origen.
class PersonaRemota {
  const PersonaRemota({
    required this.id,
    required this.nombre,
    this.grupo = '',
  });
  final String id;
  final String nombre;
  final String grupo;
}

/// [id] queda vacío si el origen no las distingue.
typedef SubtareaRemota = ({String id, String titulo, bool hecha});

typedef ComentarioRemoto = ({String autor, DateTime? fecha, String texto});

/// Sin [direccion] solo se sabe que existe. [tamano], en bytes.
typedef AdjuntoRemoto = ({String nombre, Uri? direccion, int? tamano});

class TareaRemota {
  const TareaRemota({
    required this.id,
    required this.titulo,
    required this.columna,
    this.descripcion = '',
    this.prioridad = PrioridadTarea.ninguna,
    this.vencimiento,
    this.responsable = '',
    this.responsableId = '',
    this.grupo = '',
    this.etiquetas = const [],
    this.subtareas = const [],
    this.totalComentarios = 0,
    this.totalAdjuntos = 0,
    this.creador = '',
    this.creada,
    this.actualizada,
    this.enlace,
    this.version,
  });
  final String id;
  final String titulo;
  final String columna;
  final String descripcion;
  final PrioridadTarea prioridad;

  /// Día sin hora, tal como lo da el origen.
  final DateTime? vencimiento;
  final String responsable;

  /// Cuál de las personas del tablero es; vacío si el origen no lo dice.
  final String responsableId;

  /// De quién o de qué es la tarea dentro del tablero.
  final String grupo;
  final List<String> etiquetas;
  final List<SubtareaRemota> subtareas;
  final int totalComentarios;
  final int totalAdjuntos;
  final String creador;
  final DateTime? creada;
  final DateTime? actualizada;

  /// La página de la tarea en su programa.
  final Uri? enlace;

  /// Lo que manda el origen para saber si alguien la ha cambiado entretanto.
  /// Se le devuelve tal cual.
  final Object? version;

  TareaRemota en(String columna) => copiar(columna: columna);

  /// [vencimiento] y [responsable] van en una función porque se pueden quitar.
  TareaRemota copiar({
    String? columna,
    String? titulo,
    String? descripcion,
    PrioridadTarea? prioridad,
    DateTime? Function()? vencimiento,
    PersonaRemota? Function()? responsable,
    List<String>? etiquetas,
    List<SubtareaRemota>? subtareas,
  }) {
    final persona = responsable?.call();
    return TareaRemota(
      id: id,
      titulo: titulo ?? this.titulo,
      columna: columna ?? this.columna,
      descripcion: descripcion ?? this.descripcion,
      prioridad: prioridad ?? this.prioridad,
      vencimiento: vencimiento == null ? this.vencimiento : vencimiento(),
      responsable: responsable == null
          ? this.responsable
          : persona?.nombre ?? '',
      responsableId: responsable == null ? responsableId : persona?.id ?? '',
      grupo: grupo,
      etiquetas: etiquetas ?? this.etiquetas,
      subtareas: subtareas ?? this.subtareas,
      totalComentarios: totalComentarios,
      totalAdjuntos: totalAdjuntos,
      creador: creador,
      creada: creada,
      actualizada: actualizada,
      enlace: enlace,
      version: version,
    );
  }

  /// En qué se diferencia de [otra], sin contar la columna.
  Set<CampoTarea> cambiosHasta(TareaRemota otra) => {
    if (titulo != otra.titulo) CampoTarea.titulo,
    if (descripcion != otra.descripcion) CampoTarea.descripcion,
    if (prioridad != otra.prioridad) CampoTarea.prioridad,
    if (vencimiento != otra.vencimiento) CampoTarea.vencimiento,
    if (responsable != otra.responsable || responsableId != otra.responsableId)
      CampoTarea.responsable,
    if (!_iguales(etiquetas, otra.etiquetas)) CampoTarea.etiquetas,
    if (!_iguales(subtareas, otra.subtareas)) CampoTarea.subtareas,
  };
}

bool _iguales(List<Object> una, List<Object> otra) {
  if (una.length != otra.length) return false;
  for (final (i, dato) in una.indexed) {
    if (dato != otra[i]) return false;
  }
  return true;
}

/// Lo que el origen cuenta de una sola tarea cuando se abre su ficha.
class DetalleTarea {
  const DetalleTarea({
    required this.tarea,
    this.comentarios,
    this.adjuntos = const [],
    this.personas = const [],
  });
  final TareaRemota tarea;

  /// Del más antiguo al más reciente; `null` si el origen no tiene comentarios.
  final List<ComentarioRemoto>? comentarios;
  final List<AdjuntoRemoto> adjuntos;

  /// Vacía si vale la lista del tablero.
  final List<PersonaRemota> personas;
}

class TableroRemoto {
  const TableroRemoto({
    required this.nombre,
    required this.columnas,
    required this.tareas,
    this.editable = false,
    this.campos = const {},
    this.prioridades = const [],
    this.personas = const [],
    this.conDetalle = false,
    this.comentable = false,
  });
  final String nombre;
  final List<ColumnaRemota> columnas;
  final List<TareaRemota> tareas;

  /// Si la cuenta puede mover tarjetas, o solo consultarlas.
  final bool editable;

  /// Lo que la cuenta puede cambiar en una tarea sin moverla.
  final Set<CampoTarea> campos;

  /// Las que admite el origen; vacía, todas y también ninguna.
  final List<PrioridadTarea> prioridades;

  /// A quién se le puede asignar una tarea.
  final List<PersonaRemota> personas;

  /// Si cada tarea tiene una ficha que pedir aparte, con sus comentarios.
  final bool conDetalle;

  /// Si la cuenta puede escribir comentarios.
  final bool comentable;

  List<String> get grupos => {
    for (final t in tareas)
      if (t.grupo.isNotEmpty) t.grupo,
  }.toList()..sort();

  TableroRemoto _con(List<TareaRemota> tareas) => TableroRemoto(
    nombre: nombre,
    columnas: columnas,
    tareas: tareas,
    editable: editable,
    campos: campos,
    prioridades: prioridades,
    personas: personas,
    conDetalle: conDetalle,
    comentable: comentable,
  );

  TableroRemoto conTarea(TareaRemota nueva) =>
      _con([for (final t in tareas) t.id == nueva.id ? nueva : t]);

  TableroRemoto sinTarea(String id) => _con([
    for (final t in tareas)
      if (t.id != id) t,
  ]);
}
