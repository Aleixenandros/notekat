// ignore_for_file: deprecated_member_use
// Colores de carpetas y espacios, y líneas que unen cada carpeta con su
// contenido en el árbol.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/espacio.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/panel_boveda.dart';
import 'package:notekat/sincronizacion/servicio_sincronizacion.dart';
import 'package:notekat/sincronizacion/transporte_carpeta_nativo.dart';

import 'soporte/repositorio_memoria.dart';

Nota _nota(String id, String carpeta) => Nota(
  id: id,
  titulo: 'Nota $id',
  contenido: 'Contenido $id',
  carpeta: carpeta,
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026),
);

Future<ControladorBoveda> _controlador([Boveda? boveda]) async {
  final c = ControladorBoveda(
    RepositorioMemoria()
      ..guardada =
          boveda ??
          Boveda(
            notas: [_nota('a', 'Trabajo/Clientes'), _nota('b', 'Casa')],
            carpetas: ['Trabajo', 'Trabajo/Clientes', 'Casa'],
          ),
  );
  await c.inicializar();
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  test(
    'El color sigue a la carpeta al renombrarla, moverla o borrarla',
    () async {
      final c = await _controlador();
      addTearDown(c.dispose);
      c.cambiarColorCarpeta('Trabajo', 'coral');
      c.cambiarColorCarpeta('Trabajo/Clientes', 'zafiro');
      c.cambiarColorCarpeta('Casa', 'inventado');
      c.cambiarColorCarpeta('No existe', 'coral');
      expect(c.coloresCarpetas, {
        'Trabajo': 'coral',
        'Trabajo/Clientes': 'zafiro',
      });

      c.renombrarCarpeta('Trabajo', 'Oficina');
      expect(c.coloresCarpetas, {
        'Oficina': 'coral',
        'Oficina/Clientes': 'zafiro',
      });
      c.moverCarpeta('Oficina/Clientes', 'Casa');
      expect(c.colorCarpeta('Casa/Clientes'), 'zafiro');
      // Eliminada, su color no pasa a la que la contenía.
      c.eliminarCarpeta('Casa/Clientes');
      expect(c.colorCarpeta('Casa'), '');
      expect(c.coloresCarpetas, {'Oficina': 'coral'});

      // Quitar el color se recuerda para que la sincronización lo propague.
      c.cambiarColorCarpeta('Oficina', '');
      expect(c.colorCarpeta('Oficina'), '');
      expect(c.instantanea.espacios.single.coloresCarpetas, {
        'Oficina': Espacio.sinColor,
      });

      // A otro espacio se lleva su color.
      c.cambiarColorCarpeta('Oficina', 'ambar');
      c.crearEspacio('Otro');
      final otro = c.espacioActivo;
      c.cambiarEspacio(Espacio.idPrincipal);
      expect(c.moverCarpetaAEspacio('Oficina', otro), isNull);
      expect(c.espacios.last.coloresCarpetas, {'Oficina': 'ambar'});
    },
  );

  test('El color del espacio se guarda y se lee', () async {
    final c = await _controlador();
    addTearDown(c.dispose);
    c.cambiarColorEspacio(Espacio.idPrincipal, 'esmeralda');
    expect(c.colorEspacio(Espacio.idPrincipal), 'esmeralda');
    final guardado = c.instantanea.espacios.single;
    final leido = Espacio.desdeJson(
      jsonDecode(jsonEncode(guardado.aJson())) as Map<String, dynamic>,
    );
    expect(leido.color, 'esmeralda');
    // Lo que no se reconoce, de una versión posterior, se ignora.
    final raro = Espacio.desdeJson({
      'id': 'x',
      'name': 'X',
      'color': 'fucsia',
      'folderColors': {'A': 'coral', 'B': 3, 'C': 'fucsia'},
    });
    expect(raro.color, '');
    expect(raro.coloresCarpetas, {'A': 'coral'});
    c.cambiarColorEspacio(Espacio.idPrincipal, '');
    expect(c.colorEspacio(Espacio.idPrincipal), '');
  });

  test('Los colores se sincronizan, también al quitarlos', () async {
    final carpeta = Directory.systemTemp.createTempSync('notekat-colores-');
    addTearDown(() => carpeta.deleteSync(recursive: true));
    final transporte = TransporteCarpeta(carpeta.path);
    Future<void> sincronizar(ControladorBoveda c) =>
        ServicioSincronizacion().sincronizar(c, transporte, carpeta.path);
    final a = await _controlador();
    final b = await _controlador(Boveda(notas: const []));
    addTearDown(a.dispose);
    addTearDown(b.dispose);

    a.cambiarColorCarpeta('Trabajo', 'coral');
    a.cambiarColorEspacio(Espacio.idPrincipal, 'turquesa');
    await sincronizar(a);
    await sincronizar(b);
    expect(b.colorCarpeta('Trabajo'), 'coral');
    expect(b.colorEspacio(Espacio.idPrincipal), 'turquesa');

    b.cambiarColorCarpeta('Trabajo', '');
    b.cambiarColorCarpeta('Casa', 'rosa');
    await sincronizar(b);
    await sincronizar(a);
    expect(a.colorCarpeta('Trabajo'), '');
    expect(a.colorCarpeta('Casa'), 'rosa');

    // Una versión anterior devuelve la copia sin colores: no los borra.
    final indice = File('${carpeta.path}/notekat-boveda.json');
    final datos = jsonDecode(await indice.readAsString()) as Map;
    for (final espacio in datos['spaces'] as List) {
      (espacio as Map)
        ..remove('color')
        ..remove('folderColors');
    }
    await indice.writeAsString(jsonEncode(datos));
    await sincronizar(a);
    expect(a.colorCarpeta('Casa'), 'rosa');
    expect(a.colorEspacio(Espacio.idPrincipal), 'turquesa');
  });

  test('Las guías siguen mientras queda algo en la carpeta', () {
    // Trabajo/, Clientes/, nota, nota de Trabajo, Casa/, nota de Casa, suelta.
    expect(guiasArbol([0, 1, 2, 1, 0, 1, 0]), [
      <bool>[],
      [true],
      [true, false],
      [false],
      <bool>[],
      [false],
      <bool>[],
    ]);
    expect(guiasArbol([0, 1, 1, 1]), [
      <bool>[],
      [true],
      [true],
      [false],
    ]);
  });

  testWidgets(
    'El árbol dibuja las guías y la carpeta se colorea desde su menú',
    (p) async {
      p.view.devicePixelRatio = 1;
      p.view.physicalSize = const Size(1440, 900);
      addTearDown(p.view.reset);
      GestorIdiomas.instancia.actual = 'es';
      final c = await _controlador();
      addTearDown(c.dispose);
      await p.pumpWidget(AplicacionNotekat(controller: c));
      await p.pumpAndSettle();
      expect(find.byKey(const ValueKey('guias-a')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('guias-Trabajo/Clientes')),
        findsOneWidget,
      );
      // Lo que está en la raíz no lleva guía.
      expect(find.byKey(const ValueKey('guias-Trabajo')), findsNothing);

      await p.tap(
        find.byKey(const ValueKey('carpeta-Trabajo')),
        buttons: kSecondaryButton,
        kind: PointerDeviceKind.mouse,
      );
      await p.pumpAndSettle();
      await p.tap(find.widgetWithText(SubmenuButton, 'Color de la carpeta'));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const ValueKey('color-coral')));
      await p.pumpAndSettle();
      expect(c.colorCarpeta('Trabajo'), 'coral');

      c.configurar('guias_arbol', false);
      await p.pumpAndSettle();
      expect(find.byKey(const ValueKey('guias-a')), findsNothing);
      expect(p.takeException(), isNull);
    },
  );
}
