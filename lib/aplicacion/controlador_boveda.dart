import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:uuid/uuid.dart';

import '../datos/bovedas_en_disco.dart';
import '../datos/control_escritura.dart';
import '../datos/repositorio_boveda.dart';
import '../datos/ubicacion_boveda.dart';
import '../datos/notas_bienvenida.dart';
import '../dominio/nota.dart';
import '../dominio/relevancia.dart';
import '../dominio/ruta_carpeta.dart';
import '../dominio/boveda.dart';
import '../dominio/clave_busqueda.dart';
import '../dominio/conflictos.dart';
import '../dominio/destino_enlace.dart';
import '../dominio/adjunto.dart';
import '../dominio/espacio.dart';
import '../dominio/grupo_pestanas.dart';
import '../idiomas/gestor_idiomas.dart';
import '../dominio/evento_calendario.dart';
import '../dominio/proyecto.dart';
import '../dominio/revision_enlaces.dart';
import '../dominio/tarea.dart';
import '../dominio/version_nota.dart';
import '../plugins/planificacion/fechas_plan.dart';
import '../plugins/planificacion/operaciones_plan.dart';
import '../plugins/planificacion/plan.dart';
import '../plugins/planificacion/proyecto_tipo.dart';
import '../plugins/paquetes/manifiesto_plugin.dart';
import '../plugins/paquetes/paquete_plugin.dart';
import '../plugins/registro_plugins.dart';
import '../sincronizacion/plan_compartido.dart';
import 'adjuntos_sin_uso.dart' as sin_uso;
import 'importacion.dart' as importacion;
import 'importacion.dart' show LoteImportacion, PlanImportacion;

part 'busquedas_guardadas.dart';

enum FiltroNotas { todas, favoritas, papelera }

enum EstadoGuardado { guardado, guardando, error }

enum ModoEditor { editar, dividir, leer }

enum OrdenNotas {
  modificadas,
  creadas,
  tituloAscendente,
  tituloDescendente,

  /// Lo que más se parece a lo buscado; sin búsqueda, como [modificadas].
  relevancia,
}

/// Fila del árbol: una carpeta, con el total de sus notas, o una nota.
typedef EntradaArbol = ({String? carpeta, Nota? nota, int nivel, int cantidad});

/// Las notas, con la cuenta de sus cambios: lo que se calcula a partir de
/// ellas se guarda mientras esa cuenta no se mueva.
class _ListaNotas extends ListBase<Nota> {
  final _notas = <Nota>[];
  int cambios = 0;

  @override
  int get length => _notas.length;

  @override
  set length(int valor) {
    _notas.length = valor;
    cambios++;
  }

  @override
  Nota operator [](int indice) => _notas[indice];

  @override
  void operator []=(int indice, Nota nota) {
    _notas[indice] = nota;
    cambios++;
  }

  @override
  void add(Nota element) {
    _notas.add(element);
    cambios++;
  }

  @override
  void addAll(Iterable<Nota> iterable) {
    _notas.addAll(iterable);
    cambios++;
  }
}

class ControladorBoveda extends ChangeNotifier {
  ControladorBoveda(
    this._repositorio, {
    DateTime Function()? reloj,
    this.vigilarDisco = false,
  }) : _reloj = reloj ?? DateTime.now;

  /// Sigue los cambios que otras aplicaciones hacen en los archivos de las
  /// notas. Lo activa la aplicación; las pruebas, solo si lo piden.
  final bool vigilarDisco;

  final DateTime Function() _reloj;

  RepositorioBoveda _repositorio;
  RepositorioBoveda get repositorio => _repositorio;
  final _notas = _ListaNotas();

  /// Nombre y carpetas de cada espacio, con el principal siempre el primero.
  final Map<String, String> _nombresEspacios = {Espacio.idPrincipal: ''};
  final Map<String, List<String>> _carpetasEspacios = {Espacio.idPrincipal: []};
  final Map<String, String> _iconosEspacios = {};
  final Map<String, String> _coloresEspacios = {};

  /// Color de las carpetas de cada espacio, por su ruta.
  final Map<String, Map<String, String>> _coloresCarpetas = {};
  Set<String> _noDisponibles = {};
  bool get hayEspaciosNoDisponibles => _noDisponibles.isNotEmpty;
  bool espacioDisponible(String id) => !_noDisponibles.contains(id);
  String _espacioActivo = Espacio.idPrincipal;

  /// Pestañas y nota abierta de los espacios que no están a la vista.
  final Map<String, ({List<String> abiertas, String? seleccionada})>
  _sesionesEspacios = {};
  List<String> get _carpetas => _carpetasEspacios[_espacioActivo]!;
  final List<String> _idsAbiertas = [];
  final _organizacionPorEspacio = <String, OrganizacionPestanas>{};
  OrganizacionPestanas get _organizacion => _organizacionPorEspacio.putIfAbsent(
    _espacioActivo,
    OrganizacionPestanas.new,
  );

  /// Lo que se ve de la organización: sin el plugin de pestañas avanzadas, la
  /// fila es sencilla, aunque los grupos siguen guardados en la sesión.
  OrganizacionPestanas get _organizacionVista =>
      pestanasAvanzadas ? _organizacion : _sinOrganizar;
  static final _sinOrganizar = OrganizacionPestanas();

  /// Pestañas cerradas en esta sesión, la última al final, para reabrirlas.
  final List<String> _idsCerradas = [];
  final Set<String> _idsMarcadas = {};
  String? _idAnclaSeleccion;
  final List<Tarea> _tareas = [];
  final List<EventoCalendario> _eventos = [];
  final List<Proyecto> _proyectos = [];
  final List<Hito> _hitos = [];
  final Map<String, DateTime> _planEliminado = {};

  /// Cambia si cambia algo del plan, sin recorrer su contenido.
  int get marcaPlan => Object.hash(
    Object.hashAll(_tareas.map(identityHashCode)),
    Object.hashAll(_proyectos.map(identityHashCode)),
    Object.hashAll(_hitos.map(identityHashCode)),
    Object.hashAll(_planEliminado.keys),
  );
  int? _marcaSellada;
  Map<String, String> _selladas = {};

  Boveda get _bovedaPlan => Boveda(
    notas: const [],
    tareas: _tareas,
    proyectos: _proyectos,
    hitos: _hitos,
  );

  void _recordarPlan() {
    _selladas = PlanCompartido.contenidos(_bovedaPlan);
    _marcaSellada = marcaPlan;
  }

  /// Fecha lo que ha cambiado y anota lo borrado, sea cual sea la operación.
  void _sellarPlan() {
    if (marcaPlan == _marcaSellada) return;
    final ahora = _reloj();
    final actuales = PlanCompartido.contenidos(_bovedaPlan);
    bool cambiada(String clave) => actuales[clave] != _selladas[clave];
    _sustituirTareas(
      OperacionesPlan.conTodas(
        _tareas,
        (t) => cambiada('t:${t.id}') ? t.copiar(modificadaEl: ahora) : t,
      ),
    );
    for (var i = 0; i < _proyectos.length; i++) {
      if (cambiada('p:${_proyectos[i].id}')) {
        _proyectos[i] = _proyectos[i].copiar(modificadoEl: ahora);
      }
    }
    for (var i = 0; i < _hitos.length; i++) {
      if (cambiada('h:${_hitos[i].id}')) {
        _hitos[i] = _hitos[i].copiar(modificadoEl: ahora);
      }
    }
    for (final clave in _selladas.keys) {
      if (!actuales.containsKey(clave)) _planEliminado[clave] = ahora;
    }
    _planEliminado.removeWhere((clave, _) => actuales.containsKey(clave));
    _recordarPlan();
  }

  final Map<String, dynamic> _preferencias = {};
  List<Tarea> get tareas => List.unmodifiable(
    _tareas.where((tarea) => tarea.espacio == _espacioActivo),
  );
  List<Tarea> get todasLasTareas => List.unmodifiable(_tareas);
  List<EventoCalendario> get todosLosEventos => List.unmodifiable(_eventos);
  List<EventoCalendario> get eventos => List.unmodifiable(
    _eventos.where(
      (evento) => !evento.eliminado && evento.espacio == _espacioActivo,
    ),
  );
  List<Proyecto> get proyectos => List.unmodifiable(
    _proyectos.where((proyecto) => proyecto.espacio == _espacioActivo),
  );
  List<Hito> get hitos =>
      List.unmodifiable(_hitos.where((hito) => hito.espacio == _espacioActivo));
  Map<String, dynamic> get preferencias => Map.unmodifiable(_preferencias);

  bool pluginHabilitado(String identificador) =>
      RegistroPlugins.habilitado(identificador, _preferencias);

  bool get exportacionHabilitada =>
      RegistroPlugins.exportacion.estaHabilitado(_preferencias);

  bool get numerosLinea => _preferencias['numeros_linea'] as bool? ?? false;

  /// Al editar, el texto se ve con su formato y las marcas solo asoman en la
  /// línea del cursor.
  bool get vistaViva => _preferencias['vista_viva'] as bool? ?? false;

  /// Tamaños del texto de las notas, en tanto por ciento del normal.
  static const tamanosTexto = [80, 90, 100, 110, 125, 140, 160];

  /// Cuánto se amplía el texto de las notas, al leer y al escribir.
  int get tamanoTexto {
    final guardado = _preferencias['texto_tamano'];
    return guardado is int && tamanosTexto.contains(guardado) ? guardado : 100;
  }

  /// Sube o baja un escalón el tamaño del texto; no pasa de los extremos.
  void cambiarTamanoTexto(int pasos) {
    final indice = (tamanosTexto.indexOf(tamanoTexto) + pasos).clamp(
      0,
      tamanosTexto.length - 1,
    );
    configurar('texto_tamano', tamanosTexto[indice]);
  }

  /// Anchos de línea, en puntos con el texto a su tamaño normal. El último no
  /// limita: la línea ocupa la ventana.
  static const anchosTexto = {
    'estrecho': 580.0,
    'normal': 720.0,
    'ancho': 920.0,
    'completo': double.infinity,
  };

  String get anchoTexto {
    final guardado = _preferencias['texto_ancho'];
    return anchosTexto.containsKey(guardado) ? guardado as String : 'normal';
  }

  /// La línea crece con la letra: se mide en caracteres, no en puntos.
  double get medidaTexto => anchosTexto[anchoTexto]! * tamanoTexto / 100;

  /// Al escribir, letra de ancho fijo (de fábrica) o la misma de la lectura.
  bool get editorProporcional =>
      _preferencias['texto_editor'] == 'proporcional';

  /// Notas tras `[[` y etiquetas tras `#` mientras se escribe.
  bool get sugerenciasEditor =>
      _preferencias['sugerencias_editor'] as bool? ?? true;

  /// Desactivada de fábrica; quien ya la usaba la conserva.
  bool get sincronizacionHabilitada =>
      RegistroPlugins.sincronizacion.estaHabilitado(_preferencias);

  bool get casillasHabilitadas =>
      RegistroPlugins.casillas.estaHabilitado(_preferencias);

  bool get calendarioHabilitado =>
      RegistroPlugins.calendario.estaHabilitado(_preferencias);

  bool get planificacionHabilitada =>
      RegistroPlugins.planificacion.estaHabilitado(_preferencias);

  /// Grupos, fijadas, fila vertical y módulo Pestañas.
  bool get pestanasAvanzadas =>
      RegistroPlugins.pestanas.estaHabilitado(_preferencias);
  OrdenNotas get ordenNotas =>
      // La búsqueda guardada que se está viendo lleva su propio orden.
      busquedaAbierta?.orden ??
      OrdenNotas.values
          .where((orden) => orden.name == _preferencias['orden_notas'])
          .firstOrNull ??
      OrdenNotas.modificadas;

  void cambiarOrdenNotas(OrdenNotas orden) {
    _idAnclaSeleccion = null;
    if (_ordenarBusquedaAbierta(orden)) return;
    configurar('orden_notas', orden.name);
  }

  /// Disposición del listado: árbol de carpetas, salvo que se prefiera
  /// mantener carpetas y notas en zonas separadas.
  bool get listadoEnArbol => _preferencias['listado_notas'] != 'separado';

  /// Líneas que unen cada carpeta del árbol con su contenido.
  bool get guiasArbol => _preferencias['guias_arbol'] as bool? ?? true;

  void cambiarListado({required bool enArbol}) {
    // En el árbol las carpetas no filtran: se vuelve a ver toda la bóveda.
    if (enArbol) carpeta = null;
    _idsMarcadas.clear();
    _idAnclaSeleccion = null;
    configurar('listado_notas', enArbol ? 'arbol' : 'separado');
  }

  /// El árbol agrupa cuando se ve la bóveda completa; una búsqueda, las
  /// favoritas, una etiqueta o la papelera se muestran como lista.
  bool get arbolVisible =>
      listadoEnArbol &&
      filtro == FiltroNotas.todas &&
      carpeta == null &&
      tag == null &&
      busqueda.trim().isEmpty;

  String get _clavePlegadas => _espacioActivo.isEmpty
      ? 'carpetas_plegadas'
      : 'carpetas_plegadas_$_espacioActivo';

  Set<String> get carpetasPlegadas => {
    ...(_preferencias[_clavePlegadas] as List? ?? const []).whereType<String>(),
  };

  void alternarCarpeta(String nombre) {
    final plegadas = carpetasPlegadas;
    if (!plegadas.remove(nombre)) plegadas.add(nombre);
    _idAnclaSeleccion = null;
    // Solo se recuerdan carpetas existentes.
    configurar(
      _clavePlegadas,
      plegadas.where(carpetas.contains).toList()..sort(),
    );
  }

  /// Despliega una carpeta y las que la contienen.
  void desplegarCarpeta(String carpeta) {
    if (_desplegar(carpeta)) _cambio();
  }

  /// Como [desplegarCarpeta], sin avisar. Devuelve si ha cambiado algo.
  bool _desplegar(String carpeta) {
    final plegadas = carpetasPlegadas;
    final ruta = {...RutaCarpeta.antecesoras(carpeta), carpeta};
    if (!plegadas.any(ruta.contains)) return false;
    _preferencias[_clavePlegadas] =
        plegadas.where((c) => !ruta.contains(c)).toList()..sort();
    return true;
  }

  /// Filas del árbol: en cada carpeta, primero sus subcarpetas y después sus
  /// notas. Lo que hay en una carpeta plegada se omite.
  List<EntradaArbol> get arbol {
    final porCarpeta = <String, List<Nota>>{};
    for (final nota in notasVisibles) {
      (porCarpeta[nota.carpeta] ??= []).add(nota);
    }
    final hijas = <String, List<String>>{};
    final totales = <String, int>{};
    for (final carpeta in carpetas) {
      (hijas[RutaCarpeta.padre(carpeta)] ??= []).add(carpeta);
      final propias = porCarpeta[carpeta]?.length ?? 0;
      for (final ruta in [...RutaCarpeta.antecesoras(carpeta), carpeta]) {
        totales[ruta] = (totales[ruta] ?? 0) + propias;
      }
    }
    final plegadas = carpetasPlegadas;
    final filas = <EntradaArbol>[];
    void recorrer(String padre, int nivel) {
      for (final carpeta in hijas[padre] ?? const <String>[]) {
        filas.add((
          carpeta: carpeta,
          nota: null,
          nivel: nivel,
          cantidad: totales[carpeta] ?? 0,
        ));
        if (!plegadas.contains(carpeta)) recorrer(carpeta, nivel + 1);
      }
      for (final nota in porCarpeta[padre] ?? const <Nota>[]) {
        filas.add((carpeta: null, nota: nota, nivel: nivel, cantidad: 0));
      }
    }

    recorrer('', 0);
    return filas;
  }

  /// Notas en el orden en que aparecen en pantalla, de modo que la selección
  /// por rango coincide con lo que se ve.
  List<Nota> get notasListadas =>
      arbolVisible ? [for (final fila in arbol) ?fila.nota] : notasVisibles;

  void configurar(String clave, dynamic valor) {
    _preferencias[clave] = valor;
    _cambio();
  }

  /// Quita una preferencia: vuelve a valer lo de fábrica.
  void olvidarPreferencia(String clave) {
    if (!_preferencias.containsKey(clave)) return;
    _preferencias.remove(clave);
    _cambio();
  }

  /// Varias preferencias de una vez: un solo aviso y un solo guardado.
  void configurarVarias(Map<String, dynamic> valores) {
    if (valores.isEmpty) return;
    _preferencias.addAll(valores);
    _cambio();
  }

  bool pluginIntegrado(String id) => RegistroPlugins.porId(id) != null;

  /// Guarda un plugin importado o aplica los ajustes de uno integrado.
  void importarPlugin(PaquetePlugin paquete) {
    final ficha = paquete.manifiesto;
    final integrado = RegistroPlugins.porId(ficha.id);
    if (ficha.tipo == TipoPlugin.integrado) {
      if (integrado == null) return;
      _preferencias.addAll(ajustesAdmitidos(integrado, ficha));
    } else {
      if (integrado != null) return;
      _preferencias[PluginsInstalados.clave] = PluginsInstalados.con(
        _preferencias,
        paquete,
      );
      _preferencias.remove(PluginsInstalados.claveActivo(ficha.id));
    }
    _cambio();
  }

