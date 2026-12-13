import 'nota.dart';
import 'proyecto.dart';
import 'tarea.dart';
import 'adjunto.dart';
import 'espacio.dart';
import 'evento_calendario.dart';
import 'version_nota.dart';

class Boveda {
  const Boveda({
    required this.notas,
    this.carpetas = const [],
    this.idSeleccionada,
    this.modoOscuro = false,
    this.tareas = const [],
    this.eventos = const [],
    this.proyectos = const [],
    this.hitos = const [],
    this.planEliminado = const {},
    this.preferencias = const {},
    this.adjuntos = const [],
    this.historial = const {},
    this.espacios = const [],
    this.purgadas = const {},
    this.espaciosNoDisponibles = const {},
    this.archivosIgnorados = const [],
    this.adjuntosAusentes = const [],
  });

  /// Espacios guardados en una carpeta que ahora no se puede leer.
  final Set<String> espaciosNoDisponibles;

  /// Rutas de las notas y adjuntos que no se pudieron leer al abrir. Se
  /// quedan en el disco sin tocar; no se guardan ni se sincronizan.
  final List<String> archivosIgnorados;

  /// Adjuntos cuyo archivo faltaba o estaba incompleto al abrir. No están en
  /// [adjuntos]; el almacenamiento conserva su ficha por si vuelven.
  final List<AdjuntoAusente> adjuntosAusentes;

  final List<Nota> notas;

  /// Carpetas del espacio principal; los demás guardan las suyas.
  final List<String> carpetas;

  /// Espacios adicionales y, si se ha renombrado, el principal.
  final List<Espacio> espacios;

  /// Notas eliminadas definitivamente, con la fecha de su última versión: sin
  /// esta marca volverían al sincronizar con otro dispositivo.
  final Map<String, DateTime> purgadas;
  final String? idSeleccionada;
  final bool modoOscuro;
  final List<Tarea> tareas;
  final List<EventoCalendario> eventos;
  final List<Proyecto> proyectos;
  final List<Hito> hitos;

  /// Tareas, proyectos e hitos borrados, con su fecha, para que no vuelvan al
  /// sincronizar. Las claves llevan delante «t:», «p:» o «h:».
  final Map<String, DateTime> planEliminado;
  final Map<String, dynamic> preferencias;
  final List<Adjunto> adjuntos;

  /// Versiones anteriores por nota. Son locales: no se sincronizan.
  final Map<String, List<VersionNota>> historial;

  Map<String, Object?> aJson({
    bool incluirNotas = true,
    bool incluirDatosAdjuntos = true,
    bool incluirHistorial = true,
  }) => {
    // Un cliente anterior mezclaría los espacios: el formato 3 lo impide.
    'version': espacios.any((e) => e.id != Espacio.idPrincipal)
        ? 3
        : adjuntos.isEmpty
        ? 1
        : 2,
    if (incluirNotas) 'notes': notas.map((nota) => nota.aJson()).toList(),
    'folders': carpetas,
    if (espacios.isNotEmpty)
      'spaces': espacios.map((espacio) => espacio.aJson()).toList(),
    if (purgadas.isNotEmpty)
      'purged': {
        for (final entrada in purgadas.entries)
          entrada.key: entrada.value.toIso8601String(),
      },
    'selectedId': idSeleccionada,
    'darkMode': modoOscuro,
    'tareas': tareas.map((tarea) => tarea.aJson()).toList(),
    if (eventos.isNotEmpty)
      'eventos': eventos.map((evento) => evento.aJson()).toList(),
    if (proyectos.isNotEmpty)
      'proyectos': proyectos.map((p) => p.aJson()).toList(),
    if (hitos.isNotEmpty) 'hitos': hitos.map((h) => h.aJson()).toList(),
    if (planEliminado.isNotEmpty)
      'planEliminado': {
        for (final e in planEliminado.entries)
          e.key: e.value.toUtc().toIso8601String(),
      },
    'preferencias': preferencias,
    if (incluirHistorial && historial.isNotEmpty)
      'history': {
        for (final entrada in historial.entries)
          entrada.key: entrada.value.map((v) => v.aJson()).toList(),
      },
    if (adjuntos.isNotEmpty)
      'attachments': adjuntos
          .map((a) => a.aJson(incluirDatos: incluirDatosAdjuntos))
          .toList(),
  };

