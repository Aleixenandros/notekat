import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;
import 'package:notekat/dominio/adjunto.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/plugins/ajustes_exportacion.dart';
import 'package:notekat/plugins/incrustaciones_exportacion.dart';
import 'package:notekat/plugins/plugin_exportacion.dart';
import 'package:xml/xml.dart';

const plugin = PluginExportacion();
const word =
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document';

Nota nota(String id, String titulo, String contenido) => Nota(
  id: id,
  titulo: titulo,
  contenido: contenido,
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026, 5, 6),
);

/// Los XML del documento. Al leerlos se comprueba que todos están bien
/// formados y que no falta nada de lo que enlazan.
class Documento {
  Documento(Uint8List bytes) {
    for (final archivo in ZipDecoder().decodeBytes(bytes)) {
      archivos[archivo.name] = archivo.content;
      if (archivo.name.endsWith('.xml') || archivo.name.endsWith('.rels')) {
        partes[archivo.name] = XmlDocument.parse(utf8.decode(archivo.content));
      }
    }
    for (final parte in ['document', 'footnotes', 'header1']) {
      final xml = partes['word/$parte.xml'];
      if (xml == null) continue;
      final relaciones = relacionesDe(parte);
      for (final nodo in xml.descendantElements) {
        for (final atributo in nodo.attributes) {
          if (atributo.name.prefix != 'r') continue;
          expect(relaciones, contains(atributo.value));
        }
      }
      for (final relacion in relaciones.values) {
        if (relacion.getAttribute('TargetMode') == 'External') continue;
        expect(archivos, contains('word/${relacion.getAttribute('Target')}'));
      }
    }
    final marcadores = {
      for (final nodo in documento.findAllElements('w:bookmarkStart'))
        nodo.getAttribute('w:name'),
    };
    for (final enlace in documento.findAllElements('w:hyperlink')) {
      if (enlace.getAttribute('w:anchor') case final ancla?) {
        expect(marcadores, contains(ancla));
      }
    }
  }

  final archivos = <String, Uint8List>{};
  final partes = <String, XmlDocument>{};

  XmlDocument get documento => partes['word/document.xml']!;

  Map<String, XmlElement> relacionesDe(String parte) => {
    for (final nodo
        in partes['word/_rels/$parte.xml.rels']?.findAllElements(
              'Relationship',
            ) ??
            const <XmlElement>[])
      nodo.getAttribute('Id')!: nodo,
  };

  Iterable<String> destinos([String parte = 'document']) => [
    for (final relacion in relacionesDe(parte).values)
      if (relacion.getAttribute('TargetMode') == 'External')
        relacion.getAttribute('Target')!,
  ];

  /// Estilo y texto de cada párrafo.
  List<(String, String)> get parrafos => [
    for (final parrafo in documento.findAllElements('w:p'))
      (
        parrafo
                .findAllElements('w:pStyle')
                .firstOrNull
                ?.getAttribute('w:val') ??
            '',
        parrafo.findAllElements('w:t').map((t) => t.innerText).join(),
      ),
  ];

  XmlElement parrafo(String texto) => documento
      .findAllElements('w:p')
      .firstWhere(
        (p) => p.findAllElements('w:t').map((t) => t.innerText).join() == texto,
      );

  /// Las propiedades del tramo que dice [texto].
  Set<String> formato(String texto) => {
    for (final tramo in documento.findAllElements('w:r'))
      if (tramo.innerText == texto)
        ...?tramo
            .getElement('w:rPr')
            ?.childElements
            .map((e) => e.name.qualified),
  };
}