  void desinstalarPlugin(String id) {
    _preferencias[PluginsInstalados.clave] = PluginsInstalados.sin(
      _preferencias,
      id,
    );
    _preferencias.remove(PluginsInstalados.claveActivo(id));
    _cambio();
  }

  /// Crea en el espacio activo el proyecto de una plantilla.
  Proyecto crearProyectoTipo(String xml, DateTime comienzo) {
    final tipo = ProyectoTipo.leer(xml, Dias.solo(comienzo), const Uuid().v4);
    _proyectos.add(tipo.proyecto.copiar(espacio: _espacioActivo));
    _hitos.addAll(tipo.hitos.map((h) => h.copiar(espacio: _espacioActivo)));
    _tareas.addAll(
      OperacionesPlan.quitarCiclos([
        for (final tarea in tipo.tareas) tarea.copiar(espacio: _espacioActivo),
      ]),
    );
    _cambio();
    return tipo.proyecto;
  }

  void anadirTarea(String titulo, {String? padre, DateTime? vencimiento}) {
    if (titulo.trim().isEmpty) return;
    guardarTarea(
      Tarea(
        id: const Uuid().v4(),
        titulo: titulo.trim(),
        vencimiento: vencimiento,
      ),
      padre: padre,
    );
  }

  /// Añade la tarea o sustituye la que tenga su identificador.
  void guardarTarea(Tarea tarea, {String? padre}) {
    if (Plan(_tareas)[tarea.id] != null) {
      _sustituirTareas(
        OperacionesPlan.transformar(_tareas, tarea.id, (_) => tarea),
      );
    } else {
      _sustituirTareas(
        OperacionesPlan.anadir(
          _tareas,
          tarea.copiar(
            espacio: padre == null ? _espacioActivo : Espacio.idPrincipal,
          ),
          padre: padre,
        ),
      );
    }
    _cambio();
  }

  void editarTarea(String id, String titulo) {
    if (titulo.trim().isEmpty) return;
    _transformarTarea(id, (tarea) => tarea.copiar(titulo: titulo.trim()));
    _cambio();
  }

  void programarTarea(String id, DateTime? vencimiento) {
    _transformarTarea(
      id,
      (tarea) => tarea.copiar(
        vencimiento: vencimiento,
        quitarVencimiento: vencimiento == null,
      ),
    );
    _cambio();
  }

  /// Cuándo avisar de la tarea; nulo para no avisar.
  void recordarTarea(String id, DateTime? recordatorio) {
    _transformarTarea(
      id,
      (tarea) => tarea.copiar(
        recordatorio: recordatorio,
        quitarRecordatorio: recordatorio == null,
      ),
    );
    _cambio();
  }

  /// Aplica un cambio a las tareas del espacio activo.
  void cambiarTareas(List<Tarea> Function(List<Tarea> tareas) cambio) {
    final nuevas = cambio(tareas);
    _sustituirTareas([
      ..._tareas.where((tarea) => tarea.espacio != _espacioActivo),
      for (final tarea in nuevas) tarea.copiar(espacio: _espacioActivo),
    ]);
    _cambio();
  }

  void cambiarEstadoTarea(String id, EstadoTarea estado) {
    final previa = Plan(_tareas)[id];
    if (previa == null) return;
    var nuevas = OperacionesPlan.cambiarEstado(_tareas, id, estado, _reloj());
    if (planificacionHabilitada &&
        estado == EstadoTarea.completada &&
        !previa.tarea.completada) {
      final siguiente = OperacionesPlan.siguiente(
        previa.tarea,
        const Uuid().v4,
        Dias.solo(_reloj()),
      );
      if (siguiente != null) {
        nuevas = OperacionesPlan.anadir(
          nuevas,
          siguiente,
          padre: previa.padre?.id,
          posicion: previa.posicion + 1,
        );
      }
    }
    _sustituirTareas(nuevas);
    _cambio();
  }

  void guardarProyecto(Proyecto proyecto) {
    final i = _proyectos.indexWhere((p) => p.id == proyecto.id);
    if (i < 0) {
      _proyectos.add(proyecto.copiar(espacio: _espacioActivo));
    } else {
      _proyectos[i] = proyecto;
    }
    _cambio();
  }

  /// Con [conservar], sus tareas e hitos quedan sin proyecto.
  void eliminarProyecto(String id, {required bool conservar}) {
    _proyectos.removeWhere((p) => p.id == id);
    if (conservar) {
      for (var i = 0; i < _tareas.length; i++) {
        if (_tareas[i].proyecto == id) {
          _tareas[i] = _tareas[i].copiar(proyecto: '');
        }
      }
      for (var i = 0; i < _hitos.length; i++) {
        if (_hitos[i].proyecto == id) {
          _hitos[i] = _hitos[i].copiar(proyecto: '');
        }
      }
    } else {
      for (final raiz in _tareas.where((t) => t.proyecto == id).toList()) {
        _sustituirTareas(OperacionesPlan.eliminar(_tareas, raiz.id));
      }
      for (final hito in _hitos.where((h) => h.proyecto == id).toList()) {
        _quitarHito(hito.id);
      }
    }
    _cambio();
  }

  void guardarHito(Hito hito) {
    final i = _hitos.indexWhere((h) => h.id == hito.id);
    if (i < 0) {
      _hitos.add(hito.copiar(espacio: _espacioActivo));
    } else {
      _hitos[i] = hito;
    }
    _cambio();
  }

  void eliminarHito(String id) {
    _quitarHito(id);
    _cambio();
  }

  void _quitarHito(String id) {
    _hitos.removeWhere((h) => h.id == id);
    _sustituirTareas(
      OperacionesPlan.conTodas(
        _tareas,
        (t) => t.hito == id ? t.copiar(hito: '') : t,
      ),
    );
  }

  void _moverPlanAlPrincipal(bool Function(String espacio) mover) {
    for (var i = 0; i < _proyectos.length; i++) {
      if (mover(_proyectos[i].espacio)) {
        _proyectos[i] = _proyectos[i].copiar(espacio: Espacio.idPrincipal);
      }
    }
    for (var i = 0; i < _hitos.length; i++) {
      if (mover(_hitos[i].espacio)) {
        _hitos[i] = _hitos[i].copiar(espacio: Espacio.idPrincipal);
      }
    }
  }

  EventoCalendario crearEvento({
    required String titulo,
    required DateTime inicio,
    required DateTime fin,
    String descripcion = '',
    bool todoElDia = false,
    int? aviso,
  }) {
    final ahora = _reloj();
    final evento = EventoCalendario(
      id: const Uuid().v4(),
      titulo: titulo.trim().isEmpty ? t('Sin título') : titulo.trim(),
      descripcion: descripcion.trim(),
      inicio: inicio,
      fin: fin.isBefore(inicio) ? inicio : fin,
      todoElDia: todoElDia,
      espacio: _espacioActivo,
      modificadoEl: ahora,
      aviso: aviso,
    );
    _eventos.add(evento);
    _cambio();
    return evento;
  }

  void actualizarEvento(
    String id, {
    required String titulo,
    required DateTime inicio,
    required DateTime fin,
    String descripcion = '',
    bool todoElDia = false,
    int? aviso,
  }) {
    final indice = _eventos.indexWhere((e) => e.id == id);
    if (indice < 0) return;
    _eventos[indice] = _eventos[indice].copiar(
      titulo: titulo.trim().isEmpty ? t('Sin título') : titulo.trim(),
      descripcion: descripcion.trim(),
      inicio: inicio,
      fin: fin.isBefore(inicio) ? inicio : fin,
      todoElDia: todoElDia,
      modificadoEl: _reloj(),
      aviso: aviso,
      quitarAviso: aviso == null,
    );
    _cambio();
  }

  void eliminarEvento(String id) {
    final indice = _eventos.indexWhere((e) => e.id == id);
    if (indice < 0) return;
    final actual = _eventos[indice];
    if (actual.googleId == null) {
      _eventos.removeAt(indice);
    } else {
      _eventos[indice] = actual.copiar(eliminado: true, modificadoEl: _reloj());
    }
    _cambio();
  }

  void aplicarSincronizacionCalendario(List<EventoCalendario> eventos) {
    _eventos
      ..clear()
      ..addAll(eventos);
    _cambio();
  }

  void completarTarea(String id, bool completada) {
    final tarea = Plan(_tareas)[id]?.tarea;
    if (tarea == null || tarea.completada == completada) return;
    cambiarEstadoTarea(
      id,
      completada ? EstadoTarea.completada : EstadoTarea.pendiente,
    );
  }

  void eliminarTarea(String id) {
    _sustituirTareas(OperacionesPlan.eliminar(_tareas, id));
    _cambio();
  }

  void _transformarTarea(String id, Tarea Function(Tarea) transformar) =>
      _sustituirTareas(OperacionesPlan.transformar(_tareas, id, transformar));

  void _sustituirTareas(List<Tarea> tareas) {
    final nuevas = List.of(tareas);
    _tareas
      ..clear()
      ..addAll(nuevas);
  }

  final Map<String, Adjunto> _adjuntos = {};
  List<Adjunto> get adjuntos => List.unmodifiable(_adjuntos.values);
  Adjunto? adjuntoPorId(String id) => _adjuntos[id];
  List<Adjunto> adjuntosDe(Nota nota) =>
      nota.idsAdjuntos.map(adjuntoPorId).whereType<Adjunto>().toList();

  void registrarAdjuntos(Iterable<Adjunto> nuevos) {
    final todos = {
      ..._adjuntos,
      for (final adjunto in nuevos) adjunto.id: adjunto,
    };
    validarTamanoAdjuntos(todos.values);
    _adjuntos
      ..clear()
      ..addAll(todos);
    _cambio();
  }

  static void validarTamanoAdjuntos(Iterable<Adjunto> adjuntos) {
    if (adjuntos.fold<int>(0, (total, a) => total + a.bytes.length) >
        Adjunto.maximoBovedaBytes) {
      throw const FormatException(
        'La bóveda supera el límite de 512 MB de adjuntos.',
      );
    }
  }

  /// Adjuntos que ninguna nota, ni de la papelera, ni versión del historial
  /// menciona. Sin la carpeta de algún espacio no se sabe qué usan sus notas.
  List<Adjunto> get adjuntosSinUso => hayEspaciosNoDisponibles
      ? const []
      : sin_uso.adjuntosSinUso(_adjuntos.values, _notas, _historial);

  /// Liberados en este dispositivo: la sincronización no los vuelve a traer.
  Set<String> get adjuntosLiberados => {
    ...(_preferencias[sin_uso.claveAdjuntosLiberados] as List? ?? const [])
        .whereType<String>(),
  };

  /// Borra los [ids] que siguen sin uso y devuelve cuántos ha borrado.
  int liberarAdjuntos(Iterable<String> ids) {
    final sinUso = {for (final adjunto in adjuntosSinUso) adjunto.id};
    final quitar = {
      for (final id in ids)
        if (sinUso.contains(id)) id,
    };
    if (quitar.isEmpty) return 0;
    _adjuntos.removeWhere((id, _) => quitar.contains(id));
    _preferencias[sin_uso.claveAdjuntosLiberados] = [
      ...{...adjuntosLiberados, ...quitar},
    ];
    _cambio();
    return quitar.length;
  }

  void aplicarSincronizacion(
    List<Nota> notas,
    List<String> carpetas, {
    List<Adjunto> adjuntos = const [],
    List<Espacio>? espacios,
    Map<String, DateTime>? purgadas,
    PlanCompartido? plan,
  }) {
    final todos = {
      ..._adjuntos,
      for (final adjunto in adjuntos) adjunto.id: adjunto,
    };
    validarTamanoAdjuntos(todos.values);
    _adjuntos
      ..clear()
      ..addAll(todos);
    final enPapeleraAntes = {
      for (final id in _idsAbiertas)
        if (notaPorId(id)?.eliminada ?? false) id,
    };
    // Lo recibido de otro dispositivo también se puede deshacer.
    for (final nueva in notas) {
      final anterior = notaPorId(nueva.id);
      if (anterior != null) {
        _anotarVersion(anterior, nueva.contenido, siempre: true);
      }
    }
    _notas
      ..clear()
      ..addAll(notas);
    if (purgadas != null) {
      _purgadas
        ..clear()
        ..addAll(purgadas);
      _olvidar(purgadas.keys.toSet());
    }
    _aplicarEspacios(carpetas, espacios ?? this.espacios);
    _organizacionPorEspacio.removeWhere(
      (id, _) => !_nombresEspacios.containsKey(id),
    );
    for (final entrada in _organizacionPorEspacio.entries) {
      if (espacioDisponible(entrada.key)) {
        entrada.value.olvidar([
          for (final id in {
            ...entrada.value.asignaciones.keys,
            ...entrada.value.fijadas,
          })
            if (notaPorId(id)?.espacio != entrada.key) id,
        ]);
      }
    }
    _podarPestanas(enPapeleraAntes);
    if (plan != null) {
      // Los proyectos conservan el orden que tienen aquí.
      final lugar = {for (final (i, p) in _proyectos.indexed) p.id: i};
      final proyectos = plan.proyectos
        ..sort(
          (a, b) => (lugar[a.id] ?? 1 << 30).compareTo(lugar[b.id] ?? 1 << 30),
        );
      _sustituirTareas(plan.tareas);
      _proyectos
        ..clear()
        ..addAll(proyectos);
      _hitos
        ..clear()
        ..addAll(plan.hitos);
      _planEliminado
        ..clear()
        ..addAll(plan.eliminados);
      _recordarPlan();
    }
    // Nada desaparece si otro dispositivo elimina su espacio.
    for (var i = 0; i < _tareas.length; i++) {
      if (!_nombresEspacios.containsKey(_tareas[i].espacio)) {
        _tareas[i] = _tareas[i].copiar(espacio: Espacio.idPrincipal);
      }
    }
    for (var i = 0; i < _eventos.length; i++) {
      if (!_nombresEspacios.containsKey(_eventos[i].espacio)) {
        _eventos[i] = _eventos[i].copiar(espacio: Espacio.idPrincipal);
      }
    }
    _moverPlanAlPrincipal((e) => !_nombresEspacios.containsKey(e));
    if (!_nombresEspacios.containsKey(_espacioActivo)) {
      _abrirEspacio(Espacio.idPrincipal);
    }
    if (carpeta != null && !this.carpetas.contains(carpeta)) carpeta = null;
    _cambio();
  }

  final Map<String, List<VersionNota>> _historial = {};
  final Map<String, ({DateTime inicio, DateTime ultima})> _edicionesSeguidas =
      {};

  /// Versiones anteriores, de la más reciente a la más antigua.
  List<VersionNota> versionesDe(String id) =>
      List.unmodifiable(_historial[id] ?? const []);

  /// Sustituye el contenido; el actual pasa al historial para poder volver.
  void restaurarVersion(String id, VersionNota version) {
    final nota = notaPorId(id);
    if (nota == null || nota.eliminada || nota.contenido == version.contenido) {
      return;
    }
    _anotarVersion(nota, version.contenido, siempre: true);
    _reemplazar(
      nota.copiar(contenido: version.contenido, modificadaEl: _reloj()),
    );
    _cambio();
  }

  /// Cierra un conflicto de sincronización: [idOriginal] se queda con
  /// [contenido] y la copia [idCopia] va a la papelera. Lo que se descarta de
  /// cada una pasa al historial de la original para poder volver.
  void resolverConflicto(String idOriginal, String idCopia, String contenido) {
    final original = notaPorId(idOriginal);
    final copia = notaPorId(idCopia);
    if (original == null ||
        copia == null ||
        original.eliminada ||
        copia.eliminada) {
      return;
    }
    // Primero la recibida, para que la que había aquí quede la más reciente.
    _anotarVersion(
      Nota(
        id: original.id,
        titulo: copia.titulo,
        contenido: copia.contenido,
        creadaEl: copia.creadaEl,
        modificadaEl: copia.modificadaEl,
      ),
      contenido,
      siempre: true,
    );
    _anotarVersion(original, contenido, siempre: true);
    if (original.contenido != contenido) {
      _reemplazar(
        original.copiar(contenido: contenido, modificadaEl: _reloj()),
      );
    }
    enviarNotasPapelera([idCopia]);
  }

