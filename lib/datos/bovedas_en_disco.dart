import '../dominio/nota.dart';

/// Lo que otra aplicación ha cambiado en los archivos de las notas desde que
/// Notekat los leyó o los escribió.
class CambiosExternos {
  const CambiosExternos({
    this.modificadas = const [],
    this.desaparecidas = const {},
    this.enConflicto = const {},
    this.sinArchivo = const {},
  });

  /// Las notas tal como están ahora en su archivo. Una nota que Notekat no
  /// conocía (copiada de otra bóveda, por ejemplo) también llega aquí.
  final List<Nota> modificadas;

  /// Notas cuyo archivo ya no está en ninguna parte de la bóveda.
  final Set<String> desaparecidas;

  /// De las [modificadas], las que también habían cambiado aquí: su archivo
  /// era distinto del que Notekat dejó y no se pisó al guardar. Hay que
  /// conservar las dos versiones.
  final Set<String> enConflicto;

  /// Notas que siguen en la bóveda pero cuyo archivo tiene ahora otra cosa:
  /// hay que volver a guardarlas para que tengan uno.
  final Set<String> sinArchivo;

  bool get vacios =>
      modificadas.isEmpty && desaparecidas.isEmpty && sinArchivo.isEmpty;
}

/// Una bóveda guardada en archivos que otras aplicaciones pueden abrir y
/// cambiar mientras Notekat está abierto.
abstract interface class BovedaEnDisco {
  /// Avisa, agrupando las ráfagas, de que algo ha cambiado en las carpetas de
  /// las notas. Lo que ha cambiado lo dice [leerCambiosExternos].
  Stream<void> get avisosDisco;

  /// Lee lo cambiado desde la última vez. Con [completo] repasa todos los
  /// archivos y compara su contenido; si no, solo aquellos de los que el
  /// sistema ha avisado.
  Future<CambiosExternos> leerCambiosExternos({bool completo = false});

  /// El último guardado ha dejado algo sin escribir porque en su archivo hay
  /// algo que Notekat no ha leído todavía. Tras [leerCambiosExternos] y
  /// aplicar lo que traiga, hay que guardar otra vez.
  bool get hayCambiosSinLeer;
}
