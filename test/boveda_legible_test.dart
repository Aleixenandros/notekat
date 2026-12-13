import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/datos/repositorio_boveda_nativo.dart';
import 'package:notekat/datos/rutas_notas.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/espacio.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/dominio/version_nota.dart';

import 'soporte/archivos_notas.dart';

Nota _nota(
  String id,
  String titulo, {
  String contenido = '',
  String carpeta = '',
  String espacio = '',
  int dia = 1,
}) => Nota(
  id: id,
  titulo: titulo,
  contenido: contenido,
  carpeta: carpeta,
  espacio: espacio,
  creadaEl: DateTime(2026, 1, dia),
  modificadaEl: DateTime(2026, 1, dia),
);

void main() {
  late Directory carpeta;
  setUp(() async {
    carpeta = await Directory.systemTemp.createTemp('notekat-legible-');
  });
  tearDown(() => carpeta.delete(recursive: true));

  Future<Boveda> recargar() async =>
      (await RepositorioBovedaNativo(carpeta).cargar())!;

  test('Los nombres son válidos en cualquier sistema', () {
    expect(RutasNotas.segmento('Diseño: "ñ"?'), 'Diseño_ _ñ__');
    expect(RutasNotas.segmento('a/b\\c'), 'a_b_c');
    expect(RutasNotas.segmento('Fin. '), 'Fin');
    expect(RutasNotas.segmento('.env'), '_env');
    expect(RutasNotas.segmento('..'), '_');
    expect(RutasNotas.segmento('CON'), 'CON_');
    expect(RutasNotas.segmento('lpt1.txt'), 'lpt1.txt_');
    expect(RutasNotas.segmento('  '), '_');
    expect(RutasNotas.segmento('x' * 300).length, 100);
  });

  // AUD-36: los nombres caben también medidos en bytes.
  test('El nombre se recorta por bytes sin partir un carácter', () {
    int bytes(String texto) => utf8.encode(texto).length;
    // Con «.md», « (99)» y el «.tmp» con que se escribe, menos de 255.
    for (final titulo in [
      '界' * 90,
      'ñ' * 100,
      '😀' * 60,
      '👨‍👩‍👧‍👦' * 30,
      'é' * 100,
    ]) {
      final nombre = RutasNotas.segmento(titulo);
      expect(bytes('$nombre (99).md.tmp'), lessThanOrEqualTo(255));
      expect(nombre.length, lessThanOrEqualTo(100));
      // Lo que queda es un prefijo de caracteres enteros.
      expect(titulo.startsWith(nombre), isTrue);
      expect(nombre.runes.last, isNot(0x200D));
      expect(utf8.decode(utf8.encode(nombre)), nombre);
    }
    expect(RutasNotas.segmento('界' * 90).runes.length, 80);
    // Una familia son siete signos unidos: o entra entera o no entra.
    expect(RutasNotas.segmento('👨‍👩‍👧‍👦' * 30).runes.length % 7, 0);
    // El acento no se separa de su letra.
    expect(RutasNotas.segmento('é' * 100).runes.length.isEven, isTrue);
    // Lo que ya cabía no cambia.
    expect(RutasNotas.segmento('x' * 300).length, 100);
    expect(RutasNotas.segmento('ñ' * 100), 'ñ' * 100);
  });

  test('Títulos largos en alfabetos de varios bytes se guardan y se '
      'reabren, también con el mismo prefijo', () async {
    final largo = '界' * 90;
    final notas = [
      _nota('a1', largo, contenido: 'Uno'),
      _nota('b2', '${'界' * 89}本', contenido: 'Dos', dia: 2),
      _nota('c3', '👨‍👩‍👧‍👦' * 30, contenido: 'Tres', dia: 3),
      _nota(
        'd4',
        'Dentro',
        contenido: 'Cuatro',
        carpeta: '${'文件夹' * 40}/${'子' * 95}',
        dia: 4,
      ),
    ];
    await RepositorioBovedaNativo(carpeta)
        .guardar(Boveda(notas: notas, carpetas: ['${'文件夹' * 40}/${'子' * 95}']));

    final boveda = await recargar();
    expect(boveda.archivosIgnorados, isEmpty);
    expect(
      {for (final nota in boveda.notas) nota.id: nota.titulo},
      {for (final nota in notas) nota.id: nota.titulo},
    );
    expect(
      {for (final nota in boveda.notas) nota.id: nota.contenido},
      {'a1': 'Uno', 'b2': 'Dos', 'c3': 'Tres', 'd4': 'Cuatro'},
    );
    final rutas = archivosNotas(carpeta.path);
    expect(rutas, hasLength(4));
    for (final ruta in rutas) {
      for (final parte in ruta.split('/')) {
        expect(utf8.encode('$parte.tmp').length, lessThanOrEqualTo(255));
      }
    }
    // Las dos que comparten prefijo no se pisan.
    expect(rutas.where((ruta) => ruta.endsWith(' (2).md')), hasLength(1));

    // Reabrir, cambiar una y volver a guardar no mueve las demás.
    final repositorio = RepositorioBovedaNativo(carpeta);
    final abierta = (await repositorio.cargar())!;
    await repositorio.guardar(
      Boveda(
        notas: [
          for (final nota in abierta.notas)
            nota.id == 'b2' ? nota.copiar(contenido: 'Dos y medio') : nota,
        ],
        carpetas: abierta.carpetas,
      ),
    );
    expect(archivosNotas(carpeta.path), rutas);
    expect(
      (await recargar()).notas.firstWhere((nota) => nota.id == 'b2').contenido,
      'Dos y medio',
    );
  });

  test('Una bóveda con notes/<id>.md se ordena sin perder nada', () async {
    // Como la dejaba Notekat 0.9.
    final notas = [
      _nota('a1', 'Ideas', contenido: 'Uno', carpeta: 'Proyectos/Web'),
      _nota('b2', 'Lista', contenido: 'Dos'),
      _nota('c3', 'Reunión', contenido: 'Tres', espacio: 'trabajo'),
    ];
    final dir = Directory('${carpeta.path}/notes')..createSync();
    for (final nota in notas) {
      final metadatos = nota
          .aJson(incluirContenido: false)
          .entries
          .map((e) => '${e.key}: ${jsonEncode(e.value)}')
          .join('\n');
      File('${dir.path}/${nota.id}.md')
          .writeAsStringSync('---\n$metadatos\n---\n${nota.contenido}');
    }
    File('${carpeta.path}/workspace.json').writeAsStringSync(
      jsonEncode({
        'version': 3,
        'folders': ['Proyectos', 'Proyectos/Web', 'Vacía'],
        'spaces': [
          {'id': 'trabajo', 'name': 'Trabajo', 'folders': <String>[]},
        ],
        'selectedId': 'a1',
        'darkMode': false,
        'tareas': <Object>[],
      }),
    );
    Directory('${carpeta.path}/history').createSync();
    File('${carpeta.path}/history/a1.json').writeAsStringSync(
      jsonEncode([
        VersionNota(
          titulo: 'Ideas',
          contenido: 'Cero',
          fecha: DateTime(2025),
        ).aJson(),
      ]),
    );

    final repositorio = RepositorioBovedaNativo(carpeta);
    final cargada = (await repositorio.cargar())!;
    expect(
      cargada.notas.map((n) => n.contenido),
      unorderedEquals(['Uno', 'Dos', 'Tres']),
    );
    await repositorio.guardar(cargada);

    expect(archivosNotas(carpeta.path), [
      'notes/Principal/Lista.md',
      'notes/Principal/Proyectos/Web/Ideas.md',
      'notes/Trabajo/Reunión.md',
    ]);
    expect(
      Directory('${carpeta.path}/notes/Principal/Vacía').existsSync(),
      isTrue,
    );
    final otra = await recargar();
    expect(
      {for (final n in otra.notas) n.id: n.contenido},
      {'a1': 'Uno', 'b2': 'Dos', 'c3': 'Tres'},
    );
    expect(otra.historial['a1'], hasLength(1));
    // Notekat 0.9 solo acepta del 1 al 3: no la abriría como si estuviera vacía.
    final opciones = jsonDecode(
      File('${carpeta.path}/workspace.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(opciones['version'], RepositorioBovedaNativo.formatoCarpetas);
    expect(() => Boveda.desdeJson(opciones), throwsFormatException);
  });

  test('Renombrar y mover una nota mueve su archivo', () async {
    final repositorio = RepositorioBovedaNativo(carpeta);
    var nota = _nota('n', 'Ideas', contenido: 'Texto', carpeta: 'A/B');
    await repositorio.guardar(Boveda(notas: [nota], carpetas: ['A', 'A/B']));
    expect(archivosNotas(carpeta.path), ['notes/Principal/A/B/Ideas.md']);

    nota = nota.copiar(titulo: 'Ideas nuevas');
    await repositorio.guardar(Boveda(notas: [nota], carpetas: ['A', 'A/B']));
    expect(archivosNotas(carpeta.path), [
      'notes/Principal/A/B/Ideas nuevas.md',
    ]);

    // Solo mayúsculas: también en sistemas que no las distinguen.
    nota = nota.copiar(titulo: 'IDEAS NUEVAS');
    await repositorio.guardar(Boveda(notas: [nota], carpetas: ['A', 'A/B']));
    expect(archivosNotas(carpeta.path), [
      'notes/Principal/A/B/IDEAS NUEVAS.md',
    ]);

    // Fuera de la carpeta, que ya no existe: se retira vacía.
    nota = nota.copiar(carpeta: '', contenido: 'Cambiado');
    await repositorio.guardar(Boveda(notas: [nota]));
    expect(archivosNotas(carpeta.path), ['notes/Principal/IDEAS NUEVAS.md']);
    expect(
      Directory('${carpeta.path}/notes/Principal/A').existsSync(),
      isFalse,
    );
    expect((await recargar()).notas.single.contenido, 'Cambiado');
  });

  test('Una carpeta con otros archivos no se borra', () async {
    final repositorio = RepositorioBovedaNativo(carpeta);
    await repositorio.guardar(
      Boveda(
        notas: [_nota('n', 'Nota', carpeta: 'Fotos')],
        carpetas: ['Fotos'],
      ),
    );
    File('${carpeta.path}/notes/Principal/Fotos/mía.jpg')
        .writeAsStringSync('x');
    await repositorio.guardar(Boveda(notas: [_nota('n', 'Nota')]));
    expect(
      File('${carpeta.path}/notes/Principal/Fotos/mía.jpg').existsSync(),
      isTrue,
    );
  });

  test('Nombres que chocan llevan número y no se pisan', () async {
    final repositorio = RepositorioBovedaNativo(carpeta);
    final notas = [
      _nota('a', 'a:b', contenido: 'A', dia: 1),
      _nota('b', 'a?b', contenido: 'B', dia: 2),
      _nota('c', 'Igual', contenido: 'C'),
      _nota('d', 'Igual', contenido: 'D', espacio: 'otro'),
    ];
    await repositorio.guardar(
      Boveda(
        notas: notas,
        espacios: const [Espacio(id: 'otro', nombre: 'Principal')],
      ),
    );
    expect(archivosNotas(carpeta.path), [
      'notes/Principal (2)/Igual.md',
      'notes/Principal/Igual.md',
      'notes/Principal/a_b (2).md',
      'notes/Principal/a_b.md',
    ]);
    expect(archivoNota(carpeta.path, 'a')!.path, endsWith('a_b.md'));
    // Guardar otra vez no los cambia de sitio.
    await repositorio.guardar(
      Boveda(
        notas: [notas[1], notas[0], ...notas.skip(2)],
        espacios: const [Espacio(id: 'otro', nombre: 'Principal')],
      ),
    );
    expect(archivoNota(carpeta.path, 'a')!.path, endsWith('a_b.md'));
    expect(archivoNota(carpeta.path, 'b')!.path, endsWith('a_b (2).md'));
  });

  test('Dos notas que se intercambian el título no pierden su texto', () async {
    final repositorio = RepositorioBovedaNativo(carpeta);
    await repositorio.guardar(
      Boveda(
        notas: [
          _nota('x', 'Uno', contenido: 'Texto de x'),
          _nota('y', 'Dos', contenido: 'Texto de y'),
        ],
      ),
    );
    await repositorio.guardar(
      Boveda(
        notas: [
          _nota('x', 'Dos', contenido: 'Texto de x'),
          _nota('y', 'Uno', contenido: 'Texto de y'),
        ],
      ),
    );
    expect(archivosNotas(carpeta.path), [
      'notes/Principal/Dos.md',
      'notes/Principal/Uno.md',
    ]);
    expect(archivoNota(carpeta.path, 'x')!.path, endsWith('Dos.md'));
    expect(
      archivoNota(carpeta.path, 'x')!.readAsStringSync(),
      contains('Texto de x'),
    );
    final otra = await recargar();
    expect(
      {for (final n in otra.notas) n.id: '${n.titulo}|${n.contenido}'},
      {'x': 'Dos|Texto de x', 'y': 'Uno|Texto de y'},
    );
  });

  test(
    'Un traslado interrumpido no duplica la nota; una copia a mano se avisa',
    () async {
      final repositorio = RepositorioBovedaNativo(carpeta);
      await repositorio.guardar(
        Boveda(notas: [_nota('n', 'Nota', contenido: 'X')]),
      );
      final original = archivoNota(carpeta.path, 'n')!;
      // Quedó escrita en el sitio nuevo sin borrar el anterior.
      original.copySync('${carpeta.path}/notes/n.md');
      // Y alguien copió otra a mano y la cambió. Su ruta va delante, con la
      // misma fecha: gana igualmente la que tiene una copia idéntica.
      File('${carpeta.path}/notes/Principal/A copia.md').writeAsStringSync(
        original.readAsStringSync().replaceFirst('\nX', '\nOtro texto'),
      );

      final otro = RepositorioBovedaNativo(carpeta);
      final cargada = (await otro.cargar())!;
      expect(cargada.notas, hasLength(1));
      expect(cargada.archivosIgnorados.single, endsWith('A copia.md'));
      await otro.guardar(cargada);
      expect(File('${carpeta.path}/notes/n.md').existsSync(), isFalse);
      expect(
        File('${carpeta.path}/notes/Principal/A copia.md').existsSync(),
        isTrue,
      );
    },
  );

  test('Renombrar un espacio mueve su carpeta', () async {
    final repositorio = RepositorioBovedaNativo(carpeta);
    final nota = _nota('n', 'Nota', espacio: 'e', contenido: 'Hola');
    await repositorio.guardar(
      Boveda(
        notas: [nota],
        espacios: const [Espacio(id: 'e', nombre: 'Casa')],
      ),
    );
    expect(archivosNotas(carpeta.path), ['notes/Casa/Nota.md']);
    await repositorio.guardar(
      Boveda(
        notas: [nota],
        espacios: const [Espacio(id: 'e', nombre: 'Hogar')],
      ),
    );
    expect(archivosNotas(carpeta.path), ['notes/Hogar/Nota.md']);
    expect(Directory('${carpeta.path}/notes/Casa').existsSync(), isFalse);
  });
}