  /// Escribir guarda a cada pulsación, así que se anota una versión por tramo:
  /// al empezar, tras cinco minutos de pausa, cada diez de escritura seguida y
  /// siempre que desaparece de golpe la mitad de un texto.
  void _anotarVersion(Nota anterior, String nuevo, {bool siempre = false}) {
    if (anterior.contenido == nuevo) return;
    final ahora = _reloj();
    final racha = _edicionesSeguidas[anterior.id];
    final nueva =
        siempre ||
        racha == null ||
        ahora.difference(racha.ultima) >= const Duration(minutes: 5) ||
        ahora.difference(racha.inicio) >= const Duration(minutes: 10) ||
        (anterior.contenido.length >= 200 &&
            nuevo.length * 2 < anterior.contenido.length);
    if (siempre) {
      _edicionesSeguidas.remove(anterior.id);
    } else {
      _edicionesSeguidas[anterior.id] = (
        inicio: nueva ? ahora : racha.inicio,
        ultima: ahora,
      );
    }
    final versiones = _historial[anterior.id] ?? const <VersionNota>[];
    if (!nueva ||
        anterior.contenido.trim().isEmpty ||
        versiones.firstOrNull?.contenido == anterior.contenido) {
      return;
    }
    _historial[anterior.id] = [
      VersionNota(
        fecha: anterior.modificadaEl,
        titulo: anterior.titulo,
        contenido: anterior.contenido,
      ),
      ...versiones.take(VersionNota.maximo - 1),
    ];
  }

  String? _idSeleccionada;
  String busqueda = '';
  String? carpeta;
  String? tag;
  FiltroNotas filtro = FiltroNotas.todas;
  ModoEditor modoEditor = ModoEditor.leer;
  bool modoOscuro = false;
  bool mapaVisible = false;
  bool cargada = false;

  /// Escuchar el estado del guardado aparte evita reconstruir toda la
  /// pantalla dos veces más por pulsación: solo un fallo, o su arreglo, avisa
  /// también a los oyentes del controlador.
  final avisosGuardado = ValueNotifier(EstadoGuardado.guardado);

  /// Avisa de todo salvo lo que solo cambia el texto de una nota (AUD-25):
  /// lo escucha la raíz de la interfaz para no reconstruirse entera en cada
  /// pulsación. Lo que muestra el texto escucha al controlador.
  Listenable get avisosEstructura => _avisosEstructura;
  final _avisosEstructura = _Avisos();
  bool _soloContenido = false;
  EstadoGuardado get estadoGuardado => avisosGuardado.value;
  String? errorLectura;

  /// Notas y adjuntos que no se pudieron leer al abrir la bóveda. Siguen en el
  /// disco sin tocar.
  List<String> archivosIgnorados = const [];

  /// Adjuntos cuyo archivo faltaba o estaba incompleto al abrir. Su ficha se
  /// conserva: al devolver el archivo y releer la bóveda vuelven a estar.
  List<AdjuntoAusente> adjuntosAusentes = const [];
  String? errorGuardado;
  int _revision = 0;
  int _revisionGuardada = 0;

  /// El guardado en marcha. Termina cuando todo lo pendiente está escrito de
  /// verdad, o cuando falla.
  Future<void>? _guardadoEnCurso;

  /// Quien tiene el almacenamiento para sí: leer lo cambiado fuera, trasladar
  /// o sustituir la bóveda. Mientras dura no se escribe, pero quien pide
  /// guardar sigue esperando a su escritura, no al final de este turno.
  Future<void>? _turno;
  bool _cerrado = false;

  /// Notas de todos los espacios; el resto de listados son del espacio activo.
  List<Nota> get todasLasNotas => List.unmodifiable(_notas);
  List<Nota> get notas =>
      List.unmodifiable(_notas.where((nota) => nota.espacio == _espacioActivo));
  List<Nota> get notasActivas =>
      notas.where((nota) => !nota.eliminada).toList();
  List<String> get carpetas => carpetasDe(_espacioActivo);

  /// Todas las carpetas, incluidas las que solo existen por sus subcarpetas,
  /// con cada una delante de su contenido.
  List<String> carpetasDe(String espacio) {
    final todas = {
      ...?_carpetasEspacios[espacio],
      ..._notas.where((n) => n.espacio == espacio).map((n) => n.carpeta),
    }.where((carpeta) => carpeta.isNotEmpty).toSet();
    return {
      for (final carpeta in todas) ...[
        ...RutaCarpeta.antecesoras(carpeta),
        carpeta,
      ],
    }.toList()..sort(_compararCarpetas);
  }

  int _compararCarpetas(String a, String b) {
    final (unas, otras) = (RutaCarpeta.partes(a), RutaCarpeta.partes(b));
    for (var i = 0; i < unas.length && i < otras.length; i++) {
      final orden = _claveTitulo(unas[i]).compareTo(_claveTitulo(otras[i]));
      if (orden != 0) return orden;
      final exacto = unas[i].compareTo(otras[i]);
      if (exacto != 0) return exacto;
    }
    return unas.length.compareTo(otras.length);
  }

  /// El principal, siempre el primero, y los demás por orden de creación.
  List<Espacio> get espacios => [
    for (final entrada in _nombresEspacios.entries)
      Espacio(
        id: entrada.key,
        nombre: entrada.value,
        carpetas: carpetasDe(entrada.key),
        icono: _iconosEspacios[entrada.key] ?? '',
        color: _coloresEspacios[entrada.key] ?? '',
        coloresCarpetas: _coloresVigentes(entrada.key),
      ),
  ];

  /// Los colores de las carpetas que siguen existiendo.
  Map<String, String> _coloresVigentes(String espacio) {
    final colores = _coloresCarpetas[espacio];
    if (colores == null || colores.isEmpty) return const {};
    final existentes = carpetasDe(espacio).toSet();
    return {
      for (final MapEntry(:key, :value) in colores.entries)
        if (existentes.contains(key)) key: value,
    };
  }

  /// Nombre del [ColorGrupo] del espacio; vacío si no tiene.
  String colorEspacio(String id) => _visible(_coloresEspacios[id]);

  static String _visible(String? color) =>
      color == null || ColorGrupo.porNombre(color) == null ? '' : color;

  /// Con un color vacío, el espacio se queda sin color.
  void cambiarColorEspacio(String id, String color) {
    if (!_nombresEspacios.containsKey(id)) return;
    if (color.isNotEmpty && ColorGrupo.porNombre(color) == null) return;
    if (colorEspacio(id) == color) return;
    _coloresEspacios[id] = color.isEmpty ? Espacio.sinColor : color;
    _cambio();
  }

  /// Nombre del [ColorGrupo] de una carpeta del espacio abierto; vacío si no
  /// tiene.
  String colorCarpeta(String ruta) =>
      _visible(_coloresCarpetas[_espacioActivo]?[ruta]);

  /// Colores de las carpetas del espacio abierto, por su ruta.
  Map<String, String> get coloresCarpetas => {
    for (final MapEntry(:key, :value)
        in (_coloresCarpetas[_espacioActivo] ?? const {}).entries)
      if (_visible(value).isNotEmpty) key: value,
  };

  /// Con un color vacío, la carpeta se queda sin color.
  void cambiarColorCarpeta(String ruta, String color) {
    if (!carpetas.contains(ruta)) return;
    if (color.isNotEmpty && ColorGrupo.porNombre(color) == null) return;
    if (colorCarpeta(ruta) == color) return;
    _coloresCarpetas.putIfAbsent(_espacioActivo, () => {})[ruta] = color.isEmpty
        ? Espacio.sinColor
        : color;
    _cambio();
  }

  String get espacioActivo => _espacioActivo;

  String? _validarNombreEspacio(String nombre, {String? salvo}) {
    if (nombre.isEmpty) return 'Escribe un nombre para el espacio.';
    if (_nombresEspacios.entries.any(
      (e) => e.key != salvo && e.value.toLowerCase() == nombre.toLowerCase(),
    )) {
      return 'Ese espacio ya existe.';
    }
    return null;
  }

  String? crearEspacio(String valor) {
    final nombre = valor.trim();
    final error = _validarNombreEspacio(nombre);
    if (error != null) return error;
    final id = const Uuid().v4();
    _nombresEspacios[id] = nombre;
    _carpetasEspacios[id] = [];
    _abrirEspacio(id);
    _cambio();
    return null;
  }

  String? renombrarEspacio(String id, String valor) {
    final nombre = valor.trim();
    if (!_nombresEspacios.containsKey(id)) {
      return 'No se ha encontrado el espacio.';
    }
    final error = _validarNombreEspacio(nombre, salvo: id);
    if (error != null) return error;
    _nombresEspacios[id] = nombre;
    _cambio();
    return null;
  }

  void cambiarIconoEspacio(String id, String icono) {
    if (!_nombresEspacios.containsKey(id) || icono.isEmpty) return;
    _iconosEspacios[id] = icono;
    _cambio();
  }

  void cambiarEspacio(String id) {
    if (id == _espacioActivo ||
        !_nombresEspacios.containsKey(id) ||
        !espacioDisponible(id)) {
      return;
    }
    _abrirEspacio(id);
    _cambio();
  }

  void _abrirEspacio(String id) {
    if (_nombresEspacios.containsKey(_espacioActivo)) {
      _sesionesEspacios[_espacioActivo] = (
        abiertas: List.of(_idsAbiertas),
        seleccionada: _idSeleccionada,
      );
    }
    _espacioActivo = id;
    _preferencias['espacio_activo'] = id;
    bool sigueAqui(String? idNota) {
      final nota = notaPorId(idNota);
      return nota != null && nota.espacio == id;
    }

    final sesion = _sesionesEspacios.remove(id);
    _idsAbiertas
      ..clear()
      ..addAll(sesion?.abiertas.where(sigueAqui) ?? const []);
    _idSeleccionada = sigueAqui(sesion?.seleccionada)
        ? sesion!.seleccionada
        : _idsAbiertas.lastOrNull;
    filtro = FiltroNotas.todas;
    carpeta = null;
    tag = null;
    busqueda = '';
    mapaVisible = false;
    _idsMarcadas.clear();
    _idAnclaSeleccion = null;
  }

  /// Con [conservar], notas, carpetas y tareas pasan al espacio principal. Si
  /// no, las notas van a su papelera y las tareas se eliminan.
  void eliminarEspacio(String id, {required bool conservar}) {
    if (id == Espacio.idPrincipal ||
        !_nombresEspacios.containsKey(id) ||
        !espacioDisponible(id)) {
      return;
    }
    final ahora = _reloj();
    if (conservar) {
      final destino = _carpetasEspacios[Espacio.idPrincipal]!;
      destino.addAll(carpetasDe(id).where((c) => !destino.contains(c)));
    }
    final movidas = <String>{};
    final renombradas = <String, String>{};
    for (var i = 0; i < _notas.length; i++) {
      final nota = _notas[i];
      if (nota.espacio != id) continue;
      final titulo = conservar && !nota.eliminada
          ? _tituloUnico(nota.titulo, espacio: Espacio.idPrincipal)
          : null;
      if (titulo != null && titulo != nota.titulo) {
        renombradas[nota.titulo] = titulo;
      }
      _notas[i] = nota.copiar(
        espacio: Espacio.idPrincipal,
        titulo: titulo,
        carpeta: conservar ? null : '',
        eliminada: conservar ? null : true,
        modificadaEl: ahora,
      );
      movidas.add(nota.id);
    }
    _seguirEnlaces(movidas, renombradas);
    if (conservar) {
      for (var i = 0; i < _tareas.length; i++) {
        if (_tareas[i].espacio == id) {
          _tareas[i] = _tareas[i].copiar(espacio: Espacio.idPrincipal);
        }
      }
      for (var i = 0; i < _eventos.length; i++) {
        if (_eventos[i].espacio == id) {
          _eventos[i] = _eventos[i].copiar(espacio: Espacio.idPrincipal);
        }
      }
      _moverPlanAlPrincipal((espacio) => espacio == id);
    } else {
      _tareas.removeWhere((tarea) => tarea.espacio == id);
      _proyectos.removeWhere((proyecto) => proyecto.espacio == id);
      _hitos.removeWhere((hito) => hito.espacio == id);
      for (var i = _eventos.length - 1; i >= 0; i--) {
        if (_eventos[i].espacio != id) continue;
        if (_eventos[i].googleId == null) {
          _eventos.removeAt(i);
        } else {
          _eventos[i] = _eventos[i].copiar(
            espacio: Espacio.idPrincipal,
            eliminado: true,
            modificadoEl: ahora,
          );
        }
      }
    }
    _nombresEspacios.remove(id);
    _iconosEspacios.remove(id);
    _coloresEspacios.remove(id);
    _coloresCarpetas.remove(id);
    _carpetasEspacios.remove(id);
    _sesionesEspacios.remove(id);
    _organizacionPorEspacio.remove(id);
    _preferencias.remove('carpetas_plegadas_$id');
    _preferencias.remove('plan_proyecto_$id');
    _preferencias.remove('detalles_abiertos_$id');
    _preferencias.remove(_claveBusquedas(id));
    if (_espacioActivo == id) _abrirEspacio(Espacio.idPrincipal);
    _cambio();
  }

  /// Las notas llegan sin carpeta y con un título que no choque con otro.
  /// Lleva las notas a [carpeta] de otro espacio, o a su raíz si no existe.
  void moverNotasAEspacio(
    Iterable<String> ids,
    String destino, {
    String carpeta = '',
  }) {
    if (!_nombresEspacios.containsKey(destino) || !espacioDisponible(destino)) {
      return;
    }
    final enCarpeta = carpetasDe(destino).contains(carpeta) ? carpeta : '';
    final ahora = _reloj();
    final movidas = <String>{};
    final renombradas = <String, String>{};
    for (final id in ids.toSet()) {
      final nota = notaPorId(id);
      if (nota == null || nota.eliminada || nota.espacio == destino) continue;
      _organizacionPorEspacio[nota.espacio]?.olvidar([id]);
      final titulo = _tituloUnico(nota.titulo, espacio: destino);
      if (titulo != nota.titulo) renombradas[nota.titulo] = titulo;
      _reemplazar(
        nota.copiar(
          espacio: destino,
          carpeta: enCarpeta,
          titulo: titulo,
          modificadaEl: ahora,
        ),
      );
      movidas.add(id);
    }
    if (movidas.isEmpty) return;
    _seguirEnlaces(movidas, renombradas);
    _idsAbiertas.removeWhere(movidas.contains);
    if (movidas.contains(_idSeleccionada)) {
      _idSeleccionada = _idsAbiertas.lastOrNull;
    }
    _cambio();
  }

  /// Lleva una carpeta a otro espacio, a su raíz o dentro de [dentroDe], con
  /// sus subcarpetas y sus notas. Si allí ya hay una con ese nombre, se reúnen
  /// en ella. Las notas de la papelera se quedan en la de este espacio, fuera
  /// de la carpeta.
  String? moverCarpetaAEspacio(
    String origen,
    String destino, {
    String dentroDe = '',
  }) {
    if (!carpetas.contains(origen)) return 'No se ha encontrado la carpeta.';
    if (destino == _espacioActivo ||
        !_nombresEspacios.containsKey(destino) ||
        !espacioDisponible(destino)) {
      return 'No se ha encontrado el espacio.';
    }
    if (dentroDe.isNotEmpty && !carpetasDe(destino).contains(dentroDe)) {
      return 'No se ha encontrado la carpeta.';
    }
    // Las carpetas de allí mandan sobre las mayúsculas de las que llegan.
    final alli = {
      for (final carpeta in carpetasDe(destino)) carpeta.toLowerCase(): carpeta,
    };
    String llevar(String ruta) {
      var nueva = dentroDe;
      for (final nombre in [
        RutaCarpeta.nombre(origen),
        if (ruta != origen)
          ...ruta.substring(origen.length + 1).split(RutaCarpeta.separador),
      ]) {
        final candidata = RutaCarpeta.unir(nueva, nombre);
        nueva = alli[candidata.toLowerCase()] ?? candidata;
      }
      return nueva;
    }

    final guardadas = _carpetasEspacios[destino]!;
    final coloresAqui = _coloresCarpetas[_espacioActivo] ?? {};
    for (final carpeta in carpetas) {
      if (!RutaCarpeta.contiene(origen, carpeta)) continue;
      final nueva = llevar(carpeta);
      if (!guardadas.contains(nueva)) guardadas.add(nueva);
      // El color va con la carpeta, salvo que la de allí ya tenga uno.
      if (coloresAqui.remove(carpeta) case final color?) {
        _coloresCarpetas
            .putIfAbsent(destino, () => {})
            .putIfAbsent(nueva, () => color);
      }
    }
    final fuera = RutaCarpeta.padre(origen);
    final ahora = _reloj();
    final movidas = <String>{};
    final renombradas = <String, String>{};
    for (final nota in notas) {
      if (!RutaCarpeta.contiene(origen, nota.carpeta)) continue;
      if (nota.eliminada) {
        _reemplazar(nota.copiar(carpeta: fuera, modificadaEl: ahora));
        continue;
      }
      final titulo = _tituloUnico(nota.titulo, espacio: destino);
      if (titulo != nota.titulo) renombradas[nota.titulo] = titulo;
      _reemplazar(
        nota.copiar(
          espacio: destino,
          carpeta: llevar(nota.carpeta),
          titulo: titulo,
          modificadaEl: ahora,
        ),
      );
      movidas.add(nota.id);
    }
    _seguirEnlaces(movidas, renombradas);
    // Al llevarse lo último que contenía, la de fuera no debe desaparecer.
    _organizacion.olvidar(movidas);
    _carpetas
      ..removeWhere((carpeta) => RutaCarpeta.contiene(origen, carpeta))
      ..addAll([
        for (final carpeta in RutaCarpeta.antecesoras(origen))
          if (!_carpetas.contains(carpeta)) carpeta,
      ]);
    _preferencias[_clavePlegadas] =
        carpetasPlegadas
            .where((carpeta) => !RutaCarpeta.contiene(origen, carpeta))
            .toList()
          ..sort();
    if (carpeta != null && RutaCarpeta.contiene(origen, carpeta!)) {
      carpeta = null;
    }
    _idsAbiertas.removeWhere(movidas.contains);
    if (movidas.contains(_idSeleccionada)) {
      _idSeleccionada = _idsAbiertas.lastOrNull;
    }
    _cambio();
    return null;
  }

