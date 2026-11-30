import '../dominio/boveda.dart';
import 'repositorio_boveda.dart';

/// Carpeta elegida para la bóveda o un espacio, ya comprobada.
typedef DestinoBoveda = ({String ruta, bool tieneBoveda});

/// Dónde se guardan la bóveda y sus espacios en este equipo. Solo existe donde
/// puede elegirse: Linux y Windows instalado. El portable la lleva junto a su
/// ejecutable; en macOS el aislamiento retira el acceso a la carpeta al cerrar
/// la aplicación, y en móvil y web el sistema decide el lugar.
abstract interface class UbicacionBoveda {
  String get actual;
  String get predeterminada;
  bool get personalizada;

  /// Carpeta propia del espacio, o nula si está con los demás.
  String? carpetaEspacio(String id);

  /// Lanza [FormatException], con un texto traducible, si no es utilizable.
  Future<DestinoBoveda> examinar(String carpeta);

  /// Prepara un destino vacío. Con [sustituir], lo que hubiera de una bóveda
  /// se aparta en una subcarpeta con la fecha.
  Future<TrasladoBoveda> preparar(String ruta, {required bool sustituir});

  /// Guarda el espacio en [ruta], o con los demás si es nula.
  Future<TrasladoBoveda> prepararEspacio(
    String id,
    String? ruta, {
    bool sustituir = false,
  });

  /// Recuerda una bóveda existente después de comprobar que se puede leer.
  Future<RepositorioBoveda> abrir(String ruta);

  /// Vuelve a la ubicación de fábrica sin tocar la bóveda elegida.
  Future<void> olvidar();
}

abstract interface class TrasladoBoveda {
  /// El que se usa después de confirmar.
  RepositorioBoveda get repositorio;
  Future<void> copiar(Boveda boveda);

  /// Relee lo copiado y, si está completo, recuerda la nueva ubicación.
  Future<void> confirmar(Boveda boveda);

  /// Retira lo copiado y devuelve a su sitio lo apartado.
  Future<void> deshacer();
}

/// La carpeta recordada no está: un disco sin conectar no debe acabar en una
/// bóveda nueva y vacía.
class UbicacionNoDisponible implements Exception {
  const UbicacionNoDisponible(this.ruta);
  final String ruta;
  @override
  String toString() => ruta;
}
