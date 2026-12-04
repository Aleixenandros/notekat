// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/carpeta_importacion.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion/importacion.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/interfaz/componentes/dialogo_importacion.dart';

import 'soporte/repositorio_memoria.dart';

/// Una imagen PNG mínima: lo que importa es que sean bytes de imagen.
final _png = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  ),
);

ArchivoOrigen archivo(String ruta, Object contenido) {
  final bytes = contenido is String
      ? Uint8List.fromList(utf8.encode(contenido))
      : Uint8List.fromList(contenido as List<int>);
  return (ruta: ruta, tamano: bytes.length, leer: () async => bytes);
}

Nota nota(String titulo, {String contenido = '', String carpeta = ''}) => Nota(
  id: titulo.hashCode.toRadixString(16),
  titulo: titulo,
  contenido: contenido,
  carpeta: carpeta,
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026),
);

/// Una carpeta de Markdown como las que se exportan de otras aplicaciones:
/// subcarpetas, imágenes con rutas relativas y enlaces entre notas.
List<ArchivoOrigen> carpetaViaje() => [
  archivo(
    'Viaje/Índice.md',
    '# Viaje\n'
        'Empieza por el [primer día](dias/d%C3%ADa%201.md) y mira el '
        '[mapa](<recursos/mapa del sitio.png>).\n'
        '![](img/foto.png)\n'
        '```\n[no se toca](dias/día 1.md)\n```\n',
  ),
  archivo(
    'Viaje/dias/día 1.md',
    'Vuelve al [índice](../Índice.md). ![Playa](../img/foto.png) '
        '![[foto.png]] [web](https://example.com/a.md)',
  ),
  archivo('Viaje/img/foto.png', _png),
  archivo('Viaje/img/sobra.png', _png),
  archivo('Viaje/notas.pdf', [1, 2, 3]),
  archivo('Viaje/.obsidian/app.json', '{}'),
];

