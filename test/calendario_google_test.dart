// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/datos/repositorio_boveda_nativo.dart';
import 'package:notekat/dominio/evento_calendario.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/modulos/panel_calendario.dart';
import 'package:notekat/plugins/ajustes_calendario.dart';
import 'package:notekat/sincronizacion/cuenta_google.dart';
import 'package:notekat/sincronizacion/gestor_calendario.dart';
import 'package:notekat/sincronizacion/servicio_calendario.dart';
import 'package:notekat/sincronizacion/transporte_google_calendar.dart';

import 'soporte/repositorio_memoria.dart';

/// Servidor HTTP local que simula la API Google Calendar v3 con ETag y syncToken.
class _ServidorGoogleCalendar {
  late HttpServer _servidor;
  final Map<String, Map<String, dynamic>> eventos = {};
  final List<Map<String, dynamic>> calendarios = [
    {
      'id': 'primary',
      'summary': 'Personal',
      'primary': true,
      'accessRole': 'owner',
    },
    {
      'id': 'trabajo@group.calendar.google.com',
      'summary': 'Trabajo',
      'primary': false,
      'accessRole': 'writer',
    },
  ];
  String syncTokenActual = 'sync-1';
  int _secuencia = 1;
  bool exigirSyncTokenNuevo = false;

  String get url => 'http://127.0.0.1:${_servidor.port}';

  Future<void> iniciar() async {
    _servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _servidor.listen(_atender);
  }

  Future<void> cerrar() => _servidor.close(force: true);

  Future<void> _atender(HttpRequest req) async {
    final auth = req.headers.value('authorization');
    if (auth != 'Bearer token-valido') {
      req.response
        ..statusCode = 401
        ..write('{"error":"unauthorized"}');
      await req.response.close();
      return;
    }

    final ruta = req.uri.path;
    if (req.method == 'GET' && ruta == '/calendar/v3/users/me/calendarList') {
      req.response
        ..statusCode = 200
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'items': calendarios}));
      await req.response.close();
      return;
    }

    if (req.method == 'GET' &&
        ruta.startsWith('/calendar/v3/calendars/') &&
        ruta.endsWith('/events')) {
      final tokenRecibido = req.uri.queryParameters['syncToken'];
      if (exigirSyncTokenNuevo &&
          tokenRecibido != null &&
          tokenRecibido != syncTokenActual) {
        req.response
          ..statusCode = 410
          ..headers.contentType = ContentType.json
          ..write('{"error":"gone"}');
        await req.response.close();
        return;
      }
      req.response
        ..statusCode = 200
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode({
            'items': eventos.values.toList(),
            'nextSyncToken': syncTokenActual,
          }),
        );
      await req.response.close();
      return;
    }

    if (req.method == 'POST' &&
        ruta.startsWith('/calendar/v3/calendars/') &&
        ruta.endsWith('/events')) {
      final cuerpo = jsonDecode(
        await utf8.decoder.bind(req).join(),
      ) as Map<String, dynamic>;
      final id = 'g-${_secuencia++}';
      final creado = {
        ...cuerpo,
        'id': id,
        'etag': '"etag-$_secuencia"',
        'status': 'confirmed',
        'updated': DateTime.utc(2026, 12, 1, 10).toIso8601String(),
      };
      eventos[id] = creado;
      req.response
        ..statusCode = 200
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(creado));
      await req.response.close();
      return;
    }

    if (req.method == 'PATCH' && ruta.contains('/events/')) {
      final id = Uri.decodeComponent(ruta.split('/events/').last);
      final actual = eventos[id];
      final ifMatch = req.headers.value('if-match');
      if (actual == null) {
        req.response.statusCode = 404;
        await req.response.close();
        return;
      }
      if (ifMatch != null && ifMatch != actual['etag']) {
        req.response.statusCode = 412;
        await req.response.close();
        return;
      }
      final cuerpo = jsonDecode(
        await utf8.decoder.bind(req).join(),
      ) as Map<String, dynamic>;
      final actualizado = {
        ...actual,
        ...cuerpo,
        'etag': '"etag-${++_secuencia}"',
        'updated': DateTime.utc(2026, 12, 1, 11).toIso8601String(),
      };
      eventos[id] = actualizado;
      req.response
        ..statusCode = 200
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(actualizado));
      await req.response.close();
      return;
    }

    if (req.method == 'DELETE' && ruta.contains('/events/')) {
      final id = Uri.decodeComponent(ruta.split('/events/').last);
      final actual = eventos[id];
      if (actual != null) {
        eventos[id] = {...actual, 'status': 'cancelled'};
      }
      req.response.statusCode = 204;
      await req.response.close();
      return;
    }

    req.response.statusCode = 404;
    await req.response.close();
  }
}

