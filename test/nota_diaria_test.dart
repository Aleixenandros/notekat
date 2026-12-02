// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  var ahora = DateTime(2026, 3, 9, 8, 5);
  setUp(() => ahora = DateTime(2026, 3, 9, 8, 5));

  Future<ControladorBoveda> controlador() async {
    final c = ControladorBoveda(RepositorioMemoria(), reloj: () => ahora);
    await c.inicializar();
    addTearDown(c.dispose);
    return c;
  }

  test('La nota de hoy se crea una vez, con la fecha como título', () async {
    final c = await controlador();
    final antes = c.notasActivas.length;
    final hoy = c.abrirNotaDiaria();
    expect(hoy.titulo, '2026-03-09');
    expect(hoy.carpeta, 'Diario');
    expect(hoy.contenido, isEmpty);
    expect(c.carpetas, contains('Diario'));
    expect(c.notaSeleccionada!.id, hoy.id);

    // Más tarde, el mismo día, se vuelve a la misma nota.
    c.actualizarContenido(hoy.id, 'Reunión a las diez.');
    c.crearNota(titulo: 'Otra');
    ahora = DateTime(2026, 3, 9, 23, 59);
    final otraVez = c.abrirNotaDiaria();
    expect(otraVez.id, hoy.id);
    expect(otraVez.contenido, 'Reunión a las diez.');
    expect(c.notaSeleccionada!.id, hoy.id);
    expect(c.notasActivas, hasLength(antes + 2));

    // Al día siguiente, otra.
    ahora = DateTime(2026, 3, 10, 0, 1);
    final manana = c.abrirNotaDiaria();
    expect(manana.titulo, '2026-03-10');
    expect(manana.id, isNot(hoy.id));
    expect(manana.creadaEl, ahora);
  });

  test('Usa la carpeta y la plantilla elegidas', () async {
    final c = await controlador();
    c.configurar('diario_carpeta', ' Trabajo / Bitácora ');
    c.configurar(
      'diario_plantilla',
      '# {{titulo}}\n\nEmpezada a las {{hora}} del {{fecha}}.\n\n## Hecho\n',
    );
    final hoy = c.abrirNotaDiaria();
    expect(hoy.carpeta, 'Trabajo/Bitácora');
    expect(
      hoy.contenido,
      '# 2026-03-09\n\nEmpezada a las 08:05 del 2026-03-09.\n\n## Hecho\n',
    );
    expect(c.carpetas, contains('Trabajo/Bitácora'));
  });

  test('Sin carpeta queda suelta, y reutiliza la que ya existe', () async {
    final c = await controlador();
    c.configurar('diario_carpeta', '');
    expect(c.abrirNotaDiaria().carpeta, isEmpty);

    // La carpeta ya creada manda sobre las mayúsculas de la preferencia.
    c.anadirCarpeta('diario');
    c.configurar('diario_carpeta', 'Diario');
    ahora = DateTime(2026, 3, 10, 9);
    expect(c.abrirNotaDiaria().carpeta, 'diario');
    expect(
      c.carpetas.where((carpeta) => carpeta.toLowerCase() == 'diario'),
      hasLength(1),
    );
  });

  test('Una nota de hoy en la papelera no impide crear otra', () async {
    final c = await controlador();
    final hoy = c.abrirNotaDiaria();
    c.enviarPapelera(hoy.id);
    final nueva = c.abrirNotaDiaria();
    expect(nueva.eliminada, isFalse);
    expect(nueva.titulo, '2026-03-09');
    expect(nueva.id, isNot(hoy.id));
  });

  group('En la interfaz', () {
    Future<ControladorBoveda> preparar(WidgetTester p, Size tamano) async {
      p.view.devicePixelRatio = 1;
      p.view.physicalSize = tamano;
      addTearDown(p.view.reset);
      GestorIdiomas.instancia.actual = 'es';
      final c = await controlador();
      await p.pumpWidget(AplicacionNotekat(controller: c));
      await p.pumpAndSettle();
      return c;
    }

    testWidgets('El botón del calendario abre la nota de hoy', (p) async {
      final c = await preparar(p, const Size(1280, 800));
      await p.tap(find.byKey(const Key('nota-de-hoy')));
      await p.pumpAndSettle();
      expect(c.notaSeleccionada!.titulo, '2026-03-09');
      expect(find.byKey(const Key('markdown-editor')), findsOneWidget);
      // Su carpeta queda desplegada: la nota se ve en la bóveda.
      expect(find.text('Diario'), findsWidgets);
      expect(find.text('2026-03-09'), findsWidgets);

      // Lista para escribir: el teclado ya está en ella.
      TextField editor() =>
          p.widget<TextField>(find.byKey(const Key('markdown-editor')));
      expect(editor().focusNode!.hasFocus, isTrue);
      p.testTextInput.enterText('Primera línea.');
      await p.pumpAndSettle();
      expect(c.notaSeleccionada!.contenido, 'Primera línea.');

      // Al volver desde otra nota, el cursor espera al final de lo escrito.
      final id = c.notaSeleccionada!.id;
      final larga = List.generate(120, (i) => 'Apunte $i.').join('\n');
      c.actualizarContenido(id, larga);
      c.crearNota(titulo: 'Otra');
      await p.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('nota-de-hoy')));
      await p.pumpAndSettle();
      expect(c.notaSeleccionada!.id, id);
      expect(editor().focusNode!.hasFocus, isTrue);
      expect(editor().controller!.selection.baseOffset, larga.length);
      expect(editor().controller!.selection.isCollapsed, isTrue);
      // El final queda a la vista, no el principio de la nota.
      final desplazamiento = Scrollable.of(
        p.element(find.byKey(const Key('markdown-editor'))),
      ).position;
      expect(
        desplazamiento.pixels,
        greaterThan(desplazamiento.maxScrollExtent - 60),
      );

      // Se abre para apuntar: desde la lectura pasa a edición…
      c.cambiarModoEditor(ModoEditor.leer);
      await p.pumpAndSettle();
      expect(find.byKey(const Key('markdown-editor')), findsNothing);
      await p.tap(find.byKey(const Key('nota-de-hoy')));
      await p.pumpAndSettle();
      expect(c.modoEditor, ModoEditor.editar);
      expect(editor().focusNode!.hasFocus, isTrue);
      expect(editor().controller!.selection.baseOffset, larga.length);

      // …y con la pantalla dividida, sigue dividida.
      c.cambiarModoEditor(ModoEditor.dividir);
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('nota-de-hoy')));
      await p.pumpAndSettle();
      expect(c.modoEditor, ModoEditor.dividir);
      expect(editor().focusNode!.hasFocus, isTrue);
      expect(p.takeException(), isNull);
    });

    testWidgets('Ctrl+D abre la nota de hoy, también sin foco', (p) async {
      final c = await preparar(p, const Size(1280, 800));
      c.cambiarModoEditor(ModoEditor.leer);
      await p.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await p.pumpAndSettle();
      Future<void> atajo() async {
        await p.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await p.sendKeyEvent(LogicalKeyboardKey.keyD);
        await p.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await p.pumpAndSettle();
      }

      final antes = c.notasActivas.length;
      await atajo();
      expect(c.notaSeleccionada!.titulo, '2026-03-09');
      expect(c.notasActivas, hasLength(antes + 1));
      // Con el cursor ya en la nota, repetirlo no crea otra.
      await atajo();
      expect(c.notasActivas, hasLength(antes + 1));
      expect(p.takeException(), isNull);
    });

    testWidgets('En el móvil se abre desde la bóveda y la cierra', (p) async {
      final c = await preparar(p, const Size(390, 844));
      await p.tap(find.byTooltip('Abrir bóveda'));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('nota-de-hoy')));
      await p.pumpAndSettle();
      expect(c.notaSeleccionada!.titulo, '2026-03-09');
      expect(find.byType(Drawer), findsNothing);
      expect(p.takeException(), isNull);
    });

    testWidgets('Opciones → Escritura guarda la carpeta y la plantilla', (
      p,
    ) async {
      final c = await preparar(p, const Size(1280, 800));
      await p.tap(find.byTooltip('Opciones'));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('opciones-escritura')));
      await p.pumpAndSettle();
      expect(find.text('Nota diaria'), findsOneWidget);
      expect(
        p
            .widget<TextField>(find.byKey(const Key('carpeta-diario')))
            .controller!
            .text,
        'Diario',
      );
      await p.enterText(find.byKey(const Key('carpeta-diario')), 'Bitácora');
      await p.enterText(
        find.byKey(const Key('plantilla-diario')),
        '## {{fecha}}\n',
      );
      await p.pumpAndSettle();
      expect(c.carpetaDiario, 'Bitácora');
      expect(c.plantillaDiario, '## {{fecha}}\n');

      expect(c.sugerenciasEditor, isTrue);
      await p.tap(find.byKey(const Key('sugerencias-editor-opcion')));
      await p.pumpAndSettle();
      expect(c.sugerenciasEditor, isFalse);

      final hoy = c.abrirNotaDiaria();
      expect(hoy.carpeta, 'Bitácora');
      expect(hoy.contenido, '## 2026-03-09\n');
      expect(p.takeException(), isNull);
    });
  });
}
