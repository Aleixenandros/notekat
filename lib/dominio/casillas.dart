import 'package:markdown/markdown.dart' as md;

import 'formatos_markdown.dart';

/// Casillas `- [ ]` de una nota en el orden en que el renderizador las crea:
/// las anidadas, antes que la que las contiene.
abstract final class Casillas {
  static const sintaxis = <md.BlockSyntax>[
    _ListaConCasillas(),
    _ListaOrdenadaConCasillas(),
  ];

  static List<bool> estados(String contenido) {
    final resultado = <bool>[];
    void visitar(md.Node nodo) {
      if (nodo is! md.Element) return;
      nodo.children?.forEach(visitar);
      final primero = nodo.children?.firstOrNull;
      if (nodo.tag == 'li' &&
          primero is md.Element &&
          primero.attributes['type'] == 'checkbox') {
        resultado.add(primero.attributes.containsKey('checked'));
      }
    }

    FormatosMarkdown.analizar(contenido, bloques: sintaxis).forEach(visitar);
    return resultado;
  }

  static final _candidata = RegExp(
    r'^(?:[ \t]|>)*(?:(?:[-+*]|\d{1,9}[.)])[ \t]+)*\[([ xX])\](?=[ \t])',
    multiLine: true,
  );

  /// Devuelve el contenido con la casilla cambiada, o `null` si no existe. Se
  /// comprueba que cambie esa y solo esa: un `[ ]` dentro de un bloque de
  /// código u otro texto parecido no se toca.
  static String? alternar(String contenido, int indice) {
    final originales = estados(contenido);
    if (originales.isEmpty) return null;
    // El renderizador puede repetir el recorrido sin reiniciar la cuenta.
    final buscada = indice % originales.length;
    // Cada prueba vuelve a analizar la nota entera: se empieza por las
    // candidatas cuyo orden en el texto está más cerca de la buscada, que
    // suele ser la primera o la segunda (las anidadas van antes que la suya).
    final candidatas = _candidata.allMatches(contenido).toList();
    final orden = List.generate(candidatas.length, (i) => i)
      ..sort((a, b) => (a - buscada).abs().compareTo((b - buscada).abs()));
    for (final candidata in orden.map((i) => candidatas[i])) {
      final propuesta = contenido.replaceRange(
        candidata.end - 2,
        candidata.end - 1,
        candidata[1] == ' ' ? 'x' : ' ',
      );
      final nuevos = estados(propuesta);
      if (nuevos.length != originales.length) continue;
      final cambios = [
        for (var i = 0; i < nuevos.length; i++)
          if (nuevos[i] != originales[i]) i,
      ];
      if (cambios.length == 1 && cambios.single == buscada) return propuesta;
    }
    return null;
  }
}

/// Con líneas en blanco entre elementos, la casilla queda dentro de un párrafo
/// y el renderizador pintaría una viñeta: se coloca al principio del elemento.
md.Node _destacar(md.Node lista) {
  for (final elemento in (lista as md.Element).children ?? const <md.Node>[]) {
    final hijos = elemento is md.Element ? elemento.children : null;
    final parrafo = hijos?.firstOrNull;
    if (parrafo is! md.Element || parrafo.tag != 'p') continue;
    final casilla = parrafo.children?.firstOrNull;
    if (casilla is md.Element && casilla.attributes['type'] == 'checkbox') {
      parrafo.children!.removeAt(0);
      hijos!.insert(0, casilla);
    }
  }
  return lista;
}

class _ListaConCasillas extends md.UnorderedListWithCheckboxSyntax {
  const _ListaConCasillas();
  @override
  md.Node parse(md.BlockParser parser) => _destacar(super.parse(parser));
}

class _ListaOrdenadaConCasillas extends md.OrderedListWithCheckboxSyntax {
  const _ListaOrdenadaConCasillas();
  @override
  md.Node parse(md.BlockParser parser) => _destacar(super.parse(parser));
}
