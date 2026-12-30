import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../aplicacion/controlador_boveda.dart';
import '../dominio/tablero_remoto.dart';
import '../idiomas/gestor_idiomas.dart';
import 'almacen_secreto.dart';
import 'transporte_tareas.dart';

/// La ficha abierta de una tarea ajena. Solo vive en memoria.
class EstadoDetalle {
  DetalleTarea? datos;
  bool cargando = false;
  bool enviando = false;
  String? error;

  /// El comentario a medio escribir: cerrar la ficha no lo pierde.
  String borrador = '';

  /// Sube con cada comentario enviado: una lectura empezada antes no lo trae.
  int _enviados = 0;
}

/// Lo que se sabe ahora mismo de un origen. Solo vive en memoria.
class EstadoOrigen {
  TableroRemoto? tablero;
  bool cargando = false;
  bool faltaContrasena = false;
  String? error;
  DateTime? leidoEl;

  /// Tareas cuyo cambio aún no ha confirmado el origen.
  final Set<String> moviendo = {};

  final Map<String, EstadoDetalle> _detalles = {};

  EstadoDetalle detalle(String tarea) =>
      _detalles.putIfAbsent(tarea, EstadoDetalle.new);

  /// A quién se le puede asignar: lo que diga su ficha o, si no, el tablero.
  List<PersonaRemota> personasPara(String tarea) {
    final suyas = _detalles[tarea]?.datos?.personas ?? const [];
    return suyas.isEmpty ? tablero?.personas ?? const [] : suyas;
  }

  /// Sube con cada cambio: una lectura empezada antes ya no vale.
  int _cambios = 0;
}

/// Orígenes de tareas configurados y sus tableros. Las tareas ajenas no entran
/// en la bóveda: ni se guardan, ni se sincronizan, ni van en las copias.
class GestorOrigenesTareas extends ChangeNotifier {
  GestorOrigenesTareas(
    this.controlador, {
    this._almacen = const AlmacenSecretoSistema(),
    this.crearTransporte = _transporteDe,
  });

  /// Preferencia con la lista, local al dispositivo y fuera de las copias.
  static const clave = 'origenes_tareas';

  final ControladorBoveda controlador;
  final AlmacenSecreto _almacen;
  final TransporteTareas Function(OrigenTareas origen, String contrasena)
  crearTransporte;

  final Map<String, String> _contrasenas = {};
  final Map<String, EstadoOrigen> _estados = {};

  /// El origen abierto en cada espacio; sin entrada, las tareas propias.
  final Map<String, String> _abiertos = {};
  bool _cerrado = false;

  static TransporteTareas _transporteDe(OrigenTareas o, String contrasena) =>
      TransporteApiTareas(o.direccionTablero, o.usuario, contrasena);

  bool get habilitado => controlador.planificacionHabilitada;

  /// Los de todos los espacios.
  List<OrigenTareas> get origenes {
    final guardados = controlador.preferencias[clave];
    return [
      if (guardados is List)
        for (final dato in guardados) ?OrigenTareas.desdeJson(dato),
    ];
  }

  /// Los del espacio abierto.
  List<OrigenTareas> get delEspacio => [
    for (final o in origenes)
      if (o.espacio == controlador.espacioActivo) o,
  ];

  /// El origen que se está viendo; `null` con las tareas propias.
  OrigenTareas? get abierto {
    final id = _abiertos[controlador.espacioActivo];
    return delEspacio.where((o) => o.id == id).firstOrNull;
  }

  EstadoOrigen estado(String id) => _estados.putIfAbsent(id, EstadoOrigen.new);

  /// Con `null` vuelve a las tareas propias.
  Future<void> abrir(String? id) async {
    if (id == null) {
      _abiertos.remove(controlador.espacioActivo);
    } else {
      _abiertos[controlador.espacioActivo] = id;
    }
    _notificar();
    if (id != null) await actualizar(id);
  }

  static String _claveSecreta(String id) => 'notekat_origen_tareas_$id';

  /// La contraseña va atada a su dirección y su usuario: si la preferencia
  /// cambia por otra vía, no se envía a un sitio distinto.
  static String _destino(OrigenTareas o) => '${o.usuario}|${o.direccion}';