void main() {
  Future<(ControladorBoveda, RepositorioMemoria)> crear({
    List<Nota> notas = const [],
    List<String> carpetas = const [],
  }) async {
    final repositorio = RepositorioMemoria()
      ..guardada = Boveda(notas: notas, carpetas: carpetas);
    final c = ControladorBoveda(repositorio);
    addTearDown(() async {
      await c.guardarPendientes();
      c.dispose();
    });
    await c.inicializar();
    return (c, repositorio);
  }

  test(
    'Importa el lote de una vez: un aviso, un guardado y una pestaña',
    () async {
      final (c, repositorio) = await crear(notas: [nota('Antes')]);
      c.seleccionarNota(c.notas.single.id);
      await c.guardarPendientes();
      final escrituras = repositorio.escrituras;
      final avisos = <(int, EstadoGuardado)>[];
      c.addListener(() => avisos.add((c.notas.length, c.estadoGuardado)));

      final plan = c.importarNotasEnLote(
        await leerLote([
          archivo('b.md', 'Dos'),
          archivo('a.md', 'Uno'),
          archivo('c.txt', 'Tres'),
        ]),
      );

      // Un solo aviso de cambio, con todo ya dentro, y el del guardado que
      // empieza; nunca un estado a medias.
      expect(avisos, [
        (4, EstadoGuardado.guardado),
        (4, EstadoGuardado.guardando),
      ]);
      expect(plan.nuevas.map((n) => n.titulo), ['a', 'b', 'c']);
      // Una pestaña más, la de la primera; las demás quedan marcadas.
      expect(c.notasAbiertas.map((n) => n.titulo), ['Antes', 'a']);
      expect(c.notaSeleccionada!.titulo, 'a');
      expect(c.notasMarcadas.map((n) => n.titulo).toSet(), {'a', 'b', 'c'});
      await c.guardarPendientes();
      expect(repositorio.escrituras, escrituras + 1);
      expect(repositorio.guardada!.notas, hasLength(4));
    },
  );

  test('Lee otras codificaciones y omite lo que no es texto', () async {
    final (c, _) = await crear();
    // «Canción “año” 5€…» en Windows-1252; «Ópera» en Latin-1.
    final windows = [
      ...latin1.encode('Canción '),
      0x93, ...latin1.encode('año'), 0x94, //
      ...latin1.encode(' 5'), 0x80, 0x85,
    ];
    final utf16 = [
      0xFF,
      0xFE,
      for (final u in 'Hola'.codeUnits) ...[u, 0],
    ];
    final lote = await leerLote([
      archivo('windows.txt', windows),
      archivo('latin1.md', latin1.encode('Ópera')),
      archivo('utf8.md', '﻿Árbol'),
      archivo('utf16.md', utf16),
      archivo('binario.md', [0x50, 0x4B, 0, 0, 1]),
    ]);
    expect(lote.omitidos, [
      (ruta: 'binario.md', motivo: MotivoOmision.noEsTexto),
    ]);
    expect(
      {for (final t in lote.convertidos) t.ruta: t.codificacion},
      {
        'latin1.md': 'Windows-1252',
        'utf16.md': 'UTF-16',
        'windows.txt': 'Windows-1252',
      },
    );
    c.importarNotasEnLote(lote);
    String de(String titulo) => c.notaPorTitulo(titulo)!.contenido;
    expect(de('windows'), 'Canción “año” 5€…');
    expect(de('latin1'), 'Ópera');
    expect(de('utf8'), 'Árbol');
    expect(de('utf16'), 'Hola');
  });

  test('Sanea los títulos y evita choques dentro y fuera del lote', () async {
    final (c, _) = await crear(notas: [nota('Idea', contenido: 'Otra cosa')]);
    final plan = c.importarNotasEnLote(
      await leerLote([
        archivo('Plan [v2].md', 'Plan'),
        archivo('a|b.md', 'Barra'),
        archivo('Idea.md', 'Nueva idea'),
        archivo('x/Nota.md', 'Una'),
        archivo('y/Nota.md', 'Otra'),
        archivo('Índice.md', '[Plan](Plan%20%5Bv2%5D.md), [[Idea]], [[Nota]]'),
      ]),
    );
    final titulos = {for (final n in plan.notas) n.origen: n.titulo};
    expect(titulos, {
      'Idea.md': 'Idea (2)',
      'Plan [v2].md': 'Plan (v2)',
      'a|b.md': 'a-b',
      'Índice.md': 'Índice',
      'x/Nota.md': 'Nota',
      'y/Nota.md': 'Nota (2)',
    });
    expect(
      plan.renombradas.map((n) => n.origen),
      containsAll(['Idea.md', 'Plan [v2].md', 'a|b.md', 'y/Nota.md']),
    );
    for (final titulo in titulos.values) {
      expect(titulo, isNot(matches(RegExp(r'[\[\]|]'))));
      expect(c.notaPorTitulo(titulo), isNotNull);
    }
    // Los enlaces del lote siguen a sus notas aunque cambien de título.
    expect(
      c.notaPorTitulo('Índice')!.contenido,
      '[[Plan (v2)|Plan]], [[Idea (2)]], [[Nota]]',
    );
    expect(c.notaPorTitulo('Idea')!.contenido, 'Otra cosa');
  });

  test(
    'Una carpeta conserva subcarpetas, adjunta sus imágenes y enlaza sus notas',
    () async {
      final (c, _) = await crear();
      final lote = await leerLote(carpetaViaje());
      final plan = c.planificarImportacion(lote);
      // La vista previa: nada ha cambiado todavía.
      expect(c.notas, isEmpty);
      expect(plan.nuevas.map((n) => (n.carpeta, n.titulo)), [
        ('Viaje', 'Índice'),
        ('Viaje/dias', 'día 1'),
      ]);
      expect(plan.carpetas, ['Viaje', 'Viaje/dias']);
      expect(plan.adjuntos.map((a) => a.nombre), ['foto.png']);
      expect(plan.omitidos, [
        (ruta: 'Viaje/notas.pdf', motivo: MotivoOmision.formato),
        (ruta: 'Viaje/img/sobra.png', motivo: MotivoOmision.imagenSinUso),
      ]);

      c.importarNotasEnLote(lote);
      final foto = c.adjuntos.single;
      expect(foto.bytes, _png);
      expect(c.carpetas, containsAll(['Viaje', 'Viaje/dias']));
      final indice = c.notaPorTitulo('Índice')!;
      expect(indice.carpeta, 'Viaje');
      expect(
        indice.contenido,
        '# Viaje\n'
        'Empieza por el [[día 1|primer día]] y mira el '
        '[mapa](<recursos/mapa del sitio.png>).\n'
        '![foto.png](adjunto:${foto.id})\n'
        '```\n[no se toca](dias/día 1.md)\n```\n',
      );
      final dia = c.notaPorTitulo('día 1')!;
      expect(dia.carpeta, 'Viaje/dias');
      expect(
        dia.contenido,
        'Vuelve al [[Índice]]. ![Playa](adjunto:${foto.id}) '
        '![foto.png](adjunto:${foto.id}) [web](https://example.com/a.md)',
      );
      expect(c.enlacesEntrantes(indice).single.id, dia.id);
      expect(c.adjuntosDe(dia).single.id, foto.id);
    },
  );

  test('Repetir la importación no duplica nada', () async {
    // Ya hay un «Índice» en otra carpeta: el importado se llama «Índice (2)»
    // y se reconoce igualmente la segunda vez.
    final (c, repositorio) = await crear(notas: [nota('Índice')]);
    final primera = c.importarNotasEnLote(await leerLote(carpetaViaje()));
    expect(primera.nuevas.map((n) => n.titulo), ['Índice (2)', 'día 1']);
    await c.guardarPendientes();
    final escrituras = repositorio.escrituras;
    final notas = c.todasLasNotas.length;

    var avisos = 0;
    c.addListener(() => avisos++);
    final segunda = c.importarNotasEnLote(await leerLote(carpetaViaje()));
    expect(segunda.nuevas, isEmpty);
    expect(segunda.repetidas.map((n) => n.titulo), ['Índice (2)', 'día 1']);
    expect(avisos, 0);
    expect(c.todasLasNotas, hasLength(notas));
    await c.guardarPendientes();
    expect(repositorio.escrituras, escrituras);

    // Si un archivo cambia, solo entra ese, sin tocar la nota anterior.
    final cambiada = [
      for (final a in carpetaViaje())
        a.ruta == 'Viaje/dias/día 1.md'
            ? archivo(a.ruta, 'Vuelve al [índice](../Índice.md). Y algo más.')
            : a,
    ];
    final tercera = c.importarNotasEnLote(await leerLote(cambiada));
    expect(tercera.repetidas.map((n) => n.titulo), ['Índice (2)']);
    expect(tercera.nuevas.single.titulo, 'día 1 (2)');
    expect(
      tercera.nuevas.single.contenido,
      'Vuelve al [[Índice (2)]]. Y algo más.',
    );
    expect(c.adjuntos, hasLength(1));
  });

  test(
    'Todo el lote va a la carpeta filtrada, también lo de subcarpetas',
    () async {
      final (c, _) = await crear(carpetas: ['A']);
      c.cambiarListado(enArbol: false);
      c.cambiarFiltro(FiltroNotas.todas, enCarpeta: 'A');
      c.importarNotasEnLote(
        await leerLote([
          archivo('uno.md', '1'),
          archivo('dos.md', '2'),
          archivo('Sub/tres.md', '3'),
        ]),
      );
      expect(
        {for (final n in c.notas) n.titulo: n.carpeta},
        {'uno': 'A', 'dos': 'A', 'tres': 'A/Sub'},
      );
      // Siguen a la vista: el filtro se mantiene porque todo está dentro.
      expect(c.carpeta, 'A');
      expect(c.notasVisibles, hasLength(3));
    },
  );

  test('Los ejemplos se añaden con un solo aviso y una pestaña', () async {
    final (c, _) = await crear();
    final avisos = <int>[];
    c.addListener(() => avisos.add(c.notas.length));
    c.anadirNotasEjemplo();
    final ejemplos = c.notas.length;
    expect(ejemplos, greaterThan(1));
    // El del cambio y el del guardado que empieza.
    expect(avisos, [ejemplos, ejemplos]);
    expect(c.notasAbiertas, hasLength(1));
    expect(c.modoEditor, ModoEditor.leer);
  });

  test('Renombrar una carpeta mantiene plegadas sus subcarpetas', () async {
    final (c, _) = await crear(carpetas: ['A', 'A/B']);
    c.alternarCarpeta('A/B');
    expect(c.renombrarCarpeta('A', 'C'), isNull);
    expect(c.carpetasPlegadas, {'C/B'});
  });

  test('Un ZIP se importa como la carpeta que contiene', () async {
    Uint8List zip(Map<String, String> archivos) {
      final archivo = Archive();
      for (final MapEntry(:key, :value) in archivos.entries) {
        archivo.addFile(ArchiveFile.string(key, value));
      }
      return ZipEncoder().encodeBytes(archivo);
    }

    final dentro = archivosDeZip(
      zip({'Viaje/a.md': 'A', '__MACOSX/Viaje/._a.md': 'x'}),
      'exportado.zip',
    );
    expect(dentro.map((a) => a.ruta), ['Viaje/a.md']);
    final sueltos = archivosDeZip(
      zip({'a.md': 'A', 'sub/b.md': 'B'}),
      'Notas.zip',
    );
    expect(sueltos.map((a) => a.ruta), ['Notas/a.md', 'Notas/sub/b.md']);
    expect(utf8.decode(await sueltos.last.leer()), 'B');
  });

  test(
    'Leer una carpeta del disco no cambia sus archivos y salta los ocultos',
    () async {
      final temporal = await Directory.systemTemp.createTemp('notekat-');
      addTearDown(() => temporal.delete(recursive: true));
      final raiz = Directory('${temporal.path}/Apuntes');
      final archivos = {
        'tema.md': utf8.encode('Ver [otro](sub/otro.md) ![](img/a.png)'),
        'sub/otro.md': latin1.encode('Acción'),
        'img/a.png': _png,
        '.git/config': utf8.encode('x'),
      };
      for (final MapEntry(:key, :value) in archivos.entries) {
        final f = File('${raiz.path}/$key');
        await f.create(recursive: true);
        await f.writeAsBytes(value);
      }
      final antes = {
        for (final f in raiz.listSync(recursive: true).whereType<File>())
          f.path: (f.readAsBytesSync(), f.lastModifiedSync()),
      };

      final origen = await archivosDeCarpeta(raiz.path);
      expect(origen.map((a) => a.ruta).toSet(), {
        'Apuntes/tema.md',
        'Apuntes/sub/otro.md',
        'Apuntes/img/a.png',
      });
      final (c, _) = await crear();
      final plan = c.importarNotasEnLote(await leerLote(origen));
      expect(plan.nuevas, hasLength(2));
      expect(c.notaPorTitulo('otro')!.contenido, 'Acción');
      expect(c.notaPorTitulo('tema')!.contenido, startsWith('Ver [[otro]]'));

      final despues = {
        for (final f in raiz.listSync(recursive: true).whereType<File>())
          f.path: (f.readAsBytesSync(), f.lastModifiedSync()),
      };
      expect(despues.keys, unorderedEquals(antes.keys));
      for (final ruta in antes.keys) {
        expect(despues[ruta]!.$1, antes[ruta]!.$1);
        expect(despues[ruta]!.$2, antes[ruta]!.$2);
      }
    },
  );

  testWidgets('La vista previa resume la carpeta y pide confirmación', (
    p,
  ) async {
    final (c, _) = await p.runAsync(() async {
      final creado = await crear(notas: [nota('Índice')]);
      creado.$1.importarNotasEnLote(
        await leerLote(carpetaViaje().take(3).toList()),
      );
      return creado;
    }) as (ControladorBoveda, RepositorioMemoria);
    final lote = (await p.runAsync(() => leerLote(carpetaViaje())))!;
    final plan = c.planificarImportacion(lote);
    bool? respuesta;
    await p.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (contexto) => TextButton(
            onPressed: () async =>
                respuesta = await mostrarVistaPreviaImportacion(contexto, plan),
            child: const Text('Abrir'),
          ),
        ),
      ),
    );
    await p.tap(find.text('Abrir'));
    await p.pumpAndSettle();
    expect(find.text('0 notas nuevas'), findsOneWidget);
    expect(
      find.text('2 ya estaban importadas: no se repetirán.'),
      findsOneWidget,
    );
    expect(find.textContaining('Viaje/notas.pdf'), findsOneWidget);
    // Sin nada nuevo no hay nada que confirmar.
    final boton = p.widget<FilledButton>(
      find.byKey(const Key('confirmar-importacion')),
    );
    expect(boton.onPressed, isNull);
    await p.tap(find.text('Cancelar'));
    await p.pumpAndSettle();
    expect(respuesta, isFalse);
  });
}
