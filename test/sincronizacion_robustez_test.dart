import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion/copia_seguridad.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/sincronizacion/almacen_secreto.dart';
import 'package:notekat/sincronizacion/cuenta_google.dart';
import 'package:notekat/sincronizacion/gestor_sincronizacion.dart';
import 'package:notekat/sincronizacion/servicio_sincronizacion.dart';
import 'package:notekat/sincronizacion/transporte.dart';
import 'package:notekat/sincronizacion/transporte_carpeta_nativo.dart';

import 'soporte/repositorio_memoria.dart';

/// Responde 404 a todo y apunta cada petición sin enviar nada a la red.
class _AdaptadorContador implements HttpClientAdapter {
  final peticiones = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions opciones,
    Stream<Uint8List>? cuerpo,
    Future<void>? cancelar,
  ) async {
    peticiones.add(opciones);
    return ResponseBody.fromString('', 404);
  }

  @override
  void close({bool force = false}) {}
}

/// Servidor WebDAV mínimo que responde con lo que diga [responder].
class _ServidorWebDav {
  late final HttpServer servidor;
  final metodos = <String>[];
  Future<void> Function(HttpRequest peticion)? responder;

  String get url => 'http://127.0.0.1:${servidor.port}/notas';

  Future<void> iniciar() async {
    servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    servidor.listen((peticion) async {
      metodos.add(peticion.method);
      await utf8.decoder.bind(peticion).join();
      await responder?.call(peticion);
      await peticion.response.close();
    });
  }
}

class _Llavero implements AlmacenSecreto {
  final datos = <String, String>{};
  @override
  Future<String?> leer(String clave) async => datos[clave];
  @override
  Future<void> guardar(String clave, String? valor) async {
    valor == null ? datos.remove(clave) : datos[clave] = valor;
  }
}

class _CuentaSinRed implements CuentaGoogle {
  var desconectada = false;
  @override
  bool get disponible => true;
  @override
  Future<void> desconectar() async {
    desconectada = true;
    throw const RevocacionGooglePendiente();
  }

  @override
  Future<void> recordar(bool valor) async {}
  @override
  Future<String> token({bool renovar = false, bool interactivo = true}) =>
      throw const PermisoGoogleNecesario();
}

Future<ControladorBoveda> _controlador(
  Map<String, dynamic> preferencias,
) async {
  final c = ControladorBoveda(
    RepositorioMemoria()
      ..guardada = Boveda(
        notas: [
          Nota(
            id: 'una',
            titulo: 'Una',
            contenido: 'Texto',
            creadaEl: DateTime(2026),
            modificadaEl: DateTime(2026),
          ),
        ],
        preferencias: {'plugin_sincronizacion': true, ...preferencias},
      ),
  );
  await c.inicializar();
  addTearDown(() async {
    await c.guardarPendientes();
    c.dispose();
  });
  return c;
}

