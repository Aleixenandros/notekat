import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/datos/repositorio_boveda_nativo.dart';
import 'package:notekat/dominio/adjunto.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/plugins/plugin_exportacion.dart';
import 'package:notekat/sincronizacion/servicio_sincronizacion.dart';
import 'package:notekat/sincronizacion/transporte.dart';

import 'soporte/repositorio_memoria.dart';

Nota nota(String contenido) => Nota(
  id: 'nota',
  titulo: 'Con archivos',
  contenido: contenido,
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026),
);
Adjunto archivo(String nombre, String datos) =>
    Adjunto.crear(nombre, Uint8List.fromList(utf8.encode(datos)));

class _TransporteMemoria implements TransporteSincronizacion {
  String? contenido;
  void Function()? alEscribir;
  bool fallar = false;
  @override
  Future<DocumentoRemoto> leer() async => DocumentoRemoto(contenido, null);
  @override
  Future<String?> version() async => null;
  @override
  Future<String?> escribir(String fuente, String? versionAnterior) async {
    if (fallar) throw StateError('Conflicto de versión remota');
    alEscribir?.call();
    contenido = fuente;
    return null;
  }

  @override
  void cerrar() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // AUD-37: la ficha de un adjunto ausente no se pierde al guardar.
  test('Un adjunto cuyo archivo falta conserva su ficha y vuelve al '
      'devolver el archivo, sin volver a adjuntarlo', () async {
    final carpeta = await Directory.systemTemp.createTemp('notekat-ausente-');
    addTearDown(() => carpeta.delete(recursive: true));
    final adjunto = archivo('informe.txt', 'contenido del informe');
    await RepositorioBovedaNativo(carpeta).guardar(
      Boveda(notas: [nota('Mira ${adjunto.markdown}')], adjuntos: [adjunto]),
    );
    final binario = File('${carpeta.path}/attachments/${adjunto.id}');
    final aparte = File('${carpeta.path}/aparte');
    await binario.rename(aparte.path);
    Future<List<dynamic>> fichas() async =>
        (jsonDecode(await File('${carpeta.path}/workspace.json').readAsString())
                as Map)['attachments']
            as List? ??
        const [];

    final c = ControladorBoveda(RepositorioBovedaNativo(carpeta));
    await c.inicializar();
    expect(c.adjuntoPorId(adjunto.id), isNull);
    expect(c.archivosIgnorados, hasLength(1));
    expect(c.adjuntosAusentes.single.nombre, 'informe.txt');
    expect(c.adjuntosAusentes.single.tamano, adjunto.bytes.length);
    expect(c.adjuntosAusentes.single.incompleto, isFalse);
    // Guardar cualquier otro cambio no borra la ficha.
    c.alternarFavorita('nota');
    await c.guardarPendientes();
    expect((await fichas()).single['id'], adjunto.id);

    // Una copia a medias se reconoce como tal y tampoco se da por buena.
    await binario.writeAsBytes((await aparte.readAsBytes()).sublist(0, 5));
    await c.recargar();
    expect(c.adjuntoPorId(adjunto.id), isNull);
    expect(c.adjuntosAusentes.single.incompleto, isTrue);
    c.alternarFavorita('nota');
    await c.guardarPendientes();
    expect((await fichas()).single['id'], adjunto.id);
    expect(await binario.length(), 5);

    // Vuelve el mismo archivo: el enlace funciona otra vez.
    await aparte.copy(binario.path);
    await c.recargar();
    expect(c.adjuntoPorId(adjunto.id)!.bytes, adjunto.bytes);
    expect(c.adjuntosAusentes, isEmpty);
    expect(c.archivosIgnorados, isEmpty);
    expect(c.notaPorId('nota')!.contenido, contains(adjunto.enlace));
    c.alternarFavorita('nota');
    await c.guardarPendientes();
    expect(await fichas(), hasLength(1));
    c.dispose();
  });

