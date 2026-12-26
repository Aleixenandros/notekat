// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:math' as math;

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/dominio/diagramas/diagrama.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/bloque_diagrama.dart';
import 'package:notekat/interfaz/componentes/lectura_markdown.dart';
import 'package:notekat/interfaz/componentes/pintor_diagrama.dart';
import 'package:notekat/plugins/plugin_exportacion.dart';
import 'package:xml/xml.dart';

double medir(String texto, {double tamano = 13, bool negrita = false}) =>
    texto.length * tamano * .55;

DibujoDiagrama? leer(String codigo) => Diagrama.leer(codigo, medir);

List<String> textos(DibujoDiagrama dibujo) => [
  for (final e in dibujo.elementos)
    if (e is TextoDibujo) e.texto,
];

Rect caja(FiguraDibujo figura) {
  final puntos = [for (final paso in figura.pasos) ...paso.puntos];
  final (x, y) = (puntos.map((p) => p.x), puntos.map((p) => p.y));
  return Rect.fromLTRB(
    x.reduce(math.min),
    y.reduce(math.min),
    x.reduce(math.max),
    y.reduce(math.max),
  );
}

/// Las cajas de los nodos.
List<Rect> nodos(DibujoDiagrama dibujo) => [
  for (final e in dibujo.elementos)
    if (e is FiguraDibujo && e.relleno == TonoDibujo.nodo) caja(e),
];

/// Puntos repartidos por cada línea, sin contar las puntas.
Iterable<List<Offset>> lineas(DibujoDiagrama dibujo) sync* {
  for (final e in dibujo.elementos.whereType<FiguraDibujo>()) {
    if (e.trazo != TonoDibujo.linea || e.relleno != null) continue;
    final recorrido = <Offset>[];
    for (final (:orden, :puntos) in e.pasos) {
      final p = [for (final q in puntos) Offset(q.x, q.y)];
      if (orden == 'M') {
        recorrido.add(p[0]);
        continue;
      }
      final a = recorrido.last;
      for (var i = 1; i <= 24; i++) {
        final t = i / 24;
        final s = 1 - t;
        recorrido.add(
          orden == 'L'
              ? a * s + p[0] * t
              : a * (s * s * s) +
                    p[0] * (3 * s * s * t) +
                    p[1] * (3 * s * t * t) +
                    p[2] * (t * t * t),
        );
      }
    }
    yield recorrido;
  }
}

