import 'dart:async';
import 'dart:io';

import '../dominio/adjunto.dart';
import '../dominio/boveda.dart';
import '../dominio/espacio.dart';
import '../dominio/nota.dart';
import '../dominio/version_nota.dart';
import 'bovedas_en_disco.dart';
import 'repositorio_boveda.dart';
import 'repositorio_boveda_nativo.dart';
import 'ubicacion_boveda.dart';

/// Una bóveda con algunos espacios en su propia carpeta. Las notas, adjuntos e
/// historial de esos espacios van allí; las tareas, preferencias, nombres y
/// marcas de eliminación siguen en la principal.
class RepositorioBovedaRepartida implements RepositorioBoveda, BovedaEnDisco {
  RepositorioBovedaRepartida(
    this.principal,
    this.externos, {
    Set<String> activos = const {},
    Set<String> noDisponibles = const {},
    this.alRetirarEspacio,
  }) : _activos = {...activos},
       _noDisponibles = {...noDisponibles};

  final RepositorioBovedaNativo principal;
  final Map<String, RepositorioBovedaNativo> externos;

  /// Carpetas leídas o estrenadas en esta sesión: solo en ellas se escribe.
  Set<String> _activos;
  Set<String> _noDisponibles;
  Set<String> get activos => {..._activos};
  Set<String> get noDisponibles => {..._noDisponibles};

  /// Un espacio con carpeta propia ya no existe: eliminado aquí o al
  /// sincronizar.
  final Future<void> Function(String id)? alRetirarEspacio;

  @override
  String get location => principal.location;

  @override
  Future<Boveda?> cargar() async {
    _activos = {};
    _noDisponibles = {};
    final base = await principal.cargar();
    if (base == null) return null;
    final ids = base.espacios.map((e) => e.id).toSet();
    final notas = {for (final nota in base.notas) nota.id: nota};
    final adjuntos = {for (final a in base.adjuntos) a.id: a};
    final historial = {...base.historial};
    final ignorados = [...base.archivosIgnorados];
    final ausentes = {for (final a in base.adjuntosAusentes) a.id: a};
    for (final MapEntry(key: id, value: repositorio) in externos.entries) {
      if (!ids.contains(id)) continue;
      final Boveda? propia;
      try {
        propia = await repositorio.cargar();
      } on UbicacionNoDisponible {
        _noDisponibles.add(id);
        continue;
      } on FileSystemException {
        _noDisponibles.add(id);
        continue;
      }
      _activos.add(id);
      ignorados.addAll(propia?.archivosIgnorados ?? const []);
      for (final ausente in propia?.adjuntosAusentes ?? const []) {
        ausentes[ausente.id] = ausente;
      }
      for (final nota in propia?.notas ?? const <Nota>[]) {
        // Un cierre a medias puede dejarla en dos sitios.
        final otra = notas[nota.id];
        if (otra != null && otra.modificadaEl.isAfter(nota.modificadaEl)) {
          continue;
        }
        if (base.purgadas.containsKey(nota.id)) continue;
        notas[nota.id] = nota;
        final versiones = propia!.historial[nota.id];
        if (versiones != null) historial[nota.id] = versiones;
      }
      for (final adjunto in propia?.adjuntos ?? const <Adjunto>[]) {
        adjuntos[adjunto.id] = adjunto;
      }
    }
    // Lo que falta en una carpeta puede estar entero en otra.
    ausentes.removeWhere((id, _) => adjuntos.containsKey(id));
    return Boveda(
      notas: [
        for (final nota in notas.values)
          // Un espacio que ya no existe no puede esconder sus notas.
          ids.contains(nota.espacio) || nota.espacio == Espacio.idPrincipal
              ? nota
              : nota.copiar(espacio: Espacio.idPrincipal),
      ],
      carpetas: base.carpetas,
      espacios: base.espacios,
      purgadas: base.purgadas,
      idSeleccionada: base.idSeleccionada,
      modoOscuro: base.modoOscuro,
      tareas: base.tareas,
      eventos: base.eventos,
      proyectos: base.proyectos,
      hitos: base.hitos,
      planEliminado: base.planEliminado,
      preferencias: base.preferencias,
      adjuntos: adjuntos.values.toList(),
      historial: historial,
      espaciosNoDisponibles: noDisponibles,
      archivosIgnorados: ignorados,
      adjuntosAusentes: ausentes.values.toList(),
    );
  }

  /// La parte de la bóveda que va en la carpeta de un espacio.
  static Boveda parte(Boveda boveda, String id) {
    final notas = boveda.notas.where((n) => n.espacio == id).toList();
    final usados = notas.expand((n) => n.idsAdjuntos).toSet();
    return Boveda(
      notas: notas,
      espacios: boveda.espacios.where((e) => e.id == id).toList(),
      adjuntos: boveda.adjuntos.where((a) => usados.contains(a.id)).toList(),
      historial: _historialDe(boveda, notas),
      purgadas: boveda.purgadas,
    );
  }

  static Map<String, List<VersionNota>> _historialDe(
    Boveda boveda,
    List<Nota> notas,
  ) => {for (final nota in notas) nota.id: ?boveda.historial[nota.id]};

