/// Una carpeta es una ruta de nombres separados por «/»: «Trabajo/Clientes».
abstract final class RutaCarpeta {
  static const separador = '/';

  /// Sin espacios ni barras sobrantes.
  static String normalizar(String ruta) => ruta
      .split(separador)
      .map((nombre) => nombre.trim())
      .where((nombre) => nombre.isNotEmpty)
      .join(separador);

  /// Los nombres antiguos con barras sueltas («A / B») no forman una ruta: se
  /// mantienen como una sola carpeta.
  static bool esRuta(String carpeta) => normalizar(carpeta) == carpeta;

  static List<String> partes(String carpeta) =>
      esRuta(carpeta) ? carpeta.split(separador) : [carpeta];

  static String nombre(String carpeta) => partes(carpeta).last;

  /// Vacía en las carpetas de la raíz.
  static String padre(String carpeta) {
    final todas = partes(carpeta);
    return todas.take(todas.length - 1).join(separador);
  }

  static int nivel(String carpeta) => partes(carpeta).length - 1;

  static String unir(String padre, String nombre) =>
      padre.isEmpty ? nombre : '$padre$separador$nombre';

  /// Las carpetas que contienen a [carpeta], de fuera adentro.
  static List<String> antecesoras(String carpeta) {
    final todas = partes(carpeta);
    return [
      for (var i = 1; i < todas.length; i++) todas.take(i).join(separador),
    ];
  }

  /// Si [carpeta] es [contenedora] o está dentro de ella.
  static bool contiene(String contenedora, String carpeta) =>
      carpeta == contenedora ||
      (esRuta(carpeta) && carpeta.startsWith('$contenedora$separador'));

  static String legible(String carpeta) => partes(carpeta).join(' › ');
}
