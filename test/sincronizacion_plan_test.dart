import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/proyecto.dart';
import 'package:notekat/dominio/tarea.dart';
import 'package:notekat/plugins/planificacion/operaciones_plan.dart';
import 'package:notekat/plugins/planificacion/plan.dart';
import 'package:notekat/sincronizacion/plan_compartido.dart';
import 'package:notekat/sincronizacion/servicio_sincronizacion.dart';
import 'package:notekat/sincronizacion/transporte.dart';

import 'soporte/repositorio_memoria.dart';

/// Documento compartido en memoria, con comprobación de versión.
class _Nube {
  String? contenido;
  int version = 0;
  int escrituras = 0;
  void Function()? alEscribir;
}

class _Transporte implements TransporteSincronizacion {
  _Transporte(this.nube);
  final _Nube nube;
  @override
  Future<DocumentoRemoto> leer() async => DocumentoRemoto(
    nube.contenido,
    nube.contenido == null ? null : '${nube.version}',
  );
  @override
  Future<String?> version() async => '${nube.version}';
  @override
  Future<String?> escribir(String contenido, String? version) async {
    nube.alEscribir?.call();
    nube
      ..contenido = contenido
      ..version += 1
      ..escrituras += 1;
    return '${nube.version}';
  }

  @override
  void cerrar() {}
}

Tarea t(String id, {List<Tarea> hijas = const [], String proyecto = ''}) =>
    Tarea(id: id, titulo: id, subtareas: hijas, proyecto: proyecto);