class _TransporteCalendarioMemoria implements TransporteGoogleCalendar {
  final List<EventoGoogle> remotos = [];
  int _secuencia = 1;
  Future<void> Function()? alCrear;
  int? fallaDesde;

  @override
  Future<List<CalendarioRemoto>> listarCalendarios() async => const [
    CalendarioRemoto(id: 'primary', nombre: 'Personal', principal: true),
  ];

  @override
  Future<PaginaEventosGoogle> listarEventos(
    String calendarioId, {
    String? syncToken,
  }) async => PaginaEventosGoogle(List.of(remotos), 'sync-mem');

  @override
  Future<EventoGoogle> crearEvento(
    String calendarioId,
    EventoCalendario evento,
  ) async {
    if (fallaDesde != null && _secuencia >= fallaDesde!) {
      throw const SocketException('sin red');
    }
    final creado = EventoGoogle(
      googleId: 'mem-${_secuencia++}',
      etag: '"etag-$_secuencia"',
      titulo: evento.titulo,
      descripcion: evento.descripcion,
      inicio: evento.inicio,
      fin: evento.fin,
      todoElDia: evento.todoElDia,
      modificadoEl: evento.modificadoEl,
    );
    remotos.add(creado);
    await alCrear?.call();
    return creado;
  }

  @override
  Future<EventoGoogle> actualizarEvento(
    String calendarioId,
    EventoCalendario evento,
  ) async => EventoGoogle(
    googleId: evento.googleId!,
    etag: '"etag-${++_secuencia}"',
    titulo: evento.titulo,
    descripcion: evento.descripcion,
    inicio: evento.inicio,
    fin: evento.fin,
    todoElDia: evento.todoElDia,
    modificadoEl: evento.modificadoEl,
  );

  @override
  Future<void> eliminarEvento(String calendarioId, String googleId) async {
    remotos.removeWhere((e) => e.googleId == googleId);
  }

  @override
  void cerrar() {}
}