  Future<String?> _contrasenaDe(OrigenTareas origen) async {
    final enMemoria = _contrasenas[origen.id];
    if (enMemoria != null) return enMemoria;
    final guardada = await _almacen.leer(_claveSecreta(origen.id));
    if (guardada == null) return null;
    try {
      final datos = jsonDecode(guardada) as Map<String, dynamic>;
      if (datos['destino'] != _destino(origen)) return null;
      return _contrasenas[origen.id] = datos['contrasena'] as String;
    } catch (_) {
      return null;
    }
  }

  /// Comprueba el acceso y, si vale, guarda el origen y lo que ha leído.
  /// Devuelve el motivo si no se puede. Con [contrasena] vacía se usa la que
  /// ya tenía, siempre que no cambien la dirección ni el usuario. Con [nombre]
  /// vacío se queda el de su tablero.
  Future<String?> guardar({
    String? id,
    required String nombre,
    required String direccion,
    required String usuario,
    required String contrasena,
    required bool recordar,
    required String espacio,
  }) async {
    final lista = origenes;
    final anterior = lista.where((o) => o.id == id).firstOrNull;
    var origen = OrigenTareas(
      id: anterior?.id ?? const Uuid().v4(),
      nombre: nombre.trim(),
      direccion: OrigenTareas.normalizar(direccion),
      usuario: usuario.trim(),
      espacio: espacio,
    );
    var secreta = contrasena;
    if (secreta.isEmpty &&
        anterior != null &&
        _destino(anterior) == _destino(origen)) {
      secreta = await _contrasenaDe(anterior) ?? '';
    }
    if (origen.usuario.isEmpty || secreta.isEmpty) {
      return t('Escribe el usuario y la contraseña.');
    }
    final TableroRemoto tablero;
    try {
      tablero = await _con(origen, secreta, (tr) => tr.leer());
    } catch (error) {
      return describir(error);
    }
    if (_cerrado) return null;
    if (origen.nombre.isEmpty) origen = origen.conNombre(tablero.nombre);
    _contrasenas[origen.id] = secreta;
    await _almacen.guardar(
      _claveSecreta(origen.id),
      recordar
          ? jsonEncode({'destino': _destino(origen), 'contrasena': secreta})
          : null,
    );
    // Se relee: otra ventana del diálogo ha podido cambiarla mientras tanto.
    final vigentes = origenes;
    final posicion = vigentes.indexWhere((o) => o.id == origen.id);
    controlador.configurar(clave, [
      for (final o in vigentes) (o.id == origen.id ? origen : o).aJson(),
      if (posicion < 0) origen.aJson(),
    ]);
    _estados[origen.id] = EstadoOrigen()
      ..tablero = tablero
      ..leidoEl = DateTime.now();
    _notificar();
    return null;
  }

  Future<void> quitar(String id) async {
    controlador.configurar(clave, [
      for (final o in origenes)
        if (o.id != id) o.aJson(),
    ]);
    _contrasenas.remove(id);
    _estados.remove(id);
    _abiertos.removeWhere((_, abierto) => abierto == id);
    _notificar();
    await _almacen.guardar(_claveSecreta(id), null);
  }

  Future<void> actualizar(String id) async {
    final origen = origenes.where((o) => o.id == id).firstOrNull;
    final e = estado(id);
    if (origen == null || e.cargando || !habilitado) return;
    e
      ..cargando = true
      ..error = null;
    _notificar();
    try {
      final contrasena = await _contrasenaDe(origen);
      e.faltaContrasena = contrasena == null;
      if (contrasena == null) return;
      TableroRemoto leido;
      int cambios;
      do {
        cambios = e._cambios;
        leido = await _con(origen, contrasena, (tr) => tr.leer());
        // Si se ha movido algo mientras llegaba, puede venir sin ese cambio.
      } while (!_cerrado && cambios != e._cambios && e.moviendo.isEmpty);
      if (cambios != e._cambios) return;
      e
        ..tablero = leido
        ..leidoEl = DateTime.now();
    } catch (error) {
      e.error = describir(error);
      if (error is ErrorTareas && error.fallo == FalloTareas.acceso) {
        // No se insiste con una contraseña rechazada: el origen bloquea el acceso
        // un rato tras varios fallos.
        _contrasenas.remove(id);
        await _almacen.guardar(_claveSecreta(id), null);
        e.faltaContrasena = true;
      }
    } finally {
      e.cargando = false;
      _notificar();
    }
  }