GestorSincronizacion _gestor(ControladorBoveda c, {CuentaGoogle? cuenta}) {
  final g = GestorSincronizacion(
    c,
    almacen: _Llavero(),
    cuenta: cuenta ?? _CuentaSinRed(),
  );
  addTearDown(g.dispose);
  return g;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());
  HttpOverrides? httpAnterior;
  setUp(() {
    // Las pruebas de widgets bloquean HTTP; aquí hay servidores locales.
    httpAnterior = HttpOverrides.current;
    HttpOverrides.global = null;
  });
  tearDown(() => HttpOverrides.global = httpAnterior);

  group('WebDAV', () {
    test('con credenciales no envía nada por HTTP sin permiso expreso', () {
      final adaptador = _AdaptadorContador();
      Dio cliente() => Dio()..httpClientAdapter = adaptador;
      expect(
        () => TransporteWebDav(
          'http://nas.example/notas',
          'ana',
          'secreto',
          cliente: cliente(),
        ),
        throwsA(
          isA<ErrorWebDav>().having(
            (e) => e.fallo,
            'fallo',
            FalloWebDav.inseguro,
          ),
        ),
      );
      expect(adaptador.peticiones, isEmpty);
      // Sin credenciales, o con permiso expreso, HTTP sigue funcionando.
      expect(
        TransporteWebDav(
          'http://nas.example/notas',
          '',
          '',
          cliente: cliente(),
        ),
        isNotNull,
      );
      expect(
        TransporteWebDav(
          'http://nas.example/notas',
          'ana',
          'secreto',
          permitirHttp: true,
          cliente: cliente(),
        ),
        isNotNull,
      );
      expect(
        TransporteWebDav.exigeHttps(
          'https://nas.example/notas',
          conCredenciales: true,
        ),
        isFalse,
      );
      expect(
        TransporteWebDav.exigeHttps(
          'http://localhost:8080/notas',
          conCredenciales: true,
        ),
        isFalse,
      );
    });

    test('probar conexión solo lee: PROPFIND y HEAD', () async {
      final s = _ServidorWebDav();
      await s.iniciar();
      addTearDown(() => s.servidor.close(force: true));
      var conCopia = false;
      var conEtag = true;
      s.responder = (p) async {
        if (p.method == 'PROPFIND') {
          expect(p.uri.path, '/notas/');
          expect(p.headers.value('depth'), '0');
          p.response.statusCode = 207;
        } else if (p.method == 'HEAD') {
          expect(p.uri.path, '/notas/notekat-boveda.json');
          p.response.statusCode = conCopia ? 200 : 404;
          if (conCopia && conEtag) p.response.headers.set('etag', '"1"');
        } else {
          p.response.statusCode = 500;
        }
      };
      final t = TransporteWebDav(s.url, 'ana', 'secreto');
      addTearDown(t.cerrar);
      expect(await t.probar(consultarCarpeta: true), PruebaWebDav.sinCopia);
      conCopia = true;
      expect(await t.probar(consultarCarpeta: true), PruebaWebDav.conCopia);
      conEtag = false;
      await expectLater(
        t.probar(consultarCarpeta: true),
        throwsA(
          isA<ErrorWebDav>().having(
            (e) => e.fallo,
            'fallo',
            FalloWebDav.sinEtag,
          ),
        ),
      );
      expect(s.metodos.toSet(), {'PROPFIND', 'HEAD'});
    });

    test('distingue 401, 403, 404, 409, ausencia de ETag y 412', () async {
      final s = _ServidorWebDav();
      await s.iniciar();
      addTearDown(() => s.servidor.close(force: true));
      final t = TransporteWebDav(s.url, 'ana', 'secreto');
      addTearDown(t.cerrar);
      Matcher fallo(FalloWebDav esperado) =>
          throwsA(isA<ErrorWebDav>().having((e) => e.fallo, 'fallo', esperado));
      for (final (codigo, esperado) in [
        (401, FalloWebDav.autenticacion),
        (403, FalloWebDav.permisos),
        (404, FalloWebDav.ruta),
        (405, FalloWebDav.noEsWebDav),
      ]) {
        s.responder = (p) async => p.response.statusCode = codigo;
        await expectLater(t.probar(consultarCarpeta: true), fallo(esperado));
      }
      // Al escribir, 409 indica que falta la carpeta.
      s.responder = (p) async => p.response.statusCode = 409;
      await expectLater(t.escribir('{}', null), fallo(FalloWebDav.ruta));
      // Una lectura sin ETag fuerte.
      s.responder = (p) async {
        p.response
          ..statusCode = 200
          ..headers.set('etag', 'W/"debil"')
          ..write('{}');
      };
      await expectLater(t.leer(), fallo(FalloWebDav.sinEtag));
      // El 412 se sigue tratando como cambio de otro dispositivo.
      s.responder = (p) async => p.response.statusCode = 412;
      await expectLater(
        t.escribir('{}', '"1"'),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'código',
            412,
          ),
        ),
      );
    });

    test('los mensajes no muestran la contraseña ni la dirección', () async {
      final s = _ServidorWebDav();
      await s.iniciar();
      addTearDown(() => s.servidor.close(force: true));
      s.responder = (p) async => p.response.statusCode = 401;
      final c = await _controlador({
        'tipo_sincronizacion': 'webdav',
        'webdav_url': s.url,
        'webdav_usuario': 'ana',
      });
      final g = _gestor(c)..contrasena = 'secreto-muy-largo';
      await g.sincronizar();
      expect(g.estado, EstadoSincronizacion.error);
      expect(g.mensaje, contains('usuario o la contraseña'));
      expect(g.mensaje, contains('HTTP 401'));
      await g.probarConexion();
      expect(g.mensaje, contains('usuario o la contraseña'));
      for (final secreto in ['secreto-muy-largo', 'ana', '127.0.0.1']) {
        expect(g.mensaje, isNot(contains(secreto)));
      }
    });

    test(
      'HTTP con credenciales pide permiso y lo recuerda por dirección',
      () async {
        final c = await _controlador({
          'tipo_sincronizacion': 'webdav',
          'webdav_url': 'http://nas.invalid/notas',
          'webdav_usuario': 'ana',
        });
        final g = _gestor(c)..contrasena = 'secreto';
        expect(g.webDavInseguro, isTrue);
        await g.sincronizar();
        expect(g.mensaje, contains('HTTP sin cifrar'));
        expect(g.mensaje, isNot(contains('secreto')));
        g.permitirHttp(true);
        expect(g.httpPermitido, isTrue);
        expect(
          c.preferencias['webdav_http_permitido'],
          'http://nas.invalid/notas',
        );
        // No sale en las copias de seguridad: contiene la dirección.
        expect(
          CopiaSeguridad.esPreferenciaPrivada('webdav_http_permitido'),
          isTrue,
        );
        // Otra dirección exige confirmarlo de nuevo.
        g.configurar('webdav_url', 'http://otro.invalid/notas');
        expect(g.httpPermitido, isFalse);
      },
    );
  });

  group('Carpeta', () {
    late Directory carpeta;
    setUp(() async {
      carpeta = await Directory.systemTemp.createTemp('notekat-version-');
    });
    tearDown(() => carpeta.delete(recursive: true));

    File archivo() => File('${carpeta.path}/notekat-boveda.json');

    test('version() no relee el archivo si no ha cambiado', () async {
      final t = TransporteCarpeta(carpeta.path);
      final escrita = await t.escribir('{"a":1}', null);
      // Una fecha bastante anterior al cálculo hace fiable la caché.
      final antigua = DateTime.now().subtract(const Duration(minutes: 1));
      await archivo().setLastModified(antigua);
      expect(await t.version(), escrita);
      final lecturas = TransporteCarpeta.lecturas;
      expect(await t.version(), escrita);
      expect(await TransporteCarpeta(carpeta.path).version(), escrita);
      expect(TransporteCarpeta.lecturas, lecturas);
    });

    test(
      'version() detecta cambios reales aunque el tamaño coincida',
      () async {
        final t = TransporteCarpeta(carpeta.path);
        await t.escribir('{"a":1}', null);
        final antigua = DateTime.now().subtract(const Duration(minutes: 2));
        await archivo().setLastModified(antigua);
        final primera = await t.version();
        // Otro dispositivo escribe lo mismo de largo con otra fecha.
        await archivo().writeAsString('{"a":2}');
        await archivo().setLastModified(
          antigua.add(const Duration(seconds: 30)),
        );
        final segunda = await t.version();
        expect(segunda, isNot(primera));
        expect(segunda, (await t.leer()).version);
        // Y con otro tamaño, aunque la fecha no cambie.
        await archivo().writeAsString('{"a":22}');
        await archivo().setLastModified(
          antigua.add(const Duration(seconds: 30)),
        );
        expect(await t.version(), isNot(segunda));
        await archivo().delete();
        expect(await t.version(), isNull);
      },
    );

    test('una fecha demasiado reciente no se da por buena', () async {
      final t = TransporteCarpeta(carpeta.path);
      await t.escribir('{"a":1}', null);
      final lecturas = TransporteCarpeta.lecturas;
      // Recién escrito: la fecha coincide con el cálculo y se vuelve a leer.
      await t.version();
      expect(TransporteCarpeta.lecturas, lecturas + 1);
    });
  });

  test(
    'cerrar una sincronización avisa una sola vez de sus preferencias',
    () async {
      final carpeta = await Directory.systemTemp.createTemp('notekat-avisos-');
      addTearDown(() => carpeta.delete(recursive: true));
      final c = await _controlador(const {});
      final servicio = ServicioSincronizacion();
      await servicio.sincronizar(c, TransporteCarpeta(carpeta.path), 'avisos');
      var avisos = 0;
      c.addListener(() => avisos++);
      // Sin cambios: solo se actualizan las preferencias de la sincronización.
      await servicio.sincronizar(c, TransporteCarpeta(carpeta.path), 'avisos');
      // Uno por las preferencias; antes eran nueve, siete de ellos por cada
      // preferencia y dos del estado del guardado, que ahora va aparte.
      expect(avisos, 1);
    },
  );

  test('desconectar Google sin red deja de mostrar la cuenta', () async {
    final cuenta = _CuentaSinRed();
    final c = await _controlador({
      'tipo_sincronizacion': 'google_drive',
      'google_drive_correo': 'ana@example.com',
    });
    final g = _gestor(c, cuenta: cuenta);
    await g.desconectarGoogle();
    expect(cuenta.desconectada, isTrue);
    expect(g.correoGoogle, isNull);
    expect(g.mensaje, contains('no ha podido retirar el permiso'));
  });
}
