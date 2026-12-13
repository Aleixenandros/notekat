// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/foundation.dart' show Key, ValueKey;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/controles_ventana.dart';
import 'package:notekat/interfaz/ventana_escritorio.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const canal = MethodChannel('window_manager');
  final llamadas = <String>[];

  setUpAll(() => GestorIdiomas.instancia.cargar());
  setUp(() {
    llamadas.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, (llamada) async {
          llamadas.add(llamada.method);
          return false;
        });
  });
  tearDown(() {
    VentanaEscritorio.instancia.activa = false;
    VentanaEscritorio.instancia.maximizada = false;
    VentanaEscritorio.instancia.antesDeCerrar = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, null);
  });

  test(
    'El cierre espera el guardado y evita solicitudes simultáneas',
    () async {
      final ventana = VentanaEscritorio();
      final guardado = Completer<bool>();
      ventana.antesDeCerrar = () => guardado.future;
      final cierre = ventana.cerrar();
      await ventana.cerrar();
      expect(llamadas, isEmpty);
      guardado.complete(true);
      await cierre;
      expect(llamadas, ['destroy']);
      ventana.dispose();
    },
  );

  test('Recuerda el tamaño anterior a maximizar', () async {
    var maximizada = false;
    var ancho = 1111.0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          canal,
          (llamada) async => switch (llamada.method) {
            'isMaximized' => maximizada,
            'getBounds' => {
              'x': 0.0,
              'y': 0.0,
              'width': ancho,
              'height': 777.0,
            },
            _ => false,
          },
        );
    final escritos = <Map<String, dynamic>>[];
    final ventana = VentanaEscritorio(
      leer: () async => null,
      escribir: (datos) async => escritos.add(datos),
    )..activa = true;
    ventana.onWindowResize();
    ventana.onWindowResize();
    await Future<void>.delayed(const Duration(milliseconds: 700));
    expect(escritos, [
      {'ancho': 1111.0, 'alto': 777.0, 'maximizada': false},
    ]);
    maximizada = true;
    ancho = 1920;
    await ventana.cerrar();
    expect(escritos.last, {'ancho': 1111.0, 'alto': 777.0, 'maximizada': true});
    ventana.dispose();
  });

  test('El tamaño recordado cabe en la pantalla y no baja del mínimo', () {
    Size? leer(Object? ancho, Object? alto, [Size? pantalla]) =>
        VentanaEscritorio.tamanoRecordado({
          'ancho': ancho,
          'alto': alto,
        }, pantalla);
    expect(leer(1000, 700), const Size(1000, 700));
    expect(leer(3000, 100, const Size(1366, 768)), const Size(1366, 480));
    expect(leer('x', 700), isNull);
    expect(leer(double.nan, 700), isNull);
    expect(VentanaEscritorio.tamanoRecordado(null, null), isNull);
  });

  testWidgets('Los controles funcionan y un fallo al guardar impide cerrar', (
    probador,
  ) async {
    probador.view.devicePixelRatio = 1;
    probador.view.physicalSize = const Size(1280, 720);
    addTearDown(probador.view.resetPhysicalSize);
    addTearDown(probador.view.resetDevicePixelRatio);
    final repositorio = RepositorioMemoria();
    final controlador = ControladorBoveda(repositorio);
    await controlador.inicializar();
    addTearDown(controlador.dispose);
    final ventana = VentanaEscritorio.instancia;
    ventana.activa = true;
    await probador.pumpWidget(AplicacionNotekat(controller: controlador));
    await probador.pumpAndSettle();
    final pestana = find.byKey(
      ValueKey('pestana-${controlador.notaSeleccionada!.id}'),
    );
    expect(probador.getTopLeft(pestana).dy, 0);
    expect(probador.getRect(pestana).bottom, 36);
    await probador.tap(pestana);
    await probador.pumpAndSettle();
    expect(llamadas, isNot(contains('startDragging')));
    await probador.drag(
      find.ancestor(
        of: find.byKey(const Key('arrastre-cabecera')),
        matching: find.byType(ZonaArrastreVentana),
      ),
      const Offset(40, 0),
    );
    await probador.pumpAndSettle();
    expect(llamadas, contains('startDragging'));
    llamadas.clear();
    await probador.drag(
      find.ancestor(
        of: find.byKey(const Key('espacio-libre-pestanas')),
        matching: find.byType(ZonaArrastreVentana),
      ),
      const Offset(40, 0),
    );
    await probador.pumpAndSettle();
    expect(llamadas, contains('startDragging'));
    await probador.tap(find.byTooltip('Minimizar'));
    await probador.tap(find.byTooltip('Maximizar'));
    await probador.pumpAndSettle();
    expect(llamadas, containsAll(['minimize', 'maximize']));
    ventana.onWindowMaximize();
    await probador.pumpAndSettle();
    expect(find.byTooltip('Restaurar ventana'), findsOneWidget);

    await probador.tap(find.byKey(const Key('activar-concentracion')));
    await probador.pumpAndSettle();
    expect(find.byKey(const Key('cabecera-concentracion')), findsOneWidget);
    expect(find.byTooltip('Minimizar'), findsOneWidget);
    expect(find.byTooltip('Restaurar ventana'), findsOneWidget);
    expect(find.byTooltip('Cerrar'), findsOneWidget);

    repositorio.fallar = true;
    final borrador = controlador.crearNota(contenido: 'Sin guardar');
    await probador.pumpAndSettle();
    await probador.tap(find.byTooltip('Cerrar'));
    await probador.pumpAndSettle();
    expect(llamadas, isNot(contains('destroy')));
    // Se dice por qué no se cierra y se ofrece reintentar (AUD-34).
    final aviso = find.byKey(const Key('cierre-sin-guardar'));
    // La banda de error de la pantalla tiene su propio «Reintentar».
    final reintentar = find.descendant(
      of: aviso,
      matching: find.text('Reintentar'),
    );
    expect(aviso, findsOneWidget);
    expect(
      find.descendant(of: aviso, matching: find.textContaining('Disco lleno')),
      findsOneWidget,
    );
    // Reintentar con el fallo todavía ahí vuelve a preguntar.
    await probador.tap(reintentar);
    await probador.pumpAndSettle();
    expect(aviso, findsOneWidget);
    expect(llamadas, isNot(contains('destroy')));
    // Seguir en Notekat conserva el borrador.
    await probador.tap(find.text('Seguir en Notekat'));
    await probador.pumpAndSettle();
    expect(aviso, findsNothing);
    expect(llamadas, isNot(contains('destroy')));
    expect(controlador.notaPorId(borrador.id)!.contenido, 'Sin guardar');
    expect(
      find.textContaining('No se han guardado los últimos cambios.'),
      findsOneWidget,
    );
    // Con el disco de vuelta, reintentar guarda y cierra.
    await probador.tap(find.byTooltip('Cerrar'));
    await probador.pumpAndSettle();
    repositorio.fallar = false;
    await probador.tap(reintentar);
    await probador.pumpAndSettle();
    expect(llamadas.where((llamada) => llamada == 'destroy'), hasLength(1));
    expect(
      repositorio.guardada!.notas.map((nota) => nota.contenido),
      contains('Sin guardar'),
    );
    expect(probador.takeException(), isNull);
  });
}
