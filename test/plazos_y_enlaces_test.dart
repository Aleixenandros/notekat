// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/avisos/servicio_avisos.dart';
import 'package:notekat/dominio/enlace_notekat.dart';
import 'package:notekat/dominio/plazo_tarea.dart';
import 'package:notekat/dominio/tarea.dart';
import 'package:notekat/entrada/widget_inicio.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/modulos/panel_tareas.dart';
import 'package:notekat/interfaz/modulos/planificacion/panel_planificacion.dart';
import 'package:notekat/interfaz/modulos/planificacion/vista_lista.dart';
import 'package:notekat/plugins/planificacion/operaciones_plan.dart';

import 'soporte/canal_avisos_memoria.dart';
import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(GestorIdiomas.instancia.cargar);
  setUp(() => GestorIdiomas.instancia.actual = 'es');

  /// Un día contado desde hoy.
  DateTime dia(int mas) {
    final hoy = DateTime.now();
    return DateTime(hoy.year, hoy.month, hoy.day + mas);
  }

  test('Cada tarea tiene su plazo, mirada desde hoy', () {
    final hoy = DateTime(2026, 12, 31, 23, 50);
    PlazoTarea plazo({DateTime? de, DateTime? a, bool hecha = false}) =>
        PlazoTarea.de(hoy: hoy, inicio: de, fin: a, completada: hecha);
    expect(plazo(), PlazoTarea.sinFecha);
    expect(plazo(a: DateTime(2026, 12, 30)), PlazoTarea.atrasada);
    expect(plazo(a: DateTime(2026, 12, 31)), PlazoTarea.hoy);
    expect(plazo(a: DateTime(2027)), PlazoTarea.manana);
    expect(plazo(a: DateTime(2027, 1, 2)), PlazoTarea.masTarde);
    // Lo que dura varios días es de hoy mientras dura.
    expect(
      plazo(de: DateTime(2026, 12, 20), a: DateTime(2027, 1, 9)),
      PlazoTarea.hoy,
    );
    expect(plazo(de: DateTime(2027)), PlazoTarea.manana);
    expect(plazo(a: DateTime(2026, 12, 1), hecha: true), PlazoTarea.completada);
  });

  group('El recordatorio de una tarea', () {
    final recordatorio = DateTime(2026, 12, 2, 18, 30);
    final tarea = Tarea(
      id: 'a',
      titulo: 'Regar',
      vencimiento: DateTime(2026, 12, 2),
      recordatorio: recordatorio,
      repeticion: RepeticionTarea.semanal,
    );

    test('se guarda solo si lo tiene y se puede quitar', () {
      expect(Tarea.desdeJson(tarea.aJson()).recordatorio, recordatorio);
      final sin = tarea.copiar(quitarRecordatorio: true);
      expect(sin.recordatorio, isNull);
      expect(sin.aJson().containsKey('recordatorio'), isFalse);
      expect(tarea.copiar(titulo: 'Otra').recordatorio, recordatorio);
      expect(
        Tarea.desdeJson({...tarea.aJson(), 'recordatorio': 7}).recordatorio,
        isNull,
      );
    });

    test('pasa a la siguiente repetición, a la misma hora', () {
      final siguiente = OperacionesPlan.siguiente(
        tarea,
        () => 'b',
        DateTime(2026, 12, 2),
      )!;
      expect(siguiente.vencimiento, DateTime(2026, 12, 9));
      expect(siguiente.recordatorio, DateTime(2026, 12, 9, 18, 30));
    });
  });

  test('Los enlaces a una nota, una tarea o un evento llevan su id', () {
    for (final (enlace, peticion) in [
      ('notekat://nota?id=a%3Ab', PeticionEnlace.nota),
      ('notekat://tarea?id=a%3Ab', PeticionEnlace.tarea),
      ('notekat:evento?id=a%3Ab', PeticionEnlace.evento),
    ]) {
      final leido = EnlaceNotekat.leer(enlace)!;
      expect(leido.peticion, peticion);
      expect(leido.id, 'a:b');
    }
    expect(EnlaceNotekat.leer('notekat://tarea')!.id, isEmpty);
  });

  test(
    'El widget lleva lo próximo y las notas, con enlaces que se leen',
    () async {
      final c = ControladorBoveda(RepositorioMemoria());
      await c.inicializar();
      final avisos = ServicioAvisos(c, CanalAvisosMemoria());
      addTearDown(() {
        avisos.dispose();
        c.dispose();
      });
      for (final nota in [...c.notas]) {
        c.enviarPapelera(nota.id);
      }
      final compra = c.crearNota(titulo: 'Compra');
      final modelo = c.crearNota(titulo: 'Modelo');
      c.marcarPlantilla(modelo.id, true);
      c.anadirTarea('Pasada');
      c.recordarTarea(c.tareas.last.id, dia(-1));
      c.anadirTarea('Llamar');
      c.recordarTarea(c.tareas.last.id, dia(1));

      final contenido = WidgetInicio(c, avisos: avisos).contenido;
      final recordatorios = contenido['recordatorios']! as List<Object?>;
      final aviso = recordatorios.single! as Map<String, Object?>;
      expect(aviso['titulo'], 'Llamar');
      expect(aviso['cuando'], dia(1).millisecondsSinceEpoch);
      final enlace = EnlaceNotekat.leer('${aviso['enlace']}')!;
      expect(enlace.peticion, PeticionEnlace.tarea);
      expect(enlace.id, c.tareas.last.id);
      final notas = contenido['notas']! as List<Object?>;
      final nota = notas.single! as Map<String, Object?>;
      expect(nota['titulo'], 'Compra');
      expect(EnlaceNotekat.leer('${nota['enlace']}')!.id, compra.id);
    },
  );

  testWidgets('La lista de tareas se agrupa por fecha', (p) async {
    final c = ControladorBoveda(RepositorioMemoria());
    await c.inicializar();
    addTearDown(c.dispose);
    void anadir(String titulo, [DateTime? vence, bool hecha = false]) =>
        c.guardarTarea(
          Tarea(
            id: titulo,
            titulo: titulo,
            vencimiento: vence,
            completada: hecha,
          ),
        );
    anadir('Sin día');
    // Sin vencimiento, cuenta cuándo avisa.
    anadir('Solo avisa');
    c.recordarTarea('Solo avisa', dia(7).add(const Duration(hours: 9)));
    anadir('Dentro de un mes', dia(30));
    anadir('Dentro de una semana', dia(7));
    anadir('La de mañana', dia(1));
    anadir('Ayer', dia(-1));
    anadir('Terminada', dia(-3), true);
    // Una subtarea de hoy trae a la que la contiene, que no tiene fecha.
    anadir('Viaje');
    c.anadirTarea('Billetes', padre: 'Viaje');
    final billetes = c.tareas.firstWhere((t) => t.id == 'Viaje').subtareas;
    c.programarTarea(billetes.single.id, dia(0));

    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(900, 2000);
    addTearDown(p.view.reset);
    await p.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: c,
            builder: (_, _) => PanelTareas(controlador: c),
          ),
        ),
      ),
    );
    await p.pumpAndSettle();
    expect(find.text('Hoy · 1'), findsNothing);
    await p.tap(find.byKey(const Key('agrupar-por-fecha')));
    await p.pumpAndSettle();
    const orden = [
      'Atrasadas · 1',
      'Ayer',
      'Hoy · 1',
      'Viaje',
      'Mañana · 1',
      'La de mañana',
      'Más tarde · 3',
      'Dentro de una semana',
      'Solo avisa',
      'Dentro de un mes',
      'Sin fecha · 1',
      'Sin día',
      'Completadas · 1',
      'Terminada',
    ];
    var altura = -1.0;
    for (final texto in orden) {
      final y = p.getTopLeft(find.text(texto)).dy;
      expect(y, greaterThan(altura), reason: texto);
      altura = y;
    }
  });

  testWidgets('La planificación también se agrupa por fecha', (p) async {
    final hoy = DateTime(2026, 12, 5);
    final c = ControladorBoveda(RepositorioMemoria(), reloj: () => hoy);
    await c.inicializar();
    addTearDown(c.dispose);
    c.configurar('plugin_planificacion', true);
    for (final (titulo, mas, prioridad) in [
      ('Luego', 9, PrioridadTarea.media),
      ('Normal', 0, PrioridadTarea.media),
      ('Urgente', 0, PrioridadTarea.alta),
      ('Vencida', -2, PrioridadTarea.media),
    ]) {
      c.guardarTarea(
        Tarea(
          id: titulo,
          titulo: titulo,
          vencimiento: DateTime(2026, 12, 5 + mas),
          prioridad: prioridad,
        ),
      );
    }
    c.guardarTarea(
      Tarea(
        id: 'Avisa',
        titulo: 'Avisa',
        recordatorio: DateTime(2026, 12, 6, 9),
      ),
    );
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(1440, 900);
    addTearDown(p.view.reset);
    await p.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PanelPlanificacion(
            controlador: c,
            alAbrirNota: (_) {},
            alAbrirAjustes: () {},
            ahora: hoy,
          ),
        ),
      ),
    );
    await p.pumpAndSettle();
    await p.tap(find.byKey(const Key('vista-lista')).first);
    await p.pumpAndSettle();
    await p.tap(find.byKey(const Key('agrupar-lista')));
    await p.pumpAndSettle();
    await p.tap(
      find.byWidgetPredicate(
        (w) => w is PopupMenuItem && w.value == AgrupacionLista.fecha,
      ),
    );
    await p.pumpAndSettle();
    final lista = find.byType(VistaLista);
    var altura = -1.0;
    for (final texto in [
      'Atrasadas',
      'Vencida',
      'Hoy',
      'Urgente',
      'Normal',
      'Mañana',
      'Avisa',
      'Más tarde',
      'Luego',
    ]) {
      final donde = find.descendant(
        of: lista,
        matching: find.textContaining(RegExp('^$texto\\b')),
      );
      final y = p.getTopLeft(donde.first).dy;
      expect(y, greaterThan(altura), reason: texto);
      altura = y;
    }
    expect(p.takeException(), isNull);
  });
}
