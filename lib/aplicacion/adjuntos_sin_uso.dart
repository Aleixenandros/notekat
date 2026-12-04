import '../dominio/adjunto.dart';
import '../dominio/nota.dart';
import '../dominio/version_nota.dart';

/// Preferencia de este dispositivo con los adjuntos que se han liberado aquí.
/// La copia sincronizada puede seguir teniéndolos: no vuelven a descargarse
/// mientras ninguna nota los mencione.
const claveAdjuntosLiberados = 'adjuntos_liberados';

final _enlaceAdjunto = RegExp(r'adjunto:([a-f0-9]{64})(?![a-f0-9])');

/// Adjuntos mencionados por alguna nota, también las de la papelera, o por
/// alguna versión de su historial, desde la que se pueden restaurar.
Set<String> idsAdjuntosEnUso(
  Iterable<Nota> notas,
  Map<String, List<VersionNota>> historial,
) => {
  for (final nota in notas) ...nota.idsAdjuntos,
  for (final versiones in historial.values)
    for (final version in versiones)
      for (final coincidencia in _enlaceAdjunto.allMatches(version.contenido))
        coincidencia[1]!,
};

/// Lo que se puede borrar sin dejar ninguna nota ni versión sin su archivo.
List<Adjunto> adjuntosSinUso(
  Iterable<Adjunto> adjuntos,
  Iterable<Nota> notas,
  Map<String, List<VersionNota>> historial,
) {
  final enUso = idsAdjuntosEnUso(notas, historial);
  return [
    for (final adjunto in adjuntos)
      if (!enUso.contains(adjunto.id)) adjunto,
  ];
}

/// Bytes de una lista de adjuntos. Cada archivo cuenta una sola vez aunque
/// lo usen varias notas: se guarda una única copia.
int bytesAdjuntos(Iterable<Adjunto> adjuntos) =>
    {for (final adjunto in adjuntos) adjunto.id: adjunto.bytes.length}.values
        .fold(0, (total, bytes) => total + bytes);

/// Al sincronizar, los adjuntos recibidos que este dispositivo liberó solo se
/// recuperan si alguna nota vuelve a mencionarlos. Los que ya están aquí se
/// conservan siempre.
List<Adjunto> adjuntosRecibidos({
  required Iterable<Adjunto> locales,
  required Iterable<Adjunto> remotos,
  required Set<String> liberados,
  required Iterable<Nota> notas,
}) {
  final mencionados = {for (final nota in notas) ...nota.idsAdjuntos};
  return {
    for (final adjunto in locales) adjunto.id: adjunto,
    for (final adjunto in remotos)
      if (!liberados.contains(adjunto.id) || mencionados.contains(adjunto.id))
        adjunto.id: adjunto,
  }.values.toList();
}