  /// Todo lo que no va en otra carpeta, incluidos los adjuntos sin referencias.
  Boveda resto(Boveda boveda) {
    final notas = boveda.notas
        .where((n) => !_activos.contains(n.espacio))
        .toList();
    final usados = notas.expand((n) => n.idsAdjuntos).toSet();
    final ajenos = boveda.notas
        .where((n) => _activos.contains(n.espacio))
        .expand((n) => n.idsAdjuntos)
        .toSet()
        .difference(usados);
    return Boveda(
      notas: notas,
      carpetas: boveda.carpetas,
      espacios: boveda.espacios,
      purgadas: boveda.purgadas,
      idSeleccionada: boveda.idSeleccionada,
      modoOscuro: boveda.modoOscuro,
      tareas: boveda.tareas,
      eventos: boveda.eventos,
      proyectos: boveda.proyectos,
      hitos: boveda.hitos,
      planEliminado: boveda.planEliminado,
      preferencias: boveda.preferencias,
      adjuntos: boveda.adjuntos.where((a) => !ajenos.contains(a.id)).toList(),
      historial: _historialDe(boveda, notas),
    );
  }

  @override
  Future<void> guardar(Boveda boveda) async {
    if (_activos.isEmpty) {
      await principal.guardar(boveda);
      return;
    }
    Object? fallo;
    StackTrace? traza;
    final escritos = <RepositorioBovedaNativo, Boveda>{};
    // Un disco desconectado no impide guardar lo demás.
    Future<void> escribir(
      RepositorioBovedaNativo repositorio,
      Boveda parte,
    ) async {
      try {
        await repositorio.guardar(parte, retirarSobrantes: false);
        escritos[repositorio] = parte;
      } catch (error, pila) {
        fallo ??= error;
        traza ??= pila;
      }
    }

    for (final id in _activos) {
      await escribir(externos[id]!, parte(boveda, id));
    }
    await escribir(principal, resto(boveda));
    if (fallo != null) Error.throwWithStackTrace(fallo!, traza!);
    // Solo se retira de un sitio lo que ya está escrito en el otro.
    for (final MapEntry(key: repositorio, value: parte) in escritos.entries) {
      final propias = parte.notas.map((n) => n.id).toSet();
      final propios = parte.adjuntos.map((a) => a.id).toSet();
      await repositorio.retirar(
        notas: {
          for (final nota in boveda.notas)
            if (!propias.contains(nota.id)) nota.id,
        },
        // También los que ya no están en la bóveda, como los liberados.
        adjuntos: repositorio.adjuntosGuardados.difference(propios),
      );
    }
    // La carpeta de un espacio que ya no existe acaba de vaciarse: sus notas
    // están en otro. Desde ahora no se usa.
    final existentes = boveda.espacios.map((e) => e.id).toSet();
    for (final id in _activos.difference(existentes)) {
      _activos.remove(id);
      await alRetirarEspacio?.call(id);
    }
  }

  @override
  Future<void> cerrar() async {
    await _dejarDeVigilar();
    await principal.cerrar();
    for (final repositorio in externos.values) {
      await repositorio.cerrar();
    }
  }

  /// Las carpetas en uso: la principal y las de los espacios abiertos.
  Iterable<RepositorioBovedaNativo> get _enUso => [
    principal,
    for (final MapEntry(:key, :value) in externos.entries)
      if (_activos.contains(key)) value,
  ];

  StreamController<void>? _avisos;
  final List<StreamSubscription<void>> _escuchas = [];

  @override
  Stream<void> get avisosDisco => (_avisos ??= StreamController.broadcast(
    onListen: () {
      for (final repositorio in _enUso) {
        _escuchas.add(
          repositorio.avisosDisco.listen((_) => _avisos?.add(null)),
        );
      }
    },
    onCancel: _dejarDeVigilar,
  )).stream;

  Future<void> _dejarDeVigilar() async {
    for (final escucha in _escuchas) {
      await escucha.cancel();
    }
    _escuchas.clear();
  }

  @override
  bool get hayCambiosSinLeer =>
      _enUso.any((repositorio) => repositorio.hayCambiosSinLeer);

  @override
  Future<CambiosExternos> leerCambiosExternos({bool completo = false}) async {
    final modificadas = <Nota>[];
    final desaparecidas = <String>{};
    final enConflicto = <String>{};
    final sinArchivo = <String>{};
    for (final repositorio in _enUso) {
      final cambios = await repositorio.leerCambiosExternos(completo: completo);
      modificadas.addAll(cambios.modificadas);
      desaparecidas.addAll(cambios.desaparecidas);
      enConflicto.addAll(cambios.enConflicto);
      sinArchivo.addAll(cambios.sinArchivo);
    }
    // Una nota que pasa de una carpeta a otra no ha desaparecido.
    desaparecidas.removeAll(modificadas.map((nota) => nota.id));
    sinArchivo.removeAll(modificadas.map((nota) => nota.id));
    return CambiosExternos(
      modificadas: modificadas,
      desaparecidas: desaparecidas,
      enConflicto: enConflicto,
      sinArchivo: sinArchivo,
    );
  }
}
