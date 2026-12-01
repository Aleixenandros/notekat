import '../../dominio/proyecto.dart';
import '../../dominio/tarea.dart';
import 'fechas_plan.dart';

/// Una tarea con su lugar en el árbol y lo que se deduce de él.
class NodoPlan {
  NodoPlan._(this.tarea, this.padre, this.nivel, this.posicion);
  final Tarea tarea;
  final NodoPlan? padre;
  final int nivel;

  /// Lugar entre sus hermanas.
  final int posicion;
  final List<NodoPlan> hijos = [];

  String get id => tarea.id;
  bool get hoja => hijos.isEmpty;
  NodoPlan get raiz => padre?.raiz ?? this;
  String get proyecto => raiz.tarea.proyecto;
  String get hito => tarea.hito.isNotEmpty ? tarea.hito : (padre?.hito ?? '');

  Iterable<NodoPlan> get descendientes sync* {
    for (final hijo in hijos) {
      yield hijo;
      yield* hijo.descendientes;
    }
  }

  Iterable<NodoPlan> get ascendientes sync* {
    if (padre case final superior?) {
      yield superior;
      yield* superior.ascendientes;
    }
  }

  Iterable<NodoPlan> get hojas => hoja ? [this] : hijos.expand((h) => h.hojas);

  /// Una fase sin estado propio está en curso desde que algo suyo empieza.
  EstadoTarea get estado {
    final suyo = tarea.estadoActual;
    if (hoja || suyo != EstadoTarea.pendiente) return suyo;
    return hojas.any(
          (h) =>
              h.tarea.completada ||
              h.avance > 0 ||
              h.tarea.estadoActual == EstadoTarea.enCurso ||
              h.tarea.estadoActual == EstadoTarea.enRevision,
        )
        ? EstadoTarea.enCurso
        : suyo;
  }

  Periodo? get periodoPropio {
    final inicio = tarea.inicio;
    final fin = tarea.vencimiento;
    if (inicio == null && fin == null) return null;
    final a = Dias.solo(inicio ?? fin!);
    final b = Dias.solo(fin ?? inicio!);
    return b.isBefore(a) ? Periodo(b, a) : Periodo(a, b);
  }

  /// Fechas propias ampliadas con las de las subtareas.
  late final Periodo? periodo = () {
    var resultado = periodoPropio;
    for (final hijo in hijos) {
      final suyo = hijo.periodo;
      if (suyo != null) resultado = resultado?.unir(suyo) ?? suyo;
    }
    return resultado;
  }();

  /// De 0 a 100. Las hojas pesan por sus horas previstas si todas las tienen.
  late final int avance = () {
    if (tarea.completada) return 100;
    if (hoja) return tarea.avance;
    final todas = hojas.toList();
    final conHoras = todas.every((n) => n.tarea.estimacion > 0);
    var total = 0.0, hecho = 0.0;
    for (final nodo in todas) {
      final peso = conHoras ? nodo.tarea.estimacion : 1.0;
      total += peso;
      hecho += peso * nodo.avance;
    }
    // No se redondea a 100 mientras quede algo abierto.
    return (hecho / total).floor();
  }();

  late final double estimacion =
      tarea.estimacion + hijos.fold(0.0, (suma, h) => suma + h.estimacion);

  bool atrasada(DateTime hoy) =>
      !tarea.completada && (periodo?.fin.isBefore(hoy) ?? false);
}

enum SituacionHito { alcanzado, enPlazo, enRiesgo, atrasado }

/// Vista calculada e inmutable de las tareas de un espacio.
class Plan {
  Plan(List<Tarea> tareas, {this.hitos = const [], this.proyectos = const []}) {
    NodoPlan visitar(Tarea tarea, NodoPlan? padre, int nivel, int posicion) {
      final nodo = NodoPlan._(tarea, padre, nivel, posicion);
      _porId[tarea.id] = nodo;
      nodos.add(nodo);
      for (final (i, hija) in tarea.subtareas.indexed) {
        nodo.hijos.add(visitar(hija, nodo, nivel + 1, i));
      }
      return nodo;
    }

    for (final (i, tarea) in tareas.indexed) {
      raices.add(visitar(tarea, null, 0, i));
    }
    for (final nodo in nodos) {
      for (final id in nodo.tarea.dependencias) {
        if (_porId.containsKey(id)) (_siguientes[id] ??= []).add(nodo);
      }
    }
  }

  final List<Hito> hitos;
  final List<Proyecto> proyectos;
  final List<NodoPlan> raices = [];

  /// Todas las tareas, cada una seguida de sus subtareas.
  final List<NodoPlan> nodos = [];
  final Map<String, NodoPlan> _porId = {};
  final Map<String, List<NodoPlan>> _siguientes = {};

  NodoPlan? operator [](String id) => _porId[id];

  Iterable<NodoPlan> predecesoras(NodoPlan nodo) =>
      nodo.tarea.dependencias.map((id) => _porId[id]).nonNulls;

  List<NodoPlan> sucesoras(NodoPlan nodo) => _siguientes[nodo.id] ?? const [];

