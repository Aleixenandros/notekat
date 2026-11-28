import 'nota.dart';
import 'tarea.dart';
import 'adjunto.dart';
import 'version_nota.dart';

class Boveda {
  const Boveda({
    required this.notas,
    this.carpetas = const [],
    this.idSeleccionada,
    this.modoOscuro = false,
    this.tareas = const [],
    this.preferencias = const {},
    this.adjuntos = const [],
    this.historial = const {},
  });

  final List<Nota> notas;
  final List<String> carpetas;
  final String? idSeleccionada;
  final bool modoOscuro;
  final List<Tarea> tareas;
  final Map<String, dynamic> preferencias;
  final List<Adjunto> adjuntos;

  /// Versiones anteriores por nota. Son locales: no se sincronizan.
  final Map<String, List<VersionNota>> historial;

  Map<String, Object?> aJson({
    bool incluirNotas = true,
    bool incluirDatosAdjuntos = true,
    bool incluirHistorial = true,
  }) => {
    'version': adjuntos.isEmpty ? 1 : 2,
    if (incluirNotas) 'notes': notas.map((nota) => nota.aJson()).toList(),
    'folders': carpetas,
    'selectedId': idSeleccionada,
    'darkMode': modoOscuro,
    'tareas': tareas.map((tarea) => tarea.aJson()).toList(),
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
  }) {
    if (json['version'] != 1 && json['version'] != 2) {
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
    return Boveda(
      notas: notas,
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
      tareas: (json['tareas'] as List? ?? [])
          .map(
            (dato) => Tarea.desdeJson(Map<String, dynamic>.from(dato as Map)),
          )
          .toList(),
      preferencias: Map<String, dynamic>.from(
        json['preferencias'] as Map? ?? {},
      ),
    );
  }
}