class _CuentaFalsa implements CuentaGoogle {
  bool desconectada = false;
  @override
  bool get disponible => true;
  @override
  Future<String> token({bool renovar = false, bool interactivo = true}) async =>
      'token-valido';
  @override
  Future<void> recordar(bool valor) async {}
  @override
  Future<void> desconectar() async => desconectada = true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  group('Google Calendar v3 y ServicioSincronizacionCalendario', () {
    late _ServidorGoogleCalendar servidor;
    HttpOverrides? httpAnterior;

    setUp(() async {
      httpAnterior = HttpOverrides.current;
      HttpOverrides.global = null;
      servidor = _ServidorGoogleCalendar();
      await servidor.iniciar();
    });

    tearDown(() async {
      await servidor.cerrar();
      HttpOverrides.global = httpAnterior;
    });

    TransporteGoogleCalendarHttp crearTransporte() =>
        TransporteGoogleCalendarHttp(
          ({renovar = false}) async => 'token-valido',
          servidor: servidor.url,
        );

    test(
      'Lista calendarios y sincroniza altas, ediciones y borrados',
      () async {
        final transporte = crearTransporte();
        final calendarios = await transporte.listarCalendarios();
        expect(calendarios.length, 2);
        expect(calendarios.first.principal, isTrue);
        transporte.cerrar();

        servidor.eventos['g-remoto'] = {
          'id': 'g-remoto',
          'etag': '"e1"',
          'status': 'confirmed',
          'summary': 'Reunión remota',
          'description': 'Desde Google',
          'start': {'date': '2026-12-05'},
          'end': {'date': '2026-12-06'},
          'updated': '2026-12-01T09:00:00Z',
        };

        final c = ControladorBoveda(RepositorioMemoria());
        await c.inicializar();
        addTearDown(c.dispose);
        final local = c.crearEvento(
          titulo: 'Entrega Notekat',
          inicio: DateTime(2026, 12, 10, 9, 0),
          fin: DateTime(2026, 12, 10, 10, 30),
        );

        final servicio = ServicioSincronizacionCalendario();
        final r1 = await servicio.sincronizar(c, crearTransporte(), 'primary');
        expect(r1.subidos, 1);
        expect(r1.descargados, 1);
        expect(r1.conflictos, 0);
        expect(c.eventos.length, 2);

        // El evento todo el día convierte correctamente la fecha exclusiva de Google.
        final descargado = c.eventos.firstWhere(
          (e) => e.googleId == 'g-remoto',
        );
        expect(descargado.todoElDia, isTrue);
        expect(descargado.ocupaDia(DateTime(2026, 12, 5)), isTrue);
        expect(descargado.ocupaDia(DateTime(2026, 12, 6)), isFalse);

        // El evento local ahora tiene googleId y se subió al servidor.
        final subido = c.eventos.firstWhere((e) => e.id == local.id);
        expect(subido.googleId, isNotNull);
        expect(servidor.eventos.containsKey(subido.googleId), isTrue);

        // Conflicto simultáneo: ambos lados cambian el mismo evento -> conserva ambos.
        c.actualizarEvento(
          descargado.id,
          titulo: 'Reunión editada local',
          inicio: descargado.inicio,
          fin: descargado.fin,
          todoElDia: true,
        );
        servidor.eventos['g-remoto'] = {
          ...servidor.eventos['g-remoto']!,
          'summary': 'Reunión editada en Google',
          'etag': '"e2"',
        };

        final r2 = await servicio.sincronizar(c, crearTransporte(), 'primary');
        expect(r2.conflictos, 1);
        expect(
          c.eventos.map((e) => e.titulo),
          containsAll([
            'Reunión editada en Google',
            'Reunión editada local (conflicto)',
          ]),
        );

        // Borrado local se propaga al servidor y se purga al sincronizar.
        c.eliminarEvento(subido.id);
        final r3 = await servicio.sincronizar(c, crearTransporte(), 'primary');
        expect(r3.eliminados, 1);
        expect(servidor.eventos[subido.googleId]!['status'], 'cancelled');
      },
    );

    test(
      'Reintenta lectura completa si Google responde 410 SyncTokenCaducado',
      () async {
        final c = ControladorBoveda(RepositorioMemoria());
        await c.inicializar();
        addTearDown(c.dispose);
        final servicio = ServicioSincronizacionCalendario();
        await servicio.sincronizar(c, crearTransporte(), 'primary');

        servidor.syncTokenActual = 'sync-2';
        servidor.exigirSyncTokenNuevo = true;
        servidor.eventos['g-nuevo'] = {
          'id': 'g-nuevo',
          'etag': '"e9"',
          'status': 'confirmed',
          'summary': 'Tras 410',
          'start': {'dateTime': '2026-12-15T12:00:00Z'},
          'end': {'dateTime': '2026-12-15T13:00:00Z'},
          'updated': '2026-12-01T12:00:00Z',
        };

        final res = await servicio.sincronizar(c, crearTransporte(), 'primary');
        expect(res.descargados, 1);
        expect(c.eventos.single.titulo, 'Tras 410');
      },
    );

    test(
      'Persiste eventos y vencimientos de tareas en repositorio nativo',
      () async {
        final dir = Directory.systemTemp.createTempSync('notekat-cal-');
        addTearDown(() => dir.deleteSync(recursive: true));

        final c1 = ControladorBoveda(RepositorioBovedaNativo(dir));
        await c1.inicializar();
        c1.crearEvento(
          titulo: 'Cita médica',
          inicio: DateTime(2026, 12, 20),
          fin: DateTime(2026, 12, 20),
          todoElDia: true,
        );
        c1.anadirTarea('Enviar informe', vencimiento: DateTime(2026, 12, 20));
        await c1.guardarPendientes();
        c1.dispose();

        final c2 = ControladorBoveda(RepositorioBovedaNativo(dir));
        await c2.inicializar();
        addTearDown(c2.dispose);
        expect(c2.eventos.single.titulo, 'Cita médica');
        expect(c2.tareas.single.vencimiento?.day, 20);
        expect(
          AjustesCalendario.desde(const {'cal_lunes': 'x'}).primerDiaLunes,
          isTrue,
        );
      },
    );
  });

