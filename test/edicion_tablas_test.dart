import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:notekat/dominio/formatos_markdown.dart';
import 'package:notekat/interfaz/edicion/edicion_tablas.dart';
import 'package:notekat/interfaz/edicion/operaciones_markdown.dart';

/// El texto con el cursor en «‸», o con lo que hay entre dos seleccionado.
TextEditingValue valor(String marcado) {
  final inicio = marcado.indexOf('‸');
  final fin = marcado.lastIndexOf('‸');
  return TextEditingValue(
    text: marcado.replaceAll('‸', ''),
    selection: inicio == fin
        ? TextSelection.collapsed(offset: inicio)
        : TextSelection(baseOffset: inicio, extentOffset: fin - 1),
  );
}

String marcado(TextEditingValue? valor) {
  if (valor == null) return 'nulo';
  final s = valor.selection;
  return s.isCollapsed
      ? valor.text.replaceRange(s.start, s.start, '‸')
      : valor.text.replaceRange(
          s.start,
          s.end,
          '‸${s.textInside(valor.text)}‸',
        );
}

String aplicar(String texto, AccionTabla accion, {bool comaDecimal = true}) =>
    marcado(
      EdicionTablas.aplicar(valor(texto), accion, comaDecimal: comaDecimal),
    );

/// Las celdas tal como salen en la lectura.
List<List<String>> leida(String texto) {
  final filas = <List<String>>[];
  void recorrer(md.Node nodo) {
    if (nodo is! md.Element) return;
    if (nodo.tag == 'tr') {
      filas.add([for (final celda in nodo.children!) celda.textContent]);
    } else {
      nodo.children?.forEach(recorrer);
    }
  }

  FormatosMarkdown.analizar(texto).forEach(recorrer);
  return filas;
}

