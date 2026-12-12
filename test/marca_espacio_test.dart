// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/modulos/panel_exportacion.dart';
import 'package:notekat/plugins/ajustes_exportacion.dart';
import 'package:notekat/plugins/imagen_marca.dart';
import 'package:notekat/plugins/plugin_exportacion.dart';
import 'package:notekat/plugins/registro_plugins.dart';

import 'soporte/repositorio_memoria.dart';

Future<String> imagen(int color) async {
  final grabadora = ui.PictureRecorder();
  ui.Canvas(grabadora).drawRect(
    const ui.Rect.fromLTWH(0, 0, 40, 20),
    ui.Paint()..color = ui.Color(color),
  );
  final dibujo = await grabadora.endRecording().toImage(40, 20);
  final datos = await dibujo.toByteData(format: ui.ImageByteFormat.png);
  return base64Encode(await ImagenMarca.preparar(datos!.buffer.asUint8List()));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  test('Cada espacio usa su imagen y, sin ella, la general', () async {
    final general = await imagen(0xFF1D4F9E);
    final propia = await imagen(0xFFB0302A);
    final preferencias = {
      'exp_marca': true,
      'exp_marca_tipo': 'imagen',
      'exp_marca_imagen': general,
      'exp_marca_imagenes': {'trabajo': propia, 'roto': 3, 'vacio': ''},
    };
    expect(AjustesExportacion.imagenesEspacios(preferencias), {
      'trabajo': propia,
    });
    Uint8List? de(String? espacio) =>
        AjustesExportacion.desde(preferencias, espacio: espacio).imagen;
    expect(de('trabajo'), base64Decode(propia));
    expect(de('casa'), base64Decode(general));
    expect(de(null), base64Decode(general));
    // Sin general, un espacio sin imagen propia no lleva marca.
    final sinGeneral = {...preferencias, 'exp_marca_imagen': ''};
    expect(
      AjustesExportacion.desde(sinGeneral, espacio: 'casa').imagen,
      isNull,
    );

    final html = utf8.decode(
      (await const PluginExportacion().exportar(
        [
          Nota(
            id: 'n',
            titulo: 'N',
            contenido: 'Texto',
            creadaEl: DateTime(2026),
            modificadaEl: DateTime(2026),
            espacio: 'trabajo',
          ),
        ],
        FormatoExportacion.html,
        ajustes: AjustesExportacion.desde(preferencias, espacio: 'trabajo'),
      )).bytes,
    );
    expect(html, contains(propia));
    expect(html, isNot(contains(general)));
  });

  test('Las imágenes no viajan con los ajustes del plugin', () {
    final exportables = RegistroPlugins.exportacion.ajustesExportables;
    expect(exportables, isNot(contains('exp_marca_imagen')));
    expect(exportables, isNot(contains('exp_marca_imagenes')));
    expect(exportables, contains('exp_marca_tipo'));
  });

  testWidgets('El panel muestra una fila por espacio y quita su imagen', (
    p,
  ) async {
    GestorIdiomas.instancia.actual = 'es';
    final c = ControladorBoveda(RepositorioMemoria());
    await c.inicializar();
    addTearDown(c.dispose);
    expect(c.crearEspacio('Trabajo'), isNull);
    final trabajo = c.espacios.singleWhere((e) => e.nombre == 'Trabajo').id;
    final propia = await p.runAsync(() => imagen(0xFFB0302A));
    c.configurarVarias({
      'exp_marca': true,
      'exp_marca_tipo': 'imagen',
      'exp_marca_imagenes': {trabajo: propia!, 'borrado': propia},
    });
    await p.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: c,
              builder: (_, _) => PanelExportacion(controlador: c),
            ),
          ),
        ),
      ),
    );
    await p.pumpAndSettle();
    expect(find.text('Imagen de cada espacio'), findsOneWidget);
    expect(find.byKey(const ValueKey('marca-espacio-')), findsOneWidget);
    expect(find.byKey(ValueKey('vista-marca-$trabajo')), findsOneWidget);
    // Sin imagen general, el principal no lleva marca.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('marca-espacio-')),
        matching: find.text('Sin imagen'),
      ),
      findsOneWidget,
    );

    await p.tap(
      find.descendant(
        of: find.byKey(ValueKey('marca-espacio-$trabajo')),
        matching: find.byTooltip('Quitar'),
      ),
    );
    await p.pumpAndSettle();
    expect(find.byKey(ValueKey('vista-marca-$trabajo')), findsNothing);
    // De paso se olvida la del espacio que ya no existe.
    expect(c.preferencias['exp_marca_imagenes'], isEmpty);
  });
}
