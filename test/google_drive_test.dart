import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/sincronizacion/almacen_secreto.dart';
import 'package:notekat/sincronizacion/cuenta_google.dart';
import 'package:notekat/sincronizacion/cuenta_google_escritorio_nativo.dart';
import 'package:notekat/sincronizacion/transporte_google_drive.dart';

class _Llavero implements AlmacenSecreto {
  final datos = <String, String>{};
  @override
  Future<String?> leer(String clave) async => datos[clave];
  @override
  Future<void> guardar(String clave, String? valor) async {
    valor == null ? datos.remove(clave) : datos[clave] = valor;
  }
}

/// Imita lo justo de Drive v3: listado en appDataFolder, descarga, subida
/// reanudable, `about` y 409 al repetir un identificador reservado.
class DriveFalso {
  late final HttpServer servidor;
  final archivos =
      <String, ({String contenido, String? siguiente, int orden})>{};

  /// Archivos por página del listado; `null` los devuelve todos juntos.
  int? porPagina;

  /// Sin `siguiente`, el archivo se lista con `appProperties: null` en lugar
  /// de omitirlas.
  var propiedadesNulas = false;
  var listados = 0;
  final sesiones = <Map<String, dynamic>>[];
  var tokenValido = 'bueno';
  var reservados = 0;
  var creados = 0;

  /// Objetos de la sincronización por partes: identificador → nombre y datos.
  final objetos = <String, ({String nombre, List<int> datos})>{};

  String get base => 'http://127.0.0.1:${servidor.port}';

  Future<void> iniciar() async {
    servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    servidor.listen((p) async {
      final ruta = p.uri.path;
      final id = p.uri.pathSegments.last;
      final r = p.response..headers.contentType = ContentType.json;
      if (!ruta.startsWith('/sesion') &&
          p.headers.value('authorization') != 'Bearer $tokenValido') {
        r.statusCode = 401;
      } else if (ruta == '/drive/v3/about') {
        r.write(
          jsonEncode({
            'user': {'emailAddress': 'ana@example.com'},
          }),
        );
      } else if (ruta == '/drive/v3/files/generateIds') {
        expect(p.uri.queryParameters['space'], 'appDataFolder');
        final cantidad = int.parse(p.uri.queryParameters['count']!);
        r.write(
          jsonEncode({
            'ids': [for (var i = 0; i < cantidad; i++) 'id${++reservados}'],
          }),
        );
      } else if (ruta == '/drive/v3/files' &&
          !p.uri.queryParameters['q']!.contains('name =')) {
        // Listado de objetos: todo lo de la carpeta privada, con su nombre.
        final todos = [
          for (final id in archivos.keys)
            {'id': id, 'name': 'notekat-boveda.json'},
          for (final MapEntry(:key, :value) in objetos.entries)
            {'id': key, 'name': value.nombre},
        ];
        final desde = int.parse(p.uri.queryParameters['pageToken'] ?? '0');
        final hasta = porPagina == null
            ? todos.length
            : (desde + porPagina!).clamp(0, todos.length);
        r.write(
          jsonEncode({
            'files': todos.sublist(desde, hasta),
            if (hasta < todos.length) 'nextPageToken': '$hasta',
          }),
        );
      } else if (ruta == '/drive/v3/files') {
        expect(p.uri.queryParameters['spaces'], 'appDataFolder');
        listados++;
        final todos = archivos.entries.toList();
        final desde = int.parse(p.uri.queryParameters['pageToken'] ?? '0');
        final hasta = porPagina == null
            ? todos.length
            : (desde + porPagina!).clamp(0, todos.length);
        r.write(
          jsonEncode({
            'files': [
              for (final e in todos.sublist(desde, hasta))
                {
                  'id': e.key,
                  'createdTime': DateTime.utc(2026)
                      .add(Duration(seconds: e.value.orden))
                      .toIso8601String(),
                  if (e.value.siguiente != null)
                    'appProperties': {'siguiente': e.value.siguiente}
                  else if (propiedadesNulas)
                    'appProperties': null,
                },
            ],
            if (hasta < todos.length) 'nextPageToken': '$hasta',
          }),
        );
      } else if (ruta == '/upload/drive/v3/files' &&
          p.uri.queryParameters['uploadType'] == 'multipart') {
        final limite = p.headers.contentType!.parameters['boundary']!;
        final cuerpo = latin1.decode(
          await p.fold<List<int>>([], (a, b) => a..addAll(b)),
        );
        final partes = cuerpo.split('--$limite');
        String contenidoDe(String parte) =>
            parte.substring(parte.indexOf('\r\n\r\n') + 4, parte.length - 2);
        final metadatos = Map<String, dynamic>.from(
          jsonDecode(utf8.decode(latin1.encode(contenidoDe(partes[1])))) as Map,
        );
        expect(metadatos['parents'], ['appDataFolder']);
        final nuevo = 'obj${objetos.length}';
        objetos[nuevo] = (
          nombre: metadatos['name'] as String,
          datos: latin1.encode(contenidoDe(partes[2])),
        );
        r.write(jsonEncode({'id': nuevo}));
      } else if (ruta == '/upload/drive/v3/files') {
        expect(p.uri.queryParameters['uploadType'], 'resumable');
        final datos = Map<String, dynamic>.from(
          jsonDecode(await utf8.decoder.bind(p).join()) as Map,
        );
        expect(datos['parents'], ['appDataFolder']);
        sesiones.add(datos);
        r.headers.set('location', '$base/sesion/${sesiones.length - 1}');
      } else if (ruta.startsWith('/sesion/')) {
        final datos = sesiones[int.parse(id)];
        final cuerpo = await utf8.decoder.bind(p).join();
        if (archivos.containsKey(datos['id'])) {
          r.statusCode = 409;
        } else {
          archivos[datos['id'] as String] = (
            contenido: cuerpo,
            siguiente: (datos['appProperties'] as Map)['siguiente'] as String?,
            orden: creados++,
          );
        }
      } else if (p.method == 'DELETE') {
        r.statusCode = archivos.remove(id) == null && objetos.remove(id) == null
            ? 404
            : 204;
      } else if (objetos[id] case final objeto?) {
        r
          ..headers.contentType = ContentType.binary
          ..add(objeto.datos);
      } else if (archivos.containsKey(id)) {
        r.write(archivos[id]!.contenido);
      } else {
        r.statusCode = 404;
      }
      await r.close();
    });
  }
}