  void _aplicarEspacios(List<String> carpetas, List<Espacio> espacios) {
    final nombres = {
      Espacio.idPrincipal: '',
      for (final espacio in espacios) espacio.id: espacio.nombre,
    };
    _nombresEspacios
      ..clear()
      ..addAll(nombres);
    _iconosEspacios
      ..clear()
      ..addAll({
        for (final espacio in espacios)
          if (espacio.icono.isNotEmpty) espacio.id: espacio.icono,
      });
    _coloresEspacios
      ..clear()
      ..addAll({
        for (final espacio in espacios)
          if (espacio.color.isNotEmpty) espacio.id: espacio.color,
      });
    _coloresCarpetas
      ..clear()
      ..addAll({
        for (final espacio in espacios)
          if (espacio.coloresCarpetas.isNotEmpty)
            espacio.id: Map.of(espacio.coloresCarpetas),
      });
    _carpetasEspacios
      ..clear()
      ..addAll({
        for (final espacio in espacios) espacio.id: List.of(espacio.carpetas),
        Espacio.idPrincipal: List.of(carpetas),
      });
  }

  (int, String)? _marcaEtiquetas;
  List<String> _etiquetas = const [];
  List<String> get etiquetas {
    final marca = (_notas.cambios, _espacioActivo);
    if (marca != _marcaEtiquetas) {
      _marcaEtiquetas = marca;
      _etiquetas = List.unmodifiable(
        notasActivas.expand((nota) => nota.etiquetas).toSet().toList()..sort(),
      );
    }
    return _etiquetas;
  }

  Nota? get notaSeleccionada => notaPorId(_idSeleccionada);

  /// En el orden de la fila: primero las fijadas, luego las sueltas y después
  /// cada grupo, en el orden de los grupos.
  List<Nota> get notasAbiertas {
    final abiertas = _idsAbiertas
        .map(notaPorId)
        .whereType<Nota>()
        .where((nota) => nota.espacio == _espacioActivo);
    final organizacion = _organizacionVista;
    if (organizacion.asignaciones.isEmpty && organizacion.fijadas.isEmpty) {
      return abiertas.toList();
    }
    final fijadas = <Nota>[];
    final porGrupo = <String?, List<Nota>>{};
    for (final nota in abiertas) {
      if (organizacion.fijadas.contains(nota.id)) {
        fijadas.add(nota);
      } else {
        (porGrupo[organizacion.asignaciones[nota.id]] ??= []).add(nota);
      }
    }
    return [
      ...fijadas,
      ...?porGrupo[null],
      for (final grupo in organizacion.grupos.keys) ...?porGrupo[grupo],
    ];
  }

  /// Las que se ven en la fila: las de un grupo plegado no, salvo la que está
  /// a la vista.
  List<Nota> get pestanasVisibles => [
    for (final nota in notasAbiertas)
      if (!(grupoDePestana(nota.id)?.plegado ?? false) ||
          nota.id == _idSeleccionada)
        nota,
  ];

  bool pestanaFijada(String nota) => _organizacionVista.fijadas.contains(nota);

  /// Una pestaña fijada va delante de todas y sale de su grupo.
  void fijarPestana(String nota, {required bool fijada}) {
    if (!pestanasAvanzadas ||
        !_idsAbiertas.contains(nota) ||
        pestanaFijada(nota) == fijada) {
      return;
    }
    if (fijada) {
      _organizacion.asignaciones.remove(nota);
      _organizacion.fijadas.add(nota);
    } else {
      _organizacion.fijadas.remove(nota);
    }
    _cambio();
  }

  /// Pasa a la pestaña siguiente de la fila, o a la anterior, dando la vuelta
  /// al llegar al final.
  void recorrerPestanas({bool atras = false}) {
    final fila = pestanasVisibles;
    if (fila.length < 2) return;
    final actual = fila.indexWhere((nota) => nota.id == _idSeleccionada);
    final siguiente = actual < 0
        ? 0
        : (actual + (atras ? -1 : 1)) % fila.length;
    seleccionarNota(fila[siguiente].id);
  }

  /// Deja [nota] justo detrás de [detrasDe] (al principio, sin él) y en
  /// [grupo], o suelta. Es lo que hace soltar una pestaña arrastrada.
  void colocarPestana(String nota, {String? detrasDe, String? grupo}) {
    if (!_idsAbiertas.contains(nota) || detrasDe == nota) return;
    final fijada = pestanaFijada(nota);
    final destino = fijada || !_organizacion.grupos.containsKey(grupo)
        ? null
        : grupo;
    final antes = [..._idsAbiertas];
    final grupoAntes = _organizacion.asignaciones[nota];
    _idsAbiertas.remove(nota);
    final lugar = detrasDe == null ? -1 : _idsAbiertas.indexOf(detrasDe);
    _idsAbiertas.insert(lugar + 1, nota);
    // Sin el plugin solo cambia el orden: el grupo se conserva.
    if (!pestanasAvanzadas) {
      if (!listEquals(antes, _idsAbiertas)) _cambio();
      return;
    }
    if (destino == null) {
      _organizacion.asignaciones.remove(nota);
    } else {
      _organizacion.asignaciones[nota] = destino;
    }
    if (grupoAntes != destino || !listEquals(antes, _idsAbiertas)) _cambio();
  }

  bool get pestanasVerticales => _organizacionVista.vertical;
  List<GrupoPestanas> get gruposPestanas =>
      List.unmodifiable(_organizacionVista.grupos.values);
  GrupoPestanas? grupoDePestana(String nota) {
    final organizacion = _organizacionVista;
    return organizacion.grupos[organizacion.asignaciones[nota]];
  }

  void orientarPestanas({required bool vertical}) {
    if (!pestanasAvanzadas || pestanasVerticales == vertical) return;
    _organizacion.vertical = vertical;
    _cambio();
  }

  String? guardarGrupoPestanas(
    String nombre,
    ColorGrupo color, {
    String? id,
    String? incluirNota,
  }) {
    if (!pestanasAvanzadas) return 'Grupo no disponible.';
    final limpio = nombre.trim();
    if (limpio.isEmpty) return 'Escribe un nombre.';
    final grupos = _organizacion.grupos;
    if (grupos.values.any(
      (g) => g.id != id && g.nombre.toLowerCase() == limpio.toLowerCase(),
    )) {
      return 'Ya existe un grupo con ese nombre.';
    }
    if (id != null && !grupos.containsKey(id)) return 'Grupo no disponible.';
    final clave = id ?? const Uuid().v4();
    grupos[clave] = GrupoPestanas(clave, limpio, color);
    if (incluirNota != null &&
        _idsAbiertas.contains(incluirNota) &&
        notaPorId(incluirNota)?.espacio == _espacioActivo) {
      _organizacion.asignaciones[incluirNota] = clave;
      _organizacion.fijadas.remove(incluirNota);
    }
    _cambio();
    return null;
  }

  void asignarGruposPestanas(Map<String, String?> cambios) {
    if (!pestanasAvanzadas) return;
    final abiertas = _idsAbiertas.toSet();
    var modificado = false;
    for (final MapEntry(key: nota, value: grupo) in cambios.entries) {
      if (!abiertas.contains(nota) ||
          notaPorId(nota)?.espacio != _espacioActivo ||
          _organizacion.asignaciones[nota] == grupo) {
        continue;
      }
      if (grupo == null) {
        _organizacion.asignaciones.remove(nota);
      } else if (_organizacion.grupos.containsKey(grupo)) {
        _organizacion.asignaciones[nota] = grupo;
        _organizacion.fijadas.remove(nota);
      } else {
        continue;
      }
      modificado = true;
    }
    if (modificado) _cambio();
  }

  void disolverGrupoPestanas(String id) {
    if (!pestanasAvanzadas) return;
    if (_organizacion.grupos.remove(id) == null) return;
    _organizacion.asignaciones.removeWhere((_, grupo) => grupo == id);
    _cambio();
  }

  /// Plegado, el grupo solo enseña su etiqueta en la fila.
  void plegarGrupoPestanas(String id, {bool? plegado}) {
    final grupo = _organizacionVista.grupos[id];
    if (grupo == null) return;
    final nuevo = plegado ?? !grupo.plegado;
    if (nuevo == grupo.plegado) return;
    _organizacion.grupos[id] = grupo.copiar(plegado: nuevo);
    _cambio();
  }

  /// Cierra todas las pestañas del grupo, que deja de existir. Se pueden
  /// reabrir de una en una con Ctrl/Cmd+Mayús+T.
  void cerrarGrupoPestanas(String id) {
    if (!_organizacionVista.grupos.containsKey(id)) return;
    final suyas = [
      for (final nota in notasAbiertas)
        if (_organizacion.asignaciones[nota.id] == id) nota.id,
    ];
    final fila = notasAbiertas.map((nota) => nota.id).toList();
    _organizacion.grupos.remove(id);
    _organizacion.asignaciones.removeWhere((_, grupo) => grupo == id);
    _quitarPestanas(suyas, fila);
    _cambio();
  }

  /// Adelanta o atrasa un grupo [desplazamiento] puestos en la fila.
  void moverGrupoPestanas(String id, int desplazamiento) {
    final orden = _organizacionVista.grupos.keys.toList();
    final desde = orden.indexOf(id);
    if (desde < 0) return;
    final hasta = (desde + desplazamiento).clamp(0, orden.length - 1);
    if (hasta == desde) return;
    orden
      ..removeAt(desde)
      ..insert(hasta, id);
    final grupos = Map.of(_organizacion.grupos);
    _organizacion.grupos
      ..clear()
      ..addEntries(orden.map((clave) => MapEntry(clave, grupos[clave]!)));
    _cambio();
  }

  /// Quita [ids] de la fila recordándolas para reabrirlas. Si se va la que
  /// estaba a la vista, pasa a verse su vecina en [fila], como en un
  /// navegador: la de la derecha, o la de la izquierda si era la última.
  void _quitarPestanas(Iterable<String> ids, List<String> fila) {
    final quitadas = ids.where(_idsAbiertas.contains).toList();
    if (quitadas.isEmpty) return;
    _recordarCerradas(quitadas);
    for (final id in quitadas) {
      _sitiosCerradas[id] = (
        grupo: _organizacion.asignaciones[id],
        fijada: _organizacion.fijadas.contains(id),
      );
    }
    _idsAbiertas.removeWhere(quitadas.contains);
    _organizacion.olvidar(quitadas);
    final vista = _idSeleccionada;
    if (vista == null || !quitadas.contains(vista)) return;
    final lugar = fila.indexOf(vista);
    String? vecina;
    for (var i = lugar + 1; i < fila.length && vecina == null; i++) {
      if (_idsAbiertas.contains(fila[i])) vecina = fila[i];
    }
    for (var i = lugar - 1; i >= 0 && vecina == null; i--) {
      if (_idsAbiertas.contains(fila[i])) vecina = fila[i];
    }
    _idSeleccionada = vecina ?? _idsAbiertas.lastOrNull;
  }

  /// Tras sincronizar, las pestañas de notas que han desaparecido, han ido a
  /// la papelera o a otro espacio se cierran.
  void _podarPestanas(Set<String> enPapeleraAntes) {
    bool queda(String id, String espacio) {
      final nota = notaPorId(id);
      return nota != null &&
          nota.espacio == espacio &&
          (!nota.eliminada || enPapeleraAntes.contains(id));
    }

    final fila = notasAbiertas.map((nota) => nota.id).toList();
    final sobran = [
      for (final id in _idsAbiertas)
        if (!queda(id, _espacioActivo)) id,
    ];
    if (sobran.isNotEmpty) {
      _idsAbiertas.removeWhere(sobran.contains);
      _organizacion.olvidar(sobran);
      if (sobran.contains(_idSeleccionada)) {
        final lugar = fila.indexOf(_idSeleccionada!);
        _idSeleccionada =
            fila.skip(lugar + 1).where(_idsAbiertas.contains).firstOrNull ??
            _idsAbiertas.lastOrNull;
      }
    }
    for (final MapEntry(key: espacio, value: sesion)
        in _sesionesEspacios.entries.toList()) {
      if (!espacioDisponible(espacio)) continue;
      final abiertas = sesion.abiertas
          .where((id) => queda(id, espacio))
          .toList();
      if (abiertas.length == sesion.abiertas.length) continue;
      _organizacionPorEspacio[espacio]?.olvidar(
        sesion.abiertas.where((id) => !abiertas.contains(id)),
      );
      _sesionesEspacios[espacio] = (
        abiertas: abiertas,
        seleccionada: abiertas.contains(sesion.seleccionada)
            ? sesion.seleccionada
            : abiertas.lastOrNull,
      );
    }
  }

  List<Nota> get notasMarcadas => _idsMarcadas.isEmpty
      ? []
      : notasVisibles.where((nota) => _idsMarcadas.contains(nota.id)).toList();

  void marcarNota(String id, {bool rango = false, bool acumular = true}) {
    final visibles = notasListadas.map((nota) => nota.id).toList();
    final indice = visibles.indexOf(id);
    if (indice < 0) return;
    final ancla = visibles.indexOf(_idAnclaSeleccion ?? _idSeleccionada ?? id);
    if (rango && ancla >= 0) {
      if (!acumular) _idsMarcadas.clear();
      final inicio = indice < ancla ? indice : ancla;
      final fin = indice > ancla ? indice : ancla;
      _idsMarcadas.addAll(visibles.sublist(inicio, fin + 1));
    } else {
      if (!_idsMarcadas.remove(id)) _idsMarcadas.add(id);
      _idAnclaSeleccion = id;
    }
    _notificar();
  }

  void marcarTodasVisibles() {
    _idsMarcadas
      ..clear()
      ..addAll(notasListadas.map((nota) => nota.id));
    _notificar();
  }

  void limpiarSeleccion() {
    _idsMarcadas.clear();
    _idAnclaSeleccion = null;
    _notificar();
  }

  int? _marcaIndice;
  final Map<String, Nota> _indice = {};
  Nota? notaPorId(String? id) {
    if (_marcaIndice != _notas.cambios) {
      _marcaIndice = _notas.cambios;
      _indice.clear();
      for (final nota in _notas) {
        _indice.putIfAbsent(nota.id, () => nota);
      }
    }
    return _indice[id];
  }

  /// Los títulos son únicos dentro de cada espacio.
  int? _marcaTitulos;
  Map<(String, String), Nota> _porTitulo = const {};

  /// Se consulta por cada enlace de cada nota: el índice solo se rehace si
  /// cambian las notas. Con títulos repetidos, la primera, como antes.
  Nota? notaPorTitulo(String titulo, {String? espacio}) {
    if (_marcaTitulos != _notas.cambios) {
      final indice = <(String, String), Nota>{};
      for (final nota in _notas) {
        if (nota.eliminada) continue;
        indice.putIfAbsent((
          nota.espacio,
          nota.titulo.toLowerCase(),
        ), () => nota);
      }
      _porTitulo = indice;
      _marcaTitulos = _notas.cambios;
    }
    return _porTitulo[(espacio ?? _espacioActivo, titulo.trim().toLowerCase())];
  }

  Object? _marcaVisibles;
  List<Nota> _visibles = const [];