void main() {
  const tabla =
      'Antes\n\n| Fruta | Kilos |\n| --- | --: |\n| Pera | 3‸ |\n| Uva | 12 |\n\nDespués';

  test('Reconoce la tabla del cursor y solo ella', () {
    final hallada = TablaEnTexto.en(valor(tabla))!;
    expect((hallada.filas, hallada.columnas), (3, 2));
    expect((hallada.fila, hallada.columna), (1, 1));
    expect(hallada.alineacion, AlineacionColumna.derecha);

    for (final fuera in [
      'Uno | dos‸',
      '‸Antes\n\n| a |\n| --- |',
      '| a |\n| --- |\n\n| suelta‸ |',
      // Cabecera y guiones con distinto número de celdas no son una tabla.
      '| a | b |\n| --- |\n| c‸ |',
      '```\n| a |\n| --- |\n| b‸ |\n```',
      // La selección se sale de la tabla.
      '‸Antes\n\n| a |\n| --- |\n| b‸ |',
    ]) {
      expect(TablaEnTexto.en(valor(fuera)), isNull, reason: fuera);
    }
  });

  test('Lee barras escapadas, filas sin barras y tablas dentro de citas', () {
    final escapada = TablaEnTexto.en(valor('a | b\n--- | ---\nx \\| y | z‸'))!;
    expect((escapada.fila, escapada.columna), (1, 1));
    expect(
      aplicar(
        '> | a | b |\n> | --- | --- |\n> | c‸ | d |',
        AccionTabla.filaDebajo,
      ),
      '> | a   | b   |\n> | --- | --- |\n> | c   | d   |\n> | ‸    |     |',
    );
  });

  test('Inserta, duplica, mueve y elimina filas', () {
    expect(
      aplicar(tabla, AccionTabla.filaDebajo),
      'Antes\n\n| Fruta | Kilos |\n| ----- | ----: |\n| Pera  |     3 |\n'
      '|       | ‸      |\n| Uva   |    12 |\n\nDespués',
    );
    expect(leida(valor(aplicar(tabla, AccionTabla.duplicarFila)).text), [
      ['Fruta', 'Kilos'],
      ['Pera', '3'],
      ['Pera', '3'],
      ['Uva', '12'],
    ]);
    final bajada = EdicionTablas.aplicar(valor(tabla), AccionTabla.bajarFila)!;
    expect(leida(bajada.text)[2], ['Pera', '3']);
    // El cursor sigue en su celda, y volver a subirla la deja donde estaba.
    expect(TablaEnTexto.en(bajada)!.fila, 2);
    final subida = EdicionTablas.aplicar(bajada, AccionTabla.subirFila)!;
    expect(leida(subida.text)[1], ['Pera', '3']);
    expect(leida(valor(aplicar(tabla, AccionTabla.eliminarFila)).text), [
      ['Fruta', 'Kilos'],
      ['Uva', '12'],
    ]);
  });

  test('La cabecera no se elimina, no se mueve y sigue siendo la primera', () {
    const cabecera = '| a‸ | b |\n| --- | --- |\n| 1 | 2 |';
    for (final accion in [
      AccionTabla.eliminarFila,
      AccionTabla.subirFila,
      AccionTabla.bajarFila,
    ]) {
      expect(aplicar(cabecera, accion), 'nulo');
    }
    expect(leida(valor(aplicar(cabecera, AccionTabla.filaEncima)).text), [
      ['a', 'b'],
      ['', ''],
      ['1', '2'],
    ]);
  });

  test('Inserta, mueve, alinea y elimina columnas', () {
    expect(leida(valor(aplicar(tabla, AccionTabla.columnaIzquierda)).text)[1], [
      'Pera',
      '',
      '3',
    ]);
    expect(
      aplicar(tabla, AccionTabla.moverIzquierda),
      'Antes\n\n| Kilos | Fruta |\n| ----: | ----- |\n|     3‸ | Pera  |\n'
      '|    12 | Uva   |\n\nDespués',
    );
    expect(aplicar(tabla, AccionTabla.moverDerecha), 'nulo');
    expect(
      aplicar('| a‸ |\n| --- |\n| b |', AccionTabla.alinearCentro),
      '|  a‸  |\n| :-: |\n|  b  |',
    );
    // La misma otra vez la quita.
    expect(
      aplicar('| a‸ |\n| :-: |', AccionTabla.alinearCentro),
      '| a‸   |\n| --- |',
    );
    expect(leida(valor(aplicar(tabla, AccionTabla.eliminarColumna)).text), [
      ['Fruta'],
      ['Pera'],
      ['Uva'],
    ]);
    expect(aplicar('| a‸ |\n| --- |', AccionTabla.eliminarColumna), 'nulo');
  });

  test('Ordena por valor los números y sin tildes los textos', () {
    List<String> orden(
      List<String> celdas, {
      AccionTabla accion = AccionTabla.ordenarAscendente,
      bool comaDecimal = true,
    }) => [
      for (final fila in leida(
        valor(
          aplicar(
            '| t‸ |\n| --- |\n${celdas.map((c) => '| $c |').join('\n')}',
            accion,
            comaDecimal: comaDecimal,
          ),
        ).text,
      ).skip(1))
        fila.single,
    ];
    expect(orden(['12', '3', '', '-1']), ['-1', '3', '12', '']);
    expect(orden(['12', '', '3'], accion: AccionTabla.ordenarDescendente), [
      '12',
      '3',
      '',
    ]);
    expect(orden(['zumo', 'Árbol', 'casa']), ['Árbol', 'casa', 'zumo']);
    // Signo decimal: lo dicen las demás cifras o, si no, el idioma.
    expect(orden(['1.500', '900']), ['900', '1.500']);
    expect(orden(['1.500', '900'], comaDecimal: false), ['1.500', '900']);
    expect(orden(['1.200,50 €', '30 €', '4,5 €']), [
      '4,5 €',
      '30 €',
      '1.200,50 €',
    ]);
    expect(orden(['10.5', '9.25']), ['9.25', '10.5']);
    // Una versión no es un número.
    expect(orden(['2.0.0', '1.10.0']), ['1.10.0', '2.0.0']);
  });

  test('Conserva lo escrito en filas cortas y largas, y las barras', () {
    final texto = valor(
      aplicar(
        '| a‸ | b |\n| --- | --- |\n| 1 |\n| 1 | 2 | sobra |\n| x \\| y | z |',
        AccionTabla.columnaDerecha,
      ),
    ).text;
    expect(texto, contains('sobra'));
    expect(texto, contains(r'x \| y'));
    expect(leida(texto)[1], ['1', '', '']);
  });

  test('Una tabla ancha no se rellena con espacios', () {
    final larga = 'palabra ' * 12;
    expect(
      aplicar(
        '| a‸ | b |\n| --- | --- |\n| $larga | c |',
        AccionTabla.filaDebajo,
      ),
      '| a | b |\n| --- | --- |\n| ‸ |  |\n| ${larga.trim()} | c |',
    );
  });

  test('Eliminar la tabla no deja líneas en blanco de más', () {
    expect(aplicar(tabla, AccionTabla.eliminarTabla), 'Antes\n\n‸Después');
  });

  test('Tab recorre las celdas y añade una fila tras la última', () {
    var v = valor('| ‸a | b |\n| --- | --- |\n| c |  |');
    final paradas = <String>[];
    for (var i = 0; i < 4; i++) {
      v = EdicionTablas.pasarCelda(v)!;
      paradas.add(marcado(v));
    }
    expect(paradas, [
      '| a | ‸b‸ |\n| --- | --- |\n| c |  |',
      '| a | b |\n| --- | --- |\n| ‸c‸ |  |',
      '| a | b |\n| --- | --- |\n| c | ‸ |',
      '| a   | b   |\n| --- | --- |\n| c   |     |\n| ‸    |     |',
    ]);
    v = EdicionTablas.pasarCelda(v, atras: true)!;
    expect(TablaEnTexto.en(v)!.columna, 1);
    // En la primera celda se queda.
    v = valor('| ‸a | b |\n| --- | --- |');
    expect(
      marcado(EdicionTablas.pasarCelda(v, atras: true)),
      '| ‸a‸ | b |\n| --- | --- |',
    );
    expect(EdicionTablas.pasarCelda(valor('sin ‸tabla')), isNull);
  });

  test('Intro baja de celda, añade fila y sale desde una vacía', () {
    TextEditingValue intro(String texto) {
      final antes = valor(texto);
      final i = antes.selection.start;
      return const ContinuadorListas().formatEditUpdate(
        antes,
        TextEditingValue(
          text: antes.text.replaceRange(i, i, '\n'),
          selection: TextSelection.collapsed(offset: i + 1),
        ),
      );
    }

    expect(
      marcado(intro('| a | b‸ |\n| --- | --- |\n| c | d |')),
      '| a | b |\n| --- | --- |\n| c | d‸ |',
    );
    final nueva = intro('| a |\n| --- |\n| c‸ |');
    expect(marcado(nueva), '| a   |\n| --- |\n| c   |\n| ‸    |');
    expect(marcado(intro(marcado(nueva))), '| a   |\n| --- |\n| c   |\n\n‸');
    // A mano, al final de la línea, el salto es el de siempre.
    expect(marcado(intro('| a |\n| --- |‸')), '| a |\n| --- |\n‸');
    expect(
      marcado(intro('| a |\n| --- |\n| c |‸')),
      '| a |\n| --- |\n| c |\n‸',
    );
    // Dentro de una cita, la tabla manda sobre la continuación de la cita.
    expect(
      marcado(intro('> | a‸ |\n> | --- |\n> | c |')),
      '> | a |\n> | --- |\n> | c‸ |',
    );
  });
}
