// ignore_for_file: deprecated_member_use
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/datos/repositorio_boveda.dart';
import 'package:notekat/datos/repositorio_boveda_nativo.dart';
import 'package:notekat/datos/ubicacion_boveda.dart';
import 'package:notekat/datos/ubicacion_boveda_nativa.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/modulos/panel_ubicacion.dart';
import 'package:notekat/sincronizacion/gestor_sincronizacion.dart';
import 'package:path/path.dart' as p;

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory raiz;
  late UbicacionBovedaNativa ubicacion;
  String ruta(String nombre) => p.join(raiz.path, nombre);

  UbicacionBovedaNativa nuevaUbicacion() => UbicacionBovedaNativa(
    File(ruta('soporte/ubicacion.json')),
    ruta('soporte/vault'),
  );

  Future<ControladorBoveda> abrir() async {
    final c = ControladorBoveda(await ubicacion.repositorio());
    await c.inicializar();
    return c;
  }

  setUp(() async {
    raiz = Directory(
      await (await Directory.systemTemp.createTemp('notekat-ubicacion-'))
          .resolveSymbolicLinks(),
    );
    ubicacion = nuevaUbicacion();
    await ubicacion.cargar();
  });
  tearDown(() => raiz.delete(recursive: true));

  test('Traslada la bóveda, la recuerda y no toca la anterior', () async {
    final c = await abrir();
    final destino = await ubicacion.examinar(ruta('nueva'));
    expect(destino, (ruta: ruta('nueva'), tieneBoveda: false));
    final traslado = c.trasladar(
      await ubicacion.preparar(destino.ruta, sustituir: false),
    );
    // Un cambio durante la copia también llega a la nueva ubicación.
    c.configurar('tema', 'bosque');
    await traslado;
    c.configurar('listado_notas', 'separado');
    await c.guardarPendientes();
    expect(c.estadoGuardado, EstadoGuardado.guardado);
    expect(c.repositorio.location, ruta('nueva'));

    ubicacion = nuevaUbicacion();
    await ubicacion.cargar();
    expect(ubicacion.actual, ruta('nueva'));
    final reabierta = await abrir();
    expect(reabierta.todasLasNotas.length, c.todasLasNotas.length);
    expect(reabierta.preferencias['tema'], 'bosque');
    expect(reabierta.preferencias['listado_notas'], 'separado');
    final anterior = await RepositorioBovedaNativo(
      Directory(ruta('soporte/vault')),
    ).cargar();
    expect(anterior!.notas.length, c.todasLasNotas.length);
    expect(anterior.preferencias['listado_notas'], isNull);
  });

  test('No mezcla la bóveda con otros archivos ni con sí misma', () async {
    await abrir();
    await Directory(ruta('documentos')).create();
    await File(ruta('documentos/carta.txt')).writeAsString('hola');
    expect(
      (await ubicacion.examinar(ruta('documentos'))).ruta,
      ruta('documentos/Notekat'),
    );
    await Directory(ruta('documentos/Notekat')).create();
    await File(ruta('documentos/Notekat/x.txt')).writeAsString('hola');
    for (final mala in [
      ruta('documentos'),
      ruta('soporte/vault'),
      ruta('soporte/vault/nueva'),
      'relativa',
    ]) {
      await expectLater(ubicacion.examinar(mala), throwsFormatException);
    }
    await Link(ruta('enlace')).create(ruta('soporte/vault'));
    await expectLater(
      ubicacion.examinar(ruta('enlace')),
      throwsFormatException,
    );
  });

  test('Al volver, sustituye la copia antigua y la aparta', () async {
    final c = await abrir();
    await c.trasladar(
      await ubicacion.preparar(ruta('nueva'), sustituir: false),
    );
    c.configurar('tema', 'ambar');
    final destino = await ubicacion.examinar(ubicacion.predeterminada);
    expect(destino.tieneBoveda, isTrue);
    await expectLater(
      ubicacion.preparar(destino.ruta, sustituir: false),
      throwsFormatException,
    );
    await c.trasladar(await ubicacion.preparar(destino.ruta, sustituir: true));
    expect(ubicacion.personalizada, isFalse);
    expect(await File(ruta('soporte/ubicacion.json')).exists(), isFalse);
    expect((await abrir()).preferencias['tema'], 'ambar');
    final apartada = await Directory(ruta('soporte/vault'))
        .list()
        .firstWhere((e) => p.basename(e.path).startsWith('anterior-'));
    expect(
      (await RepositorioBovedaNativo(
        Directory(apartada.path),
      ).cargar())!.notas.length,
      c.todasLasNotas.length,
    );
  });

  test('Si la copia falla, se deshace y se sigue con la anterior', () async {
    final c = await abrir();
    await RepositorioBovedaNativo(Directory(ruta('otra')))
        .guardar(c.instantanea);
    final previo = await File(ruta('otra/workspace.json')).readAsString();
    for (final (carpeta, sustituir) in [('nueva', false), ('otra', true)]) {
      final traslado = _TrasladoFallido(
        await ubicacion.preparar(ruta(carpeta), sustituir: sustituir),
      );
      await expectLater(c.trasladar(traslado), throwsFormatException);
    }
    expect(await Directory(ruta('nueva')).exists(), isFalse);
    expect(await File(ruta('otra/workspace.json')).readAsString(), previo);
    expect(
      await Directory(ruta('otra'))
          .list()
          .map((e) => p.basename(e.path))
          .toSet(),
      {'workspace.json', 'notes'},
    );
    expect(c.repositorio.location, ruta('soporte/vault'));
    expect(ubicacion.personalizada, isFalse);
    c.configurar('tema', 'oceano');
    await c.guardarPendientes();
    expect(c.estadoGuardado, EstadoGuardado.guardado);
  });

  test('Abre otra bóveda solo si se puede leer', () async {
    final c = await abrir();
    await RepositorioBovedaNativo(Directory(ruta('otra')))
        .guardar(c.instantanea);
    expect((await ubicacion.abrir(ruta('otra'))).location, ruta('otra'));
    await ubicacion.olvidar();
    await File(ruta('otra/workspace.json')).writeAsString('{"version": 99}');
    await expectLater(ubicacion.abrir(ruta('otra')), throwsFormatException);
    expect(ubicacion.personalizada, isFalse);
  });

  test('Una carpeta ausente no se convierte en una bóveda vacía', () async {
    final c = await abrir();
    await c.trasladar(
      await ubicacion.preparar(ruta('disco'), sustituir: false),
    );
    await Directory(ruta('disco')).rename(ruta('desmontado'));
    c.configurar('tema', 'ambar');
    await c.guardarPendientes();
    expect(c.estadoGuardado, EstadoGuardado.error);
    expect(await Directory(ruta('disco')).exists(), isFalse);

    ubicacion = nuevaUbicacion();
    await ubicacion.cargar();
    await expectLater(
      ubicacion.repositorio(),
      throwsA(isA<UbicacionNoDisponible>()),
    );
    // Un punto de montaje vacío tampoco.
    await Directory(ruta('disco')).create();
    await expectLater(
      ubicacion.repositorio(),
      throwsA(isA<UbicacionNoDisponible>()),
    );
    await Directory(ruta('disco')).delete();
    await Directory(ruta('desmontado')).rename(ruta('disco'));
    await c.guardarPendientes();
    expect(c.estadoGuardado, EstadoGuardado.guardado);
    expect((await abrir()).preferencias['tema'], 'ambar');

    await File(ruta('soporte/ubicacion.json')).writeAsString('roto');
    await expectLater(
      nuevaUbicacion().cargar(),
      throwsA(isA<UbicacionNoDisponible>()),
    );
  });

  group('Interfaz', () {
    setUpAll(GestorIdiomas.instancia.cargar);

    Future<(_UbicacionMemoria, ControladorBoveda)> montar(
      WidgetTester tester,
      String carpeta,
      List<String> abiertas,
    ) async {
      final falsa = _UbicacionMemoria();
      final c = ControladorBoveda(RepositorioMemoria());
      await c.inicializar();
      final sincronizacion = GestorSincronizacion(c);
      addTearDown(() {
        sincronizacion.dispose();
        c.dispose();
      });
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PanelUbicacion(
                ubicacion: falsa,
                controlador: c,
                sincronizacion: sincronizacion,
                alAbrirBoveda: (ruta) async => abiertas.add(ruta),
                elegirCarpeta: () async => carpeta,
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('cambiar-ubicacion')));
      await tester.pumpAndSettle();
      return (falsa, c);
    }

    testWidgets('Confirma antes de trasladar', (tester) async {
      final (falsa, c) = await montar(tester, '/vacia', []);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(falsa.traslados, isEmpty);
      await tester.tap(find.byKey(const Key('cambiar-ubicacion')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Cambiar ubicación'));
      await tester.pumpAndSettle();
      expect(falsa.traslados, [('/vacia', false)]);
      expect(find.textContaining('/fabrica'), findsOneWidget);
      expect(find.text('Copiando la bóveda…'), findsNothing);
      expect(c.estadoGuardado, EstadoGuardado.guardado);
    });

    testWidgets('Un espacio elige su carpeta y vuelve con los demás', (
      p,
    ) async {
      final (falsa, c) = await montar(p, '/vacia', []);
      await p.tap(find.text('Cancelar'));
      await p.pumpAndSettle();
      c.crearEspacio('Trabajo');
      final id = c.espacioActivo;
      await p.tap(find.byKey(const Key('cambiar-ubicacion')));
      await p.pumpAndSettle();
      await p.tap(find.text('Cancelar'));
      await p.pumpAndSettle();
      final elegir = find.text('Elegir carpeta');
      await p.ensureVisible(elegir);
      await p.tap(elegir);
      await p.pumpAndSettle();
      expect(find.textContaining('«Trabajo» se moverán'), findsOneWidget);
      await p.tap(find.widgetWithText(FilledButton, 'Cambiar ubicación'));
      await p.pumpAndSettle();
      expect(falsa.espacios, {id: '/vacia'});
      final reunir = find.text('Guardar con los demás');
      await p.ensureVisible(reunir);
      await p.tap(reunir);
      await p.pumpAndSettle();
      await p.tap(find.widgetWithText(FilledButton, 'Guardar con los demás'));
      await p.pumpAndSettle();
      expect(falsa.espacios, isEmpty);
      expect(p.takeException(), isNull);
    });

    testWidgets('Con una bóveda, abre o sustituye', (tester) async {
      final abiertas = <String>[];
      final (falsa, _) = await montar(tester, '/llena', abiertas);
      await tester.tap(find.text('Abrir esa bóveda'));
      await tester.pumpAndSettle();
      expect(abiertas, ['/llena']);
      await tester.tap(find.byKey(const Key('cambiar-ubicacion')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sustituir por la actual'));
      await tester.pumpAndSettle();
      expect(falsa.traslados, [('/llena', true)]);
      expect(tester.takeException(), isNull);
    });
  });
}

class _TrasladoFallido implements TrasladoBoveda {
  _TrasladoFallido(this.real);
  final TrasladoBoveda real;
  @override
  RepositorioBoveda get repositorio => real.repositorio;
  @override
  Future<void> copiar(Boveda boveda) => real.copiar(boveda);
  @override
  Future<void> confirmar(Boveda boveda) =>
      throw const FormatException('La copia de la bóveda no está completa.');
  @override
  Future<void> deshacer() => real.deshacer();
}

class _UbicacionMemoria implements UbicacionBoveda, TrasladoBoveda {
  final traslados = <(String, bool)>[];
  @override
  String actual = '/fabrica';
  @override
  String get predeterminada => '/fabrica';
  @override
  bool get personalizada => actual != predeterminada;
  @override
  Future<DestinoBoveda> examinar(String carpeta) async =>
      (ruta: carpeta, tieneBoveda: carpeta == '/llena');
  @override
  Future<TrasladoBoveda> preparar(
    String ruta, {
    required bool sustituir,
  }) async {
    traslados.add((ruta, sustituir));
    actual = ruta;
    return this;
  }

  @override
  Future<RepositorioBoveda> abrir(String ruta) async => RepositorioMemoria();
  @override
  Future<void> olvidar() async => actual = predeterminada;
  @override
  final RepositorioBoveda repositorio = RepositorioMemoria();
  @override
  String? carpetaEspacio(String id) => espacios[id];
  final espacios = <String, String>{};
  @override
  Future<TrasladoBoveda> prepararEspacio(
    String id,
    String? ruta, {
    bool sustituir = false,
  }) async {
    ruta == null ? espacios.remove(id) : espacios[id] = ruta;
    return this;
  }

  @override
  Future<void> copiar(Boveda boveda) => repositorio.guardar(boveda);
  @override
  Future<void> confirmar(Boveda boveda) async {}
  @override
  Future<void> deshacer() async {}
}
