import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/datos/bovedas_en_disco.dart';
import 'package:notekat/datos/repositorio_boveda_nativo.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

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

  @override
  Stream<void> get avisosDisco => avisos.stream;

  @override
  Future<CambiosExternos> leerCambiosExternos({bool completo = false}) async {
    alLeer?.call();
    final cambios = siguientes;
    siguientes = const CambiosExternos();
    return cambios;
  }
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
}