  /// Se pide varias veces por pantalla: solo se rehace si cambia algo de lo
  /// que depende.
  List<Nota> get notasVisibles {
    final orden = ordenNotas;
    final marca = (
      _notas.cambios,
      _espacioActivo,
      filtro,
      carpeta,
      tag,
      busqueda,
      orden,
    );
    if (marca == _marcaVisibles) return _visibles;
    // Sin búsqueda no hace falta recorrer el texto de ninguna nota. Con o
    // sin tildes: «guia» encuentra «Guía».
    final palabras = claveBusqueda(busqueda)
        .trim()
        .split(RegExp(r'\s+'))
        .where((palabra) => palabra.isNotEmpty)
        .toList();
    final patrones = palabras.map(patronClave).toList();
    final visibles = notas.where((nota) {
      if (nota.eliminada != (filtro == FiltroNotas.papelera)) return false;
      if (filtro == FiltroNotas.favoritas && !nota.favorita) return false;
      if (carpeta != null && !RutaCarpeta.contiene(carpeta!, nota.carpeta)) {
        return false;
      }
      // Con `obra` salen también las de `obra/planos`.
      if (tag case final buscada?
          when !nota.etiquetas.any(
            (etiqueta) => EtiquetasNota.contiene(buscada, etiqueta),
          )) {
        return false;
      }
      if (palabras.isEmpty) return true;
      final textoBuscable = claveBusqueda('${nota.titulo}\n${nota.contenido}');
      return patrones.every(textoBuscable.contains);
    }).toList();
    final titulos = {
      for (final nota in visibles) nota.id: _claveTitulo(nota.titulo),
    };
    final puntos = {
      if (orden == OrdenNotas.relevancia)
        for (final nota in visibles) nota.id: relevancia(nota, palabras),
    };
    visibles.sort((a, b) {
      final comparacion = switch (orden) {
        OrdenNotas.modificadas => b.modificadaEl.compareTo(a.modificadaEl),
        OrdenNotas.creadas => b.creadaEl.compareTo(a.creadaEl),
        OrdenNotas.tituloAscendente => titulos[a.id]!.compareTo(titulos[b.id]!),
        OrdenNotas.tituloDescendente => titulos[b.id]!.compareTo(
          titulos[a.id]!,
        ),
        OrdenNotas.relevancia => () {
          final orden = puntos[b.id]!.compareTo(puntos[a.id]!);
          return orden != 0 ? orden : b.modificadaEl.compareTo(a.modificadaEl);
        }(),
      };
      if (comparacion != 0) return comparacion;
      final titulo = titulos[a.id]!.compareTo(titulos[b.id]!);
      return titulo != 0 ? titulo : a.id.compareTo(b.id);
    });
    _marcaVisibles = marca;
    return _visibles = List.unmodifiable(visibles);
  }

  static const _letrasOrden = {
    'á': 'a',
    'à': 'a',
    'â': 'a',
    'ä': 'a',
    'ã': 'a',
    'å': 'a',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'í': 'i',
    'ì': 'i',
    'î': 'i',
    'ï': 'i',
    'ó': 'o',
    'ò': 'o',
    'ô': 'o',
    'ö': 'o',
    'õ': 'o',
    'ú': 'u',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ç': 'c',
    'ñ': 'n\uffff',
  };
  static final _acentosOrden = RegExp('[${_letrasOrden.keys.join()}]');
  String _claveTitulo(String titulo) => titulo.toLowerCase().replaceAllMapped(
    _acentosOrden,
    (coincidencia) => _letrasOrden[coincidencia[0]]!,
  );

  List<Nota> enlacesEntrantes(Nota destino) => notasActivas
      .where(
        (nota) =>
            nota.id != destino.id &&
            nota.enlaces.any(
              (link) =>
                  resolverEnlace(link, origen: nota)?.nota.id == destino.id,
            ),
      )
      .toList();

  /// La nota, y la sección si la hay, a la que lleva el enlace [destino]
  /// escrito en [origen]: `[[Nota]]`, `[[Nota#Sección]]` o `[[#Sección]]`.
  DestinoResuelto? resolverEnlace(String destino, {Nota? origen}) =>
      DestinoEnlace.resolver(
        destino,
        (titulo) => notaPorTitulo(titulo, espacio: origen?.espacio),
        origen: origen,
      );

  /// Las notas del espacio de [destino] que lo nombran sin enlazarlo, con
  /// dónde, hasta [maximo] notas. Se calcula al pedirlo: recorre todas.
  List<({Nota nota, List<int> posiciones})> mencionesSinEnlazar(
    Nota destino, {
    int maximo = 20,
  }) {
    final resultado = <({Nota nota, List<int> posiciones})>[];
    for (final nota in _notas) {
      if (nota.eliminada ||
          nota.id == destino.id ||
          nota.espacio != destino.espacio) {
        continue;
      }
      final posiciones = MencionesSinEnlazar.buscar(
        nota.contenido,
        destino.titulo,
      );
      if (posiciones.isEmpty) continue;
      resultado.add((nota: nota, posiciones: posiciones));
      if (resultado.length >= maximo) break;
    }
    return resultado;
  }

  /// Convierte en enlace a [destino] la mención de [origenId] que empieza en
  /// [offset]. Falso si la nota ya no la tiene ahí.
  bool enlazarMencion(String origenId, int offset, Nota destino) {
    final origen = notaPorId(origenId);
    if (origen == null || origen.eliminada) return false;
    final contenido = MencionesSinEnlazar.enlazar(
      origen.contenido,
      offset,
      destino.titulo,
    );
    if (contenido == null) return false;
    _anotarVersion(origen, contenido);
    _reemplazar(origen.copiar(contenido: contenido, modificadaEl: _reloj()));
    _cambio();
    return true;
  }

  /// Los enlaces de las notas de [espacio], el activo si no se dice, que no
  /// llevan a donde parece. [revision] recuerda lo leído y lee por tandas:
  /// mientras `completo` sea falso, pedirlo otra vez sigue con el resto.
  ResultadoRevision revisarEnlaces(
    RevisionEnlaces revision, {
    String? espacio,
  }) {
    final suyo = espacio ?? _espacioActivo;
    return revision.revisar(
      _notas,
      suyo,
      buscar: (titulo) => notaPorTitulo(titulo, espacio: suyo),
    );
  }

  /// Lleva a [destino] el [enlace] escrito en la nota [origenId], y solo ese:
  /// conserva el texto que se lee, y lo demás de la nota no cambia. Devuelve
  /// con qué deshacerlo; nulo si la nota ya no lo tiene escrito ahí.
  ReparacionEnlace? repararEnlace(
    String origenId,
    EnlaceEscrito enlace,
    String destino,
  ) {
    final nuevo = EnlaceEscrito(
      enlace.inicio,
      enlace.hacia(destino),
      incrustada: enlace.incrustada,
    );
    return _cambiarEnlace(origenId, enlace, nuevo)
        ? ReparacionEnlace(origenId, enlace, nuevo)
        : null;
  }

  /// Devuelve el enlace de [reparacion] a como estaba: si la nota no ha
  /// cambiado desde entonces, su texto vuelve a ser exactamente el de antes.
  /// Falso si ya no tiene ahí el enlace reparado: lo escrito después no se
  /// pisa.
  bool deshacerReparacion(ReparacionEnlace reparacion) =>
      _cambiarEnlace(reparacion.nota, reparacion.nuevo, reparacion.anterior);

  bool _cambiarEnlace(
    String origenId,
    EnlaceEscrito actual,
    EnlaceEscrito nuevo,
  ) {
    final origen = notaPorId(origenId);
    if (origen == null || origen.eliminada) return false;
    final contenido = RevisionEnlaces.sustituir(
      origen.contenido,
      actual,
      nuevo.texto,
    );
    if (contenido == null || contenido == origen.contenido) return false;
    _anotarVersion(origen, contenido);
    _reemplazar(origen.copiar(contenido: contenido, modificadaEl: _reloj()));
    _cambio();
    return true;
  }

  Boveda get instantanea => Boveda(
    notas: List.of(_notas),
    adjuntos: adjuntos,
    historial: Map.of(_historial),
    carpetas: List.of(_carpetasEspacios[Espacio.idPrincipal]!),
    purgadas: Map.of(_purgadas),
    espacios: [
      for (final entrada in _nombresEspacios.entries)
        if (Espacio(
              id: entrada.key,
              nombre: entrada.value,
              carpetas: List.of(_carpetasEspacios[entrada.key]!),
              icono: _iconosEspacios[entrada.key] ?? '',
              color: _coloresEspacios[entrada.key] ?? '',
              coloresCarpetas: _coloresVigentes(entrada.key),
            )
            case final espacio when espacio.tieneFicha)
          espacio,
    ],
    idSeleccionada: _idSeleccionada,
    modoOscuro: modoOscuro,
    tareas: List.of(_tareas),
    eventos: List.of(_eventos),
    proyectos: List.of(_proyectos),
    hitos: List.of(_hitos),
    planEliminado: Map.of(_planEliminado),
    preferencias: {..._preferencias, _clavePestanas: _pestanas},
  );

  static const _clavePestanas = 'pestanas';

  /// Pestañas de cada espacio y la que estaba a la vista, para encontrarlas
  /// igual en la sesión siguiente. Son de este dispositivo, como el resto de
  /// las preferencias.
  Map<String, dynamic> get _pestanas => {
    for (final MapEntry(key: espacio, value: sesion) in {
      ..._sesionesEspacios,
      _espacioActivo: (abiertas: _idsAbiertas, seleccionada: _idSeleccionada),
    }.entries)
      if (sesion.abiertas.isNotEmpty ||
          (_organizacionPorEspacio[espacio]?.personalizada ?? false))
        espacio: {
          'abiertas': List.of(sesion.abiertas),
          'seleccionada': ?sesion.seleccionada,
          ...?_organizacionPorEspacio[espacio]?.aJson(),
        },
  };

  /// Vuelve a abrir las pestañas guardadas que siguen existiendo en su
  /// espacio. La nota elegida siempre tiene pestaña.
  void _restaurarPestanas() {
    _organizacionPorEspacio.clear();
    final guardadas = _preferencias.remove(_clavePestanas);
    for (final MapEntry(key: espacio, value: sesion)
        in (guardadas is Map ? guardadas : const {}).entries) {
      if (sesion is! Map ||
          espacio is! String ||
          !_nombresEspacios.containsKey(espacio)) {
        continue;
      }
      bool sigueAqui(Object? id) =>
          id is String && notaPorId(id)?.espacio == espacio;
      final organizacion = OrganizacionPestanas.desdeJson(
        sesion,
        (id) => !espacioDisponible(espacio) || sigueAqui(id),
      );
      _organizacionPorEspacio[espacio] = organizacion;
      final lista = sesion['abiertas'];
      final abiertas = [
        ...{...(lista is List ? lista : const []).where(sigueAqui)},
      ].cast<String>();
      if (espacio == _espacioActivo) {
        _idsAbiertas.addAll(abiertas);
        if (lista is List && lista.isEmpty && sesion['seleccionada'] == null) {
          _idSeleccionada = null;
        }
      } else if (abiertas.isNotEmpty || organizacion.personalizada) {
        final seleccionada = sesion['seleccionada'];
        _sesionesEspacios[espacio] = (
          abiertas: abiertas,
          seleccionada: sigueAqui(seleccionada) ? seleccionada as String : null,
        );
      }
    }
    final elegida = _idSeleccionada;
    if (elegida != null && !_idsAbiertas.contains(elegida)) {
      _idsAbiertas.add(elegida);
    }
    // Quien organizó sus pestañas antes de que fueran un plugin lo encuentra
    // activado.
    final clave = RegistroPlugins.pestanas.clavePreferencia;
    if (!_preferencias.containsKey(clave) &&
        _organizacionPorEspacio.values.any((o) => o.personalizada)) {
      _preferencias[clave] = true;
    }
  }

  Future<void> inicializar() async {
    if (await _leerBoveda()) {
      _revision++;
      await guardarPendientes();
    }
    _notificar();
  }

  /// Lee la bóveda guardada y la pone en memoria. Devuelve si no había
  /// ninguna y hay que guardar la de bienvenida.
  Future<bool> _leerBoveda() async {
    errorLectura = null;
    _notificar();
    var sinAlmacenar = false;
    try {
      final almacenada = await repositorio.cargar();
      final boveda = almacenada ?? bovedaBienvenida();
      _adjuntos
        ..clear()
        ..addEntries(boveda.adjuntos.map((a) => MapEntry(a.id, a)));
      _historial
        ..clear()
        ..addAll(boveda.historial);
      _edicionesSeguidas.clear();
      _purgadas
        ..clear()
        ..addAll(boveda.purgadas);
      _notas
        ..clear()
        ..addAll(boveda.notas);
      _aplicarEspacios(boveda.carpetas, boveda.espacios);
      _noDisponibles = boveda.espaciosNoDisponibles;
      archivosIgnorados = List.unmodifiable(boveda.archivosIgnorados);
      adjuntosAusentes = List.unmodifiable(boveda.adjuntosAusentes);
      _sesionesEspacios.clear();
      _tareas
        ..clear()
        ..addAll(boveda.tareas);
      _eventos
        ..clear()
        ..addAll(boveda.eventos);
      _proyectos
        ..clear()
        ..addAll(boveda.proyectos);
      _hitos
        ..clear()
        ..addAll(boveda.hitos);
      _planEliminado
        ..clear()
        ..addAll(boveda.planEliminado);
      _recordarPlan();
      _preferencias
        ..clear()
        ..addAll(boveda.preferencias);
      modoOscuro = boveda.modoOscuro;
      final activo = _preferencias['espacio_activo'];
      _espacioActivo =
          _nombresEspacios.containsKey(activo) && espacioDisponible(activo)
          ? activo as String
          : Espacio.idPrincipal;
      final recordada = notaPorId(boveda.idSeleccionada);
      _idSeleccionada = recordada?.espacio == _espacioActivo
          ? recordada!.id
          : notasActivas.firstOrNull?.id;
      _idsAbiertas.clear();
      _restaurarPestanas();
      cargada = true;
      _escucharDisco();
      sinAlmacenar = almacenada == null;
    } catch (error) {
      errorLectura = error.toString();
    }
    return sinAlmacenar;
  }

  void cambiarBusqueda(String value) {
    busqueda = value;
    limpiarSeleccion();
  }

  void cambiarFiltro(
    FiltroNotas value, {
    String? enCarpeta,
    String? conEtiqueta,
  }) {
    filtro = value;
    carpeta = enCarpeta;
    tag = conEtiqueta;
    mapaVisible = false;
    limpiarSeleccion();
  }

  void mostrarMapa(bool value) {
    mapaVisible = value;
    mapaAlrededor = null;
    _notificar();
  }

  /// Con él, el mapa enseña solo esa nota y sus conexiones directas.
  String? mapaAlrededor;

  void mostrarMapaAlrededor(String id) {
    final nota = notaPorId(id);
    if (nota == null || nota.eliminada) return;
    if (nota.espacio != _espacioActivo) _abrirEspacio(nota.espacio);
    mapaVisible = true;
    mapaAlrededor = id;
    _notificar();
  }

  void cambiarModoEditor(ModoEditor mode) {
    modoEditor = mode;
    _notificar();
  }

  /// Pasa a la apariencia contraria a la que se ve. [oscuroAhora] es la que
  /// se ve: con «Sistema» puede no coincidir con [modoOscuro].
  void alternarTema({bool? oscuroAhora}) {
    modoOscuro = !(oscuroAhora ?? modoOscuro);
    _preferencias['apariencia'] = modoOscuro ? 'oscuro' : 'claro';
    _cambio();
  }

  void seleccionarNota(String id) {
    final nota = notaPorId(id);
    if (nota == null) return;
    if (nota.espacio != _espacioActivo) _abrirEspacio(nota.espacio);
    // Abierta desde una pestaña, un enlace o la búsqueda, el árbol la muestra.
    if (listadoEnArbol && nota.carpeta.isNotEmpty) _desplegar(nota.carpeta);
    _idSeleccionada = id;
    if (!_idsAbiertas.contains(id)) _idsAbiertas.add(id);
    mapaVisible = false;
    _cambio();
  }

  /// Lleva una pestaña a otra posición de la fila. Las posiciones son las de
  /// [notasAbiertas].
  void moverPestana(int desde, int hasta) {
    final abiertas = notasAbiertas.map((nota) => nota.id).toList();
    if (desde < 0 || desde >= abiertas.length) return;
    final destino = hasta.clamp(0, abiertas.length - 1);
    if (destino == desde) return;
    final grupoDestino = grupoDePestana(abiertas[destino]);
    final fijada = pestanaFijada(abiertas[destino]);
    final movida = abiertas.removeAt(desde);
    // Sin el plugin solo cambia el orden: el grupo se conserva.
    if (pestanasAvanzadas) {
      if (grupoDestino == null) {
        _organizacion.asignaciones.remove(movida);
      } else {
        _organizacion.asignaciones[movida] = grupoDestino.id;
      }
      if (fijada) {
        _organizacion.fijadas.add(movida);
      } else {
        _organizacion.fijadas.remove(movida);
      }
    }
    abiertas.insert(destino, movida);
    _idsAbiertas
      ..clear()
      ..addAll(abiertas);
    _cambio();
  }

  void cerrarPestana(String id) {
    _quitarPestanas([id], notasAbiertas.map((nota) => nota.id).toList());
    _cambio();
  }

  void _recordarCerradas(Iterable<String> ids) {
    _idsCerradas
      ..removeWhere(ids.contains)
      ..addAll(ids);
    if (_idsCerradas.length > 50) {
      _idsCerradas.removeRange(0, _idsCerradas.length - 50);
    }
    _sitiosCerradas.removeWhere((id, _) => !_idsCerradas.contains(id));
  }

  /// Grupo y fijación de las pestañas cerradas, para que al reabrirlas
  /// vuelvan a su sitio.
  final _sitiosCerradas = <String, ({String? grupo, bool fijada})>{};

  /// Una pestaña cerrada se puede reabrir si su nota sigue en este espacio,
  /// fuera de la papelera, y no está ya abierta.
  bool _reabrible(String id) {
    final nota = notaPorId(id);
    return nota != null &&
        !nota.eliminada &&
        nota.espacio == _espacioActivo &&
        !_idsAbiertas.contains(id);
  }

