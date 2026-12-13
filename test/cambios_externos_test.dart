import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/datos/bovedas_en_disco.dart';
import 'package:notekat/datos/repositorio_boveda_nativo.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/espacio.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

import 'soporte/archivos_notas.dart';
import 'soporte/repositorio_memoria.dart';

Nota _nota(
  String id,
  String titulo, {
  String contenido = '',
  String carpeta = '',
}) => Nota(
  id: id,
  titulo: titulo,
  contenido: contenido,
  carpeta: carpeta,
  creadaEl: DateTime(2026, 1, 1),
  modificadaEl: DateTime(2026, 1, 1),
);

/// Simula otra aplicación: deja la nota leída cambiada mientras Notekat lee.
class _DiscoSimulado extends RepositorioMemoria implements BovedaEnDisco {
  CambiosExternos siguientes = const CambiosExternos();
  void Function()? alLeer;
  final avisos = StreamController<void>.broadcast();

  /// Un disco lento: la lectura no termina hasta que se suelta.
  Completer<void>? retenida;
  int lecturas = 0;
  bool cerrado = false;

  @override
  Stream<void> get avisosDisco => avisos.stream;

  @override
  bool get hayCambiosSinLeer => false;

  @override
  Future<CambiosExternos> leerCambiosExternos({bool completo = false}) async {
    lecturas++;
    alLeer?.call();
    await retenida?.future;
    final cambios = siguientes;
    siguientes = const CambiosExternos();
    return cambios;
  }

  @override
  Future<void> cerrar() async => cerrado = true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  late Directory carpeta;
  setUp(() async {
    carpeta = await Directory.systemTemp.createTemp('notekat-externos-');
  });
  tearDown(() => carpeta.delete(recursive: true));

  Future<ControladorBoveda> abrir(List<Nota> notas) async {
    await RepositorioBovedaNativo(carpeta)
        .guardar(Boveda(notas: notas, carpetas: const ['Proyectos']));
    final c = ControladorBoveda(RepositorioBovedaNativo(carpeta));
    await c.inicializar();
    return c;
  }

  File archivo(String ruta) => File('${carpeta.path}/notes/$ruta');

  Future<void> reescribir(String ruta, String Function(String) cambio) async {
    final destino = archivo(ruta);
    final anterior = await destino.readAsString();
    // Un segundo después, como lo haría un editor: la fecha cambia seguro.
    await destino.writeAsString(cambio(anterior));
    await destino.setLastModified(DateTime.now().add(const Duration(days: 1)));
  }

  test('Lo editado con otro programa llega a la nota y la anterior queda '
      'en el historial', () async {
    final c = await abrir([_nota('a1', 'Ideas', contenido: 'Primera idea')]);
    await reescribir(
      'Principal/Ideas.md',
      (texto) => texto.replaceFirst('Primera idea', 'Idea editada fuera'),
    );

    final resultado = await c.traerCambiosExternos(completo: true);

    expect(resultado.actualizadas, 1);
    expect(resultado.merecenAviso, isFalse);
    expect(c.notaPorId('a1')!.contenido, 'Idea editada fuera');
    expect(
      c.versionesDe('a1').map((version) => version.contenido),
      contains('Primera idea'),
    );
    // Al guardar, el archivo sigue teniendo lo de fuera.
    await c.guardarPendientes();
    expect(
      await archivo('Principal/Ideas.md').readAsString(),
      contains('Idea editada fuera'),
    );
    // Una segunda lectura ya no encuentra nada nuevo.
    expect((await c.traerCambiosExternos(completo: true)).actualizadas, 0);
  });

  test(
    'Lo que guarda el propio Notekat no cuenta como cambio de fuera',
    () async {
      final c = await abrir([_nota('a1', 'Ideas', contenido: 'Uno')]);
      c.actualizarContenido('a1', 'Uno y dos');
      await c.guardarPendientes();
      c.renombrarNota('a1', 'Ideas nuevas');
      await c.guardarPendientes();

      final resultado = await c.traerCambiosExternos(completo: true);

      expect(resultado.actualizadas, 0);
      expect(c.notaPorId('a1')!.contenido, 'Uno y dos');
      expect(c.versionesDe('a1').length, lessThanOrEqualTo(1));
    },
  );

  test(
    'Sin la cabecera, el texto entero es la nota y la cabecera vuelve',
    () async {
      final c = await abrir([_nota('a1', 'Ideas', contenido: 'Uno')]);
      await archivo('Principal/Ideas.md')
          .writeAsString('Solo el texto\r\nnuevo');

      await c.traerCambiosExternos(completo: true);
      await c.guardarPendientes();

      final nota = c.notaPorId('a1')!;
      expect(nota.titulo, 'Ideas');
      expect(nota.contenido, 'Solo el texto\nnuevo');
      expect(
        await archivo('Principal/Ideas.md').readAsString(),
        startsWith('---\nid: "a1"'),
      );
    },
  );

