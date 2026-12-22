import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:notekat/dominio/formatos_markdown.dart';
import 'package:notekat/dominio/html_a_markdown.dart';
import 'package:notekat/interfaz/edicion/operaciones_markdown.dart';
import 'package:notekat/interfaz/edicion/portapapeles_html.dart';

String? convertir(String html) => HtmlAMarkdown.convertir(html)?.texto;

/// Cómo se lee en Notekat lo convertido.
String leido(String html) =>
    md.renderToHtml(FormatosMarkdown.analizar(convertir(html)!));

void main() {
  test('Sin formato no hay nada que convertir', () {
    for (final html in [
      '',
      'texto',
      '<meta charset="utf-8"><span style="color: red; font-weight: 400; '
          'text-decoration-style: solid">texto</span>',
      '<p>uno</p><p>dos * tres_</p>',
      // Una sola celda de una hoja de cálculo.
      '<table><tr><td>42</td></tr></table>',
      '<a href="https://ejemplo.es">https://ejemplo.es</a>',
      // Un editor de código copia sus colores.
      '<div style="font-family: \'Fira Code\', monospace; white-space: pre;">'
          '<div><span style="font-weight: bold">if</span> (a)</div></div>',
    ]) {
      expect(convertir(html), isNull, reason: html);
    }
  });

  test('Títulos, párrafos, citas y separadores', () {
    expect(
      convertir(
        '<h1><b>Plan</b></h1><p>Uno<br>dos</p><hr>'
        '<blockquote><p>Cita</p><p>Más</p></blockquote>',
      ),
      '# Plan\n\nUno\ndos\n\n---\n\n> Cita\n>\n> Más',
    );
  });

  test('Formato del texto con los espacios fuera de las marcas', () {
    expect(
      convertir(
        '<p>a<b> negrita </b>b <i>c</i> <s>d</s> <u>e</u> <mark>f</mark> '
        '<code>g`h</code> <b>x</b><b> y</b></p>',
      ),
      'a **negrita** b *c* ~~d~~ <u>e</u> ==f== ``g`h`` **x y**',
    );
    // Los estilos mandan sobre la etiqueta.
    expect(
      convertir(
        '<b style="font-weight:normal"><p><span style="font-weight:700">N</span>'
        ' <span style="font-style:italic">C</span></p></b>',
      ),
      '**N** *C*',
    );
  });

  test('Lo convertido se lee con el formato que tenía', () {
    for (final (origen, esperado) in [
      ('<b>Nota:</b>texto', '<p><strong>Nota</strong>:texto</p>'),
      ('a<b>(b)</b>c', '<p>a(<strong>b</strong>)c</p>'),
      ('<b>a</b><i>b</i>', '<p><strong>a</strong><em>b</em></p>'),
      ('<b>a <i>b</i></b>', '<p><strong>a <em>b</em></strong></p>'),
      ('<i>a <b>b</b></i>', '<p><em>a <strong>b</strong></em></p>'),
      (
        '<b>x</b> 2*3*4 a_b_c _d_ [[e]] `f` ~~g~~ ==h== &lt;u>i&lt;/u>',
        '<p><strong>x</strong> 2*3*4 a_b_c _d_ [[e]] `f` ~~g~~ ==h== '
            '<u>i</u></p>',
      ),
    ]) {
      final html = leido(origen);
      if (origen.contains('&lt;u>')) {
        // Las marcas escapadas se leen como texto.
        expect(
          FormatosMarkdown.analizar(convertir(origen)!).single.textContent,
          'x 2*3*4 a_b_c _d_ [[e]] `f` ~~g~~ ==h== <u>i</u>',
        );
        expect(html, isNot(contains('<em>')));
        expect(html, isNot(contains('<mark>')));
        expect(html, isNot(contains('<del>')));
        expect(html, isNot(contains('<code>')));
      } else {
        expect(html, esperado, reason: convertir(origen));
      }
    }
    // Lo que parece un título, una lista o una línea y no lo es.
    final nodos = FormatosMarkdown.analizar(
      convertir(
        '<p># a</p><p>- b</p><p>1. c</p><p>> d</p><p>e<br>===</p><p><b>f</b></p>',
      )!,
    );
    expect(nodos.map((n) => (n as md.Element).tag).toSet(), {'p'});
    expect(nodos.map((n) => n.textContent), [
      '# a',
      '- b',
      '1. c',
      '> d',
      'e\n===',
      'f',
    ]);
  });

  test('Enlaces e imágenes: solo direcciones de la web', () {
    expect(
      convertir(
        '<p><a href="https://ejemplo.es/a_(b)"><span style="text-decoration:'
        'underline">Ver [1]</span></a> y <a href="javascript:alert(1)">no</a> '
        '<img src="https://ejemplo.es/f.png" alt="Foto"> '
        '<img src="https://ejemplo.es/p.gif" width="1" height="1">'
        '<img src="file:///C:/x.png"></p>',
      ),
      r'[Ver \[1\]](https://ejemplo.es/a_%28b%29) y no '
      '![Foto](https://ejemplo.es/f.png)',
    );
    expect(
      convertir('<a href="https://ejemplo.es"><h2>Título</h2><p>Texto</p></a>'),
      '## [Título](https://ejemplo.es)\n\n[Texto](https://ejemplo.es)',
    );
  });

  test('Listas anidadas, numeradas y con casillas', () {
    expect(
      convertir(
        '<ul><li>uno<ul><li>dentro</li></ul></li><li><p>dos</p></li></ul>'
        '<ol start="3"><li>tres<ol><li>a</li></ol></li><li>cuatro</li></ol>'
        '<ul><li><input type="checkbox" checked> hecha</li>'
        '<li><input type="checkbox"> pendiente</li></ul>',
      ),
      '- uno\n  - dentro\n- dos\n\n'
      '3. tres\n   1. a\n4. cuatro\n\n'
      '- [x] hecha\n- [ ] pendiente',
    );
    // Google Docs cuelga la lista de dentro directamente de la de fuera.
    expect(
      convertir('<ul><li>a</li><ul><li>b</li></ul><li>c</li></ul>'),
      '- a\n  - b\n- c',
    );
  });

  test('Las listas de Word son párrafos con su nivel', () {
    String p(int nivel, String signo, String texto) =>
        "<p class=MsoListParagraph style='margin-left:36pt;"
        "mso-list:l0 level$nivel lfo1'><![if !supportLists]>"
        "<span style='mso-list:Ignore'>$signo<span>&nbsp;&nbsp; </span></span>"
        '<![endif]>$texto<o:p></o:p></p>\n';
    expect(
      convertir(
        '<html xmlns:o="urn:schemas-microsoft-com:office:office"><head><style>'
        'p{color:red}</style></head><body><!--StartFragment-->'
        '<p class=MsoTitle>Acta</p><p class=MsoNormal><o:p>&nbsp;</o:p></p>'
        '${p(1, '1.', 'Uno')}${p(2, '·', 'Dentro')}${p(1, '2.', '<b>Dos</b>')}'
        '<p class=MsoNormal>Fin</p><!--EndFragment--></body></html>',
      ),
      '# Acta\n\n1. Uno\n   - Dentro\n2. **Dos**\n\nFin',
    );
  });

  test('Tablas de una web y de una hoja de cálculo', () {
    expect(
      convertir(
        '<table><thead><tr><th>Fruta</th><th style="text-align:right">Kilos'
        '</th></tr></thead><tbody><tr><td><p>Pera</p><p>verde</p></td>'
        '<td align="right">3|4</td></tr></tbody></table>',
      ),
      '| Fruta | Kilos |\n| --- | --: |\n| Pera<br>verde | 3\\|4 |',
    );
    expect(
      convertir(
        '<table><col><tr><td colspan=2>a</td><td rowspan=2>b</td></tr>'
        '<tr><td>c</td><td>d</td></tr><tr><td></td><td></td><td></td></tr>'
        '</table>',
      ),
      '| a |  | b |\n| --- | --- | --- |\n| c | d |  |',
    );
    // Las tablas que solo colocan cosas se deshacen.
    expect(
      convertir(
        '<table><tr><td><b>x</b></td><td><table><tr><td>y</td><td>z</td></tr>'
        '</table></td></tr></table>',
      ),
      '**x**\n\n| y | z |\n| --- | --- |',
    );
  });

  test('Código con su lenguaje y sin confundir las vallas', () {
    expect(
      convertir(
        '<div class="highlight highlight-source-js"><pre>const <b>a</b> = 1;'
        '\n\n  b();\n</pre></div>',
      ),
      '```js\nconst a = 1;\n\n  b();\n```',
    );
    expect(
      convertir('<pre><code class="language-md">```\nx\n```</code></pre>'),
      '````md\n```\nx\n```\n````',
    );
  });

  test('Las líneas de un correo no se separan en párrafos', () {
    expect(
      convertir(
        '<div>Hola:</div><div><br></div><div>uno</div><div><b>dos</b></div>',
      ),
      'Hola:\n\nuno\n**dos**',
    );
  });

  test('Quita la cabecera de Windows y lee UTF-16', () {
    expect(
      convertir(
        'Version:0.9\r\nStartHTML:0000000105\r\nEndHTML:0000000200\r\n'
        '<html><body>\r\n<!--StartFragment--><b>año</b><!--EndFragment-->'
        '</body></html>\u0000\u0000',
      ),
      '**año**',
    );
    expect(decodificarHtml(utf8.encode('<b>año</b>')), '<b>año</b>');
    final utf16 = Uint8List.fromList([
      for (final unidad in '<b>año</b>'.codeUnits) ...[
        unidad & 0xff,
        unidad >> 8,
      ],
    ]);
    expect(decodificarHtml(utf16), '<b>año</b>');
    expect(
      decodificarHtml(Uint8List.fromList([0xff, 0xfe, ...utf16])),
      '<b>año</b>',
    );
  });

  test('Una página grande o anidada sin fin no bloquea', () {
    final grande =
        '<div>${'<div><p>Texto <b>negrita</b> y <a href="https://a.es">e</a>'
                '</p><ul><li>a</li><li>b</li></ul></div>' * 1000}</div>';
    final reloj = Stopwatch()..start();
    expect(convertir(grande), isNotNull);
    HtmlAMarkdown.convertir('${'<div>' * 5000}<b>x</b>');
    HtmlAMarkdown.convertir('${'<b><i>' * 300}x');
    expect(reloj.elapsed, lessThan(const Duration(seconds: 5)));
  });

  test('Pega en línea, en bloque y dentro de una celda', () {
    TextEditingValue en(String texto) => TextEditingValue(
      text: texto.replaceAll('‸', ''),
      selection: TextSelection.collapsed(offset: texto.indexOf('‸')),
    );
    String? pegar(String donde, String texto, {bool enLinea = false}) {
      final valor = OperacionesMarkdown.pegar(
        en(donde),
        texto,
        enLinea: enLinea,
      );
      return valor?.text.replaceRange(
        valor.selection.start,
        valor.selection.end,
        '‸',
      );
    }

    expect(pegar('a ‸ b', '**x**', enLinea: true), 'a **x**‸ b');
    expect(pegar('a‸', '# x'), 'a\n\n# x‸');
    expect(pegar('a‸b', '# x'), 'a\n\n# x‸\n\nb');
    expect(pegar('‸', '- x\n- y'), '- x\n- y‸');
    expect(
      pegar('| a |\n| --- |\n| ‸ |', '**x|y**\nz', enLinea: true),
      '| a |\n| --- |\n| **x\\|y**<br>z‸ |',
    );
    expect(pegar('| a |\n| --- |\n| ‸ |', '# x'), isNull);
  });
}
