import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/datos/repositorio_boveda_nativo.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/sincronizacion/servicio_sincronizacion.dart';
import 'package:notekat/sincronizacion/transporte.dart';

import 'soporte/repositorio_memoria.dart';

import 'soporte/archivos_notas.dart';

class _Nube implements TransporteSincronizacion {
  String? contenido;
  int numero = 0;
  void Function()? alEscribir;
  @override
  Future<DocumentoRemoto> leer() async =>
      DocumentoRemoto(contenido, contenido == null ? null : '$numero');
  @override
  Future<String?> version() async => contenido == null ? null : '$numero';
  @override
  Future<String?> escribir(String contenido, String? versionAnterior) async {
    alEscribir?.call();
    alEscribir = null;
    this.contenido = contenido;
    return '${++numero}';
  }

  @override
  void cerrar() {}
}

Nota _nota(String id, {String espacio = ''}) => Nota(
  id: id,
  titulo: 'Nota $id',
  contenido: 'Contenido $id',
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026),
  espacio: espacio,
);

Future<ControladorBoveda> _abrir([Boveda? boveda]) async {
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

void main() {
  test('Cada espacio tiene sus notas, carpetas, tareas y títulos', () async {
    final c = await _abrir();
    c.crearNota(titulo: 'Igual', contenido: '#casa');
    c.anadirCarpeta('Común');
    c.anadirTarea('En casa');
    final primera = c.notaSeleccionada!.id;
    expect(c.crearEspacio('Trabajo'), isNull);
    final trabajo = c.espacioActivo;
    expect(c.notas, isEmpty);
    expect(c.carpetas, isEmpty);
    expect(c.etiquetas, isEmpty);
    expect(c.tareas, isEmpty);
    expect(c.notaSeleccionada, isNull);
    final segunda = c.crearNota(titulo: 'Igual');
    expect(segunda.titulo, 'Igual');
    c.crearNota(titulo: 'Enlaza', contenido: '[[Igual]]');
    c.anadirTarea('En la oficina');
    // Renombrar solo alcanza a los enlaces del mismo espacio.
    c.renombrarNota(segunda.id, 'Otra');
    expect(c.notaPorTitulo('Enlaza')!.contenido, '[[Otra]]');
    c.cambiarEspacio('');
    expect(c.notaSeleccionada!.id, primera);
    expect(c.notas.single.titulo, 'Igual');
    expect(c.tareas.single.titulo, 'En casa');
    // Abrir una nota de otro espacio lleva a él.
    c.seleccionarNota(segunda.id);
    expect(c.espacioActivo, trabajo);
    expect(c.crearEspacio('trabajo'), 'Ese espacio ya existe.');

    await c.guardarPendientes();
    final guardada = (c.repositorio as RepositorioMemoria).guardada!;
    expect(guardada.aJson()['version'], 3);
    final reabierta = await _abrir(guardada);
    expect(reabierta.espacioActivo, trabajo);
    expect(reabierta.notas, hasLength(2));
    expect(reabierta.tareas.single.titulo, 'En la oficina');
  });

  test(
    'Eliminar un espacio conserva el contenido o lo lleva a la papelera',
    () async {
      for (final conservar in [true, false]) {
        final c = await _abrir();
        c.crearNota(titulo: 'Igual');
        c.crearEspacio('Trabajo');
        c.anadirCarpeta('Clientes');
        c.crearNota(titulo: 'Igual', enCarpeta: 'Clientes');
        c.anadirTarea('Llamar');
        c.eliminarEspacio(c.espacioActivo, conservar: conservar);
        expect(c.espacios, hasLength(1));
        expect(c.espacioActivo, '');
        expect(c.todasLasNotas, hasLength(2));
        expect(c.notasActivas.map((n) => n.titulo), [
          'Igual',
          if (conservar) 'Igual (2)',
        ]);
        expect(c.carpetas, [if (conservar) 'Clientes']);
        expect(c.tareas, hasLength(conservar ? 1 : 0));
        await c.guardarPendientes();
        expect(
          (c.repositorio as RepositorioMemoria).guardada!.aJson()['version'],
          1,
        );
      }
    },
  );

  test('Mover notas a otro espacio', () async {
    final c = await _abrir();
    final nota = c.crearNota(titulo: 'Viajera');
    c.crearEspacio('Destino');
    final destino = c.espacioActivo;
    c.cambiarEspacio('');
    c.moverNotasAEspacio([nota.id], destino);
    expect(c.notas, isEmpty);
    expect(c.notaSeleccionada, isNull);
    c.cambiarEspacio(destino);
    expect(c.notas.single.titulo, 'Viajera');
  });

  test('Mover a otro espacio deja las notas en la carpeta elegida', () async {
    final c = await _abrir();
    final suelta = c.crearNota(titulo: 'Suelta');
    c.anadirCarpeta('Recetas');
    c.crearEspacio('Cocina');
    final cocina = c.espacioActivo;
    c.anadirCarpeta('Postres/Fríos');
    c.cambiarEspacio('');
    c.moverNotasAEspacio([suelta.id], cocina, carpeta: 'Postres/Fríos');
    expect(c.notaPorId(suelta.id)!.carpeta, 'Postres/Fríos');
    // Una carpeta que allí no existe no se inventa: va a la raíz.
    final otra = c.crearNota(titulo: 'Otra');
    c.moverNotasAEspacio([otra.id], cocina, carpeta: 'Inventada');
    expect(c.notaPorId(otra.id)!.carpeta, '');
    // Una carpeta entera, dentro de otra del destino.
    c.crearNota(titulo: 'Pan', enCarpeta: 'Recetas');
    expect(
      c.moverCarpetaAEspacio('Recetas', cocina, dentroDe: 'Postres'),
      isNull,
    );
    expect(c.carpetasDe(cocina), contains('Postres/Recetas'));
    expect(
      c.moverCarpetaAEspacio('Nada', cocina, dentroDe: 'Inventada'),
      isNotNull,
    );
  });

  test('Las notas que se mueven juntas siguen enlazadas', () async {
    final c = await _abrir();
    c.crearEspacio('Trabajo');
    final trabajo = c.espacioActivo;
    c.crearNota(titulo: 'Ideas', contenido: 'de aquí');
    c.cambiarEspacio('');
    final ideas = c.crearNota(titulo: 'Ideas', contenido: 'propias');
    final plan = c.crearNota(
      titulo: 'Plan',
      contenido: 'Ver [[Ideas]] y [[ideas|esto]]; `[[Ideas]]` es código.',
    );
    c.moverNotasAEspacio([ideas.id, plan.id], trabajo);
    expect(c.notaPorId(ideas.id)!.titulo, 'Ideas (2)');
    expect(
      c.notaPorId(plan.id)!.contenido,
      'Ver [[Ideas (2)]] y [[Ideas (2)|esto]]; `[[Ideas]]` es código.',
    );
  });

  test('Los títulos no admiten lo que rompe un enlace', () async {
    final c = await _abrir();
    final nota = c.crearNota(titulo: 'Acta [v2] a|b');
    expect(nota.titulo, 'Acta (v2) a-b');
    final antes = c.notaPorId(nota.id)!.modificadaEl;
    expect(c.renombrarNota(nota.id, nota.titulo), isNull);
    expect(c.notaPorId(nota.id)!.modificadaEl, antes);
  });

  test(
    'Mover una carpeta a otro espacio se lleva todo lo que contiene',
    () async {
      final c = await _abrir();
      c.anadirCarpeta('Trabajo/Clientes/Acme');
      c.anadirCarpeta('Trabajo/Clientes/Vacía');
      final acta = c.crearNota(titulo: 'Acta', enCarpeta: 'Trabajo/Clientes');
      final oferta = c.crearNota(
        titulo: 'Oferta',
        contenido: 'Texto de la oferta',
        enCarpeta: 'Trabajo/Clientes/Acme',
      );
      final borrada = c.crearNota(
        titulo: 'Descartada',
        enCarpeta: 'Trabajo/Clientes/Acme',
      );
      c.enviarPapelera(borrada.id);
      final ajena = c.crearNota(titulo: 'Ajena', enCarpeta: 'Trabajo');
      c.alternarCarpeta('Trabajo/Clientes');
      c.seleccionarNota(oferta.id);
      c.crearEspacio('Archivo');
      final destino = c.espacioActivo;
      // Allí ya hay una nota con ese título y una carpeta con otras mayúsculas.
      final previa = c.crearNota(titulo: 'Oferta', enCarpeta: 'clientes');
      c.cambiarEspacio('');
      expect(c.notaSeleccionada!.id, oferta.id);

      expect(c.moverCarpetaAEspacio('Trabajo/Clientes', destino), isNull);

      // Aquí queda la carpeta que la contenía, y nada abierto de lo que se fue.
      expect(c.carpetas, ['Trabajo']);
      expect(c.notasActivas.map((n) => n.id), [ajena.id]);
      expect(c.notasAbiertas.map((n) => n.id), isNot(contains(oferta.id)));
      expect(c.notaSeleccionada?.id, isNot(oferta.id));
      expect(c.carpetasPlegadas, isEmpty);
      // La que estaba en la papelera sigue en la de este espacio, sin carpeta
      // que la haga reaparecer.
      final enPapelera = c.notaPorId(borrada.id)!;
      expect(enPapelera.espacio, '');
      expect(enPapelera.eliminada, isTrue);
      expect(enPapelera.carpeta, 'Trabajo');

      c.cambiarEspacio(destino);
      // Cuelga de la raíz y se reúne con la que ya existía, con su nombre.
      expect(c.carpetas, ['clientes', 'clientes/Acme', 'clientes/Vacía']);
      expect(c.notaPorId(acta.id)!.carpeta, 'clientes');
      expect(c.notaPorId(oferta.id)!.carpeta, 'clientes/Acme');
      expect(c.notaPorId(oferta.id)!.contenido, 'Texto de la oferta');
      // Ninguna nota pisa a otra: la que llega cambia de título.
      expect(c.notaPorId(previa.id)!.titulo, 'Oferta');
      expect(c.notaPorId(oferta.id)!.titulo, 'Oferta (2)');
      await c.guardarPendientes();
      final guardada = (c.repositorio as RepositorioMemoria).guardada!;
      expect(guardada.carpetas, ['Trabajo']);
      expect(
        guardada.espacios.singleWhere((e) => e.id == destino).carpetas,
        containsAll(['clientes', 'clientes/Acme', 'clientes/Vacía']),
      );
    },
  );

  test('Mover una carpeta de espacio: filtro, destino y errores', () async {
    final c = await _abrir();
    c.anadirCarpeta('Recetas');
    final pan = c.crearNota(titulo: 'Pan', enCarpeta: 'Recetas');
    expect(c.moverCarpetaAEspacio('Recetas', ''), isNotNull);
    expect(c.moverCarpetaAEspacio('Recetas', 'no-existe'), isNotNull);
    c.crearEspacio('Cocina');
    final cocina = c.espacioActivo;
    c.cambiarEspacio('');
    expect(c.moverCarpetaAEspacio('Otra', cocina), isNotNull);
    expect(c.notaPorId(pan.id)!.espacio, '');

    // Con la carpeta como filtro, el listado no se queda vacío al irse.
    c.cambiarFiltro(FiltroNotas.todas, enCarpeta: 'Recetas');
    expect(c.moverCarpetaAEspacio('Recetas', cocina), isNull);
    expect(c.carpeta, isNull);
    expect(c.carpetas, isEmpty);
    expect(c.carpetasDe(cocina), ['Recetas']);
    expect(c.notaPorId(pan.id)!.espacio, cocina);
    // Y puede volver.
    c.cambiarEspacio(cocina);
    expect(c.moverCarpetaAEspacio('Recetas', ''), isNull);
    expect(c.carpetas, isEmpty);
    expect(c.carpetasDe(''), ['Recetas']);
    expect(c.notaPorId(pan.id)!.carpeta, 'Recetas');
  });

  test('Un espacio sin ficha se reconstruye y un id peligroso se rechaza', () {
    final json = Boveda(notas: [_nota('a', espacio: 'perdido')]).aJson();
    expect(
      Boveda.desdeJson(jsonDecode(jsonEncode(json))).espacios.single.id,
      'perdido',
    );
    json['notes'] = [_nota('a', espacio: '../x').aJson()];
    expect(
      () => Boveda.desdeJson(jsonDecode(jsonEncode(json))),
      throwsFormatException,
    );
  });

  test('Los espacios se sincronizan: alta, nombre y baja', () async {
    final nube = _Nube();
    final servicio = ServicioSincronizacion();
    final a = await _abrir();
    final b = await _abrir();
    Future<void> sinc(ControladorBoveda c) =>
        servicio.sincronizar(c, nube, 'nube');
    a.crearEspacio('Trabajo');
    final id = a.espacioActivo;
    a.anadirCarpeta('Clientes');
    final nota = a.crearNota(titulo: 'Acta', enCarpeta: 'Clientes');
    await sinc(a);
    await sinc(b);
    expect(b.espacios.last.nombre, 'Trabajo');
    expect(b.notas, isEmpty);
    b.cambiarEspacio(id);
    expect(b.carpetas, ['Clientes']);
    expect(b.notas.single.id, nota.id);
    b.anadirTarea('Local de B');
    b.renombrarEspacio(id, 'Oficina');
    a.renombrarEspacio('', 'Casa');
    await sinc(b);
    await sinc(a);
    await sinc(b);
    for (final c in [a, b]) {
      expect(c.espacios.map((e) => e.nombre), ['Casa', 'Oficina']);
    }
    a.eliminarEspacio(id, conservar: true);
    await sinc(a);
    await sinc(b);
    expect(b.espacios, hasLength(1));
    expect(b.espacioActivo, '');
    expect(b.notas.single.id, nota.id);
    expect(b.carpetas, ['Clientes']);
    expect(b.tareas.single.titulo, 'Local de B');
  });

  test(
    'Una carpeta movida de espacio llega igual al otro dispositivo',
    () async {
      final nube = _Nube();
      final servicio = ServicioSincronizacion();
      final a = await _abrir();
      final b = await _abrir();
      Future<void> sinc(ControladorBoveda c) =>
          servicio.sincronizar(c, nube, 'nube');
      a.anadirCarpeta('Recetas/Postres');
      final flan = a.crearNota(titulo: 'Flan', enCarpeta: 'Recetas/Postres');
      a.crearEspacio('Cocina');
      final cocina = a.espacioActivo;
      a.cambiarEspacio('');
      await sinc(a);
      await sinc(b);
      expect(b.carpetas, ['Recetas', 'Recetas/Postres']);

      expect(a.moverCarpetaAEspacio('Recetas', cocina), isNull);
      await sinc(a);
      await sinc(b);
      await sinc(a);
      for (final c in [a, b]) {
        expect(c.carpetasDe(''), isEmpty);
        expect(c.carpetasDe(cocina), ['Recetas', 'Recetas/Postres']);
        final nota = c.notaPorId(flan.id)!;
        expect((nota.espacio, nota.carpeta), (cocina, 'Recetas/Postres'));
      }
    },
  );

  group('Eliminar definitivamente', () {
    late _Nube nube;
    late ServicioSincronizacion servicio;
    late ControladorBoveda a;
    late ControladorBoveda b;
    Future<void> sinc(ControladorBoveda c) =>
        servicio.sincronizar(c, nube, 'nube');
    setUp(() async {
      nube = _Nube();
      servicio = ServicioSincronizacion();
      a = await _abrir(Boveda(notas: [_nota('x'), _nota('y')]));
      b = await _abrir();
      await sinc(a);
      await sinc(b);
      a.enviarPapelera('x');
      a.eliminarDefinitivamente(['x', 'y']);
    });

    test('solo alcanza a la papelera y se propaga', () async {
      expect(a.notaPorId('y'), isNotNull);
      expect(a.notaPorId('x'), isNull);
      await sinc(a);
      await sinc(b);
      await sinc(a);
      expect(a.notaPorId('x'), isNull);
      expect(b.notaPorId('x'), isNull);
      expect(b.notaPorId('y'), isNotNull);
    });

    test('una edición sin sincronizar en otro dispositivo prevalece', () async {
      b.actualizarContenido('x', 'Editada en B');
      await sinc(a);
      await sinc(b);
      await sinc(a);
      expect(a.notaPorId('x')!.contenido, 'Editada en B');
      expect(a.purgadas, isEmpty);
    });

    test('un destino vacío no elimina nada', () async {
      nube.contenido = null;
      await sinc(b);
      expect(b.todasLasNotas, hasLength(2));
    });

    test('también si ocurre mientras se envían los datos', () async {
      a.enviarPapelera('y');
      nube.alEscribir = () => a.eliminarDefinitivamente(['y']);
      await sinc(a);
      expect(a.notaPorId('y'), isNull);
      await sinc(a);
      await sinc(b);
      expect(b.todasLasNotas, isEmpty);
    });
  });

  test('Eliminar definitivamente borra los archivos de la nota', () async {
    final carpeta = await Directory.systemTemp.createTemp('notekat-purga-');
    addTearDown(() => carpeta.delete(recursive: true));
    Future<ControladorBoveda> abrir() async {
      final c = ControladorBoveda(RepositorioBovedaNativo(carpeta));
      await c.inicializar();
      return c;
    }

    var c = await abrir();
    final nota = c.crearNota(titulo: 'Fuera', contenido: 'uno');
    c.actualizarContenido(nota.id, 'dos');
    await c.guardarPendientes();
    final archivo = archivoNota(carpeta.path, nota.id)!;
    final historial = File('${carpeta.path}/history/${nota.id}.json');
    expect(archivo.existsSync() && historial.existsSync(), isTrue);
    final copia = archivo.readAsStringSync();
    c.enviarPapelera(nota.id);
    c.eliminarDefinitivamente([nota.id]);
    await c.guardarPendientes();
    expect(archivo.existsSync() || historial.existsSync(), isFalse);
    c.dispose();
    // Un corte entre la anotación y el borrado no la recupera.
    archivo.writeAsStringSync(copia);
    c = await abrir();
    expect(c.notaPorId(nota.id), isNull);
    c.configurar('x', 1);
    await c.guardarPendientes();
    expect(archivo.existsSync(), isFalse);
    c.dispose();
  });
}