  /// Mueve la tarjeta al momento y la devuelve a su sitio si el origen no lo
  /// acepta. Devuelve el motivo, o `null` si ha ido bien.
  Future<String?> mover(String id, TareaRemota tarea, String columna) async {
    final e = estado(id);
    final tablero = e.tablero;
    if (tablero == null ||
        !tablero.editable ||
        tarea.columna == columna ||
        e.moviendo.contains(tarea.id)) {
      return null;
    }
    return _enviar(
      id,
      tarea,
      tarea.en(columna),
      (tr) => tr.mover(tarea, columna),
      (actual) {
        final nombre = tablero.columnas
            .where((c) => c.id == actual.columna)
            .firstOrNull
            ?.nombre;
        return t(
          'Otra persona ya había movido «{titulo}». Ahora está en {columna}.',
          {'titulo': tarea.titulo, 'columna': nombre ?? actual.columna},
        );
      },
    );
  }

  /// Deja la tarea como [despues], que se ve al momento, y la devuelve a como
  /// estaba si el origen no lo acepta. Devuelve el motivo, o `null` si ha ido
  /// bien.
  Future<String?> cambiar(
    String id,
    TareaRemota antes,
    TareaRemota despues,
  ) async {
    final e = estado(id);
    final cambios = antes.cambiosHasta(despues);
    if (cambios.isEmpty) return null;
    if (!(e.tablero?.campos.containsAll(cambios) ?? false)) {
      return t('El origen no ha aceptado el cambio.');
    }
    if (e.moviendo.contains(antes.id)) {
      return t(
        'Todavía se está guardando el cambio anterior. Prueba otra vez.',
      );
    }
    return _enviar(
      id,
      antes,
      despues,
      (tr) => tr.cambiar(antes, despues),
      (_) => t(
        'Otra persona ha cambiado «{titulo}» mientras tanto. Revísala y repite tu cambio si sigue haciendo falta.',
        {'titulo': antes.titulo},
      ),
    );
  }

  Future<String?> _enviar(
    String id,
    TareaRemota antes,
    TareaRemota despues,
    Future<TareaRemota> Function(TransporteTareas) operacion,
    String Function(TareaRemota actual) conflicto,
  ) async {
    final origen = origenes.where((o) => o.id == id).firstOrNull;
    final e = estado(id);
    if (origen == null) return null;
    e
      ..moviendo.add(antes.id)
      .._cambios += 1
      ..tablero = e.tablero?.conTarea(despues);
    _notificar();
    try {
      final contrasena = await _contrasenaDe(origen);
      if (contrasena == null) throw const ErrorTareas(FalloTareas.acceso);
      final guardada = await _con(origen, contrasena, operacion);
      e.tablero = e.tablero?.conTarea(guardada);
      return null;
    } on TareaMovidaPorOtro catch (otro) {
      e.tablero = e.tablero?.conTarea(otro.actual);
      return conflicto(otro.actual);
    } catch (error) {
      final borrada =
          error is ErrorTareas && error.fallo == FalloTareas.noExiste;
      e.tablero = borrada
          ? e.tablero?.sinTarea(antes.id)
          : e.tablero?.conTarea(antes);
      return describir(error);
    } finally {
      e
        .._cambios += 1
        ..moviendo.remove(antes.id);
      _notificar();
    }
  }

