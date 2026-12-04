// ignore_for_file: deprecated_member_use
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  Future<ControladorBoveda> preparar(
    WidgetTester probador, {
    Size tamano = const Size(1440, 900),
    String contenido = 'Texto',
    Map<String, dynamic> preferencias = const {},
  }) async {
    probador.view.devicePixelRatio = 1;
    probador.view.physicalSize = tamano;
    addTearDown(probador.view.resetPhysicalSize);
    addTearDown(probador.view.resetDevicePixelRatio);
    GestorIdiomas.instancia.actual = 'es';
    final c = ControladorBoveda(
      RepositorioMemoria()
        ..guardada = Boveda(
          notas: [
            Nota(
              id: 'una',
              titulo: 'Nota una',
              contenido: contenido,
              creadaEl: DateTime(2026),
              modificadaEl: DateTime(2026),
            ),
          ],
          carpetas: ['Proyecto'],
          idSeleccionada: 'una',
          preferencias: preferencias,
        ),
    );
    await c.inicializar();
    addTearDown(c.dispose);
    await probador.pumpWidget(AplicacionNotekat(controller: c));
    await probador.pumpAndSettle();
    return c;
  }

  Future<void> derecho(
    WidgetTester probador,
    Offset punto, {
    Duration pausa = Duration.zero,
  }) async {
    final gesto = await probador.startGesture(
      punto,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await probador.pump(pausa);
    await gesto.up();
    await probador.pumpAndSettle();
  }

  Offset hueco(WidgetTester probador) =>
      probador.getRect(find.byKey(const Key('arbol-notas'))).bottomCenter -
      const Offset(0, 30);

  testWidgets('Selector: crear un espacio, cambiar y eliminar', (p) async {
    final c = await preparar(p);
    await p.tap(find.byKey(const Key('selector-espacio')));
    await p.pumpAndSettle();
    expect(find.text('Eliminar espacio'), findsNothing);
    await p.tap(find.text('Nuevo espacio'));
    await p.pumpAndSettle();
    await p.enterText(find.byType(TextField).last, 'Trabajo');
    await p.tap(find.text('Guardar'));
    await p.pumpAndSettle();
    expect(find.text('Trabajo'), findsOneWidget);
    expect(find.text('Nota una'), findsNothing);
    await p.tap(find.byTooltip('Tareas'));
    await p.pumpAndSettle();
    await p.tap(find.byKey(const Key('selector-espacio')));
    await p.pumpAndSettle();
    await p.tap(find.byKey(const ValueKey('espacio-')));
    await p.pumpAndSettle();
    expect(c.espacioActivo, '');
    c.cambiarEspacio(c.espacios.last.id);
    await p.pumpAndSettle();
    await p.tap(find.byKey(const Key('selector-espacio')));
    await p.pumpAndSettle();
    await p.tap(find.text('Eliminar espacio'));
    await p.pumpAndSettle();
    await p.tap(find.text('Conservar el contenido'));
    await p.pumpAndSettle();
    expect(c.espacios, hasLength(1));
    expect(p.takeException(), isNull);
  });

  testWidgets('El botón derecho en la columna crea carpetas y tareas', (
    p,
  ) async {
    final c = await preparar(p);
    await derecho(p, hueco(p));
    await p.tap(find.widgetWithText(MenuItemButton, 'Nueva carpeta'));
    await p.pumpAndSettle();
    await p.enterText(find.byType(TextField).last, '🚀 Viajes');
    await p.tap(find.text('Guardar'));
    await p.pumpAndSettle();
    expect(c.carpetas, contains('🚀 Viajes'));
    expect(c.arbolVisible, isTrue);
    await derecho(p, hueco(p));
    await p.tap(find.widgetWithText(MenuItemButton, 'Nueva tarea'));
    await p.pumpAndSettle();
    await p.enterText(find.byType(TextField).last, 'Comprar');
    await p.tap(find.text('Guardar'));
    await p.pumpAndSettle();
    expect(c.tareas.single.titulo, 'Comprar');
    await p.tap(find.text('Ver tareas'));
    await p.pumpAndSettle();
    expect(find.text('Comprar'), findsOneWidget);
  });

  testWidgets('Sobre una fila prevalece su menú, aunque se mantenga pulsado', (
    p,
  ) async {
    await preparar(p);
    for (final pausa in [Duration.zero, const Duration(milliseconds: 300)]) {
      await derecho(
        p,
        p.getCenter(find.byKey(const ValueKey('nota-una'))),
        pausa: pausa,
      );
      expect(find.widgetWithText(MenuItemButton, 'Renombrar'), findsOneWidget);
      expect(
        find.widgetWithText(MenuItemButton, 'Nuevo espacio'),
        findsNothing,
      );
      await p.tapAt(const Offset(900, 700));
      await p.pumpAndSettle();
    }
  });

  testWidgets('Las casillas se marcan al pulsarlas en la lectura', (p) async {
    final c = await preparar(p, contenido: '- [ ] uno\n- [x] dos');
    await p.tap(find.byKey(const ValueKey('casilla-0')));
    await p.pumpAndSettle();
    expect(c.notaPorId('una')!.contenido, '- [x] uno\n- [x] dos');
    expect(c.modoEditor, ModoEditor.leer);
    await p.tap(find.byKey(const ValueKey('casilla-1')));
    await p.pumpAndSettle();
    expect(c.notaPorId('una')!.contenido, '- [x] uno\n- [ ] dos');
    c.enviarPapelera('una');
    c.seleccionarNota('una');
    await p.pumpAndSettle();
    await p.tap(find.byKey(const ValueKey('casilla-0')), warnIfMissed: false);
    expect(c.notaPorId('una')!.contenido, '- [x] uno\n- [ ] dos');
  });

  testWidgets('Al editar, el título se desplaza con el texto', (p) async {
    final c = await preparar(p, contenido: 'línea\n' * 200);
    c.cambiarModoEditor(ModoEditor.editar);
    await p.pumpAndSettle();
    final titulo = find.byWidgetPredicate(
      (w) => w is Text && w.data == 'Nota una' && w.style?.fontSize == 30,
    );
    expect(titulo.hitTestable(), findsOneWidget);
    await p.sendEventToBinding(
      PointerScrollEvent(
        position: const Offset(900, 500),
        scrollDelta: const Offset(0, 600),
      ),
    );
    await p.pumpAndSettle();
    expect(titulo.hitTestable(), findsNothing);
    // Un texto corto se puede pulsar en toda la altura visible.
    c.actualizarContenido('una', 'corto');
    await p.pumpAndSettle();
    expect(
      p.getSize(find.byKey(const Key('markdown-editor'))).height,
      greaterThan(500),
    );
    expect(p.takeException(), isNull);
  });

  testWidgets('Emoticono en el cuerpo y en el título', (p) async {
    final c = await preparar(p);
    c.cambiarModoEditor(ModoEditor.editar);
    await p.pumpAndSettle();
    await p.tap(find.byTooltip('Insertar emoticono'));
    await p.pumpAndSettle();
    await p.tap(find.text('😀'));
    await p.pumpAndSettle();
    expect(c.notaPorId('una')!.contenido, '😀Texto');
    await p.tap(find.text('Nota una').last);
    await p.pumpAndSettle();
    final boton = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byTooltip('Insertar emoticono'),
    );
    if (boton.evaluate().isNotEmpty) {
      await p.tap(boton);
      await p.pumpAndSettle();
      await p.tap(find.byTooltip('Símbolos'));
      await p.pumpAndSettle();
      await p.tap(find.text('✅'));
      await p.pumpAndSettle();
      await p.tap(find.text('Guardar'));
      await p.pumpAndSettle();
      expect(c.notaPorId('una')!.titulo, contains('✅'));
    } else {
      fail('El diálogo de título no ofrece emoticonos.');
    }
    expect(p.takeException(), isNull);
  });

  testWidgets('La papelera se vacía tras confirmar', (p) async {
    final c = await preparar(p);
    c.enviarPapelera('una');
    c.cambiarFiltro(FiltroNotas.papelera);
    await p.pumpAndSettle();
    await p.tap(find.byTooltip('Vaciar papelera'));
    await p.pumpAndSettle();
    await p.tap(find.text('Cancelar'));
    await p.pumpAndSettle();
    expect(c.notas, hasLength(1));
    await derecho(p, p.getCenter(find.byKey(const ValueKey('nota-una'))));
    await p.tap(find.text('Eliminar definitivamente'));
    await p.pumpAndSettle();
    await p.tap(find.widgetWithText(FilledButton, 'Eliminar'));
    await p.pumpAndSettle();
    expect(c.notas, isEmpty);
  });

  testWidgets('Pie: desactivada lleva a Plugins; activada muestra el estado', (
    p,
  ) async {
    final c = await preparar(p);
    expect(find.text('Solo en este dispositivo'), findsOneWidget);
    expect(find.byKey(const Key('sincronizar-ahora')), findsNothing);
    await p.tap(find.byKey(const Key('pie-sincronizacion')));
    await p.pumpAndSettle();
    await p.tap(find.byKey(const Key('activar-plugin-sincronizacion')));
    await p.pumpAndSettle();
    expect(find.byKey(const Key('opciones-sincronizacion')), findsOneWidget);
    await p.tap(find.byKey(const Key('configurar-sincronizacion')));
    await p.pumpAndSettle();
    await p.scrollUntilVisible(
      find.byKey(const Key('sinc-restablecer')),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('30 segundos'), findsOneWidget);
    expect(find.text('5 minutos'), findsOneWidget);
    await p.ensureVisible(find.byKey(const ValueKey('sinc_al_cerrar')));
    await p.pumpAndSettle();
    await p.tap(find.byKey(const ValueKey('sinc_al_cerrar')));
    await p.pumpAndSettle();
    expect(c.preferencias['sinc_al_cerrar'], isFalse);
    await p.ensureVisible(find.byKey(const Key('sinc-restablecer')));
    await p.pumpAndSettle();
    await p.tap(find.byKey(const Key('sinc-restablecer')));
    await p.pumpAndSettle();
    expect(c.preferencias['sinc_al_cerrar'], isTrue);
    await p.tap(find.byTooltip('Notas'));
    await p.pumpAndSettle();
    expect(find.text('WebDAV'), findsOneWidget);
    expect(find.text('Sin configurar'), findsOneWidget);
    await p.tap(find.byKey(const Key('sincronizar-ahora')));
    await p.pumpAndSettle();
    expect(find.text('URL de la carpeta WebDAV'), findsOneWidget);
    c.configurar('webdav_url', 'https://nas.example/notas');
    c.configurar('ultima_sincronizacion', DateTime.now().toIso8601String());
    await p.tap(find.byTooltip('Notas'));
    await p.pumpAndSettle();
    expect(find.textContaining('Sincronizado · hoy'), findsOneWidget);
    c.actualizarContenido('una', 'Cambio');
    // El pie se pone al día al dejar de escribir.
    await p.pump(const Duration(milliseconds: 300));
    await p.pumpAndSettle();
    expect(find.textContaining('Cambios pendientes'), findsOneWidget);
    expect(p.takeException(), isNull);
  });

  testWidgets('Quien ya sincronizaba conserva la sincronización activada', (
    p,
  ) async {
    final c = await preparar(
      p,
      tamano: const Size(390, 844),
      preferencias: {'ultima_sincronizacion': '2026-01-01T00:00:00.000'},
    );
    expect(c.sincronizacionHabilitada, isTrue);
    await p.tap(find.byTooltip('Abrir bóveda'));
    await p.pumpAndSettle();
    expect(find.byKey(const Key('sincronizar-ahora')), findsOneWidget);
    expect(p.takeException(), isNull);
  });
}
