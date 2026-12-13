import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/dominio/destino_enlace.dart';
import 'package:notekat/dominio/formatos_markdown.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:markdown/markdown.dart' as md;

Nota _nota(String contenido) => Nota(
  id: 'prueba',
  titulo: 'Prueba',
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026),
  contenido: contenido,
);

void main() {
  test(
    'Extrae enlaces, etiquetas Unicode y encabezados, excluyendo código',
    () {
      final nota = Nota(
        id: 'prueba',
        titulo: 'Prueba',
        creadaEl: DateTime(2026),
        modificadaEl: DateTime(2026),
        contenido: '''
# Encabezado
[[Otra nota|alias]] #diseño #acción
`[[No es enlace]] #codigo`
```dart
[[Tampoco]] #oculta
## Oculto
```
## Segundo
''',
      );
      expect(nota.enlaces, ['Otra nota']);
      expect(nota.etiquetas, ['acción', 'diseño']);
      expect(nota.encabezados.map((h) => h.text), ['Encabezado', 'Segundo']);
      expect(
        nota.contenido.substring(nota.encabezados.last.offset),
        startsWith('## Segundo'),
      );
    },
  );

  test('El código en línea que sigue en otra línea tampoco cuenta', () {
    Nota nota(String contenido) => Nota(
      id: 'prueba',
      titulo: 'Prueba',
      creadaEl: DateTime(2026),
      modificadaEl: DateTime(2026),
      contenido: contenido,
    );
    // Un color dentro de una hoja de estilos no es una etiqueta.
    final firma = nota(
      '`<table style="color:\n#33403f;">\n<td>[[No]] #dentro</td>\n'
      '</table>` #fuera [[Sí]]',
    );
    expect(firma.etiquetas, ['fuera']);
    expect(firma.enlaces, ['Sí']);
    // Una comilla suelta no se lleva el párrafo siguiente, ni un título o
    // una lista de más abajo.
    final suelta = nota(
      'una ` suelta #uno\n\notro párrafo #dos ` sin cerrar\n'
      '## Título `\n- #tres `\n',
    );
    expect(suelta.etiquetas, ['dos', 'tres', 'uno']);
    expect(suelta.encabezados.map((h) => h.text), ['Título `']);
  });

  group('Encabezados', () {
    test('Los subrayados con = o - cuentan, con su nivel y su posición', () {
      const contenido =
          'Inicio\n======\n\nTexto\n\nTema\n----\ncuerpo\n\n'
          '### Detalle\n';
      expect(_nota(contenido).encabezados, [
        (text: 'Inicio', level: 1, offset: 0),
        (text: 'Tema', level: 2, offset: contenido.indexOf('Tema')),
        (text: 'Detalle', level: 3, offset: contenido.indexOf('###')),
      ]);
      // El subrayado puede ser de un solo signo «=».
      expect(_nota('Uno\n=\n').encabezados.single, (
        text: 'Uno',
        level: 1,
        offset: 0,
      ));
    });

    test('Uno de varias líneas empieza en la primera', () {
      const contenido =
          'Antes\n\n  Uno\ndos  \n===\nfin\r\n\r\nTres\r\n---\r\n';
      expect(_nota(contenido).encabezados, [
        (text: 'Uno dos', level: 1, offset: 'Antes\n\n'.length),
        (text: 'Tres', level: 2, offset: contenido.indexOf('Tres')),
      ]);
    });

    test('Con almohadillas, también sangrados o con cierre', () {
      const contenido =
          '  ## Sangrado\n#\tTab\n## Cierre ##\n#\n## \n#Etiqueta\n';
      expect(_nota(contenido).encabezados, [
        (text: 'Sangrado', level: 2, offset: 0),
        (text: 'Tab', level: 1, offset: contenido.indexOf('#\t')),
        (text: 'Cierre', level: 2, offset: contenido.indexOf('## Cierre')),
      ]);
    });

    test('Un separador, una tabla, una lista o el código no lo son', () {
      for (final contenido in [
        // Tras una línea en blanco, los guiones son una línea divisoria.
        'Texto\n\n---\n\nMás\n\n===\n',
        'Texto\n***\nMás\n- - -\n',
        '| a | b |\n|---|---|\n| 1 | 2 |\n---\nfin',
        '- uno\n- dos\n---\nfin',
        '> cita\n---\nfin',
        '```\nTema\n----\n# Otro\n```\nfin',
        '~~~\n# Sin cerrar\nTema\n===',
        '    Tema\n    ----\n',
        '<!--\nTema\n----\n# Otro\n-->\nfin',
        '![[Nota]]\n---\nfin',
        'Tema\n--- x\nfin',
      ]) {
        expect(_nota(contenido).encabezados, isEmpty, reason: contenido);
      }
      // Tras un título, los guiones tampoco subrayan nada.
      expect(_nota('# A\n---\nTema\n---\n---').encabezados, [
        (text: 'A', level: 1, offset: 0),
        (text: 'Tema', level: 2, offset: 8),
      ]);
    });

    test('Una cabecera YAML al principio se lee como código', () {
      const contenido =
          '---\ntitle: "Plan"\n\ntags:\n  - uno\n---\n\nTema\n====\n';
      final nodos = FormatosMarkdown.analizar(contenido);
      final cabecera = nodos.first as md.Element;
      expect(cabecera.tag, 'pre');
      expect(cabecera.textContent, 'title: "Plan"\n\ntags:\n  - uno\n');
      expect(
        (cabecera.children!.single as md.Element).attributes['class'],
        'language-yaml',
      );
      expect(nodos.whereType<md.Element>().map((n) => n.tag), ['pre', 'h1']);
      expect(_nota(contenido).encabezados, [
        (text: 'Tema', level: 1, offset: contenido.indexOf('Tema')),
      ]);

      // Lo demás se lee como siempre: no está al principio, no es una lista
      // de claves o no se cierra.
      List<String> etiquetas(String texto) => [
        for (final nodo in FormatosMarkdown.analizar(texto))
          if (nodo is md.Element) nodo.tag,
      ];
      expect(etiquetas('Texto\n\n---\nclave: valor\n---\n'), ['p', 'hr', 'h2']);
      expect(etiquetas('---\nUna frase\n---\n'), ['hr', 'h2']);
      expect(etiquetas('---\nNota: algo\n- uno\n- dos\n---\n'), [
        'hr',
        'p',
        'ul',
        'hr',
      ]);
      expect(etiquetas('---\nclave: valor\n\nTexto\n'), ['hr', 'p', 'p']);
      expect(etiquetas('---\n---\n'), ['hr', 'hr']);
    });

    test('Son los que pinta la lectura, en el mismo orden', () {
      for (final contenido in [
        'Inicio\n======\n\nTexto\n\nTema\n----\ncuerpo',
        '# Uno\n\nDos\n---\n\n### Tres ###\n\n---\n\nCuatro\n====\n',
        '---\ntitle: x\n---\n\n# H\n\nOtra\n---\n',
        '---\nUna frase\n---\n',
        'a | b\n---\nfin',
        '| a |\n|---|\n| 1 |\n---\nTema\n---',
        '```\n# No\n```\n# Sí\nTambién\n===\n',
        '[ref]: http://ejemplo.es\nTema\n===\n',
        'Texto\n![[Nota]]\n===\n\nFin\n===',
        '#\n## \n   ### Sangrado\n    # Código\n',
        '\\# no\nTema \\#\n===',
        '**Negrita**\n===\n\n`código`\n---\n',
      ]) {
        final leidos = [
          for (final nodo in FormatosMarkdown.analizar(contenido))
            if (nodo is md.Element &&
                RegExp(r'^h[1-6]$').hasMatch(nodo.tag) &&
                nodo.textContent.trim().isNotEmpty)
              (
                int.parse(nodo.tag.substring(1)),
                DestinoEnlace.claveSeccion(nodo.textContent),
              ),
        ];
        final encabezados = _nota(contenido).encabezados;
        expect(
          encabezados.map((e) => (e.level, DestinoEnlace.claveSeccion(e.text))),
          leidos,
          reason: contenido,
        );
        // Cada uno empieza donde dice, al principio de su línea.
        for (final e in encabezados) {
          expect(
            e.offset == 0 || contenido[e.offset - 1] == '\n',
            isTrue,
            reason: contenido,
          );
          expect(
            DestinoEnlace.claveSeccion(
              contenido.substring(e.offset).replaceAll('\n', ' '),
            ),
            startsWith(DestinoEnlace.claveSeccion(e.text)),
            reason: contenido,
          );
        }
      }
    });
  });

  test('Renderiza enlaces con alias sin convertir el código inline', () {
    final html = md.markdownToHtml(
      '[[Otra nota|Ir]] `[[Código]]`',
      inlineSyntaxes: [SintaxisEnlaceInterno()],
    );
    expect(html, contains('href="notekat:Otra%20nota"'));
    expect(html, contains('>Ir</a>'));
    expect(html, contains('<code>[[Código]]</code>'));
  });

  test('Renombrar conserva alias y no modifica ejemplos de código', () {
    expect(
      SintaxisEnlaceInterno.renombrarDestino(
        '[[Antes|alias]] y `[[Antes]]`',
        'Antes',
        'Después',
      ),
      '[[Después|alias]] y `[[Antes]]`',
    );
  });

  test(
    'El extracto muestra el nombre de los adjuntos, no su identificador',
    () {
      final sha = 'a1b2c3d4' * 8;
      final nota = Nota(
        id: 'extracto',
        titulo: 'Extracto',
        creadaEl: DateTime(2026),
        modificadaEl: DateTime(2026),
        contenido:
            '## Acta\n\nVer [informe final.pdf](adjunto:$sha) y '
            '![foto](adjunto:$sha), además de ==esto== y <u>aquello</u>.',
      );
      expect(
        nota.extracto,
        'Acta Ver informe final.pdf y foto, además de esto y aquello.',
      );
      expect(nota.extracto, isNot(contains('adjunto:')));
      expect(nota.idsAdjuntos, {sha});
    },
  );

  test(
    'Lo calculado a partir del contenido se guarda y no se puede alterar',
    () {
      final nota = Nota(
        id: 'memoria',
        titulo: 'Memoria',
        creadaEl: DateTime(2026),
        modificadaEl: DateTime(2026),
        contenido: '# Uno\n[[Otra]] #etiqueta dos tres',
      );
      expect(identical(nota.etiquetas, nota.etiquetas), isTrue);
      expect(identical(nota.enlaces, nota.enlaces), isTrue);
      expect(identical(nota.encabezados, nota.encabezados), isTrue);
      expect(() => nota.etiquetas.add('otra'), throwsUnsupportedError);
      expect(() => nota.enlaces.clear(), throwsUnsupportedError);
      // Una copia con otro texto calcula lo suyo.
      final copia = nota.copiar(contenido: '[[Distinta]] #nueva');
      expect(copia.enlaces, ['Distinta']);
      expect(copia.etiquetas, ['nueva']);
      expect(nota.enlaces, ['Otra']);
      expect(nota.numeroPalabras, greaterThan(copia.numeroPalabras));
    },
  );

  test('Rechaza identificadores que intentan salir de la bóveda', () {
    expect(
      () => Nota.desdeJson({'id': '../../secreto'}),
      throwsFormatException,
    );
  });
}
