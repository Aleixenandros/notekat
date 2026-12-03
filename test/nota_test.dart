import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:markdown/markdown.dart' as md;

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