Future<Documento> exportar(
  List<Nota> notas, {
  List<Adjunto> adjuntos = const [],
  AjustesExportacion ajustes = const AjustesExportacion(),
  PlanIncrustaciones? plan,
}) async {
  final archivo = await plugin.exportar(
    notas,
    FormatoExportacion.docx,
    adjuntos: adjuntos,
    ajustes: ajustes,
    incrustadas: plan,
  );
  expect(archivo.tipoMime, word);
  expect(archivo.nombre, endsWith('.docx'));
  return Documento(archivo.bytes);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await GestorIdiomas.instancia.cargar();
    GestorIdiomas.instancia.actual = 'es';
  });

  Adjunto imagen(String nombre, {int ancho = 300, int alto = 150, int? giro}) {
    final lienzo = im.Image(width: ancho, height: alto);
    if (giro != null) lienzo.exif.imageIfd.orientation = giro;
    return Adjunto.crear(
      nombre,
      nombre.endsWith('.jpg') ? im.encodeJpg(lienzo) : im.encodePng(lienzo),
    );
  }

  test('Los títulos, los párrafos y el formato usan estilos de Word', () async {
    final d = await exportar([
      nota(
        'a',
        'Obras & <más>',
        '# Uno\n\nTexto **negrita** *cursiva* ~~tachado~~ ==marcado== '
            '<u>subrayado</u> `código`\notra línea\n\n### Tres\n\n> Cita\n\n'
            '```dart\nfinal a = 1;\n```\n\n---',
      ),
    ]);
    expect(d.parrafos.first, ('Title', 'Obras & <más>'));
    expect(d.parrafos, contains(('Heading1', 'Uno')));
    expect(d.parrafos, contains(('Heading3', 'Tres')));
    expect(d.parrafos, contains(('Quote', 'Cita')));
    expect(d.parrafos, contains(('Codigo', 'final a = 1;')));
    expect(d.parrafos.last.$1, 'Separador');
    expect(d.formato('negrita'), contains('w:b'));
    expect(d.formato('cursiva'), contains('w:i'));
    expect(d.formato('tachado'), contains('w:strike'));
    expect(d.formato('marcado'), contains('w:highlight'));
    expect(d.formato('subrayado'), contains('w:u'));
    expect(d.formato('código'), contains('w:rFonts'));
    expect(d.formato('final'), contains('w:color'));
    expect(d.documento.findAllElements('w:br'), hasLength(1));
    // Todos los estilos que se usan existen.
    final estilos = {
      for (final estilo in d.partes['word/styles.xml']!.findAllElements(
        'w:style',
      ))
        estilo.getAttribute('w:styleId'),
    };
    expect(
      estilos,
      containsAll([for (final (estilo, _) in d.parrafos) estilo]..remove('')),
    );
  });

  test(
    'Cada lista numerada lleva su cuenta y las casillas se marcan',
    () async {
      final d = await exportar([
        nota(
          'a',
          'A',
          '5. cinco\n6. seis\n\ntexto\n\n1. uno\n   - dentro\n\n'
              '- [ ] pendiente\n- [x] hecha',
        ),
      ]);
      (String?, String?) numeracion(String texto) {
        final numero = d.parrafo(texto).findAllElements('w:numPr').single;
        return (
          numero.getElement('w:numId')!.getAttribute('w:val'),
          numero.getElement('w:ilvl')!.getAttribute('w:val'),
        );
      }

      expect(numeracion('cinco'), numeracion('seis'));
      expect(numeracion('uno').$1, isNot(numeracion('cinco').$1));
      expect(numeracion('dentro'), ('1', '1'));
      final inicios = {
        for (final num in d.partes['word/numbering.xml']!.findAllElements(
          'w:num',
        ))
          num.getAttribute('w:numId'): num.findAllElements('w:startOverride')
              .firstOrNull
              ?.getAttribute('w:val'),
      };
      expect(inicios[numeracion('cinco').$1], '5');
      expect(inicios[numeracion('uno').$1], '1');
      expect(
        d.documento
            .findAllElements('w14:checked')
            .map((e) => e.getAttribute('w14:val')),
        ['0', '1'],
      );
    },
  );

  test('Las tablas repiten la cabecera y respetan la alineación', () async {
    final d = await exportar([
      nota('a', 'A', '| N | P |\n|---|--:|\n| x | 1 |\n| y |'),
    ]);
    final filas = d.documento.findAllElements('w:tr').toList();
    expect(filas, hasLength(3));
    expect(filas.first.findAllElements('w:tblHeader'), hasLength(1));
    expect(filas[1].findAllElements('w:tblHeader'), isEmpty);
    // A la fila corta se le añade la celda que le falta.
    expect(filas.map((f) => f.findElements('w:tc').length), [2, 2, 2]);
    expect(
      d.parrafo('1').findAllElements('w:jc').single.getAttribute('w:val'),
      'right',
    );
    expect(d.formato('N'), contains('w:b'));
  });

  test('Las notas al pie son las de Word, una sola vez cada una', () async {
    final d = await exportar([
      nota(
        'a',
        'A',
        'Una[^1], otra[^b] y la misma[^1].\n\n'
            '[^1]: Primera con [web](https://ejemplo.es/pie).\n[^b]: Segunda.',
      ),
      nota('b', 'B', 'Texto[^1].\n\n[^1]: Tercera.'),
    ]);
    expect(
      d.documento
          .findAllElements('w:footnoteReference')
          .map((e) => e.getAttribute('w:id')),
      ['1', '2', '3'],
    );
    expect(
      d.documento.findAllElements('w:fldSimple').single.getAttribute('w:instr'),
      contains('NOTEREF'),
    );
    final pies = d.partes['word/footnotes.xml']!
        .findAllElements('w:footnote')
        .skip(2)
        .map((e) => e.innerText.trim());
    expect(pies, ['Primera con web.', 'Segunda.', 'Tercera.']);
    expect(d.destinos('footnotes'), ['https://ejemplo.es/pie']);
    expect(d.parrafos.map((p) => p.$2).join(), isNot(contains('Primera con')));
  });

  test('Los enlaces llevan a su sitio y los dañados quedan en texto', () async {
    final d = await exportar([
      nota(
        'a',
        'A',
        '[web](https://ejemplo.es/a?b=1&c=2) [[B]] [[No está]] '
            '[vacía](http://) [rara](javascript:alert) [correo](mailto:a@ejemplo.es)',
      ),
      nota('b', 'B', 'Fin'),
    ]);
    expect(d.destinos(), [
      'https://ejemplo.es/a?b=1&c=2',
      'mailto:a@ejemplo.es',
    ]);
    expect(
      [
        for (final enlace in d.documento.findAllElements('w:hyperlink'))
          if (enlace.getAttribute('w:anchor') != null) enlace.innerText,
      ],
      ['B'],
    );
    final texto = d.parrafos.map((p) => p.$2).join('\n');
    for (final visible in ['No está', 'vacía', 'rara']) {
      expect(texto, contains(visible));
    }
    // La segunda nota empieza página.
    expect(d.parrafo('B').findAllElements('w:pageBreakBefore'), hasLength(1));
  });

  test('Las imágenes van dentro, giradas y sin pasar de la página', () async {
    final grande = imagen('grande.png', ancho: 3000, alto: 1500);
    final girada = imagen('girada.jpg', giro: 6);
    final fuente = nota(
      'a',
      'A',
      '${grande.markdown}\n\n${girada.markdown}\n\n'
          '| a |\n|---|\n| ${grande.markdown} |',
    );
    final adjuntos = [grande, girada];
    expect(
      plugin.saleComoZip([fuente], FormatoExportacion.docx, adjuntos: adjuntos),
      isFalse,
    );
    final d = await exportar([fuente], adjuntos: adjuntos);
    expect(d.archivos['word/media/${grande.id}.png'], grande.bytes);
    expect(d.archivos['word/media/${girada.id}.jpg'], girada.bytes);
    final medidas = [
      for (final e in d.documento.findAllElements('wp:extent'))
        (int.parse(e.getAttribute('cx')!), int.parse(e.getAttribute('cy')!)),
    ];
    expect(medidas, hasLength(3));
    // A4 con dos centímetros de margen a cada lado: 17 cm.
    expect(medidas[0].$1, closeTo(17 * 360000, 5000));
    expect(medidas[0].$1 / medidas[0].$2, closeTo(2, .01));
    // Las medidas son las de antes de girar.
    expect(medidas[1], (300 * 9525, 150 * 9525));
    expect(
      d.documento.findAllElements('a:xfrm').map((e) => e.getAttribute('rot')),
      [null, '5400000', null],
    );
    expect(medidas[2].$1, lessThan(medidas[0].$1));
  });

  test('Lo que no cabe dentro viaja en el ZIP, enlazado', () async {
    final informe = Adjunto.crear('informe (1).pdf', Uint8List.fromList([1]));
    final danada = Adjunto.crear('mala.png', Uint8List.fromList([1, 2]));
    final fuente = nota(
      'a',
      'Nota',
      '${informe.markdown}\n\n${danada.markdown}',
    );
    expect(
      plugin.etiquetaFormato(
        FormatoExportacion.docx,
        [fuente],
        adjuntos: [informe, danada],
      ),
      'Word (ZIP con adjuntos)',
    );
    final archivo = await plugin.exportar(
      [fuente],
      FormatoExportacion.docx,
      adjuntos: [informe, danada],
    );
    expect(archivo.nombre, 'Nota.zip');
    final zip = ZipDecoder().decodeBytes(archivo.bytes);
    expect(zip.map((a) => a.name), [
      'Nota.docx',
      informe.rutaExportada,
      danada.rutaExportada,
    ]);
    final d = Documento(zip.findFile('Nota.docx')!.content);
    expect(d.destinos(), [informe.enlaceExportado, danada.enlaceExportado]);
    expect(
      d.parrafos.map((p) => p.$2),
      containsAll(['informe (1).pdf', 'Adjunto: mala.png']),
    );
  });

  test('Las notas incrustadas entran con su contenido', () async {
    final notas = [
      nota('a', 'A', 'Antes[^1]\n\n![[B]]\n\n[[B#Parte]]\n\n[^1]: Pie de A.'),
      nota('b', 'B', '## Parte\n\nDentro[^1]\n\n![[A]]\n\n[^1]: Pie de B.'),
    ];
    final plan = PlanIncrustaciones.componer([
      notas.first,
    ], (titulo, _) => notas.where((n) => n.titulo == titulo).firstOrNull);
    final d = await exportar([notas.first], plan: plan);
    expect(
      d.parrafos,
      containsAllInOrder([
        ('Incrustada', 'B'),
        ('Heading2', 'Parte'),
        ('', 'Dentro'),
        ('', 'A · Ya se muestra más arriba.'),
      ]),
    );
    expect(d.documento.findAllElements('w:footnoteReference'), hasLength(2));
    expect(d.partes['word/footnotes.xml']!.innerText, contains('Pie de B.'));
    expect(
      d.documento
          .findAllElements('w:hyperlink')
          .map((e) => e.getAttribute('w:anchor')),
      everyElement(isNotNull),
    );
  });

  test('Los ajustes cambian la página, los datos y la marca de agua', () async {
    final a = nota('a', 'Título', 'Texto');
    XmlElement pagina(Documento d) =>
        d.documento.findAllElements('w:pgSz').single;
    final simple = await exportar([a]);
    expect(pagina(simple).getAttribute('w:w'), '11906');
    expect(simple.archivos, contains('word/footer1.xml'));
    expect(simple.archivos, isNot(contains('word/header1.xml')));

    final otra = await exportar(
      [a],
      ajustes: const AjustesExportacion(
        papel: PapelExportacion.a5,
        horizontal: true,
        titulo: false,
        datos: true,
        paginas: false,
        marcaAgua: true,
        textoMarca: 'Borrador & <x>',
      ),
    );
    expect(pagina(otra).getAttribute('w:orient'), 'landscape');
    expect(
      int.parse(pagina(otra).getAttribute('w:w')!),
      greaterThan(int.parse(pagina(otra).getAttribute('w:h')!)),
    );
    expect(otra.parrafos, [
      ('Marcador', ''),
      ('Datos', '2026-05-06'),
      ('', 'Texto'),
    ]);
    expect(otra.archivos, isNot(contains('word/footer1.xml')));
    expect(
      otra.partes['word/header1.xml']!
          .findAllElements('v:textpath')
          .last
          .getAttribute('string'),
      'Borrador & <x>',
    );

    final marca = imagen('marca.png').bytes;
    final conImagen = await exportar(
      [a],
      ajustes: AjustesExportacion(
        marcaAgua: true,
        tipoMarca: TipoMarca.imagen,
        imagenMarca: base64Encode(marca),
      ),
    );
    expect(conImagen.archivos['word/media/marca.png'], marca);
    expect(
      conImagen.partes['word/header1.xml']!
          .findAllElements('a:alphaModFix')
          .single
          .getAttribute('amt'),
      '8000',
    );
  });

  test(
    'Un texto con caracteres que XML no admite no daña el archivo',
    () async {
      final d = await exportar([
        nota(
          'a',
          'Con \u0001 control \uD800 suelto',
          'Un \u0007 timbre, \uFFFF y un 😀 entero\n\n'
              '${List.generate(12, (i) => '${'  ' * i}- nivel $i').join('\n')}',
        ),
        nota('b', '', ''),
      ]);
      expect(d.parrafos.first.$2, 'Con  control  suelto');
      expect(d.parrafos[1].$2, 'Un  timbre,  y un 😀 entero');
      expect(
        d.documento
            .findAllElements('w:ilvl')
            .map((e) => int.parse(e.getAttribute('w:val')!)),
        everyElement(lessThan(9)),
      );
    },
  );
}
