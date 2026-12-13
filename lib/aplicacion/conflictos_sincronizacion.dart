import '../dominio/conflictos.dart';
import 'controlador_boveda.dart';

export '../dominio/conflictos.dart';

/// Cómo se cierra una pareja en conflicto.
enum ResolucionConflicto {
  /// Queda la versión de este dispositivo; la recibida pasa al historial.
  local,

  /// Queda la versión recibida; la de este dispositivo pasa al historial.
  remota,

  /// Quedan las dos como notas distintas, como hasta ahora.
  ambas,

  /// Queda un texto combinado a mano; las dos pasan al historial.
  combinada,
}

/// Parejas que la sincronización ha dejado pendientes, en todos los espacios.
/// Con [externas], las que dejó otra aplicación al escribir el archivo de una
/// nota que aquí tenía cambios sin guardar.
List<ParejaConflicto> conflictosPendientes(
  ControladorBoveda controlador, {
  bool externas = false,
}) => [
  for (final pareja in parejasEnConflicto(controlador.todasLasNotas))
    if (pareja.externa == externas) pareja,
];

/// Aplica [resolucion] a [pareja]. Con [ResolucionConflicto.combinada] hace
/// falta [contenido]. Nada se borra: la versión descartada queda en el
/// historial de la nota original y la copia, en la papelera.
///
/// La copia se identifica por su id, que la sincronización deriva de la
/// versión recibida: una vez en la papelera, volver a sincronizar la conserva
/// allí y no crea otra.
void resolverConflicto(
  ControladorBoveda controlador,
  ParejaConflicto pareja,
  ResolucionConflicto resolucion, {
  String? contenido,
}) {
  final original = controlador.notaPorId(pareja.original.id);
  final copia = controlador.notaPorId(pareja.copia.id);
  if (original == null || copia == null) return;
  switch (resolucion) {
    case ResolucionConflicto.local:
      controlador.resolverConflicto(original.id, copia.id, original.contenido);
    case ResolucionConflicto.remota:
      controlador.resolverConflicto(original.id, copia.id, copia.contenido);
      // También el título que tenía en el otro dispositivo, si está libre.
      final titulo = tituloSinConflicto(copia);
      if (titulo != original.titulo) {
        controlador.renombrarNota(original.id, titulo);
      }
    case ResolucionConflicto.combinada:
      if (contenido == null) {
        throw ArgumentError.notNull('contenido');
      }
      controlador.resolverConflicto(original.id, copia.id, contenido);
    case ResolucionConflicto.ambas:
      // Sin la marca deja de ser una copia en conflicto, aquí y en los demás
      // dispositivos.
      final base = tituloSinConflicto(copia);
      var titulo = base;
      var sufijo = 2;
      while (true) {
        final ocupada = controlador.notaPorTitulo(
          titulo,
          espacio: copia.espacio,
        );
        if (ocupada == null || ocupada.id == copia.id) break;
        titulo = '$base (${sufijo++})';
      }
      controlador.renombrarNota(copia.id, titulo);
  }
}