  test('Un archivo movido a otra carpeta no cambia la nota', () async {
    final c = await abrir([
      _nota('a1', 'Ideas', contenido: 'Uno'),
      _nota('b2', 'Lista', contenido: 'Dos'),
    ]);
    await Directory('${carpeta.path}/notes/Otra').create();
    await archivo('Principal/Ideas.md').rename(archivo('Otra/Ideas.md').path);

    final resultado = await c.traerCambiosExternos(completo: true);

    expect(resultado.actualizadas, 0);
    expect(resultado.aPapelera, isEmpty);
    expect(c.notaPorId('a1')!.eliminada, isFalse);
  });

  test('Un archivo borrado fuera manda su nota a la papelera', () async {
    final c = await abrir([
      _nota('a1', 'Ideas', contenido: 'Uno'),
      _nota('b2', 'Lista', contenido: 'Dos'),
    ]);
    await archivo('Principal/Ideas.md').delete();

    final resultado = await c.traerCambiosExternos(completo: true);

    expect(resultado.aPapelera, ['Ideas']);
    expect(c.notaPorId('a1')!.eliminada, isTrue);
    expect(c.notaPorId('a1')!.contenido, 'Uno');
    expect(c.notaPorId('b2')!.eliminada, isFalse);
  });

  test('Si faltan todas las notas a la vez, no se borra ninguna', () async {
    final c = await abrir([
      _nota('a1', 'Ideas', contenido: 'Uno'),
      _nota('b2', 'Lista', contenido: 'Dos'),
    ]);
    await Directory('${carpeta.path}/notes').delete(recursive: true);

    final resultado = await c.traerCambiosExternos(completo: true);

    expect(resultado.aPapelera, isEmpty);
    expect(c.notasActivas.where((nota) => !nota.eliminada), hasLength(2));
  });

  test('Una nota copiada de otra bóveda aparece', () async {
    final c = await abrir([_nota('a1', 'Ideas', contenido: 'Uno')]);
    await archivo('Principal/Traida.md').writeAsString(
      '---\nid: "x9"\ntitle: "Traída"\nfolder: ""\n'
      'createdAt: "2026-01-02T00:00:00.000"\n'
      'updatedAt: "2026-01-02T00:00:00.000"\n'
      'isFavorite: false\nisDeleted: false\n---\nDe otra bóveda',
    );

    await c.traerCambiosExternos(completo: true);

    expect(c.notaPorId('x9')?.contenido, 'De otra bóveda');
  });

  test(
    'Si la nota cambia aquí mientras se lee, se quedan las dos versiones',
    () async {
      final disco = _DiscoSimulado();
      final c = ControladorBoveda(disco);
      disco.guardada = Boveda(notas: [_nota('a1', 'Ideas', contenido: 'Uno')]);
      await c.inicializar();
      disco.siguientes = CambiosExternos(
        modificadas: [_nota('a1', 'Ideas', contenido: 'Escrito fuera')],
      );
      // Se teclea justo mientras se leen los archivos.
      disco.alLeer = () => c.actualizarContenido('a1', 'Escrito aquí');

      final resultado = await c.traerCambiosExternos();

      expect(resultado.copias, ['Ideas']);
      expect(c.notaPorId('a1')!.contenido, 'Escrito aquí');
      final copia = c.notasActivas.singleWhere((nota) => nota.id != 'a1');
      expect(copia.contenido, 'Escrito fuera');
      expect(copia.titulo, startsWith('Ideas'));
      expect(c.avisosDisco.value?.copias, ['Ideas']);
    },
  );

  test('El título de la cabecera se respeta si no lo usa otra nota', () async {
    final c = await abrir([
      _nota('a1', 'Ideas', contenido: 'Uno'),
      _nota('b2', 'Lista', contenido: 'Dos'),
    ]);
    await reescribir(
      'Principal/Ideas.md',
      (texto) => texto.replaceFirst('title: "Ideas"', 'title: "Ideas buenas"'),
    );
    await reescribir(
      'Principal/Lista.md',
      (texto) => texto.replaceFirst('title: "Lista"', 'title: "Ideas buenas"'),
    );

    await c.traerCambiosExternos(completo: true);

    final titulos = {c.notaPorId('a1')!.titulo, c.notaPorId('b2')!.titulo};
    expect(titulos, hasLength(2));
    expect(titulos, contains('Ideas buenas'));
  });

