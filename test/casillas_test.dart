import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:notekat/dominio/casillas.dart';
import 'package:notekat/dominio/formatos_markdown.dart';

/// Las casillas tal como las pinta la lectura, que analiza la nota entera:
/// la referencia con la que se compara el análisis rápido.
List<bool> _pintadas(String contenido) {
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

  FormatosMarkdown.analizar(
    contenido,
    bloques: Casillas.sintaxis,
  ).forEach(visitar);
  return resultado;
}

/// Una nota inventada con listas anidadas, citas, código, notas al pie y
/// texto que solo parece una casilla.
String _notaAlAzar(Random azar) {
  final lineas = <String>[];
  String casilla() =>
      azar.nextBool() ? '[ ]' : (azar.nextBool() ? '[x]' : '[X]');
  String marca() => const ['-', '*', '+', '1.', '2)'][azar.nextInt(5)];
  for (var bloque = 0, total = 3 + azar.nextInt(8); bloque < total; bloque++) {
    switch (azar.nextInt(9)) {
      case 0:
        lineas.addAll(['```', '- ${casilla()} en código', '```']);
      case 1:
        lineas.addAll(['> - ${casilla()} citada', '>   - ${casilla()} hija']);
      case 2:
        lineas.add('${casilla()} suelta, sin lista');
      case 3:
        // Con líneas en blanco entre los elementos.
        lineas.addAll(['- ${casilla()} una', '', '- ${casilla()} otra']);
      case 4:
        lineas.addAll([
          'Texto con una nota[^n$bloque].',
          '',
          '[^n$bloque]: Al pie.',
          '    - ${casilla()} dentro de la nota al pie',
        ]);
      case 5:
        // Una nota al pie que nadie cita no se pinta.
        lineas.addAll(['[^suelta$bloque]: Sin cita.', '', '- ${casilla()} x']);
      case 6:
        lineas.addAll(['## Título $bloque', 'Un párrafo con `- [ ] código`.']);
      default:
        final hondo = 1 + azar.nextInt(4);
        for (var nivel = 0; nivel < hondo; nivel++) {
          final sangria = '   ' * nivel;
          lineas.add('$sangria${marca()} ${casilla()} nivel $nivel **x**');
          if (azar.nextInt(3) == 0) {
            lineas.add('$sangria   texto de continuación');
          }
        }
        if (azar.nextBool()) lineas.add('- ${casilla()} hermana');
    }
    lineas.add('');
  }
  return lineas.join(azar.nextInt(5) == 0 ? '\r\n' : '\n');
}

void main() {
  test('Cambia solo la casilla pulsada, en el orden del renderizador', () {
    const texto = '- [ ] padre\n  - [x] hija\n- [ ] otra\n\n1. [X] numerada\n';
    // La anidada se crea antes que la que la contiene.
    expect(Casillas.estados(texto), [true, false, false, true]);
    expect(Casillas.alternar(texto, 0), texto.replaceFirst('[x]', '[ ]'));
    expect(
      Casillas.alternar(texto, 1),
      texto.replaceFirst('[ ] padre', '[x] padre'),
    );
    expect(
      Casillas.alternar(texto, 2),
      texto.replaceFirst('[ ] otra', '[x] otra'),
    );
    expect(Casillas.alternar(texto, 3), texto.replaceFirst('[X]', '[ ]'));
    // Un segundo recorrido sin reiniciar la cuenta apunta a la misma.
    expect(Casillas.alternar(texto, 4), Casillas.alternar(texto, 0));
  });

  test('No toca código ni texto parecido', () {
    const texto =
        '```\n- [ ] código\n```\n\n[ ] suelto\n\n> - [ ] citada\r\n\n- [ ] suelta\n\n- [ ] separada\n';
    expect(Casillas.estados(texto), [false, false, false]);
    expect(
      Casillas.alternar(texto, 0),
      texto.replaceFirst('[ ] citada', '[x] citada'),
    );
    expect(
      Casillas.alternar(texto, 2),
      texto.replaceFirst('[ ] separada', '[x] separada'),
    );
    expect(Casillas.alternar('```\n- [ ] a\n```', 0), isNull);
  });

  // TEC-02: las casillas se cuentan sin analizar el texto de cada línea.
  test('El análisis rápido ve las mismas casillas que la lectura', () {
    for (final texto in [
      '',
      'Sin casillas',
      '- [ ] a\n  1. [x] b\n     * [ ] c\n- [X] d',
      '> - [ ] citada\n> - [x] otra\n\n- [ ] fuera',
      '- [ ] una\n\n- [x] separada\n\n  con un párrafo',
      'Cita[^1].\n\n[^1]: Al pie.\n    - [x] dentro\n\n- [ ] fuera',
      '[^nadie]: Sin cita.\n    - [x] no se pinta\n\n- [ ] sí',
      '<!-- - [x] no -->\n\n- [ ] sí',
      '---\ntitle: x\n---\n\n- [ ] tras la cabecera',
    ]) {
      expect(Casillas.estados(texto), _pintadas(texto), reason: texto);
    }
  });

  test('En notas de todo tipo cambia la casilla pulsada y solo esa', () {
    final azar = Random(20261212);
    var probadas = 0;
    for (var i = 0; i < 150; i++) {
      final texto = _notaAlAzar(azar);
      final antes = _pintadas(texto);
      expect(Casillas.estados(texto), antes, reason: texto);
      for (var indice = 0; indice < antes.length; indice++) {
        final cambiado = Casillas.alternar(texto, indice);
        expect(cambiado, isNotNull, reason: '$indice en\n$texto');
        // Un solo carácter distinto: la marca de la casilla.
        expect(cambiado!.length, texto.length);
        final distintos = [
          for (var c = 0; c < texto.length; c++)
            if (texto[c] != cambiado[c]) c,
        ];
        expect(distintos, hasLength(1), reason: '$indice en\n$texto');
        expect(_pintadas(cambiado), [
          for (var c = 0; c < antes.length; c++)
            c == indice ? !antes[c] : antes[c],
        ], reason: '$indice en\n$texto');
        probadas++;
      }
    }
    expect(probadas, greaterThan(500));
  });
}
