// ignore_for_file: deprecated_member_use
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/datos/repositorio_boveda_nativo.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/diferencias.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

import 'soporte/repositorio_memoria.dart';

Nota nota(String contenido) => Nota(
  id: 'n',
  titulo: 'Nota',
  contenido: contenido,
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  String signos(String a, String b) => compararLineas(a, b)
      .map(
        (l) => switch (l.tipo) {
          TipoLinea.igual => ' ${l.texto}',
          TipoLinea.anadida => '+${l.texto}',
          TipoLinea.eliminada => '-${l.texto}',
        },
      )
      .join('|');

  test('El diff marca líneas añadidas, quitadas e iguales', () {
    expect(signos('a\nb\nc\nd', 'a\nB\nc\nx\nd'), ' a|-b|+B| c|+x| d');
    expect(signos('', 'a'), '+a');
    expect(signos('a', ''), '-a');
    expect(signos('a\nb\na', 'a\na'), ' a|-b| a');
    final enorme = List.generate(3000, (i) => 'x$i').join('\n');
    final otra = List.generate(3000, (i) => 'y$i').join('\n');
    expect(compararLineas(enorme, otra), hasLength(6000));
  });

  test('Agrupa por tramos, conserva diez y permite volver atrás', () async {
    var ahora = DateTime(2026, 6);
    final c = ControladorBoveda(
      RepositorioMemoria()..guardada = Boveda(notas: [nota('cero')]),
      reloj: () => ahora,
    );
    await c.inicializar();
    c.actualizarContenido('n', 'cero u');
    c.actualizarContenido('n', 'cero un');
    expect(c.versionesDe('n').map((v) => v.contenido), ['cero']);
    ahora = ahora.add(const Duration(minutes: 6));
    c.actualizarContenido('n', 'cero uno');
    expect(c.versionesDe('n').map((v) => v.contenido), ['cero un', 'cero']);
    // Escritura sin pausas: una versión cada diez minutos.
    for (var i = 0; i < 12; i++) {
      ahora = ahora.add(const Duration(minutes: 1));
      c.actualizarContenido('n', 'seguido $i');
    }
    expect(c.versionesDe('n'), hasLength(3));
    // Un borrado grande se anota aunque se esté escribiendo.
    c.actualizarContenido('n', 'x' * 400);
    c.actualizarContenido('n', '');
    expect(c.versionesDe('n').first.contenido, 'x' * 400);
    c.restaurarVersion('n', c.versionesDe('n').first);
    expect(c.notaPorId('n')!.contenido, 'x' * 400);
    for (var i = 0; i < 15; i++) {
      ahora = ahora.add(const Duration(hours: 1));
      c.actualizarContenido('n', 'versión $i');
    }
    expect(c.versionesDe('n'), hasLength(10));
    expect(c.versionesDe('n').first.contenido, 'versión 13');
    // Restaurar también es reversible.
    final antigua = c.versionesDe('n').last;
    c.restaurarVersion('n', antigua);
    expect(c.notaPorId('n')!.contenido, antigua.contenido);
    expect(c.versionesDe('n').first.contenido, 'versión 14');
    // Lo que llega por sincronización también.
    c.aplicarSincronizacion([nota('de fuera')], []);
    expect(c.versionesDe('n').first.contenido, antigua.contenido);
    await c.guardarPendientes();
    c.dispose();
  });

  test('El disco conserva el historial y tolera uno dañado', () async {
    final carpeta = await Directory.systemTemp.createTemp('notekat-historial-');
    addTearDown(() => carpeta.delete(recursive: true));
    final repositorio = RepositorioBovedaNativo(carpeta);
    await repositorio.guardar(Boveda(notas: [nota('uno')]));
    final c = ControladorBoveda(RepositorioBovedaNativo(carpeta));
    await c.inicializar();
    c.actualizarContenido('n', 'dos');
    await c.guardarPendientes();
    expect(c.estadoGuardado, EstadoGuardado.guardado);
    expect(
      await File('${carpeta.path}/workspace.json').readAsString(),
      isNot(contains('history')),
    );
    final reabierta = (await RepositorioBovedaNativo(carpeta).cargar())!;
    expect(reabierta.historial['n']!.single.contenido, 'uno');
    await File('${carpeta.path}/history/n.json').writeAsString('{roto');
    final danada = (await RepositorioBovedaNativo(carpeta).cargar())!;
    expect(danada.notas.single.contenido, 'dos');
    expect(danada.historial, isEmpty);
    c.dispose();
  });

  for (final movil in [false, true]) {
    testWidgets('El historial se compara y restaura desde el menú '
        '(${movil ? 'móvil' : 'escritorio'})', (probador) async {
      GestorIdiomas.instancia.actual = 'es';
      probador.view.devicePixelRatio = 1;
      probador.view.physicalSize = movil
          ? const Size(390, 844)
          : const Size(1440, 1000);
      addTearDown(probador.view.reset);
      final c = ControladorBoveda(
        RepositorioMemoria()
          ..guardada = Boveda(
            notas: [nota('igual\nviejo')],
            idSeleccionada: 'n',
          ),
      );
      await c.inicializar();
      expect(c.modoOscuro, isFalse);
      addTearDown(c.dispose);
      c.actualizarContenido('n', 'igual\nnuevo');
      await probador.pumpWidget(AplicacionNotekat(controller: c));
      await probador.pumpAndSettle();
      await probador.tap(find.byIcon(Icons.more_horiz).hitTestable().last);
      await probador.pumpAndSettle();
      await probador.tap(find.text('Historial').last);
      await probador.pumpAndSettle();
      expect(find.text('− viejo'), findsOneWidget);
      expect(find.text('+ nuevo'), findsOneWidget);
      await probador.tap(find.text('Texto completo'));
      await probador.pumpAndSettle();
      expect(find.text('viejo'), findsWidgets);
      await probador.tap(find.text('Restaurar esta versión'));
      await probador.pumpAndSettle();
      expect(c.notaPorId('n')!.contenido, 'igual\nviejo');
      expect(c.versionesDe('n').first.contenido, 'igual\nnuevo');
      expect(probador.takeException(), isNull);
    });
  }
}
