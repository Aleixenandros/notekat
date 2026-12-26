import 'clave_busqueda.dart';
import 'nota.dart';

/// Cuánto se parece [nota] a lo buscado. Manda el título; después, sus
/// apartados y etiquetas, y al final cuántas veces sale en el texto.
/// [palabras] ya han pasado por [claveBusqueda].
int relevancia(Nota nota, List<String> palabras) {
  if (palabras.isEmpty) return 0;
  final titulo = claveBusqueda(nota.titulo).trim();
  final cuerpo = claveBusqueda(nota.contenido);
  final frase = patronClave(palabras.join(' '));
  var puntos = 0;
  if (frase.matchAsPrefix(titulo) case final principio?) {
    puntos += principio.end == titulo.length ? 1000 : 600;
  } else if (titulo.contains(frase)) {
    puntos += 400;
  }
  if (palabras.length > 1 && cuerpo.contains(frase)) puntos += 60;
  final etiquetas = [for (final e in nota.etiquetas) claveBusqueda(e)];
  // Basta con las líneas que empiezan por «#»: analizar el Markdown de todas
  // las notas en cada pulsación sería lento.
  final apartados = _apartado
      .allMatches(cuerpo)
      .map((linea) => linea[1]!)
      .join('\n');
  for (final palabra in palabras) {
    final patron = patronClave(palabra);
    final enTitulo = patron.allMatches(titulo).firstOrNull;
    if (enTitulo != null) {
      final empieza =
          enTitulo.start == 0 || !_letra.hasMatch(titulo[enTitulo.start - 1]);
      puntos += empieza ? 160 : 100;
    }
    if (etiquetas.any((etiqueta) => etiqueta.contains(patron))) puntos += 50;
    if (apartados.contains(patron)) puntos += 40;
    puntos += patron.allMatches(cuerpo).take(15).length * 2;
  }
  return puntos;
}

final _apartado = RegExp(r'^ {0,3}#{1,6}[ \t]+(.+)$', multiLine: true);
final _letra = RegExp(r'[\p{L}\p{N}]', unicode: true);
