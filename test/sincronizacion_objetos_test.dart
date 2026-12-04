import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/dominio/adjunto.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/sincronizacion/copia_por_objetos.dart';
import 'package:notekat/sincronizacion/servicio_sincronizacion.dart';
import 'package:notekat/sincronizacion/transporte.dart';
import 'package:notekat/sincronizacion/transporte_carpeta_nativo.dart';

import 'soporte/repositorio_memoria.dart';

/// Destino en memoria con índice versionado y objetos, que cuenta lo que
/// viaja.
class _Nube {
  String? indice;
  int version = 0;
  final objetos = <String, Uint8List>{};
  int lecturas = 0;
  int subidas = 0;
  int borrados = 0;

  void contadores() => lecturas = subidas = borrados = 0;

  Map<String, dynamic> get json =>
      Map<String, dynamic>.from(jsonDecode(indice!) as Map);
}

class _Transporte implements TransporteSincronizacion {
  _Transporte(this.nube);
  final _Nube nube;

  @override
  Future<DocumentoRemoto> leer() async => DocumentoRemoto(
    nube.indice,
    nube.indice == null ? null : '${nube.version}',
  );

  @override
  Future<String?> version() async =>
      nube.indice == null ? null : '${nube.version}';

  @override
  Future<String?> escribir(String contenido, String? anterior) async {
    if (anterior != (nube.indice == null ? null : '${nube.version}')) {
      throw CambioRemoto();
    }
    nube
      ..indice = contenido
      ..version += 1;
    return '${nube.version}';
  }

  @override
  void cerrar() {}
}

class _TransporteObjetos extends _Transporte implements ObjetosSincronizacion {
  _TransporteObjetos(super.nube);

  @override
  Future<Uint8List?> leerObjeto(String nombre) async {
    expect(nombreObjetoValido(nombre), isTrue);
    final datos = nube.objetos[nombre];
    if (datos != null) nube.lecturas++;
    return datos;
  }

  @override
  Future<void> escribirObjeto(String nombre, Uint8List datos) async {
    expect(nombreObjetoValido(nombre), isTrue);
    nube.subidas++;
    nube.objetos[nombre] = datos;
  }

  @override
  Future<void> borrarObjeto(String nombre) async {
    if (nube.objetos.remove(nombre) != null) nube.borrados++;
  }

  @override
  Future<Set<String>?> listarObjetos() async => nube.objetos.keys.toSet();
}

Nota _nota(String id, String contenido) => Nota(
  id: id,
  titulo: 'Nota $id',
  contenido: contenido,
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026),
);