  test(
    'El sistema avisa de lo editado, también dentro de una carpeta',
    () async {
      await RepositorioBovedaNativo(carpeta).guardar(
        Boveda(
          notas: [_nota('a1', 'Plan', contenido: 'Uno', carpeta: 'Proyectos')],
          carpetas: const ['Proyectos'],
        ),
      );
      final repositorio = RepositorioBovedaNativo(carpeta);
      await repositorio.cargar();
      if (!FileSystemEntity.isWatchSupported) return;
      final aviso = repositorio.avisosDisco.first;
      // La vigilancia de cada carpeta arranca sin esperar.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await reescribir(
        'Principal/Proyectos/Plan.md',
        (texto) => texto.replaceFirst('Uno', 'Uno, editado fuera'),
      );

      await aviso.timeout(const Duration(seconds: 5));
      final cambios = await repositorio.leerCambiosExternos();

      expect(cambios.modificadas.single.contenido, 'Uno, editado fuera');
      await repositorio.cerrar();
    },
  );

  // -------------------------------------------------------------------
  // AUD-31: lo de fuera que aún no se ha leído no se pisa al guardar.

  Future<ControladorBoveda> reabrir() async {
    final otro = ControladorBoveda(RepositorioBovedaNativo(carpeta));
    await otro.inicializar();
    return otro;
  }

  test('Guardar aquí no pisa lo que otra aplicación acaba de escribir: '
      'quedan los dos textos y una sola copia', () async {
    final c = await abrir([_nota('a1', 'Plan', contenido: 'BASE')]);
    await reescribir(
      'Principal/Plan.md',
      (texto) => texto.replaceFirst('BASE', 'EXTERNO'),
    );
    // Antes de que llegue el aviso del disco, se guarda lo escrito aquí.
    c.actualizarContenido('a1', 'LOCAL');
    await c.guardarPendientes();
    await c.traerCambiosExternos(completo: true);
    await c.guardarPendientes();

    expect(c.notaPorId('a1')!.contenido, 'LOCAL');
    final copias = c.notasActivas.where((nota) => nota.id != 'a1').toList();
    expect(copias.single.contenido, 'EXTERNO');
    expect(copias.single.titulo, startsWith('Plan'));
    expect(c.avisosDisco.value?.copias, ['Plan']);

    // Tras reiniciar siguen los dos, también después de otro repaso.
    final otro = await reabrir();
    expect(otro.notasActivas.map((nota) => nota.contenido).toSet(), {
      'LOCAL',
      'EXTERNO',
    });
    final repaso = await otro.traerCambiosExternos(completo: true);
    expect(repaso.actualizadas, 0);
    expect(repaso.copias, isEmpty);
    expect(otro.notasActivas, hasLength(2));
  });

  test('Tampoco se pisa si el otro programa guardó con un archivo temporal '
      'que renombra encima', () async {
    final c = await abrir([_nota('a1', 'Plan', contenido: 'BASE')]);
    final destino = archivo('Principal/Plan.md');
    final temporal = File('${destino.path}.otro~');
    await temporal.writeAsString(
      (await destino.readAsString()).replaceFirst('BASE', 'EXTERNO'),
    );
    await temporal.rename(destino.path);
    c.actualizarContenido('a1', 'LOCAL');
    await c.guardarPendientes();

    expect(c.notaPorId('a1')!.contenido, 'LOCAL');
    expect(
      c.notasActivas.where((nota) => nota.id != 'a1').single.contenido,
      'EXTERNO',
    );
    final otro = await reabrir();
    expect(otro.notasActivas.map((nota) => nota.contenido).toSet(), {
      'LOCAL',
      'EXTERNO',
    });
  });

  test('Si lo de aquí se guardó antes, lo de fuera llega a la nota y lo de '
      'aquí queda en el historial, sin copias', () async {
    final c = await abrir([_nota('a1', 'Plan', contenido: 'BASE')]);
    c.actualizarContenido('a1', 'LOCAL');
    await c.guardarPendientes();
    await reescribir(
      'Principal/Plan.md',
      (texto) => texto.replaceFirst('LOCAL', 'EXTERNO'),
    );

    final resultado = await c.traerCambiosExternos(completo: true);
    await c.guardarPendientes();

    expect(resultado.copias, isEmpty);
    expect(c.notasActivas, hasLength(1));
    expect(c.notaPorId('a1')!.contenido, 'EXTERNO');
    expect(
      c.versionesDe('a1').map((version) => version.contenido),
      contains('LOCAL'),
    );
    final otro = await reabrir();
    expect(otro.notaPorId('a1')!.contenido, 'EXTERNO');
    expect(
      otro.versionesDe('a1').map((version) => version.contenido),
      contains('LOCAL'),
    );
  });

  test('Si las dos aplicaciones escriben lo mismo no hay copia', () async {
    final c = await abrir([_nota('a1', 'Plan', contenido: 'BASE')]);
    await reescribir(
      'Principal/Plan.md',
      (texto) => texto.replaceFirst('BASE', 'IGUAL'),
    );
    c.actualizarContenido('a1', 'IGUAL');
    await c.guardarPendientes();

    expect(c.notasActivas, hasLength(1));
    expect(c.notaPorId('a1')!.contenido, 'IGUAL');
    expect(c.avisosDisco.value, isNull);
  });

  test('Un archivo que deja de poder leerse no se pisa ni se borra: la nota '
      'se escribe en otro', () async {
    final c = await abrir([_nota('a1', 'Plan', contenido: 'BASE')]);
    // Otro programa deja en su sitio algo que no es texto.
    await archivo('Principal/Plan.md').writeAsBytes([0xff, 0xfe, 0x00, 0xc3]);
    c.actualizarContenido('a1', 'LOCAL');
    await c.guardarPendientes();

    expect(c.estadoGuardado, EstadoGuardado.guardado);
    expect(await archivo('Principal/Plan.md').readAsBytes(), [
      0xff,
      0xfe,
      0x00,
      0xc3,
    ]);
    expect(
      await archivo('Principal/Plan (2).md').readAsString(),
      endsWith('LOCAL'),
    );
    final otro = await reabrir();
    expect(otro.notaPorId('a1')!.contenido, 'LOCAL');
  });

  test('Con el vigilante activo, guardar antes del aviso conserva lo de '
      'fuera', () async {
    await RepositorioBovedaNativo(carpeta)
        .guardar(Boveda(notas: [_nota('a1', 'Plan', contenido: 'BASE')]));
    final c = ControladorBoveda(
      RepositorioBovedaNativo(carpeta),
      vigilarDisco: true,
    );
    await c.inicializar();
    if (!FileSystemEntity.isWatchSupported) {
      c.dispose();
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await reescribir(
      'Principal/Plan.md',
      (texto) => texto.replaceFirst('BASE', 'EXTERNO'),
    );
    // Dentro de los 400 ms en que se agrupan los avisos.
    c.actualizarContenido('a1', 'LOCAL');
    await c.guardarPendientes();
    await Future<void>.delayed(const Duration(milliseconds: 900));
    await c.traerCambiosExternos(completo: true);
    await c.guardarPendientes();

    expect(c.notasActivas.map((nota) => nota.contenido).toSet(), {
      'LOCAL',
      'EXTERNO',
    });
    expect(c.notasActivas, hasLength(2));
    c.dispose();
  });

  // -------------------------------------------------------------------
  // AUD-32: un archivo ajeno en la ruta elegida se respeta.

  test('Una nota nueva no pisa un archivo ajeno que acaba de aparecer con '
      'su nombre', () async {
    final c = await abrir([_nota('a1', 'Ideas', contenido: 'Uno')]);
    await archivo('Principal/Agenda.md').writeAsString('AJENO');
    c.crearNota(titulo: 'Agenda', contenido: 'LOCAL');
    await c.guardarPendientes();

    expect(await archivo('Principal/Agenda.md').readAsString(), 'AJENO');
    expect(
      await archivo('Principal/Agenda (2).md').readAsString(),
      endsWith('LOCAL'),
    );
    // Guardar otra vez no cambia de sitio ninguna de las dos.
    c.actualizarContenido(c.notaPorTitulo('Agenda')!.id, 'LOCAL y más');
    await c.guardarPendientes();
    expect(await archivo('Principal/Agenda.md').readAsString(), 'AJENO');
    expect(
      await archivo('Principal/Agenda (2).md').readAsString(),
      endsWith('LOCAL y más'),
    );

    final otro = await reabrir();
    expect(otro.notaPorTitulo('Agenda')!.contenido, 'LOCAL y más');
    expect(await archivo('Principal/Agenda.md').readAsString(), 'AJENO');
  });

  test('Renombrar o mover una nota tampoco pisa un archivo ajeno', () async {
    final c = await abrir([
      _nota('a1', 'Ideas', contenido: 'Uno'),
      _nota('b2', 'Lista', contenido: 'Dos'),
    ]);
    await archivo('Principal/Destino.md').writeAsString('AJENO 1');
    await Directory('${carpeta.path}/notes/Principal/Proyectos').create();
    await archivo('Principal/Proyectos/Lista.md').writeAsString('AJENO 2');

    expect(c.renombrarNota('a1', 'Destino'), isNull);
    c.moverNota('b2', 'Proyectos');
    await c.guardarPendientes();

    expect(await archivo('Principal/Destino.md').readAsString(), 'AJENO 1');
    expect(
      await archivo('Principal/Proyectos/Lista.md').readAsString(),
      'AJENO 2',
    );
    expect(
      await archivo('Principal/Destino (2).md').readAsString(),
      endsWith('Uno'),
    );
    expect(
      await archivo('Principal/Proyectos/Lista (2).md').readAsString(),
      endsWith('Dos'),
    );
    expect(await archivo('Principal/Ideas.md').exists(), isFalse);
    final otro = await reabrir();
    expect(otro.notaPorId('a1')!.titulo, 'Destino');
    expect(otro.notaPorId('b2')!.carpeta, 'Proyectos');
  });

  test('Una nota con cabecera que aparece en la ruta elegida entra como '
      'otra nota', () async {
    final c = await abrir([_nota('a1', 'Ideas', contenido: 'Uno')]);
    await archivo('Principal/Agenda.md').writeAsString(
      '---\nid: "x9"\ntitle: "Agenda"\nfolder: ""\n'
      'createdAt: "2026-01-02T00:00:00.000"\n'
      'updatedAt: "2026-01-02T00:00:00.000"\n'
      'isFavorite: false\nisDeleted: false\n---\nDe otra bóveda',
    );
    final nueva = c.crearNota(titulo: 'Agenda', contenido: 'LOCAL');
    await c.guardarPendientes();
    await c.traerCambiosExternos(completo: true);
    await c.guardarPendientes();

    expect(c.notaPorId('x9')?.contenido, 'De otra bóveda');
    expect(c.notaPorId(nueva.id)!.contenido, 'LOCAL');
    final otro = await reabrir();
    expect(otro.notasActivas.map((nota) => nota.contenido).toSet(), {
      'Uno',
      'LOCAL',
      'De otra bóveda',
    });
  });

  // -------------------------------------------------------------------
  // AUD-39: una carpeta que falta no es un borrado.

  test('Con una sola nota, si falta la carpeta de las notas no va a la '
      'papelera, y al volver no hay duplicados', () async {
    final c = await abrir([_nota('a1', 'Ideas', contenido: 'Uno')]);
    final notas = Directory('${carpeta.path}/notes');
    await notas.rename('${carpeta.path}/notes-aparte');

    var resultado = await c.traerCambiosExternos(completo: true);

    expect(resultado.aPapelera, isEmpty);
    expect(c.notaPorId('a1')!.eliminada, isFalse);

    await Directory('${carpeta.path}/notes-aparte').rename(notas.path);
    resultado = await c.traerCambiosExternos(completo: true);
    await c.guardarPendientes();

    expect(resultado.actualizadas, 0);
    expect(resultado.aPapelera, isEmpty);
    expect(c.notasActivas.single.id, 'a1');
    expect(archivosNotas(carpeta.path), ['notes/Principal/Ideas.md']);
  });

  test('Con dos notas, la carpeta que falta y vuelve no deja duplicados ni '
      'bajas', () async {
    final c = await abrir([
      _nota('a1', 'Ideas', contenido: 'Uno'),
      _nota('b2', 'Lista', contenido: 'Dos'),
    ]);
    final notas = Directory('${carpeta.path}/notes');
    await notas.rename('${carpeta.path}/notes-aparte');
    expect((await c.traerCambiosExternos(completo: true)).aPapelera, isEmpty);
    await Directory('${carpeta.path}/notes-aparte').rename(notas.path);
    final resultado = await c.traerCambiosExternos(completo: true);
    await c.guardarPendientes();

    expect(resultado.actualizadas, 0);
    expect(c.notasActivas.map((nota) => nota.id).toSet(), {'a1', 'b2'});
    expect(archivosNotas(carpeta.path), [
      'notes/Principal/Ideas.md',
      'notes/Principal/Lista.md',
    ]);
  });

  test('Borrar a propósito el archivo de la única nota, con su carpeta '
      'accesible, la manda a la papelera', () async {
    final c = await abrir([_nota('a1', 'Ideas', contenido: 'Uno')]);
    await archivo('Principal/Ideas.md').delete();

    final resultado = await c.traerCambiosExternos(completo: true);

    expect(resultado.aPapelera, ['Ideas']);
    expect(c.notaPorId('a1')!.eliminada, isTrue);
    expect(c.notaPorId('a1')!.contenido, 'Uno');
  });

  test('Si desaparece la carpeta de una nota, el borrado se aplaza y solo se '
      'confirma si sigue faltando', () async {
    await RepositorioBovedaNativo(carpeta).guardar(
      Boveda(
        notas: [
          _nota('a1', 'Ideas', contenido: 'Uno'),
          _nota('b2', 'Plan', contenido: 'Dos', carpeta: 'Proyectos'),
        ],
        carpetas: const ['Proyectos'],
      ),
    );
    final c = ControladorBoveda(
      RepositorioBovedaNativo(carpeta, esperaBorradosDudosos: Duration.zero),
    );
    await c.inicializar();
    final proyectos = Directory('${carpeta.path}/notes/Principal/Proyectos');
    await proyectos.rename('${carpeta.path}/Proyectos-aparte');

    // La primera vez puede ser otro programa moviendo la carpeta.
    var resultado = await c.traerCambiosExternos(completo: true);
    expect(resultado.aPapelera, isEmpty);
    expect(c.notaPorId('b2')!.eliminada, isFalse);

    // Vuelve: no ha pasado nada.
    await Directory('${carpeta.path}/Proyectos-aparte').rename(proyectos.path);
    resultado = await c.traerCambiosExternos(completo: true);
    expect(resultado.aPapelera, isEmpty);
    expect(resultado.actualizadas, 0);
    expect(c.notasActivas, hasLength(2));

    // Se borra de verdad: a la segunda sigue faltando.
    await proyectos.delete(recursive: true);
    resultado = await c.traerCambiosExternos(completo: true);
    expect(resultado.aPapelera, isEmpty);
    resultado = await c.traerCambiosExternos(completo: true);
    expect(resultado.aPapelera, ['Plan']);
    expect(c.notaPorId('b2')!.eliminada, isTrue);
    expect(c.notaPorId('b2')!.contenido, 'Dos');
    expect(c.notaPorId('a1')!.eliminada, isFalse);
  });

  // -------------------------------------------------------------------
  // AUD-40: el repaso completo compara el contenido.

  test('El repaso completo ve un cambio que conserva tamaño y fecha', () async {
    await RepositorioBovedaNativo(carpeta)
        .guardar(Boveda(notas: [_nota('a1', 'Ideas', contenido: 'BASE')]));
    final destino = archivo('Principal/Ideas.md');
    final fecha = DateTime(2026, 1, 2, 10);
    await destino.setLastModified(fecha);
    final c = ControladorBoveda(RepositorioBovedaNativo(carpeta));
    await c.inicializar();

    await destino.writeAsString(
      (await destino.readAsString()).replaceFirst('BASE', 'OTRO'),
    );
    await destino.setLastModified(fecha);

    final primero = await c.traerCambiosExternos(completo: true);
    expect(primero.actualizadas, 1);
    expect(c.notaPorId('a1')!.contenido, 'OTRO');
    expect(
      c.versionesDe('a1').map((version) => version.contenido),
      contains('BASE'),
    );
    final segundo = await c.traerCambiosExternos(completo: true);
    expect(segundo.actualizadas, 0);
    expect(c.versionesDe('a1'), hasLength(1));
  });

  test(
    'Lo que avisa el sistema se lee aunque conserve tamaño y fecha',
    () async {
      await RepositorioBovedaNativo(carpeta)
          .guardar(Boveda(notas: [_nota('a1', 'Ideas', contenido: 'BASE')]));
      final destino = archivo('Principal/Ideas.md');
      final fecha = DateTime(2026, 1, 2, 10);
      await destino.setLastModified(fecha);
      final repositorio = RepositorioBovedaNativo(carpeta);
      await repositorio.cargar();
      if (!FileSystemEntity.isWatchSupported) return;
      final aviso = repositorio.avisosDisco.first;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await destino.writeAsString(
        (await destino.readAsString()).replaceFirst('BASE', 'OTRO'),
      );
      await destino.setLastModified(fecha);

      await aviso.timeout(const Duration(seconds: 5));
      final cambios = await repositorio.leerCambiosExternos();

      expect(cambios.modificadas.single.contenido, 'OTRO');
      await repositorio.cerrar();
    },
  );

  // -------------------------------------------------------------------
  // AUD-34 y AUD-35: guardar, cerrar y restaurar mientras se lee el disco.

  Future<(ControladorBoveda, _DiscoSimulado)> conDiscoLento() async {
    final disco = _DiscoSimulado();
    disco.guardada = Boveda(notas: [_nota('a1', 'Ideas', contenido: 'BASE')]);
    final c = ControladorBoveda(disco);
    await c.inicializar();
    disco.retenida = Completer<void>();
    return (c, disco);
  }

  test('guardarPendientes no termina hasta que lo escrito está en el '
      'repositorio, aunque se esté leyendo el disco', () async {
    final (c, disco) = await conDiscoLento();
    final trayendo = c.traerCambiosExternos();
    await pumpEventQueue();
    expect(disco.lecturas, 1);

    c.actualizarContenido('a1', 'LOCAL');
    var guardado = false;
    final espera = c.guardarPendientes().then((_) => guardado = true);
    await pumpEventQueue();
    // Mientras se lee no se escribe, y tampoco se da por guardado.
    expect(guardado, isFalse);
    expect(disco.guardada!.notas.single.contenido, 'BASE');

    disco.retenida!.complete();
    await espera;
    expect(disco.guardada!.notas.single.contenido, 'LOCAL');
    await trayendo;
  });

  test('Cerrar mientras se lee el disco no pierde lo escrito', () async {
    final (c, disco) = await conDiscoLento();
    final trayendo = c.traerCambiosExternos();
    await pumpEventQueue();
    c.actualizarContenido('a1', 'LOCAL');
    c.dispose();
    disco.retenida!.complete();
    await trayendo;
    await pumpEventQueue();

    expect(disco.guardada!.notas.single.contenido, 'LOCAL');
    expect(disco.cerrado, isTrue);
  });

  test(
    'Cerrar mientras se lee conserva también lo que llegó de fuera',
    () async {
      final (c, disco) = await conDiscoLento();
      disco.siguientes = CambiosExternos(
        modificadas: [_nota('a1', 'Ideas', contenido: 'EXTERNO')],
      );
      final trayendo = c.traerCambiosExternos();
      await pumpEventQueue();
      c.actualizarContenido('a1', 'LOCAL');
      c.dispose();
      disco.retenida!.complete();
      await trayendo;
      await pumpEventQueue();

      expect(disco.guardada!.notas.map((nota) => nota.contenido).toSet(), {
        'LOCAL',
        'EXTERNO',
      });
    },
  );

  test('Si la escritura falla, guardarPendientes lo dice y el borrador se '
      'conserva para reintentar', () async {
    final (c, disco) = await conDiscoLento();
    disco.retenida = null;
    disco.fallar = true;
    c.actualizarContenido('a1', 'LOCAL');
    await c.guardarPendientes();
    expect(c.estadoGuardado, EstadoGuardado.error);
    expect(c.notaPorId('a1')!.contenido, 'LOCAL');

    disco.fallar = false;
    await c.guardarPendientes();
    expect(c.estadoGuardado, EstadoGuardado.guardado);
    expect(disco.guardada!.notas.single.contenido, 'LOCAL');
  });

  test('Restaurar durante un repaso del disco espera a que termine, sin '
      'bucle, y sustituye una sola vez', () async {
    final (c, disco) = await conDiscoLento();
    final trayendo = c.traerCambiosExternos();
    await pumpEventQueue();
    final antes = disco.escrituras;
    var temporizador = false;
    Timer.run(() {
      temporizador = true;
      disco.retenida!.complete();
    });

    await c.sustituirBoveda(
      (actual) =>
          Boveda(notas: [_nota('z9', 'Restaurada', contenido: 'COPIA')]),
    );

    expect(temporizador, isTrue);
    expect(disco.escrituras, antes + 1);
    expect(c.notasActivas.single.contenido, 'COPIA');
    await trayendo;
  });

  test('Restaurar durante un repaso, con una edición pendiente, la guarda '
      'antes de sustituir', () async {
    final (c, disco) = await conDiscoLento();
    final trayendo = c.traerCambiosExternos();
    await pumpEventQueue();
    c.actualizarContenido('a1', 'LOCAL');
    Timer.run(() => disco.retenida!.complete());
    String? vista;

    await c.sustituirBoveda((actual) {
      vista = actual.notas.single.contenido;
      return Boveda(notas: [_nota('z9', 'Restaurada', contenido: 'COPIA')]);
    });

    expect(vista, 'LOCAL');
    expect(c.notasActivas.single.contenido, 'COPIA');
    await trayendo;
  });

  // -------------------------------------------------------------------
  // AUD-41: renombrar desde otro editor mueve los enlaces igual que aquí.

  Nota enEspacio(String id, String titulo, String contenido, String espacio) =>
      Nota(
        id: id,
        titulo: titulo,
        contenido: contenido,
        espacio: espacio,
        creadaEl: DateTime(2026, 1, 1),
        modificadaEl: DateTime(2026, 1, 1),
      );

  const textoIndice =
      'Ver [[Plan#Hoy|Lista]] y ![[Plan]].\n\n'
      '```\n[[Plan]] literal\n```\n\n'
      'Y `[[Plan]]` en línea.';

  List<Nota> notasEnlazadas() => [
    _nota('a1', 'Plan', contenido: '## Hoy\n\nTareas de [[Plan#Hoy]].'),
    _nota('b2', 'Indice', contenido: textoIndice),
  ];

  Future<void> titular(String ruta, String antes, String despues) => reescribir(
    ruta,
    (texto) => texto.replaceFirst('title: "$antes"', 'title: "$despues"'),
  );

  test('Renombrar una nota desde otro editor actualiza los enlaces que la '
      'nombran, y siguen llevando a ella tras reiniciar', () async {
    final c = await abrir(notasEnlazadas());
    await titular('Principal/Plan.md', 'Plan', 'Agenda');

    final resultado = await c.traerCambiosExternos(completo: true);

    expect(resultado.actualizadas, 1);
    expect(c.notaPorId('a1')!.titulo, 'Agenda');
    expect(
      c.notaPorId('b2')!.contenido,
      'Ver [[Agenda#Hoy|Lista]] y ![[Agenda]].\n\n'
      '```\n[[Plan]] literal\n```\n\n'
      'Y `[[Plan]]` en línea.',
    );
    // También los que la nota se hace a sí misma.
    expect(c.notaPorId('a1')!.contenido, contains('[[Agenda#Hoy]]'));
    // El texto anterior de quien enlaza queda en su historial.
    expect(
      c.versionesDe('b2').map((version) => version.contenido),
      contains(textoIndice),
    );

    await c.guardarPendientes();
    expect(await archivo('Principal/Agenda.md').exists(), isTrue);
    expect(await archivo('Principal/Plan.md').exists(), isFalse);
    final otro = await reabrir();
    final indice = otro.notaPorId('b2')!;
    final destino = otro.resolverEnlace(indice.enlaces.first, origen: indice)!;
    expect(destino.nota.id, 'a1');
    expect(destino.nota.titulo, 'Agenda');
    expect(destino.seccion, 'Hoy');
    expect(otro.enlacesEntrantes(otro.notaPorId('a1')!).single.id, 'b2');
    // Nada más que leer: lo escrito es lo que hay.
    expect((await otro.traerCambiosExternos(completo: true)).actualizadas, 0);
  });

  test('Renombrar fuera y renombrar aquí dejan las mismas notas', () async {
    final fuera = await abrir(notasEnlazadas());
    await titular('Principal/Plan.md', 'Plan', 'Agenda');
    await fuera.traerCambiosExternos(completo: true);

    final aqui = ControladorBoveda(
      RepositorioMemoria()..guardada = Boveda(notas: notasEnlazadas()),
    );
    await aqui.inicializar();
    expect(aqui.renombrarNota('a1', 'Agenda'), isNull);

    for (final id in ['a1', 'b2']) {
      expect(fuera.notaPorId(id)!.titulo, aqui.notaPorId(id)!.titulo);
      expect(fuera.notaPorId(id)!.contenido, aqui.notaPorId(id)!.contenido);
    }
  });

  test(
    'La nota del mismo título en otro espacio conserva sus enlaces',
    () async {
      await RepositorioBovedaNativo(carpeta).guardar(
        Boveda(
          notas: [
            ...notasEnlazadas(),
            enEspacio('o1', 'Plan', 'El plan del trabajo', 'otro'),
            enEspacio('o2', 'Cuaderno', 'Mira [[Plan]] y ![[Plan]].', 'otro'),
          ],
          espacios: const [Espacio(id: 'otro', nombre: 'Trabajo')],
        ),
      );
      final c = await reabrir();
      await titular('Principal/Plan.md', 'Plan', 'Agenda');

      await c.traerCambiosExternos(completo: true);

      expect(c.notaPorId('a1')!.titulo, 'Agenda');
      expect(c.notaPorId('o1')!.titulo, 'Plan');
      final cuaderno = c.notaPorId('o2')!;
      expect(cuaderno.contenido, 'Mira [[Plan]] y ![[Plan]].');
      expect(c.resolverEnlace('Plan', origen: cuaderno)!.nota.id, 'o1');
      expect(c.versionesDe('o2'), isEmpty);
      final indice = c.notaPorId('b2')!;
      expect(c.resolverEnlace('Agenda', origen: indice)!.nota.id, 'a1');
    },
  );

  test('Si quien enlaza llega cambiada a la vez, no se aparta una copia: '
      'vale su texto y sus enlaces siguen a la nota renombrada', () async {
    final c = await abrir([
      ...notasEnlazadas(),
      _nota('c3', 'Diario', contenido: 'Hoy: [[Plan]].'),
    ]);
    await titular('Principal/Plan.md', 'Plan', 'Agenda');
    // Otro Notekat ya había cambiado este enlace y además añadió texto.
    await reescribir(
      'Principal/Indice.md',
      (texto) => texto
          .replaceFirst('[[Plan#Hoy|Lista]]', '[[Agenda#Hoy|Lista]]')
          .replaceFirst('![[Plan]]', '![[Agenda]], con más texto'),
    );
    // Este otro se editó sin tocar el enlace, que se habría quedado roto.
    await reescribir(
      'Principal/Diario.md',
      (texto) => texto.replaceFirst('Hoy:', 'Ayer y hoy:'),
    );

    final resultado = await c.traerCambiosExternos(completo: true);

    expect(resultado.copias, isEmpty);
    expect(c.notasActivas, hasLength(3));
    expect(
      c.notaPorId('b2')!.contenido,
      startsWith('Ver [[Agenda#Hoy|Lista]] y ![[Agenda]], con más texto.'),
    );
    expect(c.notaPorId('c3')!.contenido, 'Ayer y hoy: [[Agenda]].');
  });

  test('Un título de fuera que ya usa otra nota no cambia ni el título ni '
      'los enlaces', () async {
    final c = await abrir([
      ...notasEnlazadas(),
      _nota('c3', 'Agenda', contenido: 'La agenda de siempre'),
    ]);
    await titular('Principal/Plan.md', 'Plan', 'Agenda');

    await c.traerCambiosExternos(completo: true);

    expect(c.notaPorId('a1')!.titulo, 'Plan');
    expect(c.notaPorId('b2')!.contenido, textoIndice);
    final indice = c.notaPorId('b2')!;
    expect(c.resolverEnlace('Plan#Hoy', origen: indice)!.nota.id, 'a1');
  });

  // -------------------------------------------------------------------
  // TEC-03 / AUD-01: dos Notekat abiertos sobre la misma carpeta.

  test('Con dos instancias sobre la misma carpeta, la segunda ve lo que '
      'guardó la primera y conserva su borrador', () async {
    final primera = await abrir([
      _nota('a1', 'Plan', contenido: 'BASE'),
      _nota('b2', 'Otra', contenido: 'Sin tocar'),
    ]);
    final segunda = await reabrir();

    primera.actualizarContenido('a1', 'DE LA PRIMERA');
    await primera.guardarPendientes();
    // La segunda aún no ha leído el disco y tiene su propio borrador.
    segunda.actualizarContenido('a1', 'BORRADOR DE LA SEGUNDA');
    await segunda.guardarPendientes();

    expect(segunda.estadoGuardado, EstadoGuardado.guardado);
    expect(segunda.notaPorId('a1')!.contenido, 'BORRADOR DE LA SEGUNDA');
    final copia = segunda.notasActivas.singleWhere(
      (nota) => nota.contenido == 'DE LA PRIMERA',
    );
    expect(copia.id, isNot('a1'));
    expect(segunda.avisosDisco.value?.copias, ['Plan']);

    // La primera lo recibe todo al repasar, sin copias de más.
    await primera.traerCambiosExternos(completo: true);
    await primera.guardarPendientes();
    await segunda.traerCambiosExternos(completo: true);
    for (final instancia in [primera, segunda, await reabrir()]) {
      expect(
        instancia.notasActivas.map((nota) => nota.contenido).toList()..sort(),
        ['BORRADOR DE LA SEGUNDA', 'DE LA PRIMERA', 'Sin tocar'],
      );
    }
  });
}