  bool get hayPestanaCerrada => _idsCerradas.any(_reabrible);

  /// Vuelve a abrir la última pestaña cerrada de este espacio. Las de otros
  /// espacios esperan a que se vuelva a ellos.
  void reabrirPestana() {
    final indice = _idsCerradas.lastIndexWhere(_reabrible);
    if (indice < 0) return;
    final id = _idsCerradas.removeAt(indice);
    final sitio = _sitiosCerradas.remove(id);
    if (sitio?.fijada ?? false) {
      _organizacion.fijadas.add(id);
    } else if (_organizacion.grupos.containsKey(sitio?.grupo)) {
      _organizacion.asignaciones[id] = sitio!.grupo!;
    }
    seleccionarNota(id);
  }

  /// Deja abierta solo la pestaña [id], y las fijadas, y la pone a la vista.
  void cerrarOtrasPestanas(String id) {
    if (!_idsAbiertas.contains(id)) return;
    final fila = notasAbiertas.map((nota) => nota.id).toList();
    final otras = [
      for (final abierta in fila)
        if (abierta != id && !pestanaFijada(abierta)) abierta,
    ];
    if (otras.isEmpty) return;
    _quitarPestanas(otras, fila);
    _idSeleccionada = id;
    _cambio();
  }

  /// Cierra las pestañas que quedan a la derecha de [id].
  void cerrarPestanasALaDerecha(String id) {
    final abiertas = notasAbiertas.map((nota) => nota.id).toList();
    final indice = abiertas.indexOf(id);
    if (indice < 0 || indice == abiertas.length - 1) return;
    final cerradas = abiertas
        .sublist(indice + 1)
        .where((abierta) => !pestanaFijada(abierta))
        .toList();
    if (cerradas.isEmpty) return;
    final veia = cerradas.contains(_idSeleccionada);
    _quitarPestanas(cerradas, abiertas);
    if (veia) _idSeleccionada = id;
    _cambio();
  }

  /// Las notas que llegan juntas a otro espacio siguen enlazándose entre sí
  /// aunque alguna cambie de título al llegar. [renombradas] va del título
  /// anterior al nuevo.
  void _seguirEnlaces(Set<String> movidas, Map<String, String> renombradas) {
    if (renombradas.isEmpty) return;
    for (var i = 0; i < _notas.length; i++) {
      final nota = _notas[i];
      if (!movidas.contains(nota.id)) continue;
      final contenido = SintaxisEnlaceInterno.renombrarDestinos(
        nota.contenido,
        renombradas,
      );
      if (contenido == nota.contenido) continue;
      _anotarVersion(nota, contenido);
      _notas[i] = nota.copiar(contenido: contenido);
    }
  }

  /// Los corchetes, la barra y los saltos de línea romperían `[[enlaces]]`.
  static String sanearTitulo(String candidato) {
    final saneado = candidato
        .replaceAll('[', '(')
        .replaceAll(']', ')')
        .replaceAll('|', '-')
        .replaceAll(RegExp(r'[\r\n]+'), ' ');
    return saneado.trim().isEmpty ? t('Sin título') : saneado.trim();
  }

  /// [ocupados], en minúsculas, son títulos de notas que aún no están en la
  /// bóveda pero van a entrar con esta.
  String _tituloUnico(
    String candidato, {
    String? espacio,
    Set<String> ocupados = const {},
  }) {
    final base = sanearTitulo(candidato);
    var titulo = base;
    var sufijo = 2;
    while (notaPorTitulo(titulo, espacio: espacio) != null ||
        ocupados.contains(titulo.toLowerCase())) {
      titulo = '$base (${sufijo++})';
    }
    return titulo;
  }

  /// Texto con el que nace una nota nueva, si no trae otro.
  String get plantillaNota => _preferencias['nota_plantilla'] as String? ?? '';

  /// Con [conPlantilla] y sin [contenido], empieza por [plantillaNota].
  Nota crearNota({
    String? titulo,
    String contenido = '',
    String? enCarpeta,
    bool conPlantilla = false,
  }) {
    final ahora = _reloj();
    // Sin título, el de vacío en el idioma de la aplicación.
    final unico = _tituloUnico(titulo ?? '');
    final nota = Nota(
      id: const Uuid().v4(),
      titulo: unico,
      contenido: conPlantilla && contenido.isEmpty
          ? rellenar(plantillaNota, ahora, titulo: unico)
          : contenido,
      carpeta: enCarpeta ?? carpeta ?? '',
      espacio: _espacioActivo,
      creadaEl: ahora,
      modificadaEl: ahora,
    );
    _notas.add(nota);
    _idSeleccionada = nota.id;
    _idsAbiertas.add(nota.id);
    filtro = FiltroNotas.todas;
    carpeta = null;
    tag = null;
    busqueda = '';
    mapaVisible = false;
    modoEditor = ModoEditor.editar;
    _idsMarcadas.clear();
    _idAnclaSeleccion = null;
    _cambio();
    return nota;
  }

  /// Notas del espacio activo que sirven de plantilla, por orden alfabético.
  List<Nota> get plantillas =>
      notasActivas.where((nota) => nota.plantilla).toList()..sort(
        (a, b) => a.titulo.toLowerCase().compareTo(b.titulo.toLowerCase()),
      );

  void marcarPlantilla(String id, bool plantilla) {
    final nota = notaPorId(id);
    if (nota == null || nota.eliminada || nota.plantilla == plantilla) return;
    _reemplazar(nota.copiar(plantilla: plantilla, modificadaEl: _reloj()));
    _cambio();
  }

  /// Crea una nota con lo que tiene la plantilla [id]. El título también
  /// puede llevar `{{fecha}}` y `{{hora}}`.
  Nota? crearNotaDePlantilla(String id, {String? enCarpeta}) {
    final plantilla = notaPorId(id);
    if (plantilla == null || plantilla.eliminada) return null;
    final ahora = _reloj();
    final titulo = _tituloUnico(rellenar(plantilla.titulo, ahora));
    return crearNota(
      titulo: titulo,
      contenido: rellenar(plantilla.contenido, ahora, titulo: titulo),
      enCarpeta: enCarpeta,
    );
  }

  /// Carpeta de las notas diarias; vacía si van sueltas.
  String get carpetaDiario => RutaCarpeta.normalizar(
    _preferencias['diario_carpeta'] as String? ?? 'Diario',
  );

  /// Texto con el que nace cada nota diaria.
  String get plantillaDiario =>
      _preferencias['diario_plantilla'] as String? ?? '';

  bool esNotaDeHoy(Nota nota) =>
      notaPorTitulo(rellenar('{{fecha}}', _reloj()))?.id == nota.id;

  /// Abre la nota de hoy, que se titula con la fecha. Si no existe, la crea
  /// en la carpeta del diario con su plantilla. Se abre para apuntar algo,
  /// así que nunca queda en lectura.
  Nota abrirNotaDiaria() {
    final hoy = _reloj();
    final titulo = rellenar('{{fecha}}', hoy);
    final existente = notaPorTitulo(titulo);
    if (existente != null) {
      if (existente.carpeta.isNotEmpty) desplegarCarpeta(existente.carpeta);
      if (modoEditor == ModoEditor.leer) modoEditor = ModoEditor.editar;
      seleccionarNota(existente.id);
      return existente;
    }
    // Se reutiliza la carpeta que ya exista, aunque cambien las mayúsculas.
    final pedida = carpetaDiario;
    final carpeta = carpetas.firstWhere(
      (c) => c.toLowerCase() == pedida.toLowerCase(),
      orElse: () => pedida,
    );
    if (carpeta.isNotEmpty) {
      if (!_carpetas.contains(carpeta)) _carpetas.add(carpeta);
      desplegarCarpeta(carpeta);
    }
    return crearNota(
      titulo: titulo,
      contenido: rellenar(plantillaDiario, hoy, titulo: titulo),
      enCarpeta: carpeta,
    );
  }

  /// Módulos de los plugins importados que están activos.
  List<ModuloInstalado> get modulosImportados =>
      PluginsInstalados.modulos(_preferencias);

  /// Notas del espacio activo que reúne un módulo, las últimas tocadas antes.
  List<Nota> notasDeModulo(ModuloPlugin modulo) =>
      notasActivas.where(modulo.reune).toList()
        ..sort((a, b) => b.modificadaEl.compareTo(a.modificadaEl));

  /// Crea una nota de un módulo importado: en su carpeta y con su plantilla.
  /// Si el módulo solo reúne una etiqueta y la plantilla no la lleva, se
  /// añade, o la nota recién creada no aparecería en él.
  Nota crearNotaDeModulo(ModuloInstalado instalado, String titulo) {
    final modulo = instalado.modulo;
    final ahora = _reloj();
    final unico = _tituloUnico(titulo);
    var contenido = rellenar(instalado.plantilla, ahora, titulo: unico);
    // Se reutiliza la carpeta que ya exista, aunque cambien las mayúsculas.
    var carpeta = '';
    if (modulo.carpeta.isNotEmpty) {
      for (final parte in RutaCarpeta.partes(modulo.carpeta)) {
        final pedida = RutaCarpeta.unir(carpeta, parte);
        carpeta = carpetas.firstWhere(
          (c) => c.toLowerCase() == pedida.toLowerCase(),
          orElse: () => pedida,
        );
      }
      if (!_carpetas.contains(carpeta)) _carpetas.add(carpeta);
      desplegarCarpeta(carpeta);
    } else if (!modulo.reune(
      Nota(
        id: '',
        titulo: unico,
        contenido: contenido,
        creadaEl: ahora,
        modificadaEl: ahora,
      ),
    )) {
      final etiqueta = '#${modulo.etiqueta}';
      contenido = contenido.trim().isEmpty
          ? '$etiqueta\n\n'
          : '${contenido.trimRight()}\n\n$etiqueta\n';
    }
    return crearNota(titulo: unico, contenido: contenido, enCarpeta: carpeta);
  }

  /// Abre la nota de un enlace, o la crea si no existe. Devuelve dónde
  /// empieza la sección enlazada, si la hay y se encuentra, para llevar allí.
  int? abrirEnlaceInterno(String destino, {Nota? origen}) {
    final resuelto = resolverEnlace(destino, origen: origen);
    if (resuelto == null) {
      final titulo = DestinoEnlace.tituloNuevo(destino);
      if (titulo.isNotEmpty) crearNota(titulo: titulo, conPlantilla: true);
      return null;
    }
    if (resuelto.nota.id != notaSeleccionada?.id) {
      seleccionarNota(resuelto.nota.id);
    }
    final seccion = resuelto.seccion;
    return seccion == null
        ? null
        : DestinoEnlace.encabezado(resuelto.nota, seccion)?.offset;
  }

  List<Nota> duplicarNotas(Iterable<String> ids) {
    final seleccion = ids.toSet();
    final originales = notasActivas
        .where((nota) => seleccion.contains(nota.id))
        .toList();
    final nuevas = <Nota>[];
    final ahora = _reloj();
    for (final original in originales) {
      final copia = Nota(
        id: const Uuid().v4(),
        titulo: _tituloUnico(original.titulo),
        contenido: original.contenido,
        carpeta: original.carpeta,
        espacio: original.espacio,
        favorita: original.favorita,
        creadaEl: ahora,
        modificadaEl: ahora,
      );
      _notas.add(copia);
      nuevas.add(copia);
    }
    if (nuevas.isEmpty) return nuevas;
    filtro = FiltroNotas.todas;
    carpeta = null;
    tag = null;
    busqueda = '';
    mapaVisible = false;
    _idsMarcadas.clear();
    if (nuevas.length > 1) _idsMarcadas.addAll(nuevas.map((nota) => nota.id));
    _idAnclaSeleccion = nuevas.first.id;
    _idSeleccionada = nuevas.first.id;
    _idsAbiertas.add(nuevas.first.id);
    modoEditor = ModoEditor.editar;
    _cambio();
    return nuevas;
  }

  /// Todas de una vez: un solo guardado y una sola pestaña, la primera.
  void anadirNotasEjemplo() {
    final ejemplos = bovedaBienvenida().notas;
    if (ejemplos.isEmpty) return;
    final ocupados = <String>{};
    final titulos = <String, String>{};
    for (final ejemplo in ejemplos) {
      final titulo = _tituloUnico(ejemplo.titulo, ocupados: ocupados);
      ocupados.add(titulo.toLowerCase());
      titulos[ejemplo.titulo] = titulo;
    }
    final renombrados = {
      for (final MapEntry(:key, :value) in titulos.entries)
        if (key != value) key: value,
    };
    final ahora = _reloj();
    final nuevas = [
      for (final ejemplo in ejemplos)
        Nota(
          id: const Uuid().v4(),
          titulo: titulos[ejemplo.titulo]!,
          contenido: SintaxisEnlaceInterno.renombrarDestinos(
            ejemplo.contenido,
            renombrados,
          ),
          carpeta: ejemplo.carpeta,
          espacio: _espacioActivo,
          creadaEl: ahora,
          modificadaEl: ahora,
        ),
    ];
    _notas.addAll(nuevas);
    _idSeleccionada = nuevas.first.id;
    if (!_idsAbiertas.contains(nuevas.first.id)) {
      _idsAbiertas.add(nuevas.first.id);
    }
    filtro = FiltroNotas.todas;
    carpeta = null;
    tag = null;
    busqueda = '';
    mapaVisible = false;
    modoEditor = ModoEditor.leer;
    _idsMarcadas.clear();
    _idAnclaSeleccion = null;
    _cambio();
  }

  // --- Importación en lote ---

  /// Dónde va lo importado: [dentroDe] si existe o, si no se indica, la
  /// carpeta por la que se está filtrando. Así todo el lote va al mismo sitio.
  String _destinoImportacion(String? dentroDe) {
    final pedida = RutaCarpeta.normalizar(dentroDe ?? carpeta ?? '');
    return carpetas.contains(pedida) ? pedida : '';
  }

  /// Qué haría [importarNotasEnLote] con [lote], sin cambiar nada.
  PlanImportacion planificarImportacion(
    LoteImportacion lote, {
    String? dentroDe,
    bool omitirRepetidas = true,
  }) => importacion.planificarImportacion(
    lote,
    destino: _destinoImportacion(dentroDe),
    notasActuales: notasActivas,
    carpetasActuales: carpetas,
    sanear: sanearTitulo,
    tituloUnico: (candidato, ocupados) =>
        _tituloUnico(candidato, ocupados: ocupados),
    omitirRepetidas: omitirRepetidas,
  );

  /// Crea de una vez todas las notas nuevas de [lote], con sus carpetas y sus
  /// imágenes: o entra todo o no entra nada, y se guarda una sola vez. Lo que
  /// ya estaba importado no se repite.
  ///
  /// Se abre una sola pestaña, la de la primera nota nueva, y las demás
  /// quedan marcadas en el listado: así se ve enseguida qué ha entrado sin
  /// llenar la fila de pestañas. El modo del editor no cambia.
  PlanImportacion importarNotasEnLote(
    LoteImportacion lote, {
    String? dentroDe,
    bool omitirRepetidas = true,
  }) {
    final plan = planificarImportacion(
      lote,
      dentroDe: dentroDe,
      omitirRepetidas: omitirRepetidas,
    );
    final planeadas = plan.nuevas;
    if (planeadas.isEmpty) return plan;
    // Se comprueba antes de tocar nada.
    validarTamanoAdjuntos(
      {
        ..._adjuntos,
        for (final adjunto in plan.adjuntos) adjunto.id: adjunto,
      }.values,
    );
    final ahora = _reloj();
    final nuevas = [
      for (final planeada in planeadas)
        Nota(
          id: const Uuid().v4(),
          titulo: planeada.titulo,
          contenido: planeada.contenido,
          carpeta: planeada.carpeta,
          espacio: _espacioActivo,
          creadaEl: ahora,
          modificadaEl: ahora,
        ),
    ];
    for (final adjunto in plan.adjuntos) {
      _adjuntos[adjunto.id] = adjunto;
    }
    _notas.addAll(nuevas);
    for (final carpeta in plan.carpetas) {
      if (!_carpetas.contains(carpeta)) _carpetas.add(carpeta);
    }
    // Se ve lo importado: su carpeta, y las que la contienen, desplegadas.
    final destino = {...RutaCarpeta.antecesoras(plan.destino), plan.destino};
    _preferencias[_clavePlegadas] =
        carpetasPlegadas.where((c) => !destino.contains(c)).toList()..sort();
    filtro = FiltroNotas.todas;
    tag = null;
    busqueda = '';
    mapaVisible = false;
    if (carpeta != null && !RutaCarpeta.contiene(carpeta!, plan.destino)) {
      carpeta = null;
    }
    _idsMarcadas.clear();
    if (nuevas.length > 1) _idsMarcadas.addAll(nuevas.map((nota) => nota.id));
    _idAnclaSeleccion = nuevas.first.id;
    _idSeleccionada = nuevas.first.id;
    _idsAbiertas.add(nuevas.first.id);
    _cambio();
    return plan;
  }

