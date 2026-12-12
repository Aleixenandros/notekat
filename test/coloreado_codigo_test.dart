// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/dominio/coloreado_codigo.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/lectura_markdown.dart';
import 'package:notekat/plugins/plugin_exportacion.dart';

/// El tipo de la primera ficha cuyo texto es exactamente [texto].
TipoFicha? tipoDe(List<Ficha> fichas, String texto) =>
    fichas.where((f) => f.texto == texto).firstOrNull?.tipo;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  test('El lenguaje sale de la clase que pone Markdown', () {
    expect(ColoreadoCodigo.lenguaje('language-JavaScript'), 'javascript');
    expect(ColoreadoCodigo.lenguaje('language-python extra'), 'python');
    expect(ColoreadoCodigo.lenguaje(null), isNull);
    expect(ColoreadoCodigo.lenguaje('language-'), isNull);
    expect(ColoreadoCodigo.conoce('js'), isTrue);
    expect(ColoreadoCodigo.conoce('html'), isTrue);
    expect(ColoreadoCodigo.conoce('brainfuck'), isFalse);
    expect(ColoreadoCodigo.conoce(null), isFalse);
  });

  test('Unidas, las fichas devuelven el texto exacto en cada lenguaje', () {
    const muestras = {
      'javascript':
          'const saludo = () => console.log("Hola Markdown");\n'
          '// fin\n/* varias\nlíneas */ let x = `a\${b}` + 0x1F;',
      'python':
          'def f(a, b=None):\n    """Doc\n    larga"""\n    return a # nota\n',
      'dart': "class A {\n  final b = 'it''s';\n  int c() => 1.5e3;\n}",
      'bash':
          r'echo "$HOME" ${PATH} # comentario'
          '\nls -la #no',
      'sql': "SELECT * FROM notas WHERE titulo = 'Año' -- fin",
      'json': '{"clave": [1, true, null, "valor"]}',
      'yaml': "nombre: Notekat\nlista:\n  - it's\n  - 3\nactivo: true",
      'css':
          'a:hover { color: #fff !important; }\n@media (x) { margin: 10px; }',
      'html':
          '<!DOCTYPE html>\n<p class="a" hidden>Hola &amp; adiós<!-- c --></p>',
      'rust': 'fn main() { let s = "sin cerrar',
      'go': 'func main() {\n\tfmt.Println("ñ")\n}',
      'desconocido': 'cualquier <cosa> "rara"',
    };
    for (final MapEntry(key: lenguaje, value: codigo) in muestras.entries) {
      final fichas = ColoreadoCodigo.fichas(codigo, lenguaje);
      expect(fichas.map((f) => f.texto).join(), codigo, reason: lenguaje);
      expect(fichas.every((f) => f.texto.isNotEmpty), isTrue, reason: lenguaje);
    }
  });

  test(
    'JavaScript distingue palabras clave, cadenas, comentarios y llamadas',
    () {
      final fichas = ColoreadoCodigo.fichas(
        'const saludo = () => console.log("Hola Markdown"); // dice hola\n'
            'return null;',
        'javascript',
      );
      expect(tipoDe(fichas, 'const'), TipoFicha.palabraClave);
      expect(tipoDe(fichas, 'return'), TipoFicha.palabraClave);
      expect(tipoDe(fichas, '"Hola Markdown"'), TipoFicha.cadena);
      expect(tipoDe(fichas, 'log'), TipoFicha.funcion);
      expect(tipoDe(fichas, 'null'), TipoFicha.literal);
      // El comentario de línea acaba en el salto y no se come la siguiente.
      expect(tipoDe(fichas, '// dice hola'), TipoFicha.comentario);
    },
  );

  test('Python reconoce las cadenas triples y los números', () {
    final fichas = ColoreadoCodigo.fichas(
      'x = """uno\ndos"""\ny = 42\n',
      'python',
    );
    expect(tipoDe(fichas, '"""uno\ndos"""'), TipoFicha.cadena);
    expect(tipoDe(fichas, '42'), TipoFicha.numero);
  });

  test('En JSON, una cadena antes de los dos puntos es una clave', () {
    final fichas = ColoreadoCodigo.fichas('{"clave": "valor"}', 'json');
    expect(tipoDe(fichas, '"clave"'), TipoFicha.propiedad);
    expect(tipoDe(fichas, '"valor"'), TipoFicha.cadena);
  });

  test('HTML separa etiquetas, atributos, valores y comentarios', () {
    final fichas = ColoreadoCodigo.fichas(
      '<a href="#x">Ir &amp; volver</a><!-- nota -->',
      'html',
    );
    expect(tipoDe(fichas, '<a'), TipoFicha.etiqueta);
    expect(tipoDe(fichas, 'href'), TipoFicha.propiedad);
    expect(tipoDe(fichas, '"#x"'), TipoFicha.cadena);
    expect(tipoDe(fichas, '&amp;'), TipoFicha.literal);
    expect(tipoDe(fichas, '</a'), TipoFicha.etiqueta);
    expect(tipoDe(fichas, '<!-- nota -->'), TipoFicha.comentario);
  });

  test('Sin un lenguaje conocido, todo es texto', () {
    for (final lenguaje in [null, 'inventado']) {
      final fichas = ColoreadoCodigo.fichas('const x = 1;', lenguaje);
      expect(fichas, hasLength(1));
      expect(fichas.single.tipo, TipoFicha.texto);
    }
  });

  testWidgets('El bloque de código se lee en colores', (p) async {
    GestorIdiomas.instancia.actual = 'es';
    Future<List<InlineSpan>> trozos(String? lenguaje) async {
      await p.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BloqueCodigo(
              codigo: 'const saludo = "hola";',
              lenguaje: lenguaje,
              estilo: const TextStyle(fontFamily: 'monospace'),
              alCopiar: (_) {},
            ),
          ),
        ),
      );
      final texto = p.widget<RichText>(
        find
            .descendant(
              of: find.byType(BloqueCodigo),
              matching: find.byType(RichText),
            )
            .first,
      );
      final hojas = <InlineSpan>[];
      texto.text.visitChildren((span) {
        if (span is TextSpan && (span.text?.isNotEmpty ?? false)) {
          hojas.add(span);
        }
        return true;
      });
      expect(texto.text.toPlainText(), 'const saludo = "hola";');
      return hojas;
    }

    final coloreado = await trozos('javascript');
    final colores = {for (final s in coloreado.cast<TextSpan>()) s.style?.color}
      ..remove(null);
    expect(colores.length, greaterThanOrEqualTo(2));

    final plano = await trozos(null);
    expect(plano.cast<TextSpan>().every((s) => s.style?.color == null), isTrue);
  });

  test('La exportación HTML conserva los colores del código', () async {
    final nota = Nota(
      id: 'codigo',
      titulo: 'Código',
      creadaEl: DateTime(2026),
      modificadaEl: DateTime(2026),
      contenido:
          '```javascript\nconst a = "<b>";\n```\n\n```\nconst b = 1;\n```',
    );
    final html = utf8.decode(
      (await const PluginExportacion().exportar([
        nota,
      ], FormatoExportacion.html)).bytes,
    );
    expect(html, contains('<span style="color:#cf222e">const</span>'));
    // El texto del código sigue escapado dentro de los colores.
    expect(html, contains('&quot;&lt;b&gt;&quot;'));
    expect(html, isNot(contains('"<b>"')));
    // Sin lenguaje, el bloque sale como siempre.
    expect(html, contains('<code>const b = 1;'));
  });
}
