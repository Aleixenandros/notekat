// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  Future<ControladorBoveda> abrir(WidgetTester p, Size tamano) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = tamano;
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final c = ControladorBoveda(RepositorioMemoria());
    await c.inicializar();
    addTearDown(c.dispose);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    return c;
  }

  Brightness brillo(WidgetTester p) =>
      Theme.of(p.element(find.byType(Scaffold).first)).brightness;

  testWidgets('La barra lateral cambia de apariencia sin pasar por Opciones', (
    p,
  ) async {
    final c = await abrir(p, const Size(1280, 900));
    final boton = find.byKey(const Key('alternar-tema'));
    expect(brillo(p), Brightness.light);
    await p.tap(boton);
    await p.pumpAndSettle();
    expect(c.preferencias['apariencia'], 'oscuro');
    expect(brillo(p), Brightness.dark);
    expect(find.byTooltip('Cambiar a apariencia clara'), findsOneWidget);
    await p.tap(boton);
    await p.pumpAndSettle();
    expect(c.preferencias['apariencia'], 'claro');
    expect(brillo(p), Brightness.light);
  });

  testWidgets('Con «Sistema», cambia a la contraria de la que se ve', (
    p,
  ) async {
    p.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(p.platformDispatcher.clearPlatformBrightnessTestValue);
    final c = await abrir(p, const Size(1280, 900));
    c.configurar('apariencia', 'sistema');
    await p.pumpAndSettle();
    expect(brillo(p), Brightness.dark);
    await p.tap(find.byKey(const Key('alternar-tema')));
    await p.pumpAndSettle();
    expect(c.preferencias['apariencia'], 'claro');
    expect(brillo(p), Brightness.light);
  });

  testWidgets('En el teléfono está en el menú de módulos', (p) async {
    final c = await abrir(p, const Size(390, 800));
    expect(find.byKey(const Key('alternar-tema')), findsNothing);
    await p.tap(find.byKey(const Key('movil-modulos')));
    await p.pumpAndSettle();
    await p.tap(find.byKey(const Key('movil-tema')));
    await p.pumpAndSettle();
    expect(c.preferencias['apariencia'], 'oscuro');
    expect(brillo(p), Brightness.dark);
    expect(p.takeException(), isNull);
  });
}
