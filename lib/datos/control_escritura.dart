import 'package:flutter/foundation.dart';

import '../dominio/boveda.dart';
import '../idiomas/gestor_idiomas.dart';

/// Un almacenamiento que pueden abrir a la vez varias pestañas: solo escribe
/// la que tiene la última revisión; las demás quedan en solo lectura hasta que
/// toman el control. Avisa a quien escucha cuando cambia [soloLectura].
abstract interface class ControlEscritura implements Listenable {
  bool get soloLectura;

  /// Vuelve a mirar si otra pestaña ha escrito después; si es así, esta pasa
  /// a solo lectura.
  Future<void> comprobar();

  /// Aparta como copias las notas de [pendiente] que no se habían guardado y
  /// deja a las demás pestañas sin permiso para escribir. Hasta volver a
  /// cargar, esta tampoco escribe: lo que tiene en memoria es anterior.
  Future<void> tomarControl([Boveda? pendiente]);
}

/// Aviso entre pestañas del mismo navegador de que ha cambiado la revisión.
abstract interface class CanalPestanas {
  Stream<void> get avisos;
  void avisar();
  void cerrar();
}

/// Otra pestaña ha escrito en la bóveda después de que esta la leyera.
class ControlPerdido implements Exception {
  const ControlPerdido();

  @override
  String toString() => t(
    'Otra pestaña ha guardado cambios en esta bóveda. Esta queda en solo lectura y lo que no se había guardado se conserva como copia.',
  );
}