  factory Boveda.desdeJson(
    Map<String, dynamic> json, {
    List<Adjunto>? adjuntosCargados,
    Map<String, List<VersionNota>>? historialCargado,
    List<String> archivosIgnorados = const [],
    List<AdjuntoAusente> adjuntosAusentes = const [],
  }) {
    if (!const [1, 2, 3].contains(json['version'])) {
      throw const FormatException('Versión de bóveda no compatible.');
    }
    final notas = (json['notes'] as List? ?? [])
        .map((value) => Nota.desdeJson(Map<String, dynamic>.from(value as Map)))
        .toList();
    if (notas.map((nota) => nota.id).toSet().length != notas.length) {
      throw const FormatException(
        'La bóveda contiene identificadores repetidos.',
      );
    }
    final adjuntos = <Adjunto>[];
    var tamano = 0;
    for (final dato in adjuntosCargados ?? json['attachments'] as List? ?? []) {
      final adjunto = dato is Adjunto
          ? dato
          : Adjunto.desdeJson(Map<String, dynamic>.from(dato as Map));
      tamano += adjunto.bytes.length;
      if (tamano > Adjunto.maximoBovedaBytes) {
        throw const FormatException(
          'La bóveda supera el límite de 512 MB de adjuntos.',
        );
      }
      adjuntos.add(adjunto);
    }
    if (adjuntos.map((a) => a.id).toSet().length != adjuntos.length) {
      throw const FormatException('La bóveda contiene adjuntos repetidos.');
    }
    final tareas = (json['tareas'] as List? ?? [])
        .map((dato) => Tarea.desdeJson(Map<String, dynamic>.from(dato as Map)))
        .toList();
    final eventos = (json['eventos'] as List? ?? [])
        .map(
          (dato) => EventoCalendario.desdeJson(
            Map<String, dynamic>.from(dato as Map),
          ),
        )
        .toList();
    final proyectos = (json['proyectos'] as List? ?? [])
        .map(
          (dato) => Proyecto.desdeJson(Map<String, dynamic>.from(dato as Map)),
        )
        .toList();
    final hitos = (json['hitos'] as List? ?? [])
        .map((dato) => Hito.desdeJson(Map<String, dynamic>.from(dato as Map)))
        .toList();
    final espacios = <String, Espacio>{};
    for (final dato in json['spaces'] as List? ?? []) {
      final espacio = Espacio.desdeJson(Map<String, dynamic>.from(dato as Map));
      espacios.putIfAbsent(espacio.id, () => espacio);
    }
    // Nada queda fuera de la vista si falta la ficha de su espacio.
    for (final id in {
      ...notas.map((nota) => nota.espacio),
      ...tareas.map((tarea) => tarea.espacio),
      ...eventos.map((evento) => evento.espacio),
      ...proyectos.map((proyecto) => proyecto.espacio),
      ...hitos.map((hito) => hito.espacio),
    }) {
      if (id == Espacio.idPrincipal || espacios.containsKey(id)) continue;
      Espacio.validarId(id);
      espacios[id] = Espacio(id: id, nombre: id);
    }
    return Boveda(
      notas: notas,
      espacios: espacios.values.toList(),
      purgadas: {
        for (final entrada in (json['purged'] as Map? ?? {}).entries)
          entrada.key as String: DateTime.parse(entrada.value as String),
      },
      adjuntos: adjuntos,
      historial:
          historialCargado ??
          {
            for (final entrada in (json['history'] as Map? ?? {}).entries)
              entrada.key as String: VersionNota.lista(entrada.value as List),
          },
      carpetas: (json['folders'] as List? ?? []).cast<String>(),
      idSeleccionada: json['selectedId'] as String?,
      modoOscuro: json['darkMode'] as bool? ?? false,
      tareas: tareas,
      eventos: eventos,
      proyectos: proyectos,
      hitos: hitos,
      planEliminado: {
        for (final e in (json['planEliminado'] as Map? ?? {}).entries)
          e.key as String: DateTime.parse(e.value as String),
      },
      preferencias: Map<String, dynamic>.from(
        json['preferencias'] as Map? ?? {},
      ),
      archivosIgnorados: archivosIgnorados,
      adjuntosAusentes: adjuntosAusentes,
    );
  }
}
