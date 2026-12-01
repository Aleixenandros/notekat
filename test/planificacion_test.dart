// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/proyecto.dart';
import 'package:notekat/dominio/tarea.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/modulos/planificacion/panel_planificacion.dart';
import 'package:notekat/interfaz/tema_aplicacion.dart';
import 'package:notekat/plugins/ajustes_planificacion.dart';
import 'package:notekat/plugins/planificacion/exportacion_plan.dart';
import 'package:notekat/plugins/planificacion/fechas_plan.dart';
import 'package:notekat/plugins/planificacion/operaciones_plan.dart';
import 'package:notekat/plugins/planificacion/plan.dart';
import 'package:notekat/plugins/planificacion/proyecto_tipo.dart';

import 'soporte/repositorio_memoria.dart';
import 'soporte/selector_archivos_memoria.dart';

DateTime dia(int d, [int mes = 12]) => DateTime(2026, mes, d);

Tarea tarea(
  String id, {
  int? de,
  int? a,
  List<String> tras = const [],
  List<Tarea> hijas = const [],
  bool hecha = false,
  int avance = 0,
  double horas = 0,
  String proyecto = '',
  String hito = '',
  RepeticionTarea repeticion = RepeticionTarea.ninguna,
}) => Tarea(
  id: id,
  titulo: id,
  inicio: de == null ? null : dia(de),
  vencimiento: a == null ? null : dia(a),
  dependencias: tras,
  subtareas: hijas,
  completada: hecha,
  avance: avance,
  estimacion: horas,
  proyecto: proyecto,
  hito: hito,
  repeticion: repeticion,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  group('Plan', () {
    test('Los días no se alteran con el cambio de hora', () {
      expect(Dias.entre(DateTime(2026, 3, 28), DateTime(2026, 3, 30)), 2);
      expect(Dias.entre(DateTime(2026, 10, 24), DateTime(2026, 10, 26)), 2);
      expect(Dias.sumarMeses(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 28));
      expect(Periodo(dia(1), dia(3)).dias, 3);
    });

    test('Agrupa fechas y avance sin llegar a 100 con algo abierto', () {
      final plan = Plan([
        tarea(
          'f',
          hijas: [
            tarea('a', de: 2, a: 4, hecha: true),
            tarea('b', de: 8, a: 9, avance: 99),
          ],
        ),
      ]);
      expect(plan['f']!.periodo, Periodo(dia(2), dia(9)));
      expect(plan['f']!.avance, 99);
      final pesado = Plan([
        tarea(
          'f',
          hijas: [tarea('a', hecha: true, horas: 1), tarea('b', horas: 3)],
        ),
      ]);
      expect(pesado['f']!.avance, 25);
    });

    test('Rechaza ciclos, también a través de las subtareas', () {
      final plan = Plan([
        tarea('a', hijas: [tarea('a1')]),
        tarea('b', tras: ['a']),
        tarea('c', tras: ['b']),
      ]);
      expect(plan.admiteDependencia('a1', 'c'), isFalse);
      expect(plan.admiteDependencia('a', 'a1'), isFalse);
      expect(plan.admiteDependencia('a1', 'a1'), isFalse);
      expect(plan.admiteDependencia('c', 'a1'), isTrue);
    });

    test('Ruta crítica y holgura', () {
      final plan = Plan([
        tarea('a', de: 1, a: 3),
        tarea('b', de: 4, a: 8, tras: ['a']),
        tarea('corta', de: 4, a: 5, tras: ['a']),
        tarea('fin', de: 9, a: 10, tras: ['b', 'corta']),
      ]);
      expect(plan.criticas, {'a', 'b', 'fin'});
      expect(plan.holguras['corta'], 3);
      expect(Plan([tarea('x', de: 1, a: 2)]).criticas, isEmpty);
    });

    test('Un ciclo en datos dañados no bloquea los cálculos', () {
      final tareas = [
        tarea('a', de: 1, a: 2, tras: ['b']),
        tarea('b', de: 1, a: 2, tras: ['a']),
      ];
      expect(Plan(tareas).holguras, hasLength(2));
      OperacionesPlan.empujar(tareas, 'a');
      final limpio = OperacionesPlan.quitarCiclos(tareas);
      expect(limpio.expand((t) => t.dependencias), hasLength(1));
    });

    test(
      'Mover retrasa lo que depende y no adelanta ni toca lo completado',
      () {
        final tareas = [
          tarea('a', de: 1, a: 3),
          tarea('b', tras: ['a'], hijas: [tarea('b1', de: 4, a: 6)]),
          tarea('c', de: 7, a: 7, tras: ['b']),
          tarea('hecha', de: 4, a: 4, tras: ['a'], hecha: true),
          tarea('suelta', de: 4, a: 4),
        ];
        final movidas = Plan(OperacionesPlan.mover(tareas, 'a', 2));
        expect(movidas['b1']!.periodo, Periodo(dia(6), dia(8)));
        expect(movidas['c']!.periodo, Periodo(dia(9), dia(9)));
        expect(movidas['hecha']!.periodo, Periodo(dia(4), dia(4)));
        expect(movidas['suelta']!.periodo, Periodo(dia(4), dia(4)));
        final antes = Plan(OperacionesPlan.mover(tareas, 'a', -1));
        expect(antes['b1']!.periodo, Periodo(dia(4), dia(6)));
        final previas = OperacionesPlan.fechas(tareas);
        final vuelta = OperacionesPlan.restaurarFechas(
          OperacionesPlan.mover(tareas, 'a', 5),
          previas,
        );
        expect(OperacionesPlan.fechas(vuelta), previas);
        final solas = Plan(
          OperacionesPlan.mover(tareas, 'a', 2, arrastrar: false),
        );
        expect(solas['b1']!.periodo, Periodo(dia(4), dia(6)));
        expect(solas.incumpleDependencias(solas['b']!), isTrue);
      },
    );

    test('Estados: cerrar y reabrir alcanza a las subtareas', () {
      var tareas = [
        tarea('a', hijas: [tarea('a1'), tarea('a2', hecha: true)]),
      ];
      tareas = OperacionesPlan.cambiarEstado(
        tareas,
        'a1',
        EstadoTarea.completada,
        dia(2),
      );
      expect(tareas.single.completada, isTrue);
      tareas = OperacionesPlan.cambiarEstado(
        tareas,
        'a',
        EstadoTarea.enCurso,
        dia(3),
      );
      expect(tareas.single.estadoActual, EstadoTarea.enCurso);
      expect(tareas.single.subtareas.every((t) => !t.completada), isTrue);
      expect(tareas.single.subtareas.first.completadaEl, isNull);
    });

    test('Eliminar limpia las dependencias; cambiar de nivel evita ciclos', () {
      final tareas = [
        tarea('a', hijas: [tarea('a1')], proyecto: 'p'),
        tarea('b', tras: ['a1']),
        tarea('c', tras: ['b']),
      ];
      expect(
        Plan(OperacionesPlan.eliminar(tareas, 'a'))['b']!.tarea.dependencias,
        isEmpty,
      );
      final dentro = Plan(OperacionesPlan.cambiarPadre(tareas, 'c', 'b'));
      expect(dentro['c']!.padre!.id, 'b');
      expect(dentro['c']!.tarea.dependencias, isEmpty);
      final fuera = Plan(OperacionesPlan.cambiarPadre(tareas, 'a1', null));
      expect(fuera['a1']!.padre, isNull);
      expect(fuera['a1']!.proyecto, 'p');
      // Una tarea no puede quedar dentro de sí misma.
      expect(OperacionesPlan.cambiarPadre(tareas, 'a', 'a1'), same(tareas));
      final orden = OperacionesPlan.reordenar(tareas, 'c', -5);
      expect(orden.map((t) => t.id), ['c', 'a', 'b']);
    });

    test('La siguiente repetición no nace vencida', () {
      var n = 0;
      final siguiente = OperacionesPlan.siguiente(
        tarea('a', de: 1, a: 2, repeticion: RepeticionTarea.semanal),
        () => 'n${n++}',
        dia(20),
      )!;
      expect(siguiente.vencimiento, dia(23));
      expect(siguiente.inicio, dia(22));
      expect(siguiente.id, 'n0');
      expect(OperacionesPlan.siguiente(tarea('x'), () => '', dia(1)), isNull);
    });

    test('Situación de los hitos', () {
      final plan = Plan(
        [tarea('a', de: 1, a: 12, hito: 'h')],
        hitos: [
          Hito(id: 'h', titulo: 'h', fecha: dia(10)),
          Hito(id: 'libre', titulo: 'libre', fecha: dia(20)),
        ],
      );
      expect(plan.situacion(plan.hitos.first, dia(5)), SituacionHito.enRiesgo);
      expect(plan.situacion(plan.hitos.first, dia(11)), SituacionHito.atrasado);
      expect(plan.situacion(plan.hitos.last, dia(5)), SituacionHito.enPlazo);
    });

    test('El filtro conserva lo que contiene a lo encontrado', () {
      final plan = Plan(
        [
          tarea('fase', hijas: [tarea('diseño'), tarea('otra')]),
          tarea('oculta', proyecto: 'viejo'),
        ],
        proyectos: const [
          Proyecto(id: 'viejo', nombre: 'Viejo', archivado: true),
        ],
      );
      expect(const FiltroPlan(texto: 'DISEÑO').visibles(plan, dia(1)), {
        'fase',
        'diseño',
      });
      expect(
        const FiltroPlan().visibles(plan, dia(1)),
        isNot(contains('oculta')),
      );
      expect(const FiltroPlan(proyecto: 'viejo').visibles(plan, dia(1)), {
        'oculta',
      });
    });
  });

  group('Datos', () {
    test('Se guardan, y los valores dañados no impiden abrir', () {
      final completa = Tarea(
        id: 'a',
        titulo: 'A',
        inicio: dia(1),
        vencimiento: dia(3),
        estado: EstadoTarea.enRevision,
        prioridad: PrioridadTarea.alta,
        etiquetas: const ['x'],
        responsable: 'Ana',
        estimacion: 2.5,
        dependencias: const ['b'],
        notas: const ['n'],
        repeticion: RepeticionTarea.mensual,
        inicioBase: dia(1),
        finBase: dia(2),
      );
      final boveda = Boveda.desdeJson(
        jsonDecode(
          jsonEncode(
            Boveda(
              notas: const [],
              tareas: [completa],
              proyectos: const [Proyecto(id: 'p', nombre: 'P', color: 3)],
              hitos: [Hito(id: 'h', titulo: 'H', fecha: dia(9))],
            ).aJson(),
          ),
        ) as Map<String, dynamic>,
      );
      expect(boveda.tareas.single.aJson(), completa.aJson());
      expect(boveda.proyectos.single.color, 3);
      expect(boveda.hitos.single.fecha, dia(9));
      final rara = Tarea.desdeJson({
        'id': 'r',
        'titulo': 'R',
        'estado': 'inventado',
        'avance': double.nan,
        'estimacion': -3,
        'etiquetas': 'no',
        'inicio': 'ayer',
      });
      expect(rara.estadoActual, EstadoTarea.pendiente);
      expect(rara.avance, 0);
      expect(rara.estimacion, 0);
      final ajustes = AjustesPlanificacion.desde(const {
        'plan_vista': 4,
        'plan_arrastrar': 'sí',
      });
      expect(ajustes.vista, VistaPlan.lista);
      expect(ajustes.arrastrarDependientes, isTrue);
    });

    test('Proyectos e hitos siguen a su espacio', () async {
      final c = ControladorBoveda(RepositorioMemoria());
      await c.inicializar();
      addTearDown(c.dispose);
      expect(c.crearEspacio('Otro'), isNull);
      final id = c.espacios.last.id;
      c.cambiarEspacio(id);
      c.guardarProyecto(const Proyecto(id: 'p', nombre: 'P'));
      c.guardarHito(Hito(id: 'h', titulo: 'H', fecha: dia(1), proyecto: 'p'));
      c.guardarTarea(tarea('a', proyecto: 'p', hito: 'h'));
      c.cambiarEspacio('');
      expect(c.proyectos, isEmpty);
      c.eliminarEspacio(id, conservar: true);
      expect(c.proyectos.single.id, 'p');
      expect(c.hitos.single.id, 'h');
      c.eliminarProyecto('p', conservar: true);
      expect(c.tareas.single.proyecto, '');
      c.eliminarHito('h');
      expect(c.tareas.single.hito, '');
    });

    test('Completar crea la repetición solo con el plugin activo', () async {
      final c = ControladorBoveda(RepositorioMemoria(), reloj: () => dia(5));
      await c.inicializar();
      addTearDown(c.dispose);
      c.guardarTarea(tarea('a', a: 5, repeticion: RepeticionTarea.diaria));
      c.completarTarea('a', true);
      expect(c.tareas, hasLength(1));
      c.completarTarea('a', false);
      c.configurar('plugin_planificacion', true);
      c.completarTarea('a', true);
      expect(c.tareas, hasLength(2));
      expect(c.tareas.last.vencimiento, dia(6));
      expect(c.tareas.first.completadaEl, dia(5));
    });
  });

  group('Exportación', () {
    test('CSV escapa y neutraliza fórmulas', () {
      final plan = Plan([
        Tarea(id: 'a', titulo: '=1+1', responsable: 'Ana, "la jefa"'),
      ]);
      final csv = ExportacionPlan.csv(plan, plan.nodos, (clave) => clave);
      expect(csv, contains("\r\n'=1+1,"));
      expect(csv, contains('"Ana, ""la jefa"""'));
    });

    test('Markdown anida y no deja pasar formato', () {
      final plan = Plan([
        tarea('*x*', de: 1, a: 2, hijas: [tarea('y', hecha: true), tarea('z')]),
      ]);
      final texto = ExportacionPlan.markdown(plan, {
        '*x*',
        'y',
        'z',
      }, (clave) => clave);
      expect(texto, contains(r'- [ ] \*x\* (2026-12-01 → 2026-12-02 · 50 %)'));
      expect(texto, contains('  - [x] y'));
    });

    test('Un proyecto tipo conserva estructura y cambia fechas e ids', () {
      final plan = Plan(
        [
          tarea('a', de: 5, a: 6, proyecto: 'p', hito: 'h'),
          tarea('b', de: 7, a: 8, tras: ['a'], proyecto: 'p'),
        ],
        hitos: [Hito(id: 'h', titulo: 'Entrega', fecha: dia(9), proyecto: 'p')],
        proyectos: const [Proyecto(id: 'p', nombre: 'Lanzar')],
      );
      final xml = ProyectoTipo.aXml(plan.proyectos.single, plan);
      var n = 0;
      final tipo = ProyectoTipo.leer(xml, DateTime(2027, 2), () => 'n${n++}');
      expect(tipo.proyecto.nombre, 'Lanzar');
      expect(tipo.tareas.first.inicio, DateTime(2027, 2));
      expect(tipo.tareas.last.dependencias, [tipo.tareas.first.id]);
      expect(tipo.tareas.first.hito, tipo.hitos.single.id);
      expect(tipo.hitos.single.fecha, DateTime(2027, 2, 5));
      expect(
        () => ProyectoTipo.leer('<otro/>', dia(1), () => ''),
        throwsFormatException,
      );
    });
  });

  group('Interfaz', () {
    Future<ControladorBoveda> preparar(
      WidgetTester p, {
      Size tamano = const Size(1440, 900),
      bool oscuro = false,
    }) async {
      p.view.devicePixelRatio = 1;
      p.view.physicalSize = tamano;
      addTearDown(p.view.reset);
      GestorIdiomas.instancia.actual = 'es';
      final c = ControladorBoveda(RepositorioMemoria(), reloj: () => dia(5));
      await c.inicializar();
      addTearDown(c.dispose);
      c.configurar('plugin_planificacion', true);
      c.guardarProyecto(const Proyecto(id: 'p', nombre: 'Web nueva'));
      c.guardarHito(
        Hito(id: 'h', titulo: 'Entrega', fecha: dia(18), proyecto: 'p'),
      );
      c.guardarTarea(
        tarea(
          'Fase',
          proyecto: 'p',
          hito: 'h',
          hijas: [
            tarea('Diseño', de: 3, a: 6),
            tarea('Montaje', de: 7, a: 10, tras: ['Diseño']),
          ],
        ),
      );
      c.guardarTarea(tarea('Suelta'));
      await p.pumpWidget(
        ListenableBuilder(
          listenable: c,
          builder: (_, _) => MaterialApp(
            theme: TemaAplicacion.build(
              oscuro ? Brightness.dark : Brightness.light,
            ),
            home: Scaffold(
              body: PanelPlanificacion(
                controlador: c,
                alAbrirNota: (_) {},
                alAbrirAjustes: () {},
                ahora: dia(5),
              ),
            ),
          ),
        ),
      );
      await p.pumpAndSettle();
      return c;
    }

    Future<void> vista(WidgetTester p, VistaPlan v) async {
      final pestana = find.byKey(Key('vista-${v.name}'));
      await p.ensureVisible(pestana);
      await p.pumpAndSettle();
      await p.tap(pestana);
      await p.pumpAndSettle();
    }

    for (final tamano in const [
      Size(1440, 900),
      Size(900, 600),
      Size(390, 800),
      Size(360, 420),
    ]) {
      for (final idioma in ['es', 'de']) {
        testWidgets('Todas las vistas caben en $tamano ($idioma)', (p) async {
          await preparar(p, tamano: tamano);
          GestorIdiomas.instancia.actual = idioma;
          for (final v in VistaPlan.values) {
            await vista(p, v);
            expect(p.takeException(), isNull, reason: v.name);
          }
          await vista(p, VistaPlan.gantt);
          for (final escala in EscalaPlan.values) {
            await p.pumpAndSettle();
            expect(p.takeException(), isNull, reason: escala.name);
          }
          GestorIdiomas.instancia.actual = 'es';
        });
      }
    }

    testWidgets('Añade, edita y filtra en la lista', (p) async {
      final c = await preparar(p);
      await p.enterText(find.byKey(const Key('tarea-rapida')), 'Rápida');
      await p.testTextInput.receiveAction(TextInputAction.done);
      await p.pumpAndSettle();
      expect(c.tareas.last.titulo, 'Rápida');
      await p.tap(find.text('Rápida'));
      await p.pumpAndSettle();
      await p.enterText(find.byKey(const Key('titulo-tarea')), 'Cambiada');
      await p.tap(find.byKey(const Key('campo-estado')));
      await p.pumpAndSettle();
      await p.tap(find.text('En curso').last);
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('guardar-plan')));
      await p.pumpAndSettle();
      expect(c.tareas.last.titulo, 'Cambiada');
      expect(c.tareas.last.estadoActual, EstadoTarea.enCurso);
      await p.enterText(find.byKey(const Key('buscar-tarea')), 'mont');
      await p.pumpAndSettle();
      expect(find.text('Montaje'), findsOneWidget);
      expect(find.text('Fase'), findsOneWidget);
      expect(find.text('Cambiada'), findsNothing);
      expect(p.takeException(), isNull);
    });

    testWidgets('El tablero cambia el estado al arrastrar', (p) async {
      final c = await preparar(p);
      await vista(p, VistaPlan.tablero);
      final gesto = await p.startGesture(
        p.getCenter(find.text('Suelta')),
        kind: PointerDeviceKind.mouse,
      );
      await p.pump();
      await gesto.moveBy(const Offset(20, 0));
      await p.pump();
      await gesto.moveTo(
        p.getCenter(find.byKey(const ValueKey('columna-enRevision'))),
      );
      await p.pump();
      await gesto.up();
      await p.pumpAndSettle();
      expect(c.tareas.last.estadoActual, EstadoTarea.enRevision);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    testWidgets('El Gantt mueve, arrastra lo dependiente y deshace', (p) async {
      final c = await preparar(p);
      await vista(p, VistaPlan.gantt);
      Future<void> arrastrar(String clave, double dx) async {
        final gesto = await p.startGesture(
          p.getCenter(find.byKey(ValueKey(clave))),
          kind: PointerDeviceKind.mouse,
        );
        await p.pump();
        await gesto.moveBy(Offset(dx.sign * 20, 0));
        await p.pump();
        await gesto.moveBy(Offset(dx, 0));
        await p.pump();
        await gesto.up();
        await p.pumpAndSettle();
      }

      final px = EscalaPlan.semana.pixelesDia;
      await arrastrar('arrastre-mover-Diseño', px * 3);
      var plan = Plan(c.tareas);
      expect(plan['Diseño']!.periodo, isNot(Periodo(dia(3), dia(6))));
      expect(plan['Diseño']!.periodo!.dias, 4);
      expect(
        plan['Montaje']!.periodo!.inicio,
        Dias.sumar(plan['Diseño']!.periodo!.fin, 1),
      );
      await p.tap(find.text('Deshacer'));
      await p.pumpAndSettle();
      plan = Plan(c.tareas);
      expect(plan['Diseño']!.periodo, Periodo(dia(3), dia(6)));
      expect(plan['Montaje']!.periodo, Periodo(dia(7), dia(10)));

      await arrastrar('arrastre-fin-Montaje', px * 2);
      plan = Plan(c.tareas);
      expect(plan['Montaje']!.periodo!.inicio, dia(7));
      expect(plan['Montaje']!.periodo!.fin.isAfter(dia(10)), isTrue);
      expect(p.takeException(), isNull);
    });

    testWidgets('Crea proyecto, hito y exporta a CSV', (p) async {
      final anterior = FilePickerPlatform.instance;
      final selector = SelectorArchivosMemoria();
      FilePickerPlatform.instance = selector;
      addTearDown(() => FilePickerPlatform.instance = anterior);
      final c = await preparar(p);
      await p.tap(find.byKey(const Key('nuevo-plan')));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('menu-nuevo-proyecto')));
      await p.pumpAndSettle();
      await p.enterText(find.byKey(const Key('nombre-proyecto')), 'Reforma');
      await p.tap(find.byKey(const Key('guardar-plan')));
      await p.pumpAndSettle();
      expect(c.proyectos.last.nombre, 'Reforma');
      // Con el proyecto elegido, lo nuevo le pertenece.
      await p.enterText(find.byKey(const Key('tarea-rapida')), 'Pintar');
      await p.testTextInput.receiveAction(TextInputAction.done);
      await p.pumpAndSettle();
      expect(c.tareas.last.proyecto, c.proyectos.last.id);
      expect(find.text('Suelta'), findsNothing);
      await p.tap(find.byKey(const Key('nuevo-plan')));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('menu-nuevo-hito')));
      await p.pumpAndSettle();
      await p.enterText(find.byKey(const Key('titulo-hito')), 'Fin de obra');
      await p.tap(find.byKey(const Key('guardar-plan')));
      await p.pumpAndSettle();
      expect(c.hitos.last.proyecto, c.proyectos.last.id);
      await p.tap(find.byKey(const Key('mas-plan')));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('exportar-csv')));
      await p.pumpAndSettle();
      final csv = utf8.decode(selector.archivos.single.bytes);
      expect(csv, contains('Pintar'));
      expect(csv, isNot(contains('Suelta')));
      expect(p.takeException(), isNull);
    });

    testWidgets('Activarlo y desactivarlo conserva las tareas', (p) async {
      p.view.devicePixelRatio = 1;
      p.view.physicalSize = const Size(1280, 760);
      addTearDown(p.view.reset);
      final c = ControladorBoveda(RepositorioMemoria());
      await c.inicializar();
      addTearDown(c.dispose);
      await p.pumpWidget(AplicacionNotekat(controller: c));
      c.guardarTarea(
        Tarea(id: 'a', titulo: 'Con todo', inicio: dia(1), responsable: 'Ana'),
      );
      await p.pumpAndSettle();
      await p.tap(find.byTooltip('Tareas'));
      await p.pumpAndSettle();
      expect(find.byKey(const Key('vista-gantt')), findsNothing);
      c.configurar('plugin_planificacion', true);
      await p.pumpAndSettle();
      expect(find.byKey(const Key('vista-gantt')), findsOneWidget);
      expect(find.text('Con todo'), findsOneWidget);
      c.configurar('plugin_planificacion', false);
      await p.pumpAndSettle();
      await p.tap(find.byType(Checkbox));
      await p.pumpAndSettle();
      expect(c.tareas.single.completada, isTrue);
      expect(c.tareas.single.responsable, 'Ana');
      expect(p.takeException(), isNull);
    });
  });
}
