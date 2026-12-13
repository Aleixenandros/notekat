import 'package:markdown/markdown.dart' as md;

import 'formatos_markdown.dart';

/// Casillas `- [ ]` de una nota en el orden en que el renderizador las crea:
/// las anidadas, antes que la que las contiene.
abstract final class Casillas {
  static const sintaxis = <md.BlockSyntax>[
    _ListaConCasillas(),
    _ListaOrdenadaConCasillas(),
  ];

  static List<bool> estados(String contenido) => [
    for (final casilla in _casillas(contenido)) casilla.marcada,
  ];

  static final _notaAlPie = RegExp(r'\[\^[^\]\n]+\]:');

  /// Las casillas en el orden del renderizador, cada una con el puesto que
  /// ocupa en el texto, donde la que contiene a otras va antes que ellas.
  ///
  /// Las crean las listas, así que basta con los bloques: analizar además el
  /// texto de cada línea costaba la mayor parte del tiempo en una nota larga.
  /// Con notas al pie sí hace falta entero, porque al terminar se recolocan y
  /// se quitan las que nadie cita, con las casillas que lleven dentro.
  static List<({bool marcada, int enTexto})> _casillas(String contenido) {
    final resultado = <({bool marcada, int enTexto})>[];
    var siguiente = 0;
    void visitar(md.Node nodo) {
      if (nodo is! md.Element) return;
      final primero = nodo.children?.firstOrNull;
      final marcada =
          nodo.tag == 'li' &&
              primero is md.Element &&
              primero.attributes['type'] == 'checkbox'
          ? primero.attributes.containsKey('checked')
          : null;
      final enTexto = marcada == null ? -1 : siguiente++;
      nodo.children?.forEach(visitar);
      if (marcada != null) {
        resultado.add((marcada: marcada, enTexto: enTexto));
      }
    }

    final nodos = _notaAlPie.hasMatch(contenido)
        ? FormatosMarkdown.analizar(contenido, bloques: sintaxis)
        : FormatosMarkdown.analizarBloques(contenido, bloques: sintaxis);
    nodos.forEach(visitar);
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
    final originales = _casillas(contenido);
    if (originales.isEmpty) return null;
    // El renderizador puede repetir el recorrido sin reiniciar la cuenta.
    final buscada = indice % originales.length;
    // Cada prueba vuelve a analizar la nota: se empieza por la candidata que
    // ocupa en el texto el puesto de la buscada, que es ella salvo que antes
    // haya algo que solo parezca una casilla, y se sigue por las de alrededor.
    final candidatas = _candidata.allMatches(contenido).toList();
    final puesto = originales[buscada].enTexto;
    final orden = List.generate(candidatas.length, (i) => i)
      ..sort((a, b) => (a - puesto).abs().compareTo((b - puesto).abs()));
    for (final candidata in orden.map((i) => candidatas[i])) {
      final propuesta = contenido.replaceRange(
        candidata.end - 2,
        candidata.end - 1,
        candidata[1] == ' ' ? 'x' : ' ',
      );
      final nuevos = _casillas(propuesta);
      if (nuevos.length != originales.length) continue;
      final cambios = [
        for (var i = 0; i < nuevos.length; i++)
          if (nuevos[i].marcada != originales[i].marcada) i,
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
