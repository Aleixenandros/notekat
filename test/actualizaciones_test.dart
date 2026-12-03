// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/actualizaciones/servicio_actualizaciones.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/modulos/panel_acerca.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  test('Compara versiones semánticas numéricamente', () {
    expect(ServicioActualizaciones.esMasReciente('0.10.0', '0.9.9'), isTrue);
    expect(ServicioActualizaciones.esMasReciente('1.0.0', '0.99.0'), isTrue);
    expect(ServicioActualizaciones.esMasReciente('0.1.0', '0.1.0'), isFalse);
    expect(ServicioActualizaciones.esMasReciente('0.1.0', '0.2.0'), isFalse);
  });

  Future<void> abrir(WidgetTester p) async {
    GestorIdiomas.instancia.actual = 'es';
    await p.pumpWidget(const MaterialApp(home: Scaffold(body: PanelAcerca())));
    await p.pumpAndSettle();
  }

  const boton = Key('comprobar-actualizaciones');

  testWidgets('En iOS las actualizaciones son cosa de la tienda', (p) async {
    await abrir(p);
    expect(actualizaPorTienda, isTrue);
    expect(find.byKey(boton), findsNothing);
    expect(find.textContaining('GitHub Releases'), findsNothing);
    expect(
      find.text('Las actualizaciones llegan desde la tienda de aplicaciones.'),
      findsOneWidget,
    );
    // El enlace al código sigue ahí.
    expect(find.text('Ver repositorio'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets(
    'Fuera de las tiendas se pueden comprobar las actualizaciones',
    (p) async {
      await abrir(p);
      expect(actualizaPorTienda, isFalse);
      expect(find.byKey(boton), findsOneWidget);
      expect(find.textContaining('GitHub Releases'), findsOneWidget);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.linux,
      TargetPlatform.macOS,
      TargetPlatform.windows,
    }),
  );
}
