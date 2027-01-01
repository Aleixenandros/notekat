// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/avisos/aviso.dart';
import 'package:notekat/avisos/canal_avisos.dart';
import 'package:notekat/avisos/servicio_avisos.dart';
import 'package:notekat/dominio/evento_calendario.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/recordatorios.dart';

import 'soporte/canal_avisos_memoria.dart';
import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(GestorIdiomas.instancia.cargar);
  setUp(() => GestorIdiomas.instancia.actual = 'es');

  late CanalAvisosMemoria canal;
  late ServicioAvisos servicio;

  /// Un momento contado desde ahora, sin segundos.
  DateTime dentro(Duration espera) {
    final momento = DateTime.now().add(espera);
    return DateTime(
      momento.year,
      momento.month,
      momento.day,
      momento.hour,
      momento.minute,
    );
  }

  Future<ControladorBoveda> abrir(
    WidgetTester p, {
    void Function(ControladorBoveda c)? antes,
    Size tamano = const Size(1440, 1000),
  }) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = tamano;
    addTearDown(p.view.reset);
    final c = ControladorBoveda(RepositorioMemoria());
    await c.inicializar();
    antes?.call(c);
    canal = CanalAvisosMemoria();
    servicio = ServicioAvisos(c, canal, espera: Duration.zero);
    ServicioAvisos.actual = servicio;
    await servicio.iniciar();
    addTearDown(() {
      servicio.dispose();
      ServicioAvisos.actual = null;
      c.dispose();
    });
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    return c;
  }

  Future<void> cerrar(WidgetTester p) async {
    expect(p.takeException(), isNull);
    await p.pumpWidget(const SizedBox());
    await p.pump(const Duration(seconds: 10));
  }

  RespuestaAviso pulsado(String id, DateTime base) => RespuestaAviso(
    accion: AccionAviso.abrir,
    origen: OrigenAviso.tarea,
    id: id,
    base: base,
  );

  testWidgets('Pulsar un aviso abre su tarea, y de ahí se pospone o se hace', (
    p,
  ) async {
    final base = dentro(const Duration(minutes: -2));
    final c = await abrir(
      p,
      antes: (c) {
        c.anadirTarea('Llamar al taller');
        c.recordarTarea(c.tareas.single.id, base);
      },
    );
    final id = c.tareas.single.id;
    servicio.porAbrir.value = pulsado(id, base);
    await p.pumpAndSettle();
    expect(find.byKey(const Key('dialogo-recordatorio')), findsOneWidget);
    await p.tap(find.byKey(const Key('recordatorio-posponer')));
    await p.pumpAndSettle();
    final pospuesto = servicio.proximos.single;
    expect(pospuesto.base, base);
    expect(
      pospuesto.cuando.difference(DateTime.now()).inMinutes,
      inInclusiveRange(9, 10),
    );

    servicio.porAbrir.value = pulsado(id, base);
    await p.pumpAndSettle();
    expect(find.textContaining('Pospuesto hasta:'), findsOneWidget);
    await p.tap(find.byKey(const Key('recordatorio-hecha')));
    await p.pumpAndSettle();
    expect(c.tareas.single.completada, isTrue);
    expect(servicio.proximos, isEmpty);
    await cerrar(p);
  });

  testWidgets('Lo último que se pulsa queda delante', (p) async {
    final base = dentro(const Duration(hours: 2));
    final c = await abrir(
      p,
      antes: (c) {
        for (final titulo in ['Una', 'Otra']) {
          c.anadirTarea(titulo);
          c.recordarTarea(c.tareas.last.id, base);
        }
      },
    );
    Finder dialogo(String titulo) => find.descendant(
      of: find.byKey(const Key('dialogo-recordatorio')),
      matching: find.text(titulo),
    );
    servicio.porAbrir.value = pulsado(c.tareas.first.id, base);
    await p.pumpAndSettle();
    expect(dialogo('Una'), findsOneWidget);
    // Aún no ha sonado: no hay nada que posponer.
    expect(find.byKey(const Key('recordatorio-posponer')), findsNothing);
    servicio.porAbrir.value = pulsado(c.tareas.last.id, base);
    await p.pumpAndSettle();
    expect(dialogo('Otra'), findsOneWidget);
    expect(dialogo('Una'), findsNothing);
    await p.tap(find.text('Cerrar'));
    await p.pumpAndSettle();
    expect(find.byKey(const Key('dialogo-recordatorio')), findsNothing);
    expect(c.tareas.any((tarea) => tarea.completada), isFalse);

    servicio.porAbrir.value = pulsado('borrada', base);
    await p.pumpAndSettle();
    expect(
      find.text('Ese recordatorio ya no está en esta bóveda.'),
      findsOneWidget,
    );
    await cerrar(p);
  });

  testWidgets(
    'Un recordatorio que llega de otro equipo ofrece avisar, una vez',
    (p) async {
      final c = await abrir(
        p,
        antes: (c) {
          c.anadirTarea('De otro equipo');
          c.recordarTarea(c.tareas.single.id, dentro(const Duration(hours: 3)));
        },
      );
      expect(
        find.text(
          'Tienes recordatorios, y este dispositivo aún no deja avisar.',
        ),
        findsOneWidget,
      );
      expect(canal.programados, isEmpty);
      await p.tap(find.text('Permitir'));
      await p.pumpAndSettle();
      await servicio.actualizar();
      expect(canal.programados, hasLength(1));
      expect(c.preferencias[ServicioAvisos.clavePermisoOfrecido], isTrue);
      await cerrar(p);
    },
  );

  testWidgets('Desde el menú de la tarea se pone y se quita', (p) async {
    final c = await abrir(p, antes: (c) => c.anadirTarea('Regar'));
    await p.tap(find.byTooltip('Tareas').first);
    await p.pumpAndSettle();

    Future<void> menu(String opcion) async {
      await p.tap(find.byType(PopupMenuButton<String>).last);
      await p.pumpAndSettle();
      await p.tap(find.text(opcion));
      await p.pumpAndSettle();
    }

    await menu('Recordatorio');
    await p.tap(find.byTooltip('Mes siguiente'));
    await p.pumpAndSettle();
    await p.tap(find.text('15'));
    await p.tap(find.text('ACEPTAR'));
    await p.pumpAndSettle();
    expect(find.text('Hora del recordatorio'), findsOneWidget);
    await p.tap(find.text('ACEPTAR'));
    await p.pumpAndSettle();
    final hoy = DateTime.now();
    final elegido = DateTime(hoy.year, hoy.month + 1, 15, 9);
    expect(c.tareas.single.recordatorio, elegido);
    expect(canal.peticiones, 1);
    await servicio.actualizar();
    expect(canal.programados.values.single.cuando, elegido);
    expect(find.textContaining('9:00'), findsOneWidget);

    await menu('Quitar recordatorio');
    expect(c.tareas.single.recordatorio, isNull);
    await servicio.actualizar();
    expect(canal.programados, isEmpty);
    await cerrar(p);
  });

  testWidgets('Opciones enciende, apaga y cambia la espera', (p) async {
    final c = await abrir(
      p,
      antes: (c) {
        c.anadirTarea('Regar');
        c.recordarTarea(c.tareas.single.id, dentro(const Duration(hours: 3)));
        c.configurar(ServicioAvisos.clavePermisoOfrecido, true);
      },
    );
    canal.actual = PermisoAvisos.aproximado;
    await servicio.reanudar();
    await p.tap(find.byTooltip('Opciones').first);
    await p.pumpAndSettle();
    await p.tap(find.byKey(const Key('opciones-recordatorios')));
    await p.pumpAndSettle();
    await p.tap(find.byKey(const Key('avisos-hora-exacta')));
    await p.pumpAndSettle();
    expect(find.text('Avisa a la hora exacta.'), findsOneWidget);

    await p.tap(find.byKey(const Key('avisos-posponer')));
    await p.pumpAndSettle();
    await p.tap(find.text('30 minutos').last);
    await p.pumpAndSettle();
    expect(servicio.minutos, 30);

    expect(canal.programados, hasLength(1));
    await p.tap(find.byKey(const Key('avisos-activos')));
    await p.pumpAndSettle();
    await servicio.actualizar();
    expect(c.preferencias[ServicioAvisos.claveActivos], isFalse);
    expect(canal.programados, isEmpty);
    expect(find.text('Avisa a la hora exacta.'), findsNothing);
    await cerrar(p);
  });

  testWidgets('Un evento propone cuándo avisar según dure', (p) async {
    final c = await abrir(
      p,
      antes: (c) => c.configurar('plugin_calendario', true),
    );
    await p.tap(find.byTooltip('Calendario').first);
    await p.pumpAndSettle();
    await p.tap(find.byKey(const Key('nuevo-evento')));
    await p.pumpAndSettle();
    await p.enterText(find.byKey(const Key('evento-titulo')), 'Reunión');

    Future<void> elegir(bool todoElDia, String opcion) async {
      final campo = find.byKey(ValueKey('evento-aviso-$todoElDia'));
      await p.ensureVisible(campo);
      await p.pumpAndSettle();
      await p.tap(campo);
      await p.pumpAndSettle();
      await p.tap(find.text(opcion).last);
      await p.pumpAndSettle();
    }

    final deTodoElDia = find
        .byKey(const ValueKey('evento-aviso-true'))
        .evaluate()
        .isNotEmpty;
    if (deTodoElDia) {
      await p.tap(find.byKey(const Key('evento-todo-el-dia')));
      await p.pumpAndSettle();
    }
    await elegir(false, '15 minutos antes');
    await p.tap(find.byKey(const Key('evento-todo-el-dia')));
    await p.pumpAndSettle();
    expect(find.text('El mismo día a las 9:00'), findsOneWidget);
    await elegir(true, 'El día antes a las 9:00');
    await p.tap(find.text('Guardar'));
    await p.pumpAndSettle();
    final evento = c.todosLosEventos.single;
    expect(evento.aviso, EventoCalendario.avisoDiaAntes);
    final ayer = DateUtils.addDaysToDate(
      DateUtils.dateOnly(DateTime.now()),
      -1,
    );
    expect(evento.avisoEl, DateTime(ayer.year, ayer.month, ayer.day, 9));
    expect(canal.peticiones, 1);
    await cerrar(p);
  });

  testWidgets('Pulsar el aviso de un evento abre el calendario en su día', (
    p,
  ) async {
    final hoy = DateUtils.dateOnly(DateTime.now());
    final inicio = DateTime(hoy.year, hoy.month + 2, 15, 12);
    final c = await abrir(
      p,
      antes: (c) {
        c.configurar('plugin_calendario', true);
        c.crearEvento(
          titulo: 'Reunión',
          inicio: inicio,
          fin: inicio.add(const Duration(hours: 1)),
          aviso: 15,
        );
      },
    );
    final evento = c.todosLosEventos.single;
    servicio.porAbrir.value = RespuestaAviso(
      accion: AccionAviso.abrir,
      origen: OrigenAviso.evento,
      id: evento.id,
      base: evento.avisoEl!,
    );
    await p.pumpAndSettle();
    expect(find.text('Evento a las 12:00'), findsOneWidget);
    // Un evento no se marca como hecho.
    expect(find.byKey(const Key('recordatorio-hecha')), findsNothing);
    await p.tap(find.text('Cerrar'));
    await p.pumpAndSettle();
    expect(find.byKey(ValueKey('evento-${evento.id}')), findsOneWidget);
    await cerrar(p);
  });

  testWidgets('El campo avisa de una hora que ya ha pasado', (p) async {
    DateTime? valor = dentro(const Duration(hours: -1));
    await p.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, cambiar) => CampoRecordatorio(
              valor: valor,
              alCambiar: (nuevo) => cambiar(() => valor = nuevo),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Esa hora ya ha pasado.'), findsOneWidget);
    await p.tap(find.byTooltip('Quitar recordatorio'));
    await p.pumpAndSettle();
    expect(valor, isNull);
    expect(find.text('Esa hora ya ha pasado.'), findsNothing);
  });

  testWidgets('En un teléfono estrecho y con letra grande, el diálogo cabe', (
    p,
  ) async {
    final base = dentro(const Duration(minutes: -2));
    p.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(p.platformDispatcher.clearTextScaleFactorTestValue);
    final c = await abrir(
      p,
      tamano: const Size(360, 640),
      antes: (c) {
        c.anadirTarea('Llamar al taller para pedir cita de la revisión');
        c.recordarTarea(c.tareas.single.id, base);
      },
    );
    servicio.porAbrir.value = pulsado(c.tareas.single.id, base);
    await p.pumpAndSettle();
    expect(find.byKey(const Key('recordatorio-hecha')), findsOneWidget);
    await cerrar(p);
  });
}