void main() {
  late _Nube nube;
  final servicio = ServicioSincronizacion();

  setUp(() => nube = _Nube());

  Future<ControladorBoveda> equipo([Boveda? boveda]) async {
    final c = ControladorBoveda(
      RepositorioMemoria()..guardada = boveda ?? const Boveda(notas: []),
    );
    await c.inicializar();
    addTearDown(() async {
      await c.guardarPendientes();
      c.dispose();
    });
    return c;
  }

  Future<int> sinc(ControladorBoveda c, {bool conObjetos = true}) =>
      servicio.sincronizar(
        c,
        conObjetos ? _TransporteObjetos(nube) : _Transporte(nube),
        'objetos',
      );

  String nombreDe(ControladorBoveda c, String id) =>
      CopiaPorObjetos.nombreNota(huellaNota(c.notaPorId(id)!));

  test('Solo viaja la nota que cambia', () async {
    final a = await equipo(
      Boveda(notas: [for (var i = 0; i < 50; i++) _nota('n$i', 'Texto $i')]),
    );
    final b = await equipo();
    await sinc(a);
    expect(nube.subidas, 50);
    expect(nube.json['formato'], CopiaPorObjetos.formato);
    expect(nube.json.containsKey('notes'), isFalse);
    expect(nube.indice, isNot(contains('Texto 7')));

    nube.contadores();
    await sinc(b);
    expect(nube.lecturas, 50);
    expect(nube.subidas, 0);
    expect(b.notaPorId('n7')!.contenido, 'Texto 7');

    a.actualizarContenido('n7', 'Cambiado');
    nube.contadores();
    await sinc(a);
    expect((nube.lecturas, nube.subidas, nube.borrados), (0, 1, 0));

    nube.contadores();
    await sinc(b);
    expect((nube.lecturas, nube.subidas), (1, 0));
    expect(b.notaPorId('n7')!.contenido, 'Cambiado');

    // Sin cambios no se escribe ni se descarga nada.
    final version = nube.version;
    nube.contadores();
    await sinc(a);
    await sinc(b);
    expect((nube.version, nube.lecturas, nube.subidas), (version, 0, 0));
  });

  test('Lo que deja de usarse se borra una escritura después', () async {
    final a = await equipo(Boveda(notas: [_nota('n', 'Uno')]));
    final b = await equipo();
    await sinc(a);
    await sinc(b);
    final viejo = nombreDe(a, 'n');

    a.actualizarContenido('n', 'Dos');
    await sinc(a);
    // Quien aún lea el índice anterior lo encuentra.
    expect(nube.objetos, contains(viejo));
    expect(nube.json['retirados'], [viejo]);

    await sinc(b);
    expect(nube.objetos, contains(viejo), reason: 'B no ha escrito');
    b.actualizarContenido('n', 'Dos y tres');
    await sinc(b);
    expect(nube.objetos, isNot(contains(viejo)));
    expect(nube.objetos.keys, hasLength(2), reason: 'la de «Dos» y la nueva');
    await sinc(a);
    expect(a.notaPorId('n')!.contenido, 'Dos y tres');
  });

  test('Dos dispositivos que escriben a la vez no pierden nada', () async {
    final a = await equipo(Boveda(notas: [_nota('x', 'X'), _nota('y', 'Y')]));
    final b = await equipo();
    await sinc(a);
    await sinc(b);
    a.actualizarContenido('x', 'X de A');
    b.actualizarContenido('y', 'Y de B');
    await sinc(a);
    await sinc(b);
    await sinc(a);
    for (final c in [a, b]) {
      expect(c.notaPorId('x')!.contenido, 'X de A');
      expect(c.notaPorId('y')!.contenido, 'Y de B');
    }

    // El mismo párrafo en los dos: se conserva el conflicto.
    a.actualizarContenido('x', 'Versión A');
    b.actualizarContenido('x', 'Versión B');
    await sinc(a);
    expect(await sinc(b), 1);
    await sinc(a);
    final textos = a.todasLasNotas.map((n) => n.contenido).toSet();
    expect(textos, containsAll(['Versión A', 'Versión B']));
  });

  test('Una copia del formato anterior se convierte', () async {
    final a = await equipo(Boveda(notas: [_nota('n', 'Antigua')]));
    await sinc(a, conObjetos: false);
    expect(nube.json.containsKey('notes'), isTrue);

    final b = await equipo();
    await sinc(b);
    expect(b.notaPorId('n')!.contenido, 'Antigua');
    expect(CopiaPorObjetos.es(nube.json), isTrue);
    expect(nube.objetos, contains(nombreDe(b, 'n')));

    // Notekat 0.9 la rechaza en lugar de tomarla por vacía.
    expect(() => Boveda.desdeJson(nube.json), throwsFormatException);
    // Un destino sin objetos no puede leerla.
    await expectLater(
      sinc(a, conObjetos: false),
      throwsA(isA<CopiaRemotaDanada>()),
    );
  });

  test('Un objeto perdido lo repara quien tiene la nota', () async {
    final a = await equipo(Boveda(notas: [_nota('n', 'Hola')]));
    final b = await equipo();
    await sinc(a);
    await sinc(b);
    // B la cambia y A la tiene en otra versión: al no encontrar el objeto de
    // la de B, A pone la suya y escribe aunque crea que no hay cambios.
    b.actualizarContenido('n', 'Hola de B');
    await sinc(b);
    nube.objetos.clear();
    final version = nube.version;
    await sinc(a);
    expect(nube.version, version + 1);
    expect(nube.objetos, contains(nombreDe(a, 'n')));

    final c = await equipo();
    await sinc(c);
    expect(c.notaPorId('n')!.contenido, 'Hola');
  });

  test('Al sincronizar a mano se repone el objeto que nadie lee', () async {
    final a = await equipo(Boveda(notas: [_nota('n', 'Hola')]));
    final b = await equipo();
    await sinc(a);
    await sinc(b);
    // Los dos tienen la nota igual: ninguno descargaría su objeto.
    final perdido = nombreDe(a, 'n');
    nube.objetos.remove(perdido);
    await servicio.sincronizar(
      b,
      _TransporteObjetos(nube),
      'objetos',
      automatica: true,
    );
    expect(nube.objetos, isNot(contains(perdido)));
    final version = nube.version;
    await sinc(b);
    expect(nube.objetos, contains(perdido));
    // No hacía falta escribir el índice.
    expect(nube.version, version);
    final c = await equipo();
    await sinc(c);
    expect(c.notaPorId('n')!.contenido, 'Hola');
  });

  test('Una carpeta lista sus objetos', () async {
    final carpeta = Directory.systemTemp.createTempSync('notekat-objetos-');
    addTearDown(() => carpeta.deleteSync(recursive: true));
    final t = TransporteCarpeta(carpeta.path);
    expect(await t.listarObjetos(), isEmpty);
    final n = 'n-${'c' * 64}';
    await t.escribirObjeto(n, Uint8List.fromList([1]));
    File('${carpeta.path}/notekat-objetos/$n.tmp').writeAsStringSync('x');
    expect(await t.listarObjetos(), {n});
    expect(objetosEn('<d:href>/x/notekat-objeto-$n</d:href>'), {n});
    expect(objetosEn('/x/notekat-objeto-$n.tmp'), isEmpty);
  });

  test('Sin la nota ni su objeto no se aplica nada', () async {
    final a = await equipo(Boveda(notas: [_nota('n', 'Hola')]));
    await sinc(a);
    nube.objetos.clear();
    final b = await equipo(Boveda(notas: [_nota('m', 'Mía')]));
    final version = nube.version;
    await expectLater(sinc(b), throwsA(isA<CambioRemoto>()));
    expect(nube.version, version);
    expect(b.todasLasNotas.map((n) => n.id), ['m']);
  });

  test('Un objeto que no coincide con su huella se rechaza', () async {
    final a = await equipo(Boveda(notas: [_nota('n', 'Hola')]));
    await sinc(a);
    nube.objetos[nombreDe(a, 'n')] = Uint8List.fromList(
      utf8.encode(jsonEncode(_nota('n', 'Otro').aJson())),
    );
    final b = await equipo();
    await expectLater(sinc(b), throwsA(isA<CopiaRemotaDanada>()));
    expect(b.todasLasNotas, isEmpty);
  });

  test('Un adjunto liberado aquí sigue en la copia para los demás', () async {
    final suelto = Adjunto.crear('suelto.txt', Uint8List.fromList([1, 2, 3]));
    final a = await equipo();
    final b = await equipo();
    a.registrarAdjuntos([suelto]);
    await sinc(a);
    expect(nube.objetos, contains(CopiaPorObjetos.nombreAdjunto(suelto.id)));
    await sinc(b);
    expect(b.adjuntoPorId(suelto.id)!.bytes, suelto.bytes);

    expect(a.liberarAdjuntos([suelto.id]), 1);
    nube.contadores();
    await sinc(a);
    await sinc(a);
    expect(nube.lecturas, 0, reason: 'no vuelve a descargarlo');
    expect(a.adjuntoPorId(suelto.id), isNull);
    expect((nube.json['attachments'] as List).map((x) => (x as Map)['id']), [
      suelto.id,
    ]);

    // Otros cambios de A tampoco lo retiran.
    a.crearNota(titulo: 'Otra', contenido: 'Texto');
    await sinc(a);
    a.crearNota(titulo: 'Y otra', contenido: 'Más');
    await sinc(a);
    expect(nube.objetos, contains(CopiaPorObjetos.nombreAdjunto(suelto.id)));

    // Si otro dispositivo vuelve a usarlo, regresa.
    b.crearNota(titulo: 'Recupera', contenido: suelto.markdown);
    await sinc(b);
    await sinc(a);
    expect(a.adjuntoPorId(suelto.id)!.bytes, suelto.bytes);
  });

  test('WebDAV: dos dispositivos sincronizan por objetos', () async {
    // Servidor mínimo con ETag, If-Match e If-None-Match.
    final archivos = <String, (List<int>, String)>{};
    var etiquetas = 0;
    final metodos = <String>[];
    final servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => servidor.close(force: true));
    servidor.listen((p) async {
      final r = p.response;
      final ruta = p.uri.path;
      final actual = archivos[ruta];
      metodos.add('${p.method} ${ruta.split('/').last}');
      final cuerpo = await p.fold<List<int>>([], (a, b) => a..addAll(b));
      switch (p.method) {
        case 'GET' || 'HEAD':
          if (actual == null) {
            r.statusCode = 404;
          } else {
            r.headers.set('etag', actual.$2);
            if (p.method == 'GET') r.add(actual.$1);
          }
        case 'PUT':
          final siNo = p.headers.value('if-none-match');
          final si = p.headers.value('if-match');
          if ((siNo == '*' && actual != null) ||
              (si != null && actual?.$2 != si)) {
            r.statusCode = 412;
          } else {
            final etiqueta = '"${++etiquetas}"';
            archivos[ruta] = (cuerpo, etiqueta);
            r
              ..statusCode = actual == null ? 201 : 204
              ..headers.set('etag', etiqueta);
          }
        case 'DELETE':
          r.statusCode = archivos.remove(ruta) == null ? 404 : 204;
        case 'PROPFIND' when p.headers.value('depth') == '1':
          r
            ..statusCode = 207
            ..headers.contentType = ContentType('application', 'xml')
            ..write(
              '<?xml version="1.0"?><d:multistatus xmlns:d="DAV:">'
              '<d:response><d:href>$ruta</d:href></d:response>'
              '${[for (final k in archivos.keys)
                if (k.startsWith(ruta)) '<d:response><d:href>$k</d:href></d:response>'].join()}</d:multistatus>',
            );
        default:
          r.statusCode = 405;
      }
      await r.close();
    });
    final url = 'http://127.0.0.1:${servidor.port}/notas/';
    Future<int> sincWebDav(ControladorBoveda c) => servicio.sincronizar(
      c,
      TransporteWebDav(url, 'ana', 'secreto'),
      'webdav',
    );

    final foto = Adjunto.crear('foto.png', Uint8List.fromList([0, 255, 1]));
    final a = await equipo(
      Boveda(
        notas: [_nota('n', 'Mira ![](${foto.enlace})'), _nota('m', 'Otra')],
        adjuntos: [foto],
      ),
    );
    final b = await equipo();
    await sincWebDav(a);
    await sincWebDav(b);
    expect(b.notaPorId('n')!.contenido, contains(foto.enlace));
    expect(b.adjuntoPorId(foto.id)!.bytes, foto.bytes);
    expect(
      archivos.keys.where((k) => k.contains('notekat-objeto-')),
      hasLength(3),
    );

    b.actualizarContenido('m', 'Otra de B');
    metodos.clear();
    await sincWebDav(b);
    // Lee el índice, sube la nota cambiada y escribe el índice.
    expect(metodos.where((m) => m.startsWith('PUT')), hasLength(2));
    expect(metodos.where((m) => m.startsWith('GET')), hasLength(1));
    await sincWebDav(a);
    expect(a.notaPorId('m')!.contenido, 'Otra de B');

    // Un objeto que desaparece del servidor lo repone el siguiente.
    final perdido = archivos.keys.firstWhere(
      (k) => k.endsWith(CopiaPorObjetos.nombreAdjunto(foto.id)),
    );
    archivos.remove(perdido);
    await sincWebDav(b);
    expect(archivos, contains(perdido));
    expect(metodos.where((m) => m.startsWith('PROPFIND')), isNotEmpty);
  });
}
