import '../dominio/adjunto.dart';
import '../dominio/conflictos.dart';
import '../dominio/nota.dart';
import 'controlador_boveda.dart';

/// Lo que espera a que alguien lo mire, porque Notekat no lo resuelve solo.
/// Lo que ha pasado con los archivos de este dispositivo va aparte de lo que
/// viene de la copia remota: un guardado correcto no dice nada de la
/// sincronización, ni al revés.
class CambiosPorRevisar {
  const CambiosPorRevisar({
    this.copiasExternas = const [],
    this.borradasFuera = const [],
    this.adjuntosAusentes = const [],
    this.archivosSinLeer = const [],
    this.conflictos = const [],
  });

  factory CambiosPorRevisar.de(ControladorBoveda controlador) {
    final parejas = parejasEnConflicto(controlador.todasLasNotas);
    final ausentes = controlador.adjuntosAusentes;
    final idsAusentes = {for (final adjunto in ausentes) adjunto.id};
    return CambiosPorRevisar(
      copiasExternas: [
        for (final pareja in parejas)
          if (pareja.externa) pareja,
      ],
      borradasFuera: controlador.borradasFuera,
      adjuntosAusentes: ausentes,
      // El repositorio también cuenta entre lo no leído los adjuntos que
      // faltan: aquí cada uno sale una vez, con su nombre.
      archivosSinLeer: [
        for (final ruta in controlador.archivosIgnorados)
          if (!_esAdjunto(ruta, idsAusentes)) ruta,
      ],
      conflictos: [
        for (final pareja in parejas)
          if (!pareja.externa) pareja,
      ],
    );
  }

  /// Notas que cambiaron aquí y con otra aplicación a la vez: la versión de
  /// fuera es la copia.
  final List<ParejaConflicto> copiasExternas;

  /// Notas en la papelera porque su archivo se borró fuera de Notekat.
  final List<Nota> borradasFuera;

  /// Adjuntos con ficha cuyo archivo falta o está incompleto.
  final List<AdjuntoAusente> adjuntosAusentes;

  /// Archivos de la bóveda que no se han podido leer.
  final List<String> archivosSinLeer;

  /// Notas con otra versión llegada al sincronizar.
  final List<ParejaConflicto> conflictos;

  /// Lo que atañe a lo guardado en este dispositivo.
  int get locales =>
      copiasExternas.length +
      borradasFuera.length +
      adjuntosAusentes.length +
      archivosSinLeer.length;

  /// Lo que atañe a la copia remota.
  int get remotos => conflictos.length;

  int get total => locales + remotos;

  static final _separador = RegExp(r'[\\/]');

  static bool _esAdjunto(String ruta, Set<String> ids) {
    if (ids.isEmpty) return false;
    final partes = ruta.split(_separador);
    return partes.length >= 2 &&
        partes[partes.length - 2] == 'attachments' &&
        ids.contains(partes.last);
  }
}
