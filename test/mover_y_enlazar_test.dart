// ignore_for_file: deprecated_member_use
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/apertura_rapida.dart';
import 'package:notekat/interfaz/modulos/panel_plugins.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());
  late List<String> copiados;

  Future<ControladorBoveda> preparar(
    WidgetTester p, {
    bool movil = false,
    bool otroEspacio = true,
  }) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = movil ? const Size(390, 844) : const Size(1440, 1000);
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    copiados = [];
    p.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (llamada) async {
        if (llamada.method == 'Clipboard.setData') {
          copiados.add((llamada.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => p.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final repositorio = RepositorioMemoria()
      ..guardada = Boveda(
        notas: [
          for (final (indice, (id, carpeta)) in const [
            ('uno', 'Proyecto'),
            ('dos', 'Proyecto/Actas'),
            ('tres', ''),
          ].indexed)
            Nota(
              id: id,
              titulo: 'Nota $id',
              contenido: 'Contenido $id',
              creadaEl: DateTime(2026),
              modificadaEl: DateTime(2026, 1, indice + 1),
              carpeta: carpeta,
            ),
        ],
        carpetas: ['Proyecto', 'Proyecto/Actas'],
        idSeleccionada: 'tres',
      );
    final c = ControladorBoveda(repositorio);
    await c.inicializar();
    addTearDown(c.dispose);
    if (otroEspacio) {
      c.crearEspacio('Archivo');
      c.cambiarEspacio('');
    }
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    return c;
  }

  Future<void> menu(WidgetTester p, String clave) async {
    await p.tap(
      find.byKey(ValueKey(clave)),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await p.pumpAndSettle();
  }

  Future<void> elegir(WidgetTester p, String texto) async {
    final accion = find.widgetWithText(MenuItemButton, texto);
    await p.tap(
      accion.evaluate().isNotEmpty ? accion.first : find.text(texto).last,
    );
    await p.pumpAndSettle();
  }

  Future<void> comando(WidgetTester p, String texto) async {
    await p.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await p.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await p.sendKeyEvent(LogicalKeyboardKey.keyP);
    await p.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await p.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await p.pumpAndSettle();
    await p.enterText(find.byKey(const Key('apertura-rapida')), '>$texto');
    await p.pumpAndSettle();
  }

  testWidgets('Una carpeta se lleva a otro espacio desde su menú', (p) async {
    final c = await preparar(p);
    final archivo = c.espacios.last;
    await menu(p, 'carpeta-Proyecto');
    await p.tap(find.widgetWithText(SubmenuButton, 'Mover a otro espacio'));
    await p.pumpAndSettle();
    await elegir(p, 'Archivo');

    expect(c.carpetas, isEmpty);
    expect(c.notasActivas.map((n) => n.id), ['tres']);
    expect(find.byKey(const ValueKey('carpeta-Proyecto')), findsNothing);
    expect(c.carpetasDe(archivo.id), ['Proyecto', 'Proyecto/Actas']);
    expect(c.notaPorId('dos')!.espacio, archivo.id);
    expect(c.notaPorId('dos')!.carpeta, 'Proyecto/Actas');

    // El aviso dice adónde ha ido y lleva hasta allí.
    expect(find.text('Movido a «Archivo».'), findsOneWidget);
    await p.tap(find.widgetWithText(SnackBarAction, 'Abrir'));
    await p.pumpAndSettle();
    expect(c.espacioActivo, archivo.id);
    expect(find.byKey(const ValueKey('carpeta-Proyecto')), findsOneWidget);
    expect(p.takeException(), isNull);
  });

  testWidgets('Sin otro espacio no se ofrece llevarse nada', (p) async {
    final c = await preparar(p, otroEspacio: false);
    await menu(p, 'carpeta-Proyecto');
    expect(find.text('Mover carpeta'), findsOneWidget);
    expect(find.text('Mover a otro espacio'), findsNothing);
    await p.tapAt(const Offset(1200, 900));
    await p.pumpAndSettle();
    await menu(p, 'nota-tres');
    expect(find.text('Mover a carpeta'), findsOneWidget);
    expect(find.text('Mover a otro espacio'), findsNothing);
    await p.tapAt(const Offset(1200, 900));
    await p.pumpAndSettle();

    await comando(p, 'mover la nota');
    expect(find.textContaining('Mover la nota al espacio'), findsNothing);
    expect(c.espacios, hasLength(1));
    expect(p.takeException(), isNull);
  });

  testWidgets('Copiar enlace interno dice qué ha copiado y para qué', (
    p,
  ) async {
    await preparar(p);
    await menu(p, 'nota-uno');
    expect(find.text('Copiar enlace'), findsNothing);
    await p.tap(find.byKey(const Key('copiar-enlace')));
    await p.pumpAndSettle();
    expect(copiados, ['[[Nota uno]]']);
    expect(
      find.text(
        'Copiado [[Nota uno]]. Pégalo en otra nota para enlazarla con esta.',
      ),
      findsOneWidget,
    );
    expect(p.takeException(), isNull);
  });

  testWidgets('Los comandos mueven la nota, copian su enlace y abren Plugins', (
    p,
  ) async {
    final c = await preparar(p);
    final archivo = c.espacios.last;
    await comando(p, 'copiar enlace');
    await p.testTextInput.receiveAction(TextInputAction.done);
    await p.pumpAndSettle();
    expect(find.byType(AperturaRapida), findsNothing);
    expect(copiados, ['[[Nota tres]]']);

    await comando(p, 'mover la nota archivo');
    expect(find.text('Mover la nota al espacio «Archivo»'), findsOneWidget);
    await p.testTextInput.receiveAction(TextInputAction.done);
    await p.pumpAndSettle();
    expect(c.notaPorId('tres')!.espacio, archivo.id);
    expect(find.text('Movido a «Archivo».'), findsOneWidget);

    await comando(p, 'plugins');
    await p.testTextInput.receiveAction(TextInputAction.done);
    await p.pumpAndSettle();
    expect(find.byType(PanelPlugins), findsOneWidget);
    expect(find.byKey(const Key('importar-plugin')), findsOneWidget);
    expect(p.takeException(), isNull);
  });

  testWidgets('En el móvil el aviso del enlace no queda tras la bóveda', (
    p,
  ) async {
    await preparar(p, movil: true);
    await p.tap(find.byTooltip('Abrir bóveda'));
    await p.pumpAndSettle();
    await p.longPress(find.byKey(const ValueKey('nota-uno')));
    await p.pumpAndSettle();
    await p.tap(find.text('Copiar enlace interno').last);
    await p.pumpAndSettle();
    expect(copiados, ['[[Nota uno]]']);
    expect(find.byType(Drawer), findsNothing);
    expect(find.textContaining('Pégalo en otra nota'), findsOneWidget);
    expect(p.takeException(), isNull);
  });
}