  void actualizarContenido(String id, String contenido) {
    final nota = notaPorId(id);
    if (nota == null || nota.eliminada || nota.contenido == contenido) return;
    _anotarVersion(nota, contenido);
    _reemplazar(nota.copiar(contenido: contenido, modificadaEl: _reloj()));
    _soloContenido = true;
    try {
      _cambio();
    } finally {
      _soloContenido = false;
    }
  }

  /// Añade [texto] al final de una nota, separado de lo que ya tiene.
  void anadirAlFinal(String id, String texto) {
    final nota = notaPorId(id);
    if (nota == null || texto.trim().isEmpty) return;
    final anterior = nota.contenido.trimRight();
    actualizarContenido(
      id,
      anterior.isEmpty ? '$texto\n' : '$anterior\n\n$texto\n',
    );
  }

  /// Los títulos son únicos para que los enlaces internos se resuelvan sin ambigüedad.
  String? renombrarNota(String id, String titulo) {
    final nota = notaPorId(id);
    final recortado = titulo.trim();
    if (nota == null) return 'No se ha encontrado la nota.';
    if (recortado.isEmpty) return 'Escribe un título.';
    if (recortado.contains(RegExp(r'[\[\]|\n\r]'))) {
      return 'El título no puede contener corchetes, | ni saltos de línea.';
    }
    final existente = notaPorTitulo(recortado, espacio: nota.espacio);
    if (existente != null && existente.id != id) {
      return 'Ya existe una nota con ese título.';
    }
    // Sin cambios no hay nada que guardar ni que sincronizar.
    if (recortado == nota.titulo) return null;
    final ahora = _reloj();
    _reemplazar(nota.copiar(titulo: recortado, modificadaEl: ahora));
    _seguirTitulos(nota.espacio, {nota.titulo: recortado}, ahora);
    _cambio();
    return null;
  }

  /// Lleva a los títulos nuevos los enlaces de las notas de [espacio] que
  /// nombran los anteriores, para que sigan abriendo la misma nota. [cambios]
  /// va del título anterior al nuevo. Es el mismo recorrido al renombrar aquí
  /// y cuando el título llega cambiado de otra aplicación.
  ///
  /// El texto de las [recienLeidas] lo acaba de escribir otro programa, que
  /// puede nombrar ya a otra nota con un título anterior: en ellas solo se
  /// cambian los títulos que han quedado libres.
  void _seguirTitulos(
    String espacio,
    Map<String, String> cambios,
    DateTime ahora, {
    Set<String> recienLeidas = const {},
  }) {
    if (cambios.isEmpty) return;
    final titulos = {
      for (final nota in _notas)
        if (!nota.eliminada && nota.espacio == espacio)
          nota.titulo.toLowerCase(),
    };
    bool existe(String titulo) => titulos.contains(titulo.toLowerCase());
    final libres = {
      for (final MapEntry(key: anterior, value: nuevo) in cambios.entries)
        if (!existe(anterior)) anterior: nuevo,
    };
    for (var i = 0; i < _notas.length; i++) {
      final actual = _notas[i];
      if (actual.espacio != espacio) continue;
      final contenido = SintaxisEnlaceInterno.renombrarDestinos(
        actual.contenido,
        recienLeidas.contains(actual.id) ? libres : cambios,
        // Con una nota «Plan#Hoy», `[[Plan#Hoy]]` es suyo y no de «Plan».
        existe: existe,
      );
      if (contenido == actual.contenido) continue;
      _anotarVersion(actual, contenido);
      _notas[i] = actual.copiar(contenido: contenido, modificadaEl: ahora);
    }
  }

  /// Cambia el nombre de una etiqueta en todas las notas del espacio, también
  /// el de las que tenga dentro: al llamar «casa» a «obra», `#obra/planos`
  /// pasa a `#casa/planos`. Si el nombre ya existe, las dos se juntan.
  /// Devuelve por qué no se puede, o nulo.
  String? renombrarEtiqueta(String vieja, String nueva) {
    final limpia = nueva.trim().replaceFirst(RegExp('^#+'), '');
    if (limpia.isEmpty) return 'Escribe un nombre para la etiqueta.';
    if (!EtiquetasNota.esValida(limpia)) {
      return 'Una etiqueta solo lleva letras, números, guiones y barras.';
    }
    if (limpia == vieja) return null;
    final ahora = _reloj();
    for (var i = 0; i < _notas.length; i++) {
      final nota = _notas[i];
      if (nota.espacio != _espacioActivo) continue;
      final contenido = EtiquetasNota.renombrar(nota.contenido, vieja, limpia);
      if (contenido == nota.contenido) continue;
      _anotarVersion(nota, contenido, siempre: true);
      _notas[i] = nota.copiar(contenido: contenido, modificadaEl: ahora);
    }
    if (tag case final vista?) {
      tag = EtiquetasNota.mover(vista, vieja, limpia);
    }
    _seguirEtiqueta(vieja, limpia);
    _cambio();
    return null;
  }

  /// Une varias notas en [destino], que conserva su título: el texto de las
  /// demás se añade al final, cada uno bajo el suyo, y ellas van a la
  /// papelera. Los enlaces que las nombraban llevan a su apartado.
  void fusionarNotas(Iterable<String> ids, String destino) {
    final principal = notaPorId(destino);
    if (principal == null || principal.eliminada) return;
    final otras = [
      for (final id in ids.toSet())
        if (notaPorId(id) case final nota?
            when id != destino &&
                !nota.eliminada &&
                nota.espacio == principal.espacio)
          nota,
    ];
    if (otras.isEmpty) return;
    final titulos = {
      for (final nota in _notas)
        if (!nota.eliminada && nota.espacio == principal.espacio)
          nota.titulo.toLowerCase(),
    };
    final unidas = {for (final nota in otras) nota.titulo.toLowerCase()};
    bool antes(String titulo) => titulos.contains(titulo.toLowerCase());
    bool despues(String titulo) =>
        antes(titulo) && !unidas.contains(titulo.toLowerCase());

    /// [texto] con los enlaces a las unidas llevados a su apartado. Dentro
    /// de la propia nota basta con el apartado.
    String seguir(String texto, {required bool dentro}) {
      final nombre = dentro ? '' : principal.titulo;
      var resultado = texto;
      for (final enlace in SintaxisEnlaceInterno.escritos(
        texto,
      ).toList().reversed) {
        final partes = enlace.texto
            .substring(2, enlace.texto.length - 2)
            .split('|');
        final lectura = DestinoEnlace.lectura(partes.first, antes);
        if (lectura == null || !unidas.contains(lectura.nota.toLowerCase())) {
          continue;
        }
        final nuevo = '$nombre#${lectura.seccion ?? lectura.nota}';
        final queda = DestinoEnlace.lectura(nuevo, despues);
        if (queda == null || queda.nota.toLowerCase() != nombre.toLowerCase()) {
          continue;
        }
        // Lo que se leía sigue igual.
        final alias = partes.length > 1
            ? '|${partes.sublist(1).join('|')}'
            : enlace.incrustada
            ? ''
            : '|${partes.first.trim()}';
        resultado = resultado.replaceRange(
          enlace.inicio,
          enlace.inicio + enlace.texto.length,
          '[[$nuevo$alias]]',
        );
      }
      return resultado;
    }

    final ahora = _reloj();
    final apartados = {for (final nota in otras) nota.id};
    for (var i = 0; i < _notas.length; i++) {
      final nota = _notas[i];
      if (nota.espacio != principal.espacio || apartados.contains(nota.id)) {
        continue;
      }
      final esta = nota.id == destino;
      var contenido = seguir(nota.contenido, dentro: esta);
      if (esta) {
        contenido = [
          if (contenido.trim().isNotEmpty) contenido.trimRight(),
          for (final otra in otras)
            [
              '# ${otra.titulo}',
              if (otra.contenido.trim().isNotEmpty)
                seguir(otra.contenido, dentro: true).trim(),
            ].join('\n\n'),
        ].join('\n\n');
        contenido = '$contenido\n';
      }
      if (contenido == nota.contenido) continue;
      _anotarVersion(nota, contenido, siempre: esta);
      _notas[i] = nota.copiar(contenido: contenido, modificadaEl: ahora);
    }
    enviarNotasPapelera(apartados);
    seleccionarNota(destino);
  }

  bool _existeCarpeta(String ruta, {String? salvo}) => carpetas.any(
    (actual) => actual != salvo && actual.toLowerCase() == ruta.toLowerCase(),
  );

  /// El nombre puede ser una ruta: «Trabajo/Clientes» crea las dos carpetas.
  String? anadirCarpeta(String value, {String dentroDe = ''}) {
    final name = RutaCarpeta.normalizar(value);
    if (name.isEmpty) return 'Escribe un nombre para la carpeta.';
    var ruta = dentroDe;
    final nuevas = <String>[];
    for (final parte in RutaCarpeta.partes(name)) {
      ruta = RutaCarpeta.unir(ruta, parte);
      // Se reutiliza la que ya existe, aunque cambien las mayúsculas.
      final existente = carpetas
          .where((c) => c.toLowerCase() == ruta.toLowerCase())
          .firstOrNull;
      if (existente == null) {
        nuevas.add(ruta);
      } else {
        ruta = existente;
      }
    }
    if (nuevas.isEmpty) return 'Esa carpeta ya existe.';
    _carpetas.addAll(nuevas);
    for (final nueva in nuevas) {
      for (final antecesora in RutaCarpeta.antecesoras(nueva)) {
        desplegarCarpeta(antecesora);
      }
    }
    // En el árbol la carpeta nueva ya se ve; filtrar por ella lo ocultaría.
    cambiarFiltro(FiltroNotas.todas, enCarpeta: listadoEnArbol ? null : ruta);
    _cambio();
    return null;
  }

  void moverNota(String id, String destino) {
    moverNotas([id], destino);
  }

  void moverNotas(Iterable<String> ids, String destino) {
    final seleccion = ids.toSet();
    final ahora = _reloj();
    for (var i = 0; i < _notas.length; i++) {
      if (seleccion.contains(_notas[i].id) && !_notas[i].eliminada) {
        _notas[i] = _notas[i].copiar(carpeta: destino, modificadaEl: ahora);
      }
    }
    _cambio();
  }

  /// Cambia el nombre; la carpeta sigue dentro de la misma.
  String? renombrarCarpeta(String origen, String nombre) {
    final nuevo = nombre.trim();
    if (!carpetas.contains(origen)) return 'No se ha encontrado la carpeta.';
    if (nuevo.isEmpty) return 'Escribe un nombre para la carpeta.';
    if (nuevo.contains(RutaCarpeta.separador)) {
      return 'El nombre no puede contener «/».';
    }
    final destino = RutaCarpeta.unir(RutaCarpeta.padre(origen), nuevo);
    if (_existeCarpeta(destino, salvo: origen)) return 'Esa carpeta ya existe.';
    if (origen == destino) return null;
    _recolocarCarpeta(origen, destino);
    return null;
  }

  /// Lleva una carpeta, con todo su contenido, dentro de otra o a la raíz.
  String? moverCarpeta(String origen, String destino) {
    if (!carpetas.contains(origen) ||
        (destino.isNotEmpty && !carpetas.contains(destino))) {
      return 'No se ha encontrado la carpeta.';
    }
    if (RutaCarpeta.contiene(origen, destino)) {
      return 'Una carpeta no se puede mover dentro de sí misma.';
    }
    if (!RutaCarpeta.esRuta(origen) ||
        (destino.isNotEmpty && !RutaCarpeta.esRuta(destino))) {
      return 'El nombre no puede contener «/».';
    }
    final ruta = RutaCarpeta.unir(destino, RutaCarpeta.nombre(origen));
    if (ruta == origen) return null;
    if (_existeCarpeta(ruta)) return 'Esa carpeta ya existe.';
    _recolocarCarpeta(origen, ruta);
    if (destino.isNotEmpty) desplegarCarpeta(destino);
    return null;
  }

  /// Elimina la agrupación y conserva todo lo demás: sus notas, incluidas las
  /// eliminadas, y sus subcarpetas pasan a la carpeta que la contenía.
  void eliminarCarpeta(String nombre) {
    if (!carpetas.contains(nombre)) return;
    _recolocarCarpeta(nombre, RutaCarpeta.padre(nombre));
  }

  /// Cambia el principio de la ruta en carpetas, notas, plegadas y filtro.
  void _recolocarCarpeta(String origen, String destino) {
    String mover(String ruta) => !RutaCarpeta.contiene(origen, ruta)
        ? ruta
        : ruta == origen
        ? destino
        : RutaCarpeta.unir(destino, ruta.substring(origen.length + 1));
    // Al mover lo último que contenía, la de fuera no debe desaparecer.
    final antecesoras = RutaCarpeta.antecesoras(origen);
    final nuevas = {
      ...antecesoras,
      for (final ruta in {..._carpetas, origen}) mover(ruta),
    }..remove('');
    final plegadas = carpetasPlegadas.map(mover).toSet()..remove('');
    _carpetas
      ..clear()
      ..addAll(nuevas);
    // Los colores siguen a su carpeta. La eliminada se lleva el suyo, y en
    // una que se reúne con otra manda el de la que ya estaba.
    if (_coloresCarpetas[_espacioActivo] case final colores?) {
      final eliminada = destino == RutaCarpeta.padre(origen);
      final antes = Map.of(colores);
      final movidas = antes.keys.where((r) => RutaCarpeta.contiene(origen, r));
      for (final ruta in movidas.toList()) {
        colores.remove(ruta);
      }
      for (final ruta in movidas.toList()) {
        if (eliminada && ruta == origen) continue;
        final nueva = mover(ruta);
        if (nueva.isNotEmpty) colores.putIfAbsent(nueva, () => antes[ruta]!);
      }
    }
    final ahora = _reloj();
    for (var i = 0; i < _notas.length; i++) {
      final nota = _notas[i];
      if (nota.espacio != _espacioActivo) continue;
      final ruta = mover(nota.carpeta);
      if (ruta != nota.carpeta) {
        _notas[i] = nota.copiar(carpeta: ruta, modificadaEl: ahora);
      }
    }
    // Al eliminar una carpeta plegada no se pliega la que la contenía.
    if (destino == RutaCarpeta.padre(origen) &&
        !carpetasPlegadas.contains(destino)) {
      plegadas.remove(destino);
    }
    _preferencias[_clavePlegadas] = plegadas.toList()..sort();
    if (carpeta != null) {
      final ruta = mover(carpeta!);
      carpeta = ruta.isEmpty ? null : ruta;
    }
    _recolocarBusquedas(origen, destino, mover);
    _cambio();
  }

  /// Notas activas de una carpeta y de sus subcarpetas.
  List<Nota> notasDeCarpeta(String carpeta) => notasActivas
      .where((nota) => RutaCarpeta.contiene(carpeta, nota.carpeta))
      .toList();

  void alternarFavorita(String id) {
    final nota = notaPorId(id);
    if (nota == null) return;
    marcarFavoritas([id], !nota.favorita);
  }

  void marcarFavoritas(Iterable<String> ids, bool favorita) {
    final seleccion = ids.toSet();
    final ahora = _reloj();
    for (var i = 0; i < _notas.length; i++) {
      if (seleccion.contains(_notas[i].id) && !_notas[i].eliminada) {
        _notas[i] = _notas[i].copiar(favorita: favorita, modificadaEl: ahora);
      }
    }
    _cambio();
  }

  void enviarPapelera(String id) {
    enviarNotasPapelera([id]);
  }

  void enviarNotasPapelera(Iterable<String> ids) {
    final seleccion = ids.toSet();
    final ahora = _reloj();
    for (var i = 0; i < _notas.length; i++) {
      if (seleccion.contains(_notas[i].id)) {
        _notas[i] = _notas[i].copiar(eliminada: true, modificadaEl: ahora);
      }
    }
    final fila = notasAbiertas.map((nota) => nota.id).toList();
    _quitarPestanas(seleccion, fila);
    // Lo que se va a la papelera se recupera desde ella, no con el atajo.
    _idsCerradas.removeWhere(seleccion.contains);
    _idsMarcadas.removeAll(seleccion);
    if (seleccion.contains(_idSeleccionada)) {
      _idSeleccionada = _idsAbiertas.lastOrNull;
    }
    _cambio();
  }

  final Map<String, DateTime> _purgadas = {};
  Map<String, DateTime> get purgadas => Map.unmodifiable(_purgadas);

  /// Solo desde la papelera. Se borran la nota y su historial; los adjuntos se
  /// conservan porque otras notas pueden usarlos.
  void eliminarDefinitivamente(Iterable<String> ids) {
    final seleccion = {
      for (final id in ids)
        if (notaPorId(id)?.eliminada ?? false) id,
    };
    if (seleccion.isEmpty) return;
    for (final id in seleccion) {
      _purgadas[id] = notaPorId(id)!.modificadaEl;
    }
    _notas.removeWhere((nota) => seleccion.contains(nota.id));
    _olvidar(seleccion);
    _cambio();
  }