  group('Sincronización interrumpida', () {
    Future<ControladorBoveda> preparar() async {
      final c = ControladorBoveda(RepositorioMemoria());
      await c.inicializar();
      addTearDown(c.dispose);
      return c;
    }

    EventoCalendario crear(ControladorBoveda c, String titulo) => c.crearEvento(
      titulo: titulo,
      inicio: DateTime(2026, 12, 10, 9),
      fin: DateTime(2026, 12, 10, 10),
    );

    test('un corte a medias no duplica eventos', () async {
      final c = await preparar();
      crear(c, 'uno');
      crear(c, 'dos');
      final transporte = _TransporteCalendarioMemoria()..fallaDesde = 2;
      final servicio = ServicioSincronizacionCalendario();
      await expectLater(
        servicio.sincronizar(c, transporte, 'primary'),
        throwsA(isA<SocketException>()),
      );
      transporte.fallaDesde = null;
      await servicio.sincronizar(c, transporte, 'primary');
      expect(transporte.remotos.length, 2);
      expect(c.eventos.map((e) => e.titulo), unorderedEquals(['uno', 'dos']));
    });

    test('no se pierde lo editado mientras sincroniza', () async {
      final c = await preparar();
      final uno = crear(c, 'uno');
      final dos = crear(c, 'dos');
      final transporte = _TransporteCalendarioMemoria();
      var hecho = false;
      transporte.alCrear = () async {
        if (hecho) return;
        hecho = true;
        c.actualizarEvento(
          uno.id,
          titulo: 'uno editado',
          inicio: uno.inicio,
          fin: uno.fin,
        );
        c.eliminarEvento(dos.id);
        crear(c, 'tres');
      };
      await ServicioSincronizacionCalendario().sincronizar(
        c,
        transporte,
        'primary',
      );
      expect(
        c.eventos.map((e) => e.titulo),
        unorderedEquals(['uno editado', 'tres']),
      );
      expect(c.eventos.firstWhere((e) => e.id == uno.id).googleId, isNotNull);
      // El borrado se propagará en la próxima sincronización.
      expect(
        c.todosLosEventos.firstWhere((e) => e.id == dos.id).eliminado,
        isTrue,
      );
      await ServicioSincronizacionCalendario().sincronizar(
        c,
        transporte,
        'primary',
      );
      expect(transporte.remotos.length, 2);
    });
  });

  group('Interfaz de PluginCalendario', () {
    testWidgets(
      'Activar en Plugins, crear evento y tarea con fecha, y sincronizar',
      (p) async {
        p.view.devicePixelRatio = 1;
        p.view.physicalSize = const Size(1280, 800);
        addTearDown(p.view.reset);
        GestorIdiomas.instancia.actual = 'es';

        final c = ControladorBoveda(RepositorioMemoria());
        await c.inicializar();
        addTearDown(c.dispose);

        await p.pumpWidget(AplicacionNotekat(controller: c));
        await p.pumpAndSettle();

        // Desactivado por defecto.
        expect(find.byTooltip('Calendario'), findsNothing);

        // Activar desde Opciones → Plugins.
        await p.tap(find.byTooltip('Opciones'));
        await p.pumpAndSettle();
        await p.tap(find.byKey(const Key('opciones-plugins')));
        await p.pumpAndSettle();
        final interruptor = find.byKey(const Key('activar-plugin-calendario'));
        await p.ensureVisible(interruptor);
        await p.pumpAndSettle();
        await p.tap(interruptor);
        await p.pumpAndSettle();

        expect(c.calendarioHabilitado, isTrue);
        expect(find.byKey(const Key('opciones-calendario')), findsOneWidget);
        expect(find.byTooltip('Calendario'), findsOneWidget);

        // Probar PanelCalendario con transporte en memoria.
        final transporte = _TransporteCalendarioMemoria();
        final gestor = GestorCalendario(
          c,
          cuenta: _CuentaFalsa(),
          crearTransporte: () => transporte,
        );
        addTearDown(gestor.dispose);

        final diaPrueba = DateTime(2026, 12, 1);
        c.anadirTarea('Revisar presupuesto', vencimiento: diaPrueba);
        await p.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PanelCalendario(
                controlador: c,
                gestor: gestor,
                alAbrirAjustes: () {},
                ahora: diaPrueba,
              ),
            ),
          ),
        );
        await p.pumpAndSettle();

        // La tarea con fecha aparece en el día seleccionado.
        expect(find.text('Revisar presupuesto'), findsOneWidget);

        // Crear evento desde el diálogo.
        await p.tap(find.byKey(const Key('nuevo-evento')));
        await p.pumpAndSettle();
        await p.enterText(
          find.byKey(const Key('evento-titulo')),
          'Demo calendario',
        );
        await p.tap(find.text('Guardar'));
        await p.pumpAndSettle();
        expect(find.text('Demo calendario'), findsOneWidget);

        // Sincronizar pulsando el botón de la interfaz.
        await p.tap(find.byKey(const Key('sincronizar-calendario')));
        await p.pumpAndSettle();
        expect(transporte.remotos.length, 1);
        expect(c.eventos.single.googleId, 'mem-1');
        expect(find.byIcon(Icons.cloud_done_outlined), findsOneWidget);
        expect(p.takeException(), isNull);
      },
    );
  });
}