  /// Pide la ficha de una tarea, si el origen la ofrece. Lo que ya se sabía de
  /// ella sigue a la vista mientras llega, y también si falla.
  Future<void> abrirDetalle(String id, String tarea) async {
    final origen = origenes.where((o) => o.id == id).firstOrNull;
    final e = estado(id);
    final d = e.detalle(tarea);
    if (origen == null ||
        d.cargando ||
        !habilitado ||
        !(e.tablero?.conDetalle ?? false)) {
      return;
    }
    d
      ..cargando = true
      ..error = null;
    _notificar();
    try {
      final contrasena = await _contrasenaDe(origen);
      if (contrasena == null) throw const ErrorTareas(FalloTareas.acceso);
      DetalleTarea leido;
      int enviados, cambios;
      do {
        enviados = d._enviados;
        cambios = e._cambios;
        leido = await _con(origen, contrasena, (tr) => tr.detalle(tarea));
        // Si entretanto se ha enviado un comentario, puede venir sin él.
      } while (!_cerrado && enviados != d._enviados);
      d.datos = leido;
      // La tarea solo se pone al día si no se ha tocado mientras llegaba, y si
      // sigue en un estado que el tablero conoce.
      final columna = leido.tarea.columna;
      if (cambios == e._cambios &&
          leido.tarea.id == tarea &&
          (e.tablero?.columnas.any((c) => c.id == columna) ?? false)) {
        e.tablero = e.tablero?.conTarea(leido.tarea);
      }
    } catch (error) {
      d.error = describir(error);
    } finally {
      d.cargando = false;
      _notificar();
    }
  }

  /// Envía el comentario y vuelve a leer la ficha. Devuelve el motivo si no ha
  /// entrado.
  Future<String?> comentar(String id, String tarea, String texto) async {
    final origen = origenes.where((o) => o.id == id).firstOrNull;
    final e = estado(id);
    final d = e.detalle(tarea);
    if (origen == null ||
        d.enviando ||
        texto.trim().isEmpty ||
        !(e.tablero?.comentable ?? false)) {
      return null;
    }
    d.enviando = true;
    _notificar();
    try {
      final contrasena = await _contrasenaDe(origen);
      if (contrasena == null) throw const ErrorTareas(FalloTareas.acceso);
      await _con(origen, contrasena, (tr) => tr.comentar(tarea, texto.trim()));
      d
        .._enviados += 1
        ..borrador = '';
    } catch (error) {
      return describir(error);
    } finally {
      d.enviando = false;
      _notificar();
    }
    unawaited(abrirDetalle(id, tarea));
    return null;
  }

  Future<T> _con<T>(
    OrigenTareas origen,
    String contrasena,
    Future<T> Function(TransporteTareas) operacion,
  ) async {
    final transporte = crearTransporte(origen, contrasena);
    try {
      return await operacion(transporte);
    } finally {
      transporte.cerrar();
    }
  }

  static String describir(Object error) => switch (error) {
    ErrorTareas(fallo: FalloTareas.inseguro) => t(
      'La dirección tiene que empezar por https:// para no enviar la contraseña a la vista.',
    ),
    ErrorTareas(fallo: FalloTareas.direccion) => t(
      'La dirección no es válida.',
    ),
    ErrorTareas(fallo: FalloTareas.acceso) => t(
      'El usuario o la contraseña no son correctos.',
    ),
    ErrorTareas(fallo: FalloTareas.permiso) => t(
      'Tu cuenta no tiene permiso para hacer esto en el origen.',
    ),
    ErrorTareas(fallo: FalloTareas.noExiste) => t(
      'Esa tarea ya no existe en el origen.',
    ),
    ErrorTareas(fallo: FalloTareas.espera) => t(
      'Demasiados intentos seguidos. Espera un minuto.',
    ),
    ErrorTareas(fallo: FalloTareas.rechazado, :final detalle) =>
      detalle ?? t('El origen no ha aceptado el cambio.'),
    ErrorTareas(fallo: FalloTareas.noReconocido, :final detalle?) => t(
      'La respuesta no tiene el formato que espera Notekat: revisa «{campo}».',
      {'campo': detalle},
    ),
    ErrorTareas(fallo: FalloTareas.noReconocido) => t(
      'En esa dirección no hay un tablero de tareas que Notekat reconozca.',
    ),
    _ => t('No se ha podido conectar con el origen.'),
  };

  void _notificar() {
    if (!_cerrado) notifyListeners();
  }

  @override
  void dispose() {
    _cerrado = true;
    super.dispose();
  }
}