  test('La ficha de un adjunto retirado a propósito sí deja de guardarse, '
      'y la de uno ausente sigue', () async {
    final carpeta = await Directory.systemTemp.createTemp('notekat-ausente-');
    addTearDown(() => carpeta.delete(recursive: true));
    final presente = archivo('uno.txt', 'uno');
    final ausente = archivo('dos.txt', 'dos');
    final notas = [nota('${presente.markdown} ${ausente.markdown}')];
    await RepositorioBovedaNativo(carpeta)
        .guardar(Boveda(notas: notas, adjuntos: [presente, ausente]));
    await File('${carpeta.path}/attachments/${ausente.id}').delete();

    final repositorio = RepositorioBovedaNativo(carpeta);
    final boveda = (await repositorio.cargar())!;
    expect(boveda.adjuntos.single.id, presente.id);
    // Se libera el que está: se guarda la bóveda sin él.
    await repositorio.guardar(Boveda(notas: boveda.notas));

    final opciones = jsonDecode(
      await File('${carpeta.path}/workspace.json').readAsString(),
    ) as Map;
    expect((opciones['attachments'] as List).map((ficha) => ficha['id']), [
      ausente.id,
    ]);
    expect(
      await File('${carpeta.path}/attachments/${presente.id}').exists(),
      isFalse,
    );
    // Si llega de nuevo (al sincronizar, por ejemplo), se escribe y deja de
    // constar como ausente.
    await repositorio.guardar(Boveda(notas: boveda.notas, adjuntos: [ausente]));
    final otra = (await RepositorioBovedaNativo(carpeta).cargar())!;
    expect(otra.adjuntos.single.id, ausente.id);
    expect(otra.adjuntosAusentes, isEmpty);
  });

  test(
    'Los adjuntos son inmutables, verificables y no colisionan por nombre',
    () {
      final datos = Uint8List.fromList([1, 2, 3]);
      final adjunto = Adjunto.crear('../../información [final].pdf', datos);
      datos[0] = 9;
      expect(adjunto.nombre, 'información [final].pdf');
      expect(adjunto.bytes, [1, 2, 3]);
      expect(() => adjunto.bytes[0] = 9, throwsUnsupportedError);
      expect(adjunto.id, isNot(Adjunto.crear(adjunto.nombre, datos).id));
      expect(
        adjunto.id,
        Adjunto.crear(adjunto.nombre, Uint8List.fromList([1, 2, 3])).id,
      );
      expect(adjunto.markdown, contains(r'información \[final\].pdf'));
      expect(Adjunto.desdeJson(adjunto.aJson()).bytes, adjunto.bytes);
      expect(
        () => Adjunto.desdeJson({...adjunto.aJson(), 'data': 'YWJj'}),
        throwsFormatException,
      );
      expect(
        () => Adjunto.desdeJson({...adjunto.aJson(), 'id': '../fuera'}),
        throwsFormatException,
      );
      expect(Boveda.desdeJson({'version': 1, 'notes': []}).adjuntos, isEmpty);
      expect(
        Boveda.desdeJson(Boveda(notas: [], adjuntos: [adjunto]).aJson())
            .adjuntos
            .single
            .id,
        adjunto.id,
      );
    },
  );

  test('Distingue vídeo WebM y audio M4A aunque compartan contenedor', () {
    final ebml = Uint8List.fromList([0x1a, 0x45, 0xdf, 0xa3, 0x9f]);
    expect(Adjunto.crear('video.webm', ebml).esVideo, isTrue);
    expect(archivo('grabacion.m4a', 'audio').esAudio, isTrue);
    expect(
      Adjunto.crear(
        'informe.docx',
        Uint8List.fromList([0x50, 0x4b, 3, 4]),
      ).tipoMime,
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    );
    final especial = archivo('informe) final.pdf', '%PDF-1.7');
    expect(especial.enlaceExportado, contains('%29%20'));
    expect(archivo('CON.txt', 'texto').nombre, 'archivo-CON.txt');
  });

  test('El repositorio conserva binarios sin reescribirlos al editar; detecta daños', () async {
    final carpeta = await Directory.systemTemp.createTemp('notekat-adjuntos-');
    addTearDown(() => carpeta.delete(recursive: true));
    final adjunto = archivo('informe.pdf', '%PDF-1.7\narchivo');
    final original = nota(adjunto.markdown);
    final repositorio = RepositorioBovedaNativo(carpeta);
    await repositorio.guardar(Boveda(notas: [original], adjuntos: [adjunto]));
    final binario = File('${carpeta.path}/attachments/${adjunto.id}');
    final fecha = DateTime(2000);
    await binario.setLastModified(fecha);
    await repositorio.guardar(
      Boveda(
        notas: [
          original.copiar(
            contenido: '${original.contenido}\nEditada',
            eliminada: true,
          ),
        ],
        adjuntos: [adjunto],
      ),
    );
    expect((await binario.lastModified()).year, 2000);
    final metadatos = jsonDecode(
      await File('${carpeta.path}/workspace.json').readAsString(),
    ) as Map;
    // En disco, el formato de las carpetas legibles; el contenido es el de
    // siempre.
    expect(metadatos['version'], RepositorioBovedaNativo.formatoCarpetas);
    expect(
      (metadatos['attachments'] as List).single.containsKey('data'),
      isFalse,
    );
    final reabierta = await RepositorioBovedaNativo(carpeta).cargar();
    expect(reabierta!.adjuntos.single.bytes, adjunto.bytes);
    expect(reabierta.notas.single.eliminada, isTrue);
    await binario.writeAsString('dañado');
    // Un adjunto dañado no impide abrir la bóveda: se aparta sin tocarlo.
    final danada = RepositorioBovedaNativo(carpeta);
    final conDano = (await danada.cargar())!;
    expect(conDano.adjuntos, isEmpty);
    expect(conDano.archivosIgnorados.single, endsWith(adjunto.id));
    await danada.guardar(conDano);
    expect(await binario.readAsString(), 'dañado');
  });

