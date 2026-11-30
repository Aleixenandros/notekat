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
    final archivo = File('${carpeta.path}/notes/${nota.id}.md');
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