  void _olvidar(Set<String> ids) {
    for (final organizacion in _organizacionPorEspacio.values) {
      organizacion.olvidar(ids);
    }
    _historial.removeWhere((id, _) => ids.contains(id));
    _edicionesSeguidas.removeWhere((id, _) => ids.contains(id));
    _idsAbiertas.removeWhere(ids.contains);
    _idsMarcadas.removeAll(ids);
    if (ids.contains(_idSeleccionada)) {
      _idSeleccionada = _idsAbiertas.lastOrNull;
    }
  }

  void restaurarNota(String id) {
    restaurarNotas([id]);
  }

  void restaurarNotas(Iterable<String> ids) {
    String? ultima;
    for (final id in ids.toSet()) {
      final nota = notaPorId(id);
      if (nota == null || !nota.eliminada) continue;
      _reemplazar(
        nota.copiar(
          titulo: _tituloUnico(nota.titulo, espacio: nota.espacio),
          eliminada: false,
          modificadaEl: _reloj(),
        ),
      );
      ultima = id;
    }
    if (ultima == null) return;
    cambiarFiltro(FiltroNotas.todas);
    seleccionarNota(ultima);
  }

  void _reemplazar(Nota nota) =>
      _notas[_notas.indexWhere((n) => n.id == nota.id)] = nota;

  void _cambio() {
    if (_idsMarcadas.isNotEmpty) {
      _idsMarcadas.retainAll(notasVisibles.map((nota) => nota.id));
    }
    _sellarPlan();
    _revision++;
    _notificar();
    // Las escrituras serializadas agrupan los cambios recibidos durante un guardado.
    unawaited(guardarPendientes());
  }

  // ---------------------------------------------------------------------
  // Cambios hechos fuera de Notekat.

  /// Lo último que ha llegado de otra aplicación y merece un aviso.
  final avisosDisco = ValueNotifier<ResultadoCambiosExternos?>(null);

  /// Notas que han ido a la papelera porque su archivo se borró fuera.
  final _borradasFuera = <String>{};

  /// Las notas cuyo archivo se ha borrado fuera de Notekat desde que se
  /// abrió y que siguen en la papelera sin que nadie lo haya dado por visto.
  List<Nota> get borradasFuera => [
    for (final id in _borradasFuera)
      if (notaPorId(id) case final nota? when nota.eliminada) nota,
  ];

  /// El aviso de los archivos borrados fuera ya se ha leído: las notas se
  /// quedan en la papelera.
  void darPorVistasBorradasFuera() {
    if (_borradasFuera.isEmpty) return;
    _borradasFuera.clear();
    _notificar();
  }

  StreamSubscription<void>? _escuchaDisco;
  Future<Object?>? _trayendo;

  void _escucharDisco() {
    unawaited(_escuchaDisco?.cancel());
    _escuchaDisco = null;
    if (!vigilarDisco || _cerrado) return;
    if (_repositorio case final BovedaEnDisco disco) {
      _escuchaDisco = disco.avisosDisco.listen(
        (_) => unawaited(traerCambiosExternos()),
      );
    }
  }

  /// Trae lo que otra aplicación ha cambiado en los archivos de las notas.
  /// Con [completo] repasa toda la bóveda, por ejemplo al volver a la
  /// ventana. Nada de lo escrito aquí se pierde: si una nota ha cambiado en
  /// los dos sitios a la vez, la versión de fuera llega como otra nota.
  Future<ResultadoCambiosExternos> traerCambiosExternos({
    bool completo = false,
  }) {
    final anterior = _trayendo ?? Future<Object?>.value();
    final este = anterior.then((_) => _traerCambios(completo));
    _trayendo = este;
    unawaited(
      este.whenComplete(() {
        if (identical(_trayendo, este)) _trayendo = null;
      }),
    );
    return este;
  }

  Future<ResultadoCambiosExternos> _traerCambios(bool completo) async {
    const nada = ResultadoCambiosExternos();
    final repositorio = _repositorio;
    if (repositorio is! BovedaEnDisco || !cargada || _cerrado) return nada;
    final disco = repositorio as BovedaEnDisco;
    // Con todo lo de aquí escrito, lo que difiera en disco viene de fuera. Si
    // al escribir se encuentra un archivo cambiado, no se pisa: llega aquí
    // como otra versión (ver [_vaciarGuardados]).
    if (!await _esperarLibre()) return nada;
    if (_cerrado || !identical(repositorio, _repositorio)) return nada;
    // Mientras se lee no se escribe: lo tecleado entretanto espera.
    final fin = Completer<void>();
    _turno = fin.future;
    final alLeer = {for (final nota in _notas) nota.id: nota};
    CambiosExternos cambios;
    try {
      cambios = await disco.leerCambiosExternos(completo: completo);
    } catch (_) {
      cambios = const CambiosExternos();
    } finally {
      _turno = null;
      fin.complete();
    }
    // También si se está cerrando: lo leído no volverá a avisarse, y si la
    // nota ha cambiado aquí entretanto hay que guardar las dos versiones.
    final resultado = cambios.vacios
        ? nada
        : _aplicarCambiosExternos(cambios, alLeer);
    await guardarPendientes();
    if (resultado.merecenAviso && !_cerrado) avisosDisco.value = resultado;
    return resultado;
  }

  /// Espera a que nadie esté usando el almacenamiento y a que lo pendiente
  /// esté escrito. Devuelve falso si el guardado falla.
  Future<bool> _esperarLibre() async {
    while (true) {
      // Se espera a la operación en curso, no a un futuro ya resuelto: así
      // el bucle cede el paso a lo que tiene que terminar.
      if (_turno case final turno?) {
        await turno;
      } else if (_guardadoEnCurso case final enCurso?) {
        await enCurso;
      } else if (cargada && _revision != _revisionGuardada) {
        await guardarPendientes();
        if (estadoGuardado == EstadoGuardado.error) return false;
      } else {
        return true;
      }
    }
  }

  ResultadoCambiosExternos _aplicarCambiosExternos(
    CambiosExternos cambios,
    Map<String, Nota> alLeer,
  ) {
    var actualizadas = 0;
    final copias = <String>[];
    final ahora = _reloj();
    // Los títulos que cambian fuera, por espacio, y las notas cuyo texto es
    // el que acaba de llegar: los enlaces se repasan al final, con todo leído.
    final renombradas = <String, Map<String, String>>{};
    final leidas = <String>{};
    for (final externa in cambios.modificadas) {
      final actual = notaPorId(externa.id);
      if (actual == null) {
        // Una nota que no estaba: de otra copia de la bóveda, por ejemplo.
        if (_purgadas.containsKey(externa.id)) continue;
        leidas.add(externa.id);
        final espacio = _nombresEspacios.containsKey(externa.espacio)
            ? externa.espacio
            : Espacio.idPrincipal;
        _notas.add(
          externa.copiar(
            espacio: espacio,
            titulo: _tituloUnico(externa.titulo, espacio: espacio),
            carpeta: _carpetasEspacios[espacio]!.contains(externa.carpeta)
                ? externa.carpeta
                : '',
          ),
        );
        actualizadas++;
        continue;
      }
      final titulo = _tituloExterno(actual, externa.titulo);
      final restaurar = actual.eliminada && !externa.eliminada;
      if (actual.contenido == externa.contenido &&
          titulo == actual.titulo &&
          !restaurar) {
        continue;
      }
      if (identical(actual, alLeer[actual.id]) &&
          !cambios.enConflicto.contains(actual.id)) {
        _anotarVersion(actual, externa.contenido, siempre: true);
        _reemplazar(
          actual.copiar(
            titulo: titulo,
            contenido: externa.contenido,
            eliminada: restaurar ? false : null,
            modificadaEl: externa.modificadaEl,
          ),
        );
        if (titulo != actual.titulo) {
          (renombradas[actual.espacio] ??= {})[actual.titulo] = titulo;
        }
        leidas.add(actual.id);
        actualizadas++;
      } else {
        // También se ha escrito aquí mientras tanto: se quedan las dos. La
        // copia se llama como el texto que guarda, así que el mismo texto no
        // la repite, tampoco si ya se revisó y está en la papelera.
        final idCopia = idCopiaExterna(
          actual.id,
          sha256.convert(utf8.encode(externa.contenido)).toString(),
        );
        if (notaPorId(idCopia) != null || _purgadas.containsKey(idCopia)) {
          continue;
        }
        _notas.add(
          Nota(
            id: idCopia,
            titulo: _tituloUnico(
              t('{titulo} (cambio externo)', {'titulo': actual.titulo}),
              espacio: actual.espacio,
            ),
            contenido: externa.contenido,
            carpeta: actual.carpeta,
            espacio: actual.espacio,
            creadaEl: ahora,
            modificadaEl: ahora,
          ),
        );
        copias.add(actual.titulo);
      }
    }
    // Renombrar fuera es renombrar: quien enlazaba a la nota la sigue.
    for (final MapEntry(key: espacio, value: titulos) in renombradas.entries) {
      _seguirTitulos(espacio, titulos, ahora, recienLeidas: leidas);
    }
    // Lo borrado fuera va a la papelera, de donde se puede recuperar.
    final borradas = [
      for (final id in cambios.desaparecidas)
        if (notaPorId(id) case final nota? when !nota.eliminada) nota,
    ];
    if (borradas.isNotEmpty) {
      _borradasFuera.addAll(borradas.map((nota) => nota.id));
      enviarNotasPapelera(borradas.map((nota) => nota.id));
    } else if (actualizadas > 0 ||
        copias.isNotEmpty ||
        cambios.sinArchivo.isNotEmpty) {
      // Una nota que se ha quedado sin archivo necesita otro guardado.
      _cambio();
    }
    return ResultadoCambiosExternos(
      actualizadas: actualizadas,
      copias: copias,
      aPapelera: [for (final nota in borradas) nota.titulo],
    );
  }

  /// El título que trae la cabecera, si es válido y no lo usa otra nota.
  String _tituloExterno(Nota actual, String propuesto) {
    final limpio = propuesto.trim();
    if (limpio == actual.titulo ||
        limpio.isEmpty ||
        limpio.contains(RegExp(r'[\[\]|\n\r]'))) {
      return actual.titulo;
    }
    final otra = notaPorTitulo(limpio, espacio: actual.espacio);
    return otra == null || otra.id == actual.id ? limpio : actual.titulo;
  }

  /// Termina cuando todo lo cambiado hasta ahora está escrito en el
  /// almacenamiento, o cuando la escritura falla ([estadoGuardado] lo dice).
  /// Si otro tiene el turno, la escritura espera a que acabe.
  Future<void> guardarPendientes() {
    if (!cargada || _revision == _revisionGuardada) return Future.value();
    return _guardadoEnCurso ??= _vaciarGuardados().whenComplete(
      () => _guardadoEnCurso = null,
    );
  }

  /// Copia la bóveda, o un espacio, a otro lugar y sigue guardando allí. Si
  /// algo falla se sigue usando el anterior. Mientras copia no hay otro guardado.
  Future<void> trasladar(TrasladoBoveda traslado) async {
    while (_turno != null || _guardadoEnCurso != null) {
      await (_turno ?? _guardadoEnCurso);
    }
    final fin = Completer<void>();
    _turno = fin.future;
    try {
      final copia = instantanea;
      try {
        await traslado.copiar(copia);
        await traslado.confirmar(copia);
      } catch (_) {
        await traslado.deshacer();
        rethrow;
      }
      _repositorio = traslado.repositorio;
      _escucharDisco();
      // Guardar de nuevo recoge lo cambiado y retira lo que ya no va aquí.
      _revision++;
    } finally {
      _turno = null;
      fin.complete();
    }
    await guardarPendientes();
  }

  /// Sustituye la bóveda guardada por la que [construir] hace a partir de la
  /// actual, sin que ningún guardado automático se cruce, y después la relee.
  /// Si la escritura falla se intenta dejar la anterior y se relanza el error.
  /// Lo editado mientras escribe se descarta: la bóveda nueva manda.
  Future<void> sustituirBoveda(Boveda Function(Boveda actual) construir) async {
    // Primero lo pendiente; luego se toma el turno sin ceder entre medias.
    if (!await _esperarLibre()) {
      throw StateError(errorGuardado ?? 'guardado');
    }
    final fin = Completer<void>();
    _turno = fin.future;
    var sinAlmacenar = false;
    try {
      final anterior = instantanea;
      try {
        await repositorio.guardar(construir(anterior));
      } catch (_) {
        try {
          await repositorio.guardar(anterior);
        } catch (_) {
          // Lo que hay en memoria se volverá a guardar con el próximo cambio.
        }
        rethrow;
      }
      // Se relee sin soltar el turno: un guardado automático que se colara
      // aquí escribiría la bóveda anterior encima de la nueva.
      sinAlmacenar = await _leerBoveda();
      _revisionGuardada = _revision;
    } finally {
      _turno = null;
      fin.complete();
    }
    if (sinAlmacenar) {
      _revision++;
      await guardarPendientes();
    }
    _notificar();
  }

  /// Vuelve a leer la bóveda, por ejemplo al conectar un disco.
  Future<void> recargar() async {
    if (!await _esperarLibre()) return;
    final fin = Completer<void>();
    _turno = fin.future;
    var sinAlmacenar = false;
    try {
      sinAlmacenar = await _leerBoveda();
    } finally {
      _turno = null;
      fin.complete();
    }
    if (sinAlmacenar) {
      _revision++;
      await guardarPendientes();
    }
    _notificar();
  }

  Future<void> _vaciarGuardados() async {
    final habiaError = estadoGuardado == EstadoGuardado.error;
    _estadoGuardado(EstadoGuardado.guardando);
    errorGuardado = null;
    if (habiaError) _notificar();
    try {
      while (true) {
        // Mientras otro tiene el turno (se están leyendo los archivos, por
        // ejemplo) no se escribe. Al volver puede que ya no haga falta.
        while (_turno != null) {
          await _turno;
        }
        if (_revisionGuardada == _revision) break;
        final revision = _revision;
        final repositorio = this.repositorio;
        try {
          await repositorio.guardar(instantanea);
        } on ControlPerdido {
          // Lo escrito durante el intento aún no se ha apartado: otro intento
          // lo aparta antes de volver a fallar.
          if (_revision == revision) rethrow;
          continue;
        }
        // Algún archivo había cambiado fuera y no se ha pisado: se trae lo
        // que tiene y se guarda otra vez, ya con las dos versiones.
        if (repositorio case final BovedaEnDisco disco
            when disco.hayCambiosSinLeer) {
          await _traerSinLeer(disco);
          continue;
        }
        _revisionGuardada = revision;
      }
      _estadoGuardado(EstadoGuardado.guardado);
    } catch (error) {
      errorGuardado = error.toString();
      _estadoGuardado(EstadoGuardado.error);
      _notificar();
    }
  }

  /// Dentro de un guardado: lee lo que el almacenamiento no ha querido pisar
  /// y lo incorpora. El guardado siguiente escribe ya las dos versiones.
  Future<void> _traerSinLeer(BovedaEnDisco disco) async {
    final alLeer = {for (final nota in _notas) nota.id: nota};
    CambiosExternos cambios;
    try {
      cambios = await disco.leerCambiosExternos();
    } catch (_) {
      return;
    }
    if (cambios.vacios) return;
    final resultado = _aplicarCambiosExternos(cambios, alLeer);
    if (resultado.merecenAviso && !_cerrado) avisosDisco.value = resultado;
  }

  void _estadoGuardado(EstadoGuardado estado) {
    if (!_cerrado) avisosGuardado.value = estado;
  }

  void _notificar() {
    if (_cerrado) return;
    notifyListeners();
    if (!_soloContenido) _avisosEstructura.avisar();
  }

  @override
  void dispose() {
    _cerrado = true;
    unawaited(_escuchaDisco?.cancel());
    avisosGuardado.dispose();
    avisosDisco.dispose();
    _avisosEstructura.dispose();
    unawaited(_cerrarAlmacenamiento());
    super.dispose();
  }

  /// Lo último que se hace: escribir lo pendiente, también lo que una lectura
  /// del disco aún en marcha pueda traer, y soltar el almacenamiento.
  Future<void> _cerrarAlmacenamiento() async {
    final repositorio = this.repositorio;
    try {
      await _trayendo;
    } catch (_) {
      // Lo que no se haya podido leer se verá al volver a abrir.
    }
    await guardarPendientes();
    await repositorio.cerrar();
  }
}

class _Avisos extends ChangeNotifier {
  void avisar() => notifyListeners();
}

/// Lo que ha hecho [ControladorBoveda.traerCambiosExternos].
class ResultadoCambiosExternos {
  const ResultadoCambiosExternos({
    this.actualizadas = 0,
    this.copias = const [],
    this.aPapelera = const [],
  });

  /// Notas puestas al día con lo que hay en su archivo.
  final int actualizadas;

  /// Títulos de las notas que han cambiado aquí y fuera a la vez: la versión
  /// de fuera es ahora otra nota.
  final List<String> copias;

  /// Títulos de las notas cuyo archivo se ha borrado: están en la papelera.
  final List<String> aPapelera;

  bool get merecenAviso => copias.isNotEmpty || aPapelera.isNotEmpty;
}
