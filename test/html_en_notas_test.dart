// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/datos/notas_bienvenida.dart';
import 'package:notekat/dominio/casillas.dart';
import 'package:notekat/dominio/formatos_markdown.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/lectura_markdown.dart';
import 'package:notekat/plugins/plugin_exportacion.dart';

import 'soporte/repositorio_memoria.dart';

/// La firma de correo de la que salió el fallo: HTML entre comillas
/// invertidas, con una etiqueta al principio de cada línea.
const firma =
    '`<table style="font-family: Arial, Helvetica, sans-serif; font-size: '
    '13px; color: #33403f; line-height: 1.45;" border="0" cellspacing="0" '
    'cellpadding="0">\n'
    '<tbody>\n'
    '<tr>\n'
    '<td style="padding: 0 14px 0 0;">Ana Pérez</td>\n'
    '</tr>\n'
    '<!-- pie -->\n'
    '</tbody>\n'
    '</table>`';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  String html(String contenido) => md.renderToHtml(
    FormatosMarkdown.analizar(contenido, bloques: Casillas.sintaxis),
  );

  test('El código con etiquetas HTML no se corta en la primera línea', () {
    final nodos = FormatosMarkdown.analizar(firma);
    // Un solo párrafo con todo dentro del código: antes se quedaba en la
    // primera línea y el resto era un bloque HTML que no se pintaba.
    expect(nodos, hasLength(1));
    final parrafo = nodos.single as md.Element;
    expect(parrafo.tag, 'p');
    final codigo = parrafo.children!.single as md.Element;
    expect(codigo.tag, 'code');
    for (final trozo in [
      '<table style=',
      'cellpadding="0">',
      '<tbody>',
      '<td style="padding: 0 14px 0 0;">Ana Pérez</td>',
      '<!-- pie -->',
      '</table>',
    ]) {
      expect(codigo.textContent, contains(trozo));
    }
  });

  test('El HTML suelto es texto: no desaparece ni parte los párrafos', () {
    for (final (contenido, visibles) in [
      (
        'Antes\n\n<table>\n<tr><td>Hola</td></tr>\n</table>\n\nDespués',
        ['Antes', '<table>', '<tr><td>Hola</td></tr>', '</table>', 'Después'],
      ),
      (
        'Una línea\n<div class="a">\notra\n</div>\nfin',
        ['Una línea', '<div class="a">', 'otra', '</div>', 'fin'],
      ),
      (
        '<details>\n<summary>Ver</summary>\n\nOculto\n\n</details>',
        ['<details>', '<summary>Ver</summary>', 'Oculto', '</details>'],
      ),
      (
        '- uno\n  <span>dos</span>\n- <p>tres</p>',
        ['uno', '<span>dos</span>', '<p>tres</p>'],
      ),
      ('> cita\n> <b>negrita</b>', ['cita', '<b>negrita</b>']),
      (
        '<?php echo 1; ?>\n\n<!DOCTYPE html>',
        ['<?php echo 1; ?>', '<!DOCTYPE html>'],
      ),
    ]) {
      final texto = FormatosMarkdown.analizar(
        contenido,
        bloques: Casillas.sintaxis,
      ).map((nodo) => nodo.textContent).join('\n');
      for (final visible in visibles) {
        expect(texto, contains(visible), reason: contenido);
      }
      // Nada queda fuera de un bloque, que es lo que la lectura no pinta.
      expect(
        FormatosMarkdown.analizar(contenido).whereType<md.Text>(),
        isEmpty,
        reason: contenido,
      );
    }
  });

  test('Un comentario en su línea sigue oculto, y solo si está cerrado', () {
    expect(html('Uno\n\n<!-- oculto -->\n\nDos'), '<p>Uno</p>\n<p>Dos</p>');
    expect(
      html('Uno\n\n<!-- varias\nlíneas\nocultas -->\nDos'),
      '<p>Uno</p>\n<p>Dos</p>',
    );
    // Tras un comentario, un título subrayado no se lo lleva dentro.
    expect(html('<!-- nota -->\nTítulo\n==='), '<h1>Título</h1>');
    // Sin cierre no esconde el resto de la nota.
    expect(html('<!-- sin cerrar\n\nSigue aquí'), contains('Sigue aquí'));
    expect(html('<!-- sin cerrar\n\nSigue aquí'), contains('<!-- sin cerrar'));
    // En mitad de un párrafo es texto, y dentro del código, código.
    expect(html('Uno\n<!-- dentro -->\nDos'), contains('<!-- dentro -->'));
    expect(html('```html\n<!-- c -->\n```'), contains('<!-- c -->'));
    expect(Casillas.estados('<!-- - [x] no -->\n\n- [ ] sí'), [false]);
  });

  test('<br> salta de línea, también en una tabla', () {
    expect(
      html('uno<br>dos<BR/>tres<br />fin'),
      '<p>uno<br />\ndos<br />\ntres<br />\nfin</p>',
    );
    expect(html('| a |\n| - |\n| x<br>y |'), contains('<td>x<br />\ny</td>'));
    // En el código se queda como está.
    expect(html('`a<br>b`'), '<p><code>a<br>b</code></p>');
  });

  test('Sin HTML, las notas se leen igual que antes', () {
    String antes(String contenido) => md.renderToHtml(
      md.Document(
        blockSyntaxes: Casillas.sintaxis,
        inlineSyntaxes: FormatosMarkdown.enLinea,
        extensionSet: md.ExtensionSet.gitHubFlavored,
        encodeHtml: false,
      ).parseLines(const LineSplitter().convert(contenido)),
    );
    const muestra = '''
# Título

Texto con **negrita**, *cursiva*, ~~tachado~~, `código`, ==resaltado== y
[[Enlace interno]]. Una dirección: https://ejemplo.es/ruta y <https://e.es>.

Subtítulo
---------

1. uno
2. dos
   - anidada
   - [x] hecha
   - [ ] pendiente

> Cita en
> dos líneas

```dart
final x = 1 < 2;
```

    código sangrado

| a | b |
| - | :-: |
| 1 | 2 |

***

[ref]: https://ejemplo.es "Título"

Un [enlace][ref] y una nota al pie[^1].

[^1]: La nota.
''';
    for (final contenido in [
      muestra,
      ...bovedaBienvenida().notas.map((nota) => nota.contenido),
    ]) {
      expect(html(contenido), antes(contenido));
    }
  });

  test('Al exportar, el HTML sale escrito y los comentarios no', () async {
    final archivo = await const PluginExportacion().exportar([
      Nota(
        id: 'a',
        titulo: 'Firma',
        contenido: '$firma\n\n<!-- privado -->\n\n<div>\nsuelto\n</div>',
        creadaEl: DateTime(2026),
        modificadaEl: DateTime(2026),
      ),
    ], FormatoExportacion.html);
    final salida = utf8.decode(archivo.bytes);
    expect(salida, contains('&lt;tbody&gt;'));
    expect(salida, contains('Ana Pérez&lt;&#47;td&gt;'));
    expect(salida, contains('&lt;&#47;table&gt;</code>'));
    expect(salida, contains('&lt;div&gt;<br>suelto<br>&lt;&#47;div&gt;'));
    expect(salida, isNot(contains('privado')));
    expect(salida, isNot(contains('<tbody>')));
  });

  testWidgets('La lectura muestra entero el código con HTML', (p) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(1280, 800);
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final c = ControladorBoveda(RepositorioMemoria());
    addTearDown(c.dispose);
    await c.inicializar();
    c.crearNota(
      titulo: 'Firma de Correo',
      contenido: '$firma\n\n<p>Suelto</p>\n\n<!-- oculto -->\n\nFin<br>de nota',
    );
    c.cambiarModoEditor(ModoEditor.leer);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();

    final leido = p
        .widgetList<RichText>(
          find.descendant(
            of: find.byType(CuerpoLectura),
            matching: find.byType(RichText),
          ),
        )
        .map((texto) => texto.text.toPlainText())
        .join('\n');
    for (final trozo in [
      '<table style="font-family: Arial',
      '<tbody>',
      'Ana Pérez</td>',
      '</table>',
      '<p>Suelto</p>',
      'Fin\nde nota',
    ]) {
      expect(leido, contains(trozo));
    }
    expect(leido, isNot(contains('oculto')));
    expect(p.takeException(), isNull);
  });
}
