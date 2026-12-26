import 'clave_busqueda.dart';

/// Un trozo de texto que coincide con lo buscado: de [inicio] a [fin], sin
/// incluir este.
typedef TramoCoincidente = ({int inicio, int fin});

/// Las palabras de [consulta], como las compara la búsqueda de notas: sin
/// mayúsculas ni tildes.
List<String> palabrasBusqueda(String consulta) => [
  for (final palabra in claveBusqueda(consulta).split(RegExp(r'\s+')))
    if (palabra.isNotEmpty) palabra,
];

/// Dónde aparece en [texto] cada uno de [terminos], ya pasados por
/// [claveBusqueda], en el orden del texto. Las posiciones valen en el
/// original. Dos coincidencias no se solapan: gana la que empieza antes y,
/// si empiezan a la vez, la más larga.
List<TramoCoincidente> coincidenciasEn(
  String texto,
  Iterable<String> terminos,
) {
  final clave = claveBusqueda(texto);
  final halladas = <TramoCoincidente>[];
  for (final termino in terminos.toSet()) {
    if (termino.isEmpty) continue;
    final patron = patronClave(termino);
    for (
      var tramo = patron.allMatches(clave).firstOrNull;
      tramo != null;
      tramo = patron.allMatches(clave, tramo.start + 1).firstOrNull
    ) {
      halladas.add((inicio: tramo.start, fin: tramo.end));
    }
  }
  halladas.sort((a, b) {
    final orden = a.inicio.compareTo(b.inicio);
    return orden != 0 ? orden : b.fin.compareTo(a.fin);
  });
  final resultado = <TramoCoincidente>[];
  for (final tramo in halladas) {
    if (resultado.isEmpty || tramo.inicio >= resultado.last.fin) {
      resultado.add(tramo);
    }
  }
  return resultado;
}