  test(
    'Sincroniza conflictos y adjuntos añadidos durante el envío sin pérdidas',
    () async {
      final a = ControladorBoveda(
        RepositorioMemoria()..guardada = Boveda(notas: [nota('base')]),
      );
      final b = ControladorBoveda(
        RepositorioMemoria()..guardada = const Boveda(notas: []),
      );
      await a.inicializar();
      await b.inicializar();
      addTearDown(() async {
        await a.guardarPendientes();
        await b.guardarPendientes();
        a.dispose();
        b.dispose();
      });
      final transporte = _TransporteMemoria();
      final servicio = ServicioSincronizacion();
      Future<int> sincronizar(ControladorBoveda c) =>
          servicio.sincronizar(c, transporte, 'prueba');
      await sincronizar(a);
      await sincronizar(b);
      final primero = archivo('igual.txt', 'desde A');
      final segundo = archivo('igual.txt', 'desde B');
      a.registrarAdjuntos([primero]);
      a.actualizarContenido('nota', primero.markdown);
      b.registrarAdjuntos([segundo]);
      b.actualizarContenido('nota', segundo.markdown);
      await sincronizar(a);
      expect(await sincronizar(b), 1);
      expect(
        b.adjuntos.map((a) => a.id),
        containsAll([primero.id, segundo.id]),
      );
      expect(
        b.notas.expand((n) => n.idsAdjuntos),
        containsAll([primero.id, segundo.id]),
      );
      final durante = archivo('durante.txt', 'Conservar');
      // Sin cambios no se envía nada: hace falta uno para que haya escritura.
      b.crearNota(titulo: 'Otra');
      transporte.alEscribir = () {
        b.registrarAdjuntos([durante]);
        b.actualizarContenido(
          'nota',
          '${segundo.markdown}\n${durante.markdown}',
        );
      };
      await sincronizar(b);
      expect(b.adjuntoPorId(durante.id), isNotNull);
      expect(b.notaPorId('nota')!.idsAdjuntos, contains(durante.id));
      transporte.alEscribir = null;
      await sincronizar(b);
      await sincronizar(a);
      expect(a.adjuntoPorId(durante.id)!.bytes, durante.bytes);
      final copia = a.duplicarNotas(['nota']).single;
      expect(a.adjuntosDe(copia), isNotEmpty);
      final antes = a.instantanea.aJson();
      transporte.fallar = true;
      await expectLater(sincronizar(a), throwsStateError);
      expect(a.instantanea.aJson(), antes);
      final remota = jsonDecode(transporte.contenido!) as Map;
      expect(remota['preferencias'], isEmpty);
    },
  );

  test(
    'Las exportaciones incluyen los archivos originales y enlaces relativos',
    () async {
      final adjunto = archivo('informe ñ.pdf', '%PDF-1.7\ntexto');
      final imagen = Adjunto.crear(
        'foto.png',
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
        ),
      );
      final fuente = nota('${adjunto.markdown}\n\n${imagen.markdown}');
      final plugin = PluginExportacion();
      for (final formato in FormatoExportacion.values) {
        final salida = await plugin.exportar(
          [fuente],
          formato,
          adjuntos: [adjunto, imagen],
        );
        expect(salida.tipoMime, 'application/zip');
        final zip = ZipDecoder().decodeBytes(salida.bytes, verify: true);
        expect(zip.findFile(adjunto.rutaExportada)!.content, adjunto.bytes);
        expect(zip.findFile(imagen.rutaExportada)!.content, imagen.bytes);
        if (formato == FormatoExportacion.markdown ||
            formato == FormatoExportacion.html) {
          final documento = utf8
              .decode(zip.files.first.content)
              .replaceAll('&#47;', '/');
          expect(documento, isNot(contains('adjunto:')));
          expect(
            documento,
            contains('adjuntos/${adjunto.id}/informe%20%C3%B1.pdf'),
          );
          if (formato == FormatoExportacion.html) {
            expect(documento, contains('<img src="adjuntos/'));
          }
        }
      }
      await expectLater(
        plugin.exportar([fuente], FormatoExportacion.markdown),
        throwsFormatException,
      );
    },
  );
}
