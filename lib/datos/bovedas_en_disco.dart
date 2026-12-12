import '../dominio/nota.dart';

/// Lo que otra aplicación ha cambiado en los archivos de las notas desde que
/// Notekat los leyó o los escribió.
class CambiosExternos {
  const CambiosExternos({
    this.modificadas = const [],
    this.desaparecidas = const {},
  });

  /// Las notas tal como están ahora en su archivo. Una nota que Notekat no
  /// conocía (copiada de otra bóveda, por ejemplo) también llega aquí.
  final List<Nota> modificadas;

  /// Notas cuyo archivo ya no está en ninguna parte de la bóveda.
  final Set<String> desaparecidas;

  bool get vacios => modificadas.isEmpty && desaparecidas.isEmpty;
}

/// Una bóveda guardada en archivos que otras aplicaciones pueden abrir y
/// cambiar mientras Notekat está abierto.
abstract interface class BovedaEnDisco {
  /// Avisa, agrupando las ráfagas, de que algo ha cambiado en las carpetas de
  /// las notas. Lo que ha cambiado lo dice [leerCambiosExternos].
  Stream<void> get avisosDisco;

  /// Lee lo cambiado desde la última vez. Con [completo] repasa todos los
  /// archivos; si no, solo aquellos de los que el sistema ha avisado.
  Future<CambiosExternos> leerCambiosExternos({bool completo = false});
}