void main() {
  late DriveFalso drive;
  setUp(() async {
    drive = DriveFalso();
    await drive.iniciar();
  });
  tearDown(() => drive.servidor.close(force: true));

  TransporteGoogleDrive transporte(
    Future<String> Function({bool renovar}) token,
  ) => TransporteGoogleDrive(token, servidor: drive.base);

  Future<String> bueno({bool renovar = false}) async => 'bueno';

  test('Drive crea, actualiza, limpia y rechaza una versión vieja', () async {
    final t = transporte(bueno);
    addTearDown(t.cerrar);
    expect(await t.correo(), 'ana@example.com');
    expect((await t.leer()).contenido, isNull);
    await t.escribir('uno', null);
    final uno = await t.leer();
    expect(uno.contenido, 'uno');
    await t.escribir('dos', uno.version);
    await expectLater(
      t.escribir('tres', uno.version),
      throwsA(isA<CambioRemotoGoogleDrive>()),
    );
    await expectLater(
      t.escribir('tres', null),
      throwsA(isA<CambioRemotoGoogleDrive>()),
    );
    final dos = await t.leer();
    expect(dos.contenido, 'dos');
    await t.escribir('tres', dos.version);
    expect((await t.leer()).contenido, 'tres');
    expect(drive.archivos.values.map((a) => a.contenido), ['dos', 'tres']);
  });

  for (final inicial in [false, true]) {
    test('Dos escrituras simultáneas: solo una se acepta '
        '(${inicial ? 'copia nueva' : 'copia existente'})', () async {
      final a = transporte(bueno);
      final b = transporte(bueno);
      addTearDown(a.cerrar);
      addTearDown(b.cerrar);
      if (!inicial) await a.escribir('base', null);
      final version = (await a.leer()).version;
      Future<bool> intentar(TransporteGoogleDrive t, String texto) async {
        try {
          await t.escribir(texto, version);
          return true;
        } on CambioRemotoGoogleDrive {
          return false;
        }
      }

      final aceptadas = await Future.wait([
        intentar(a, 'de A'),
        intentar(b, 'de B'),
      ]);
      expect(aceptadas.where((aceptada) => aceptada), hasLength(1));
      expect((await a.leer()).contenido, aceptadas[0] ? 'de A' : 'de B');
    });
  }

  test('Drive guarda objetos aparte de la copia', () async {
    final t = transporte(bueno);
    addTearDown(t.cerrar);
    final n = 'n-${'a' * 64}';
    final a = 'a-${'b' * 64}';
    // Bytes que no son texto válido: deben llegar intactos.
    final datos = Uint8List.fromList([0, 255, 13, 10, 45, 45, 1]);
    expect(await t.leerObjeto(n), isNull);
    await t.escribirObjeto(n, datos);
    await t.escribirObjeto(a, Uint8List.fromList([7]));
    // Ya está: no se vuelve a subir.
    await t.escribirObjeto(n, datos);
    expect(drive.objetos, hasLength(2));
    expect(drive.objetos.values.map((o) => o.nombre), {
      'notekat-objeto-$n',
      'notekat-objeto-$a',
    });

    // La copia sigue siendo la única versión.
    await t.escribir('{"x":1}', null);
    expect((await t.leer()).contenido, '{"x":1}');

    // Otro dispositivo, con el listado por páginas.
    drive.porPagina = 1;
    final otro = transporte(bueno);
    addTearDown(otro.cerrar);
    expect(await otro.leerObjeto(n), datos);
    await otro.borrarObjeto(n);
    await otro.borrarObjeto(n);
    expect(await otro.leerObjeto(n), isNull);
    expect(drive.objetos.values.single.nombre, 'notekat-objeto-$a');
    expect(() => otro.leerObjeto('../x'), throwsArgumentError);
    // El listado vuelve a preguntar: el primero ya tenía su índice guardado.
    expect(await t.listarObjetos(), {a});
  });

  test('Drive renueva el token una vez tras un 401', () async {
    drive.tokenValido = 'nuevo';
    final renovaciones = <bool>[];
    final t = transporte(({bool renovar = false}) async {
      renovaciones.add(renovar);
      return renovar ? 'nuevo' : 'caducado';
    });
    addTearDown(t.cerrar);
    expect(await t.correo(), 'ana@example.com');
    expect(renovaciones, [false, true]);
  });

  test(
    'OAuth de escritorio usa PKCE, comprueba state y renueva sin navegador',
    () async {
      final tokens = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final formularios = <Map<String, String>>[];
      tokens.listen((p) async {
        final datos = Uri.splitQueryString(await utf8.decoder.bind(p).join());
        formularios.add(datos);
        p.response.headers.contentType = ContentType.json;
        p.response.write(
          jsonEncode({
            'access_token': 'acceso${formularios.length}',
            'expires_in': 0,
            if (datos['grant_type'] == 'authorization_code')
              'refresh_token': 'renovar',
          }),
        );
        await p.response.close();
      });
      addTearDown(() => tokens.close(force: true));
      Uri? abierta;
      final llavero = _Llavero();
      final cuenta = CuentaGoogleEscritorio(
        idCliente: 'cliente',
        secreto: 'secreto',
        almacen: llavero,
        tokens: 'http://127.0.0.1:${tokens.port}/token',
        abrirNavegador: (uri) async {
          abierta = uri;
          final retorno = Uri.parse(uri.queryParameters['redirect_uri']!);
          // El navegador devuelve primero una petición ajena y luego el código.
          final cliente = Dio();
          await cliente.get<void>(
            '$retorno/favicon.ico',
            options: Options(validateStatus: (_) => true),
          );
          await cliente.get<String>(
            retorno.toString(),
            queryParameters: {
              'code': 'codigo',
              'state': uri.queryParameters['state'],
            },
          );
          cliente.close();
          return true;
        },
      );
      await expectLater(
        cuenta.token(interactivo: false),
        throwsA(isA<PermisoGoogleNecesario>()),
      );
      expect(abierta, isNull);
      expect(await cuenta.token(), 'acceso1');
      expect(llavero.datos, isEmpty);
      expect(abierta!.queryParameters['code_challenge_method'], 'S256');
      expect(
        abierta!.queryParameters['scope'],
        'https://www.googleapis.com/auth/drive.appdata',
      );
      final intercambio = formularios.single;
      expect(intercambio['code'], 'codigo');
      expect(intercambio['client_secret'], 'secreto');
      expect(intercambio['code_verifier'], hasLength(greaterThan(42)));
      // El token caduca enseguida: se renueva sin volver al navegador.
      abierta = null;
      expect(await cuenta.token(), 'acceso2');
      expect(abierta, isNull);
      expect(formularios.last['grant_type'], 'refresh_token');
      expect(formularios.last['refresh_token'], 'renovar');
      // Recordado, al reabrir se renueva sin navegador; olvidado, no.
      CuentaGoogleEscritorio reabrir() => CuentaGoogleEscritorio(
        idCliente: 'cliente',
        tokens: 'http://127.0.0.1:${tokens.port}/token',
        almacen: llavero,
        abrirNavegador: (_) async => fail('No debe abrir el navegador'),
      );
      await cuenta.recordar(true);
      final reabierta = reabrir();
      await reabierta.recordar(true);
      expect(await reabierta.token(interactivo: false), 'acceso3');
      await reabierta.recordar(false);
      expect(llavero.datos, isEmpty);
      final olvidada = reabrir();
      await olvidada.recordar(true);
      await expectLater(
        olvidada.token(interactivo: false),
        throwsA(isA<PermisoGoogleNecesario>()),
      );
    },
  );

  test('OAuth de escritorio rechaza un state distinto', () async {
    final cuenta = CuentaGoogleEscritorio(
      idCliente: 'cliente',
      abrirNavegador: (uri) async {
        final retorno = uri.queryParameters['redirect_uri']!;
        final cliente = Dio();
        await cliente.get<String>(
          retorno,
          queryParameters: {'code': 'x', 'state': 'otro'},
        );
        cliente.close();
        return true;
      },
    );
    await expectLater(cuenta.token(), throwsA(isA<StateError>()));
  });

  test('Drive recorre todas las páginas del listado', () async {
    drive.porPagina = 2;
    final t = transporte(bueno);
    addTearDown(t.cerrar);
    await t.escribir('uno', null);
    final vigente = drive.archivos.keys.single;
    // Una cadena de versiones antiguas que la limpieza no llegó a borrar y
    // que acaba en la vigente. Sin leer todas las páginas, la primera vieja
    // parecería no tener sucesora y pasaría por la vigente.
    for (var i = 0; i < 5; i++) {
      drive.archivos['vieja$i'] = (
        contenido: 'vieja',
        siguiente: i == 4 ? vigente : 'vieja${i + 1}',
        orden: -10 + i,
      );
    }
    final antes = drive.listados;
    final leido = await t.leer();
    expect(leido.contenido, 'uno');
    expect(drive.listados - antes, 3);
    var version = leido.version;
    for (final texto in ['dos', 'tres']) {
      await t.escribir(texto, version);
      version = (await t.leer()).version;
    }
    expect((await t.leer()).contenido, 'tres');
    // Las viejas, aunque estuvieran en otras páginas, se han limpiado.
    expect(drive.archivos.keys.where((id) => id.startsWith('vieja')), isEmpty);
  });

  for (final nulas in [false, true]) {
    test('Drive admite un archivo sin appProperties '
        '(${nulas ? 'nulas' : 'ausentes'})', () async {
      drive.propiedadesNulas = nulas;
      drive.archivos['huerfano'] = (
        contenido: 'antiguo',
        siguiente: null,
        orden: -1,
      );
      final t = transporte(bueno);
      addTearDown(t.cerrar);
      final leido = await t.leer();
      expect(leido.contenido, 'antiguo');
      expect(leido.version, 'huerfano');
      await t.escribir('nuevo', leido.version);
      final nuevo = await t.leer();
      expect(nuevo.contenido, 'nuevo');
      await t.escribir('otro', nuevo.version);
      expect((await t.leer()).contenido, 'otro');
      expect(drive.archivos.containsKey('huerfano'), isFalse);
    });
  }

  test('OAuth de escritorio se puede cancelar antes del límite', () async {
    final abierto = Completer<void>();
    final cuenta = CuentaGoogleEscritorio(
      idCliente: 'cliente',
      espera: const Duration(minutes: 5),
      abrirNavegador: (_) async {
        abierto.complete();
        return true;
      },
    );
    expect(cuenta.esperandoPermiso.value, isFalse);
    final token = cuenta.token();
    await abierto.future;
    expect(cuenta.esperandoPermiso.value, isTrue);
    cuenta.cancelarPermiso();
    await expectLater(token, throwsA(isA<PermisoGoogleCancelado>()));
    expect(cuenta.esperandoPermiso.value, isFalse);
  });

  test('Desconectar sin red olvida el permiso local y avisa', () async {
    // Un puerto cerrado: la revocación falla como sin conexión.
    final cerrado = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final puerto = cerrado.port;
    await cerrado.close();
    final llavero = _Llavero()..datos['google_drive_permiso'] = 'renovar';
    final cuenta = CuentaGoogleEscritorio(
      idCliente: 'cliente',
      almacen: llavero,
      revocacion: 'http://127.0.0.1:$puerto/revoke',
    );
    await cuenta.recordar(true);
    await expectLater(
      cuenta.desconectar(),
      throwsA(isA<RevocacionGooglePendiente>()),
    );
    expect(llavero.datos, isEmpty);
    await expectLater(
      cuenta.token(interactivo: false),
      throwsA(isA<PermisoGoogleNecesario>()),
    );
  });
}
