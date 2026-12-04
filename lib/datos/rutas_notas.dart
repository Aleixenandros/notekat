import '../dominio/espacio.dart';
import '../dominio/nota.dart';
import '../dominio/ruta_carpeta.dart';

/// Dónde va cada nota dentro de la bóveda en disco:
/// `notes/<espacio>/<carpeta>/<título>.md`. El nombre del archivo solo sirve
/// para encontrarlo a mano; la nota se reconoce por el identificador de su
/// cabecera YAML.
abstract final class RutasNotas {
  static const raiz = 'notes';

  /// Carpeta del espacio principal cuando no tiene nombre. No se traduce: la
  /// ruta no debe cambiar con el idioma.
  static const principal = 'Principal';

  static const _maximo = 100;
  static final _prohibidos = RegExp(r'[<>:"/\\|?*\x00-\x1F\x7F]');
  static final _reservados = RegExp(
    r'^(con|prn|aux|nul|com[0-9]|lpt[0-9])$',
    caseSensitive: false,
  );

  /// Un nombre válido en Windows, macOS, Linux, Android e iOS.
  static String segmento(String texto) {
    var nombre = texto.replaceAll(_prohibidos, '_').trim();
    if (nombre.length > _maximo) nombre = nombre.substring(0, _maximo).trim();
    // Windows no admite punto ni espacio al final.
    nombre = nombre.replaceFirst(RegExp(r'[. ]+$'), '');
    // Un punto inicial lo ocultaría; «.» y «..» serían otra carpeta.
    if (nombre.startsWith('.')) nombre = '_${nombre.substring(1)}';
    if (nombre.isEmpty) nombre = '_';
    if (_reservados.hasMatch(nombre.split('.').first)) nombre = '${nombre}_';
    return nombre;
  }

  /// La forma de comparar rutas: macOS y Windows no distinguen mayúsculas.
  static String clave(String ruta) => ruta.toLowerCase();

  /// Nombre de carpeta de cada espacio, sin repetir.
  static Map<String, String> carpetasEspacios(List<Espacio> espacios) {
    final nombres = {
      Espacio.idPrincipal: '',
      for (final espacio in espacios) espacio.id: espacio.nombre,
    };
    final usadas = <String>{};
    return {
      for (final MapEntry(key: id, value: nombre) in nombres.entries)
        id: _libre(
          segmento(
            nombre.trim().isEmpty && id == Espacio.idPrincipal
                ? principal
                : nombre.trim().isEmpty
                ? id
                : nombre,
          ),
          usadas,
        ),
    };
  }

  static String _libre(String base, Set<String> usadas, [String fin = '']) {
    var nombre = '$base$fin';
    for (var i = 2; !usadas.add(clave(nombre)); i++) {
      nombre = '$base ($i)$fin';
    }
    return nombre;
  }

  /// Carpeta, relativa a la bóveda y con `/`, de una carpeta de un espacio.
  static String carpeta(String espacio, String ruta) => [
    raiz,
    espacio,
    for (final parte in RutaCarpeta.partes(ruta))
      if (parte.trim().isNotEmpty) segmento(parte),
  ].join('/');

  /// Ruta de cada nota. Una nota conserva la que ya tiene si sigue siendo la
  /// suya; las demás toman la siguiente libre con « (2)», « (3)»… Nunca se
  /// usan las de [ocupadas], como archivos que no se han podido leer.
  static Map<String, String> asignar(
    List<Nota> notas,
    List<Espacio> espacios, {
    Map<String, String> actuales = const {},
    Set<String> ocupadas = const {},
  }) {
    final carpetas = carpetasEspacios(espacios);
    final usadas = {for (final ruta in ocupadas) clave(ruta)};
    String base(Nota nota) =>
        '${carpeta(carpetas[nota.espacio] ?? carpetas[Espacio.idPrincipal]!, nota.carpeta)}'
        '/${segmento(nota.titulo)}';
    final rutas = <String, String>{};
    // Primero las que ya están donde les toca, para que no las desplace otra.
    final pendientes = <Nota>[];
    for (final nota in notas) {
      final actual = actuales[nota.id];
      final propia = base(nota);
      if (actual != null &&
          _esVariante(actual, propia) &&
          usadas.add(clave(actual))) {
        rutas[nota.id] = actual;
      } else {
        pendientes.add(nota);
      }
    }
    // El resto, en un orden estable.
    pendientes.sort((a, b) {
      final fecha = a.creadaEl.compareTo(b.creadaEl);
      return fecha != 0 ? fecha : a.id.compareTo(b.id);
    });
    for (final nota in pendientes) {
      rutas[nota.id] = _libre(base(nota), usadas, '.md');
    }
    return rutas;
  }

  /// [ruta] es `base.md` o `base (n).md`.
  static bool _esVariante(String ruta, String base) {
    if (ruta == '$base.md') return true;
    if (!ruta.startsWith('$base (') || !ruta.endsWith(').md')) return false;
    final numero = ruta.substring(base.length + 2, ruta.length - 4);
    final n = int.tryParse(numero);
    return n != null && n >= 2;
  }
}