void main() {
  late _Nube nube;
  late DateTime ahora;
  late ServicioSincronizacion servicio;

  setUp(() {
    nube = _Nube();
    ahora = DateTime.utc(2026, 12, 1);
    servicio = ServicioSincronizacion();
  });

  Future<ControladorBoveda> equipo([Boveda? boveda]) async {
    final c = ControladorBoveda(
      RepositorioMemoria()..guardada = boveda ?? const Boveda(notas: []),
      reloj: () => ahora = ahora.add(const Duration(seconds: 1)),
    );
    await c.inicializar();
    addTearDown(() async {
      await c.guardarPendientes();
      c.dispose();
    });
    return c;
  }

  Future<int> sinc(ControladorBoveda c) =>
      servicio.sincronizar(c, _Transporte(nube), 'prueba');

  /// Hasta que ninguno tenga nada que enviar.
  Future<void> todos(List<ControladorBoveda> equipos) async {
    for (var i = 0; i < 2; i++) {
      for (final c in equipos) {
        await sinc(c);
      }
    }
  }

  String huella(ControladorBoveda c) => PlanCompartido.de(c.instantanea).huella;

  void iguales(List<ControladorBoveda> equipos) {
    for (final c in equipos) {
      expect(huella(c), huella(equipos.first));
    }
  }

  test('Se comparten tareas, proyectos, hitos, orden y anidación', () async {
    final a = await equipo();
    final b = await equipo();
    a.guardarProyecto(const Proyecto(id: 'p', nombre: 'P'));
    a.guardarHito(
      Hito(id: 'h', titulo: 'H', fecha: DateTime(2026, 12, 9), proyecto: 'p'),
    );
    a.guardarTarea(t('1', hijas: [t('1a'), t('1b')], proyecto: 'p'));
    a.guardarTarea(t('2'));
    b.guardarTarea(t('propia'));
    await todos([a, b]);
    iguales([a, b]);
    expect(b.proyectos.single.nombre, 'P');
    expect(b.hitos.single.proyecto, 'p');
    expect(Plan(b.tareas)['1b']!.padre!.id, '1');
    expect(a.tareas.map((x) => x.id), containsAll(['1', '2', 'propia']));

    final escrituras = nube.escrituras;
    await todos([a, b]);
    expect(nube.escrituras, escrituras, reason: 'sin cambios no se reenvía');

    a.cambiarTareas((l) => OperacionesPlan.reordenar(l, '2', -9));
    b.guardarTarea(t('nueva'));
    await todos([a, b]);
    iguales([a, b]);
    expect(
      b.tareas.map((x) => x.id).toList().indexOf('2'),
      lessThan(b.tareas.map((x) => x.id).toList().indexOf('1')),
    );
  });

  test('Cambios en campos distintos de la misma tarea se suman', () async {
    final a = await equipo();
    final b = await equipo();
    a.guardarTarea(
      const Tarea(id: 'x', titulo: 'X', etiquetas: ['uno', 'dos']),
    );
    await todos([a, b]);
    a.completarTarea('x', true);
    a.guardarTarea(a.tareas.single.copiar(etiquetas: ['uno', 'tres']));
    b.programarTarea('x', DateTime(2026, 12, 24));
    b.guardarTarea(b.tareas.single.copiar(etiquetas: ['uno', 'dos', 'cuatro']));
    await todos([a, b]);
    iguales([a, b]);
    final x = a.tareas.single;
    expect(x.completada, isTrue);
    expect(x.vencimiento, DateTime(2026, 12, 24));
    expect(x.etiquetas, unorderedEquals(['uno', 'tres', 'cuatro']));
  });

  test(
    'Dos textos distintos se conservan; en lo demás manda lo último',
    () async {
      final a = await equipo();
      final b = await equipo();
      a.guardarTarea(t('x'));
      await todos([a, b]);
      a.editarTarea('x', 'Título de A');
      b.editarTarea('x', 'Título de B');
      await sinc(a);
      expect(await sinc(b), 1);
      await todos([a, b]);
      iguales([a, b]);
      final titulos = a.tareas.map((x) => x.titulo).join('|');
      expect(titulos, contains('Título de A'));
      expect(titulos, contains('Título de B'));
      expect(a.tareas, hasLength(2));

      a.guardarTarea(a.tareas.first.copiar(prioridad: PrioridadTarea.alta));
      b.guardarTarea(b.tareas.first.copiar(prioridad: PrioridadTarea.baja));
      await todos([a, b]);
      iguales([a, b]);
      expect(a.tareas.first.prioridad, PrioridadTarea.baja);
      expect(a.tareas, hasLength(2));
    },
  );

  test('Lo borrado no vuelve, salvo que otro lo estuviera cambiando', () async {
    final a = await equipo();
    final b = await equipo();
    a.guardarTarea(t('x', hijas: [t('hija')]));
    a.guardarTarea(t('y'));
    await todos([a, b]);
    a.eliminarTarea('y');
    a.eliminarTarea('x');
    b.editarTarea('hija', 'Cambiada');
    await todos([a, b]);
    iguales([a, b]);
    expect(a.tareas.single.titulo, 'Cambiada');
    expect(a.tareas.single.subtareas, isEmpty);
    // Un tercero que aún las tenía tampoco las devuelve.
    final c = await equipo(Boveda(notas: const [], tareas: [t('y')]));
    await todos([c, a, b]);
    iguales([a, b, c]);
    expect(a.tareas.map((x) => x.id), isNot(contains('y')));
  });

  test('Una versión anterior que reescribe sin tareas no las borra', () async {
    final a = await equipo();
    final b = await equipo();
    a.guardarTarea(t('de-a'));
    await sinc(a);
    await sinc(b);
    b.guardarTarea(t('de-b'));
    await sinc(b);
    // Notekat 0.4.0 solo conoce las notas.
    final documento = jsonDecode(nube.contenido!) as Map<String, dynamic>;
    nube
      ..contenido = jsonEncode(documento..remove('plan'))
      ..version += 1;
    await sinc(a);
    await todos([a, b]);
    iguales([a, b]);
    expect(a.tareas.map((x) => x.id), unorderedEquals(['de-a', 'de-b']));
  });

  test(
    'Una bóveda abierta con una versión anterior no pierde campos',
    () async {
      final a = await equipo();
      final b = await equipo();
      a.guardarTarea(
        const Tarea(id: 'x', titulo: 'X', responsable: 'Ana', estimacion: 2),
      );
      await todos([a, b]);
      final guardada = (a.repositorio as RepositorioMemoria).guardada!;
      final antigua = await equipo(
        Boveda(
          notas: const [],
          tareas: const [Tarea(id: 'x', titulo: 'X corregida')],
          preferencias: guardada.preferencias,
        ),
      );
      await todos([antigua, b]);
      expect(b.tareas.single.titulo, 'X corregida');
      expect(b.tareas.single.responsable, 'Ana');
    },
  );

  test('Lo que juntos no encaja se repara igual en todas partes', () async {
    final a = await equipo();
    final b = await equipo();
    for (final id in ['x', 'y', 'z']) {
      a.guardarTarea(t(id));
    }
    a.guardarProyecto(const Proyecto(id: 'p', nombre: 'P'));
    await todos([a, b]);
    // Cada uno mete una dentro de la otra y crea media dependencia circular.
    a.cambiarTareas((l) => OperacionesPlan.cambiarPadre(l, 'x', 'y'));
    b.cambiarTareas((l) => OperacionesPlan.cambiarPadre(l, 'y', 'x'));
    await todos([a, b]);
    iguales([a, b]);
    expect(Plan(a.tareas).nodos, hasLength(3));
    final libre = a.tareas.firstWhere((x) => x.id == 'z');
    final otra = a.tareas.firstWhere((x) => x.id != 'z');
    a.guardarTarea(libre.copiar(dependencias: [otra.id]));
    b.guardarTarea(
      b.tareas.firstWhere((x) => x.id == otra.id).copiar(dependencias: ['z']),
    );
    await todos([a, b]);
    iguales([a, b]);
    expect(OperacionesPlan.hayCiclos(Plan(a.tareas)), isFalse);
    // Un proyecto borrado mientras otro le añadía una tarea.
    a.eliminarProyecto('p', conservar: true);
    b.guardarTarea(t('tarde', proyecto: 'p'));
    await todos([a, b]);
    iguales([a, b]);
    expect(a.tareas.firstWhere((x) => x.id == 'tarde').proyecto, '');
  });

  test('Los espacios eliminados no esconden ni resucitan tareas', () async {
    final a = await equipo();
    final b = await equipo();
    a.crearEspacio('Obra');
    final id = a.espacios.last.id;
    await todos([a, b]);
    b.cambiarEspacio(id);
    b.guardarTarea(t('en-obra'));
    a.eliminarEspacio(id, conservar: false);
    await todos([a, b]);
    iguales([a, b]);
    expect(a.espacios, hasLength(1));
    expect(a.tareas.single.id, 'en-obra');
  });

  test('Lo que se cambia durante el envío no se pierde', () async {
    final a = await equipo();
    final b = await equipo();
    a.guardarTarea(t('x'));
    nube.alEscribir = () {
      nube.alEscribir = null;
      a
        ..guardarTarea(t('mientras'))
        ..completarTarea('x', true);
    };
    await sinc(a);
    expect(a.tareas.map((x) => x.id), contains('mientras'));
    await todos([a, b]);
    iguales([a, b]);
    expect(b.tareas.firstWhere((x) => x.id == 'x').completada, isTrue);
  });

  test('Un documento dañado se rechaza sin tocar las tareas', () async {
    final a = await equipo();
    a.guardarTarea(t('x'));
    await sinc(a);
    for (final plan in [
      {
        'registros': {
          't:z': {'id': 'otra', 'titulo': 'Z'},
        },
      },
      {
        'registros': {
          't:z': {'id': 'z'},
        },
      },
    ]) {
      final documento = jsonDecode(nube.contenido!) as Map<String, dynamic>;
      nube.contenido = jsonEncode({...documento, 'plan': plan});
      nube.version++;
      await expectLater(sinc(a), throwsA(anything));
      expect(a.tareas.single.id, 'x');
    }
  });

  test('Tres equipos con cambios al azar acaban iguales', () async {
    for (var semilla = 0; semilla < 25; semilla++) {
      nube = _Nube();
      final azar = Random(semilla);
      final equipos = [await equipo(), await equipo(), await equipo()];
      var n = 0;
      for (var paso = 0; paso < 60; paso++) {
        final c = equipos[azar.nextInt(3)];
        final nodos = Plan(c.tareas).nodos;
        String? alguna() =>
            nodos.isEmpty ? null : nodos[azar.nextInt(nodos.length)].id;
        final id = alguna();
        switch (azar.nextInt(9)) {
          case 0 || 1:
            c.guardarTarea(
              t('s$semilla-${n++}'),
              padre: azar.nextBool() ? id : null,
            );
          case 2 when id != null:
            c.eliminarTarea(id);
          case 3 when id != null:
            c.completarTarea(id, azar.nextBool());
          case 4 when id != null:
            c.cambiarTareas(
              (l) => OperacionesPlan.cambiarPadre(l, id, alguna()),
            );
          case 5 when id != null:
            c.cambiarTareas(
              (l) => OperacionesPlan.reordenar(l, id, azar.nextInt(5) - 2),
            );
          case 6 when id != null:
            final otra = alguna()!;
            if (Plan(c.tareas).admiteDependencia(id, otra)) {
              c.cambiarTareas(
                (l) => OperacionesPlan.transformar(
                  l,
                  id,
                  (x) => x.copiar(dependencias: [otra]),
                ),
              );
            }
          case 7 when id != null:
            c.editarTarea(id, 'Título ${azar.nextInt(99)}');
          default:
            await sinc(c);
        }
      }
      for (var i = 0; i < 3; i++) {
        await todos(equipos);
      }
      iguales(equipos);
      final escrituras = nube.escrituras;
      await todos(equipos);
      expect(nube.escrituras, escrituras, reason: 'semilla $semilla');
      expect(OperacionesPlan.hayCiclos(Plan(equipos.first.tareas)), isFalse);
      final ids = Plan(equipos.first.tareas).nodos.map((x) => x.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
    }
  });
}