  /// Tareas abiertas que impiden empezar esta, incluidas las de sus superiores.
  List<NodoPlan> esperaA(NodoPlan nodo) => [
    for (final n in [nodo, ...nodo.ascendientes])
      ...predecesoras(n).where((p) => !p.tarea.completada),
  ];

  /// Si [id] puede depender de [otra] sin formar un ciclo. Una tarea depende
  /// también de lo que dependan sus subtareas y las que la contienen.
  bool admiteDependencia(String id, String otra) {
    final destino = _porId[id];
    final origen = _porId[otra];
    if (destino == null || origen == null) return false;
    final familia = {
      destino,
      ...destino.ascendientes,
      ...destino.descendientes,
    };
    if (familia.contains(origen)) return false;
    final vistos = <NodoPlan>{};
    final cola = [origen];
    while (cola.isNotEmpty) {
      final nodo = cola.removeLast();
      if (!vistos.add(nodo)) continue;
      for (final n in [nodo, ...nodo.ascendientes, ...nodo.descendientes]) {
        for (final previa in predecesoras(n)) {
          if (familia.contains(previa)) return false;
          cola.add(previa);
        }
      }
    }
    return true;
  }

  /// Días que puede retrasarse cada hoja con fechas sin alargar su proyecto.
  late final Map<String, int> holguras = () {
    final finales = <String, DateTime>{};
    for (final nodo in nodos) {
      final fin = nodo.periodo?.fin;
      if (fin == null) continue;
      finales.update(
        nodo.proyecto,
        (previo) => Dias.mayor(previo, fin),
        ifAbsent: () => fin,
      );
    }
    final resultado = <String, int>{};
    final enCurso = <String>{};
    int holgura(NodoPlan hoja) {
      final conocida = resultado[hoja.id];
      if (conocida != null) return conocida;
      final periodo = hoja.periodo!;
      var limite = finales[hoja.proyecto]!;
      // Un ciclo llegado de datos dañados no debe bloquear la aplicación.
      if (enCurso.add(hoja.id)) {
        for (final origen in [hoja, ...hoja.ascendientes]) {
          for (final destino in sucesoras(origen)) {
            for (final siguiente in destino.hojas) {
              final suyo = siguiente.periodo;
              if (suyo == null || siguiente == hoja) continue;
              final tope = Dias.sumar(suyo.inicio, holgura(siguiente) - 1);
              limite = Dias.menor(limite, tope);
            }
          }
        }
        enCurso.remove(hoja.id);
      }
      return resultado[hoja.id] = Dias.entre(periodo.fin, limite);
    }

    for (final nodo in nodos) {
      if (nodo.hoja && nodo.periodo != null) holgura(nodo);
    }
    return resultado;
  }();

  /// En la ruta crítica: retrasarla alarga el proyecto. Solo se calcula en
  /// proyectos con dependencias; sin ellas no hay ruta que mostrar.
  late final Set<String> criticas = () {
    final conRuta = {
      for (final nodo in nodos)
        if (predecesoras(nodo).isNotEmpty) nodo.proyecto,
    };
    final resultado = <String>{};
    for (final nodo in nodos) {
      if (!nodo.hoja || !conRuta.contains(nodo.proyecto)) continue;
      if ((holguras[nodo.id] ?? 1) <= 0) {
        resultado
          ..add(nodo.id)
          ..addAll(nodo.ascendientes.map((n) => n.id));
      }
    }
    return resultado;
  }();

  /// La tarea empieza antes de que termine otra de la que depende.
  bool incumpleDependencias(NodoPlan nodo) {
    final periodo = nodo.periodo;
    if (periodo == null || nodo.tarea.completada) return false;
    return predecesoras(nodo).any(
      (previa) =>
          previa.periodo != null &&
          !periodo.inicio.isAfter(previa.periodo!.fin),
    );
  }

  List<NodoPlan> tareasDeHito(String hito) => [
    for (final nodo in nodos)
      if (nodo.hoja && nodo.hito == hito) nodo,
  ];

  int avanceDe(Iterable<NodoPlan> tareas) {
    final hojas = tareas.expand((n) => n.hojas).toSet();
    if (hojas.isEmpty) return 0;
    final conHoras = hojas.every((n) => n.tarea.estimacion > 0);
    var total = 0.0, hecho = 0.0;
    for (final nodo in hojas) {
      final peso = conHoras ? nodo.tarea.estimacion : 1.0;
      total += peso;
      hecho += peso * nodo.avance;
    }
    return (hecho / total).floor();
  }

  SituacionHito situacion(Hito hito, DateTime hoy) {
    if (hito.alcanzado) return SituacionHito.alcanzado;
    final fecha = Dias.solo(hito.fecha);
    if (fecha.isBefore(hoy)) return SituacionHito.atrasado;
    final enRiesgo = tareasDeHito(hito.id).any(
      (n) =>
          !n.tarea.completada &&
          (n.atrasada(hoy) || (n.periodo?.fin.isAfter(fecha) ?? false)),
    );
    return enRiesgo ? SituacionHito.enRiesgo : SituacionHito.enPlazo;
  }

