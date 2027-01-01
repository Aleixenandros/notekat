import 'aviso.dart';

/// Qué deja hacer el sistema con los avisos de Notekat.
enum PermisoAvisos {
  /// Todavía no se ha pedido, o se ha negado.
  denegado,

  /// Avisa, pero puede retrasarse: Android reserva la hora exacta a quien la
  /// permite aparte.
  aproximado,
  concedido,
}

/// Los textos de un aviso, ya en el idioma de la aplicación: el sistema los
/// enseña cuando Notekat puede no estar en marcha.
class TextosAviso {
  const TextosAviso({
    required this.detalle,
    required this.hecha,
    required this.posponer,
    required this.minutos,
    required this.canal,
    required this.explicacionCanal,
  });

  final String detalle;
  final String hecha;
  final String posponer;

  /// Cuánto se pospone.
  final int minutos;
  final String canal;
  final String explicacionCanal;
}

/// Los avisos del sistema donde corre Notekat.
abstract class CanalAvisos {
  /// Si el sistema enseña solo lo programado, también con Notekat cerrada. Si
  /// no, hay que llevar la cuenta aquí y solo avisa mientras está abierta.
  bool get programa;

  /// Falso si aquí no se puede avisar.
  Future<bool> iniciar(void Function(RespuestaAviso respuesta) alResponder);

  Future<PermisoAvisos> permiso();

  /// Pregunta si hace falta. Hay sistemas que solo preguntan una vez.
  Future<PermisoAvisos> pedirPermiso();

  /// Si se puede ir a los ajustes del sistema, donde se corrige un permiso
  /// negado.
  bool get abreAjustes;
  Future<void> abrirAjustes();

  /// Lleva a donde se permite avisar a la hora exacta.
  Future<PermisoAvisos> pedirHoraExacta();

  Future<void> programar(Aviso aviso, TextosAviso textos);
  Future<void> mostrar(Aviso aviso, TextosAviso textos);

  /// Quita un aviso, programado o a la vista.
  Future<void> retirar(int numero);

  /// Olvida lo programado, sin tocar lo que ya se está enseñando.
  Future<void> retirarProgramados();

  /// Lo que se ha respondido con Notekat cerrada.
  Future<List<RespuestaAviso>> respuestasPendientes();

  void cerrar();
}