/// Nada se sale, ningún nodo pisa a otro y ninguna línea pasa por encima de
/// uno.
void comprobarColocacion(DibujoDiagrama dibujo, String codigo) {
  final todo = Rect.fromLTWH(0, 0, dibujo.ancho, dibujo.alto).inflate(.01);
  final cajas = nodos(dibujo);
  for (final (i, a) in cajas.indexed) {
    expect(todo.contains(a.topLeft), isTrue, reason: codigo);
    expect(todo.contains(a.bottomRight), isTrue, reason: codigo);
    for (final b in cajas.skip(i + 1)) {
      expect(a.deflate(1).overlaps(b.deflate(1)), isFalse, reason: codigo);
    }
  }
  for (final linea in lineas(dibujo)) {
    for (final punto in linea) {
      expect(todo.contains(punto), isTrue, reason: '$punto en $codigo');
      for (final nodo in cajas) {
        expect(
          // El borde de las formas inclinadas está dentro de su caja.
          nodo.deflate(8).contains(punto),
          isFalse,
          reason: 'Una línea pasa sobre $nodo en $punto:\n$codigo',
        );
      }
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Flujo', () {
    test('formas, flechas y textos', () {
      final dibujo = leer('''
flowchart LR
  %% un comentario
  a[Uno] -->|con texto| b(Dos) & c{"¿Tres; o [cuatro]?"}
  b -- sí --> d([Cuatro]):::clase
  c -. no .-> d
  d ==> e((Cinco)) --x f[(Seis)] <--> g{{Siete}}
  g ~~~ h>Ocho]
  h --- i[[Nueve]] --o j[/Diez/]
  classDef clase fill:#f00
''')!;
      expect(
        textos(dibujo),
        containsAll([
          'Uno', 'con texto', 'Dos', '¿Tres; o [cuatro]?', 'sí', 'Cuatro', //
          'no', 'Cinco', 'Seis', 'Siete', 'Ocho', 'Nueve', 'Diez',
        ]),
      );
      expect(dibujo.descripcion, contains('Uno → con texto → Dos'));
      expect(dibujo.descripcion, contains('Dos → sí → Cuatro'));
      // El enlace invisible coloca, pero ni se dibuja ni se cuenta.
      expect(dibujo.descripcion, isNot(contains('Siete → Ocho')));
      // Nueve líneas y el aspa de `--x`.
      expect(lineas(dibujo), hasLength(10));
    });

    test('en una sola línea, con sus cuatro direcciones', () {
      for (final (direccion, dx, dy) in [
        ('TD', 0, 1),
        ('BT', 0, -1),
        ('LR', 1, 0),
        ('RL', -1, 0),
      ]) {
        final cajas = nodos(leer('graph $direccion; a-->b;')!);
        expect(cajas, hasLength(2));
        final paso = cajas[1].center - cajas[0].center;
        expect((paso.dx.sign, paso.dy.sign), (dx, dy), reason: direccion);
      }
    });

    test('cada grupo encierra lo suyo', () {
      final dibujo = leer('''
flowchart TB
  subgraph uno [El primero]
    direction LR
    a --> b
    subgraph dentro
      c
    end
  end
  fuera --> uno
  c --> d
''')!;
      final grupos = [
        for (final e in dibujo.elementos.whereType<FiguraDibujo>())
          if (e.trazo == TonoDibujo.bordeGrupo) caja(e),
      ];
      expect(grupos, hasLength(2));
      expect(grupos[0].contains(grupos[1].topLeft), isTrue);
      expect(grupos[0].contains(grupos[1].bottomRight), isTrue);
      final dentro = nodos(dibujo).where((n) => grupos[0].contains(n.center));
      expect(dentro, hasLength(3));
      expect(textos(dibujo), containsAll(['El primero', 'dentro', 'fuera']));
    });

    test('nada se pisa, con diagramas al azar', () {
      final azar = math.Random(7);
      var dibujados = 0;
      for (var vez = 0; vez < 150; vez++) {
        final cuantos = 2 + azar.nextInt(12);
        final formas = [
          '[*]',
          '(*)',
          '{*}',
          '((*))',
          '([*])',
          '[/*/]',
          '[(*)]',
        ];
        final codigo = StringBuffer(
          'graph ${['TB', 'BT', 'LR', 'RL'][azar.nextInt(4)]}\n',
        );
        final enGrupo = vez.isOdd ? cuantos ~/ 2 : 0;
        for (var i = 0; i < cuantos; i++) {
          if (i == 0 && enGrupo > 0) codigo.writeln('subgraph g [Un grupo]');
          final texto = 'n$i ${'palabra ' * azar.nextInt(5)}'.trim();
          codigo.writeln(
            'n$i${formas[azar.nextInt(formas.length)].replaceFirst('*', texto)}',
          );
          if (i == enGrupo - 1) codigo.writeln('end');
        }
        final aristas = azar.nextInt(cuantos * 2);
        for (var i = 0; i < aristas; i++) {
          codigo.writeln(
            'n${azar.nextInt(cuantos)} '
            '${azar.nextInt(3) == 0 ? '-->|un texto $i|' : '-->'} '
            'n${azar.nextInt(cuantos)}',
          );
        }
        final dibujo = leer('$codigo');
        if (dibujo == null) continue;
        dibujados++;
        comprobarColocacion(dibujo, '$codigo');
      }
      // Solo se renuncia cuando una línea no tiene por dónde pasar.
      expect(dibujados, greaterThan(140));
    });

    test('uno enorme no deja esperando', () {
      final codigo = StringBuffer('graph TD\n');
      for (var i = 0; i < 380; i++) {
        codigo.writeln('n${i * 7 % 190} --> n${i * 13 % 190}');
      }
      final reloj = Stopwatch()..start();
      leer('$codigo');
      expect(reloj.elapsedMilliseconds, lessThan(2000));
    });
  });

  test('Secuencia: mensajes, notas, bloques y actividad', () {
    final dibujo = leer('''
sequenceDiagram
  autonumber
  actor A as Ana
  participant B as Benito<br>Gil
  A->>+B: Hola
  alt puede
    B-->>-A: Sí
  else no puede
    B-xA: No
  end
  Note over A,B: Los dos
  loop
    A->>A: Piensa
  end
''')!;
    expect(
      textos(dibujo),
      containsAll([
        'Ana', 'Benito', 'Gil', '1. Hola', 'alt', '[puede]', '2. Sí', //
        '[no puede]', '3. No', 'Los dos', 'loop', '4. Piensa',
      ]),
    );
    expect(dibujo.descripcion, contains('Ana → Benito Gil: Hola'));
    for (final e in dibujo.elementos.whereType<FiguraDibujo>()) {
      expect(caja(e).right, lessThanOrEqualTo(dibujo.ancho));
      expect(caja(e).left, greaterThanOrEqualTo(0));
      expect(caja(e).bottom, lessThanOrEqualTo(dibujo.alto));
    }
  });

  test('Estados: principio, final, elección y estados compuestos', () {
    final dibujo = leer('''
stateDiagram-v2
  [*] --> Quieto
  Quieto --> Marcha : arrancar
  state Marcha {
    [*] --> Lento
    Lento --> [*]
  }
  state si <<choice>>
  Marcha --> si
  si --> [*] : fin
  Quieto : Está quieto
''')!;
    expect(
      textos(dibujo),
      containsAll(['Está quieto', 'arrancar', 'Marcha', 'Lento', 'fin']),
    );
    expect(textos(dibujo), isNot(contains('[*]')));
  });

  test('Tarta: partes, porcentajes y datos', () {
    final dibujo = leer(
      'pie showData\n title Gastos\n "Suelo" : 75\n "Luz" : 25\n "Nada" : 0',
    )!;
    expect(textos(dibujo), [
      'Gastos',
      'Suelo  75 % (75)',
      'Luz  25 % (25)',
      'Nada  0 % (0)',
    ]);
    // Una sola parte es el círculo entero.
    expect(leer('pie\n"Todo" : 3'), isNotNull);
    expect(leer('pie\n"Nada" : 0'), isNull);
  });

  test('Lo que no se entiende entero no se dibuja a medias', () {
    for (final codigo in [
      '',
      'gantt\n title A',
      'classDiagram\n A <|-- B',
      'graph TD',
      'graph XX\n a-->b',
      'graph TD\n a-->',
      'graph TD\n a[sin cerrar',
      'graph TD\n subgraph g\n a-->b',
      'graph TD\n a-->b\n end',
      'graph TD\n a@{ shape: cloud }',
      'graph TD\n subgraph g\n a\n end\n g --> a',
      'sequenceDiagram\n A->>B: x\n create participant C',
      'sequenceDiagram\n loop a\n A->>B: x',
      'sequenceDiagram\n deactivate A',
      'stateDiagram-v2\n a --> b\n note right of a: hola',
      'pie\n "a" : muchos',
      'pie\n "a" : -1',
      '---\ntitle: sin cierre',
      'graph TD\n${'a-->b\n' * 4000}',
    ]) {
      expect(
        leer(codigo),
        isNull,
        reason: codigo.split('\n').take(4).join(';'),
      );
    }
    expect(leer('---\ntitle: Con cabecera\n---\ngraph TD\n a-->b'), isNotNull);
  });

  test('El SVG es XML válido y no deja pasar etiquetas', () {
    final dibujo = leer(
      'graph TD\n a["x #lt;script#gt; & #quot;y#quot;"] --> b',
    )!;
    final svg = PinturaDiagrama.svg(dibujo);
    final raiz = XmlDocument.parse(svg).rootElement;
    expect(raiz.findAllElements('script'), isEmpty);
    expect(
      raiz.findAllElements('text').map((e) => e.innerText),
      contains('x <script> & "y"'),
    );
  });

  group('En las notas', () {
    const codigo = 'graph LR\nuno[Salida] --> dos[Llegada]';
    const roto = 'gantt\ntitle Plan';
    final nota = Nota(
      id: 'a',
      titulo: 'A',
      contenido: '```mermaid\n$codigo\n```\n\n```mermaid\n$roto\n```',
      creadaEl: DateTime(2026),
      modificadaEl: DateTime(2026),
    );
    const plugin = PluginExportacion();

    setUpAll(() => GestorIdiomas.instancia.cargar());

    testWidgets('se dibuja, se amplía y se copia su código', (p) async {
      GestorIdiomas.instancia.actual = 'es';
      String? copiado;
      Future<void> montar(String texto) => p.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 150,
                child: BloqueCodigo(
                  codigo: texto,
                  lenguaje: 'mermaid',
                  estilo: const TextStyle(),
                  alCopiar: (c) => copiado = c,
                ),
              ),
            ),
          ),
        ),
      );
      await montar(codigo);
      expect(find.byType(BloqueDiagrama), findsOneWidget);
      expect(p.getSize(find.byKey(const Key('diagrama'))).width, 134);
      expect(
        find.bySemanticsLabel(RegExp('Diagrama. Salida → Llegada')),
        findsOneWidget,
      );
      await p.tap(find.byKey(const Key('copiar-codigo')));
      expect(copiado, codigo);
      await p.tap(find.byKey(const Key('diagrama')));
      await p.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await p.tap(find.byTooltip('Cerrar'));
      await p.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);

      await montar(roto);
      expect(find.byType(BloqueDiagrama), findsNothing);
      expect(find.textContaining('gantt', findRichText: true), findsOneWidget);
      expect(p.takeException(), isNull);
    });

    test('sale dibujado en HTML, PDF y Word', () async {
      final html = utf8.decode(
        (await plugin.exportar([nota], FormatoExportacion.html)).bytes,
      );
      expect('<svg'.allMatches(html), hasLength(1));
      expect(html, contains('>Llegada</text>'));
      expect(html, contains('title Plan'));

      final pdf = await plugin.exportar([nota], FormatoExportacion.pdf);
      expect(pdf.tipoMime, 'application/pdf');

      final word = ZipDecoder().decodeBytes(
        (await plugin.exportar([nota], FormatoExportacion.docx)).bytes,
      );
      final imagenes = word.files.where((f) => f.name.endsWith('.png'));
      expect(imagenes, hasLength(1));
      final documento = utf8.decode(
        word.findFile('word/document.xml')!.content,
      );
      expect(documento, contains('descr="Salida → Llegada"'));
      expect(documento, contains('gantt'));
    });
  });
}