  List<NodoPlan> raicesDe(String proyecto) =>
      raices.where((n) => n.tarea.proyecto == proyecto).toList();

  /// Lo que abarcan el plazo del proyecto, sus tareas y sus hitos.
  Periodo? periodoDe(Proyecto proyecto) {
    Periodo? resultado;
    void anadir(Periodo? otro) {
      if (otro != null) resultado = resultado?.unir(otro) ?? otro;
    }

    void dia(DateTime? fecha) {
      if (fecha == null) return;
      anadir(Periodo(Dias.solo(fecha), Dias.solo(fecha)));
    }

    dia(proyecto.inicio);
    dia(proyecto.fin);
    for (final raiz in raicesDe(proyecto.id)) {
      anadir(raiz.periodo);
    }
    for (final hito in hitos) {
      if (hito.proyecto == proyecto.id) dia(hito.fecha);
    }
    return resultado;
  }

  Set<String> get responsables => {
    for (final nodo in nodos)
      if (nodo.tarea.responsable.isNotEmpty) nodo.tarea.responsable,
  };

  Set<String> get etiquetas => {
    for (final nodo in nodos) ...nodo.tarea.etiquetas,
  };
}

/// Criterios de las vistas. Un conjunto vacío no filtra.
class FiltroPlan {
  const FiltroPlan({
    this.texto = '',
    this.proyecto,
    this.estados = const {},
    this.prioridades = const {},
    this.responsable,
    this.etiqueta,
    this.hito,
    this.ocultarCompletadas = false,
    this.soloAtrasadas = false,
  });

  final String texto;

  /// Nulo para todos; vacío para las tareas sin proyecto.
  final String? proyecto;
  final Set<EstadoTarea> estados;
  final Set<PrioridadTarea> prioridades;
  final String? responsable;
  final String? etiqueta;
  final String? hito;
  final bool ocultarCompletadas;
  final bool soloAtrasadas;

  /// Criterios activos aparte del texto y el proyecto, que siempre se ven.
  int get activos =>
      (estados.isEmpty ? 0 : 1) +
      (prioridades.isEmpty ? 0 : 1) +
      (responsable == null ? 0 : 1) +
      (etiqueta == null ? 0 : 1) +
      (hito == null ? 0 : 1) +
      (ocultarCompletadas ? 1 : 0) +
      (soloAtrasadas ? 1 : 0);

  bool admite(NodoPlan nodo, DateTime hoy) {
    final tarea = nodo.tarea;
    if (proyecto != null && nodo.proyecto != proyecto) return false;
    if (ocultarCompletadas && tarea.completada) return false;
    if (soloAtrasadas && !nodo.atrasada(hoy)) return false;
    if (estados.isNotEmpty && !estados.contains(nodo.estado)) {
      return false;
    }
    if (prioridades.isNotEmpty && !prioridades.contains(tarea.prioridad)) {
      return false;
    }
    if (responsable != null && tarea.responsable != responsable) return false;
    if (etiqueta != null && !tarea.etiquetas.contains(etiqueta)) return false;
    if (hito != null && nodo.hito != hito) return false;
    final buscado = texto.trim().toLowerCase();
    return buscado.isEmpty ||
        tarea.titulo.toLowerCase().contains(buscado) ||
        tarea.descripcion.toLowerCase().contains(buscado) ||
        tarea.responsable.toLowerCase().contains(buscado) ||
        tarea.etiquetas.any((e) => e.toLowerCase().contains(buscado));
  }

  /// Tareas que cumplen el filtro y, para situarlas, las que las contienen.
  Set<String> visibles(Plan plan, DateTime hoy) {
    final resultado = <String>{};
    final archivados = {
      for (final p in plan.proyectos)
        if (p.archivado) p.id,
    };
    for (final nodo in plan.nodos) {
      // Lo archivado solo se ve al elegir su proyecto.
      if (proyecto == null && archivados.contains(nodo.proyecto)) continue;
      if (!admite(nodo, hoy)) continue;
      resultado
        ..add(nodo.id)
        ..addAll(nodo.ascendientes.map((n) => n.id));
    }
    return resultado;
  }

  FiltroPlan con({
    String? texto,
    String? Function()? proyecto,
    Set<EstadoTarea>? estados,
    Set<PrioridadTarea>? prioridades,
    String? Function()? responsable,
    String? Function()? etiqueta,
    String? Function()? hito,
    bool? ocultarCompletadas,
    bool? soloAtrasadas,
  }) => FiltroPlan(
    texto: texto ?? this.texto,
    proyecto: proyecto == null ? this.proyecto : proyecto(),
    estados: estados ?? this.estados,
    prioridades: prioridades ?? this.prioridades,
    responsable: responsable == null ? this.responsable : responsable(),
    etiqueta: etiqueta == null ? this.etiqueta : etiqueta(),
    hito: hito == null ? this.hito : hito(),
    ocultarCompletadas: ocultarCompletadas ?? this.ocultarCompletadas,
    soloAtrasadas: soloAtrasadas ?? this.soloAtrasadas,
  );
}
