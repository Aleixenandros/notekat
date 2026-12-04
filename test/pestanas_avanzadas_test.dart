// ignore_for_file: deprecated_member_use
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/grupo_pestanas.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  const titulos = {
    'a': 'Alfa',
    'b': 'Beta',
    'c': 'Gamma',
    'd': 'Delta',
    'e': 'Épsilon',
  };

  Future<ControladorBoveda> abrir({int cuantas = 5}) async {
    final repositorio = RepositorioMemoria()
      ..guardada = Boveda(
        notas: [
          for (final MapEntry(key: id, value: titulo) in titulos.entries)
            Nota(
              id: id,
              titulo: titulo,
              contenido: 'Texto de $titulo',
              creadaEl: DateTime(2026),
              modificadaEl: DateTime(2026),
            ),
        ],
        idSeleccionada: 'a',
        preferencias: {'plugin_pestanas': true},
      );
    final c = ControladorBoveda(repositorio);
    await c.inicializar();
    for (final id in titulos.keys.take(cuantas)) {
      c.seleccionarNota(id);
    }
    return c;
  }

  List<String> orden(ControladorBoveda c) =>
      c.notasAbiertas.map((nota) => nota.id).toList();
  List<String> visibles(ControladorBoveda c) =>
      c.pestanasVisibles.map((nota) => nota.id).toList();

  String grupo(ControladorBoveda c, String nombre, List<String> notas) {
    expect(c.guardarGrupoPestanas(nombre, ColorGrupo.turquesa), isNull);
    final id = c.gruposPestanas.last.id;
    c.asignarGruposPestanas({for (final nota in notas) nota: id});
    return id;
  }

  test('Al cerrar la pestaña a la vista se ve su vecina', () async {
    final c = await abrir();
    addTearDown(c.dispose);
    c.seleccionarNota('b');
    c.cerrarPestana('b');
    expect(c.notaSeleccionada!.id, 'c', reason: 'la de la derecha');
    c.seleccionarNota('e');
    c.cerrarPestana('e');
    expect(c.notaSeleccionada!.id, 'd', reason: 'la última, la izquierda');
  });

  test('Las fijadas van delante, sin grupo, y resisten a «Cerrar las '
      'demás»', () async {
    final c = await abrir();
    addTearDown(c.dispose);
    final g = grupo(c, 'Ideas', ['a', 'd']);
    c.fijarPestana('d', fijada: true);
    expect(c.pestanaFijada('d'), isTrue);
    expect(c.grupoDePestana('d'), isNull);
    expect(orden(c), ['d', 'b', 'c', 'e', 'a']);

    c.cerrarOtrasPestanas('b');
    expect(orden(c), ['d', 'b']);
    expect(c.notaSeleccionada!.id, 'b');
    c.cerrarPestanasALaDerecha('d');
    expect(orden(c), ['d'], reason: 'la fijada no se cierra a sí misma');

    // Asignarla a un grupo la desfija.
    c.asignarGruposPestanas({'d': g});
    expect(c.pestanaFijada('d'), isFalse);
    c.fijarPestana('d', fijada: true);

    // Cerrada, al reabrirla vuelve fijada.
    c.cerrarPestana('d');
    expect(c.pestanaFijada('d'), isFalse);
    c.reabrirPestana();
    expect(c.pestanaFijada('d'), isTrue);

    await c.guardarPendientes();
    final otra = ControladorBoveda(c.repositorio);
    addTearDown(otra.dispose);
    await otra.inicializar();
    expect(otra.pestanaFijada('d'), isTrue);
  });

  test(
    'Un grupo plegado esconde sus pestañas menos la que está a la vista',
    () async {
      final c = await abrir();
      addTearDown(c.dispose);
      final g = grupo(c, 'Archivo', ['b', 'c']);
      c.seleccionarNota('a');
      c.plegarGrupoPestanas(g);
      expect(c.gruposPestanas.single.plegado, isTrue);
      expect(visibles(c), ['a', 'd', 'e']);
      expect(orden(c), ['a', 'd', 'e', 'b', 'c']);

      // Ctrl+Tab recorre solo lo visible y da la vuelta.
      c.recorrerPestanas();
      expect(c.notaSeleccionada!.id, 'd');
      c.seleccionarNota('e');
      c.recorrerPestanas();
      expect(c.notaSeleccionada!.id, 'a');
      c.recorrerPestanas(atras: true);
      expect(c.notaSeleccionada!.id, 'e');

      // Abrir una de sus notas la enseña aunque siga plegado.
      c.seleccionarNota('c');
      expect(visibles(c), ['a', 'd', 'e', 'c']);

      await c.guardarPendientes();
      final otra = ControladorBoveda(c.repositorio);
      addTearDown(otra.dispose);
      await otra.inicializar();
      expect(otra.gruposPestanas.single.plegado, isTrue);
      otra.plegarGrupoPestanas(g);
      expect(otra.gruposPestanas.single.plegado, isFalse);
    },
  );

  test('Cerrar, ordenar y colocar grupos', () async {
    final c = await abrir();
    addTearDown(c.dispose);
    final uno = grupo(c, 'Uno', ['a']);
    final dos = grupo(c, 'Dos', ['b', 'c']);
    expect(orden(c), ['d', 'e', 'a', 'b', 'c']);
    c.moverGrupoPestanas(dos, -1);
    expect(c.gruposPestanas.map((g) => g.id), [dos, uno]);
    expect(orden(c), ['d', 'e', 'b', 'c', 'a']);
    c.moverGrupoPestanas(dos, -5);
    expect(c.gruposPestanas.first.id, dos);

    // Soltar una pestaña junto a las de un grupo la mete en él.
    c.colocarPestana('e', detrasDe: 'b', grupo: dos);
    expect(c.grupoDePestana('e')?.id, dos);
    expect(orden(c), ['d', 'b', 'e', 'c', 'a']);
    // Y fuera de todo grupo, la saca.
    c.colocarPestana('e', grupo: null);
    expect(c.grupoDePestana('e'), isNull);
    expect(orden(c), ['e', 'd', 'b', 'c', 'a']);

    c.seleccionarNota('c');
    c.cerrarGrupoPestanas(dos);
    expect(orden(c), ['e', 'd', 'a']);
    expect(c.gruposPestanas.map((g) => g.id), [uno]);
    expect(c.notaSeleccionada!.id, 'a');
    // Se reabren sueltas: el grupo ya no existe.
    c.reabrirPestana();
    expect(orden(c), ['e', 'd', 'c', 'a']);
    expect(c.grupoDePestana('c'), isNull);
  });

  test(
    'Tras sincronizar se cierran las pestañas de notas que se van',
    () async {
      final c = await abrir();
      addTearDown(c.dispose);
      grupo(c, 'Grupo', ['b']);
      c.seleccionarNota('c');
      // Abierta y ya en la papelera: se queda.
      c.enviarPapelera('e');
      c.seleccionarNota('e');
      c.seleccionarNota('c');
      final remotas = [
        for (final nota in c.todasLasNotas)
          switch (nota.id) {
            'b' || 'c' => nota.copiar(eliminada: true),
            _ => nota,
          },
      ];
      c.aplicarSincronizacion(remotas, c.carpetas);
      expect(orden(c), ['a', 'd', 'e']);
      expect(c.notaSeleccionada!.id, 'd');
      expect(c.grupoDePestana('b'), isNull);
    },
  );

  Future<ControladorBoveda> preparar(WidgetTester p) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(1400, 800);
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final c = await abrir(cuantas: 4);
    addTearDown(c.dispose);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    return c;
  }

  Finder pestana(String id) => find.byKey(ValueKey('pestana-$id'));

  testWidgets('La etiqueta del grupo lo pliega y Ctrl+Tab cambia de pestaña', (
    p,
  ) async {
    final c = await preparar(p);
    final g = grupo(c, 'Viaje', ['b', 'c']);
    c.seleccionarNota('a');
    await p.pumpAndSettle();
    final etiqueta = find.byKey(ValueKey('grupo-$g'));
    expect(find.text('Viaje'), findsOneWidget);
    // Las del grupo van detrás de su etiqueta.
    expect(p.getTopLeft(etiqueta).dx, lessThan(p.getTopLeft(pestana('b')).dx));
    await p.tap(etiqueta);
    await p.pumpAndSettle();
    expect(c.gruposPestanas.single.plegado, isTrue);
    expect(pestana('b'), findsNothing);
    expect(pestana('c'), findsNothing);
    expect(pestana('d'), findsOneWidget);

    Future<void> pulsar({bool mayus = false}) async {
      await p.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      if (mayus) await p.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await p.sendKeyEvent(LogicalKeyboardKey.tab);
      if (mayus) await p.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await p.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await p.pumpAndSettle();
    }

    await pulsar();
    expect(c.notaSeleccionada!.id, 'd');
    // También con el cursor dentro de la nota.
    c.cambiarModoEditor(ModoEditor.editar);
    await p.pumpAndSettle();
    await p.tap(find.byType(EditableText).last);
    await p.pumpAndSettle();
    await pulsar(mayus: true);
    expect(c.notaSeleccionada!.id, 'a');
    expect(c.notaPorId('d')!.contenido, 'Texto de Delta');

    // El botón derecho de la etiqueta ofrece sus acciones.
    await p.tap(
      etiqueta,
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await p.pumpAndSettle();
    await p.tap(find.text('Cerrar grupo'));
    await p.pumpAndSettle();
    expect(orden(c), ['a', 'd']);
    expect(p.takeException(), isNull);
  });

  testWidgets('Una pestaña fijada es compacta y sin aspa', (p) async {
    final c = await preparar(p);
    await p.tap(
      pestana('c'),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await p.pumpAndSettle();
    await p.tap(find.text('Fijar pestaña'));
    await p.pumpAndSettle();
    expect(c.pestanaFijada('c'), isTrue);
    expect(p.getSize(pestana('c')).width, lessThan(60));
    expect(
      p.getTopLeft(pestana('c')).dx,
      lessThan(p.getTopLeft(pestana('a')).dx),
    );
    expect(find.byTooltip('Cerrar Gamma'), findsNothing);
    expect(find.byTooltip('Cerrar Alfa'), findsOneWidget);
    // Se cierra igual desde su menú.
    await p.tap(
      pestana('c'),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await p.pumpAndSettle();
    expect(find.text('Desfijar pestaña'), findsOneWidget);
    await p.tap(find.text('Cerrar').last);
    await p.pumpAndSettle();
    expect(orden(c), ['a', 'b', 'd']);
    expect(p.takeException(), isNull);
  });

  testWidgets('Cada pestaña recuerda su cursor, su sitio y lo que se puede '
      'deshacer', (p) async {
    final c = await preparar(p);
    final largo = List.generate(80, (i) => 'Línea $i').join('\n');
    c.actualizarContenido('a', largo);
    c.seleccionarNota('a');
    c.cambiarModoEditor(ModoEditor.editar);
    await p.pumpAndSettle();
    EditableTextState campo() =>
        p.state<EditableTextState>(find.byType(EditableText).last);
    ScrollPosition desplazamiento() =>
        Scrollable.of(p.element(find.byType(EditableText).last)).position;

    campo().widget.focusNode.requestFocus();
    await p.pumpAndSettle();
    campo().userUpdateTextEditingValue(
      TextEditingValue(
        text: '$largo!',
        selection: TextSelection.collapsed(offset: largo.length + 1),
      ),
      SelectionChangedCause.keyboard,
    );
    await p.pumpAndSettle();
    desplazamiento().jumpTo(300);
    await p.pumpAndSettle();
    final cursor = campo().textEditingValue.selection;

    c.seleccionarNota('b');
    await p.pumpAndSettle();
    expect(campo().textEditingValue.selection.baseOffset, 0);
    c.seleccionarNota('a');
    await p.pumpAndSettle();
    expect(campo().textEditingValue.selection, cursor);
    expect(desplazamiento().pixels, 300);

    // Lo escrito antes de cambiar de pestaña aún se deshace.
    // El campo es más alto que la vista: se enfoca sin tocar su centro.
    campo().widget.focusNode.requestFocus();
    await p.pumpAndSettle();
    await p.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await p.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await p.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await p.pumpAndSettle();
    expect(c.notaPorId('a')!.contenido, largo);
    expect(p.takeException(), isNull);
  });

  test(
    'Sin el plugin la fila es sencilla y los grupos esperan guardados',
    () async {
      final c = await abrir();
      addTearDown(c.dispose);
      final id = grupo(c, 'Diseño', ['a', 'b']);
      c.fijarPestana('e', fijada: true);
      c.orientarPestanas(vertical: true);
      expect(orden(c), ['e', 'c', 'd', 'a', 'b']);

      c.configurar('plugin_pestanas', false);
      expect(c.pestanasAvanzadas, isFalse);
      expect(orden(c), ['a', 'b', 'c', 'd', 'e']);
      expect(c.gruposPestanas, isEmpty);
      expect(c.grupoDePestana('a'), isNull);
      expect(c.pestanaFijada('e'), isFalse);
      expect(c.pestanasVerticales, isFalse);
      // Lo que se ofrece sin el plugin no toca la organización guardada.
      c.fijarPestana('c', fijada: true);
      c.orientarPestanas(vertical: false);
      expect(c.guardarGrupoPestanas('Otro', ColorGrupo.coral), isNotNull);
      c.moverPestana(0, 3);
      expect(orden(c), ['b', 'c', 'd', 'a', 'e']);

      // Una sesión nueva respeta que esté desactivado.
      await c.guardarPendientes();
      final otra = ControladorBoveda(c.repositorio);
      addTearDown(otra.dispose);
      await otra.inicializar();
      expect(otra.pestanasAvanzadas, isFalse);
      expect(otra.gruposPestanas, isEmpty);

      otra.configurar('plugin_pestanas', true);
      expect(otra.gruposPestanas.single.id, id);
      expect(otra.grupoDePestana('a')?.id, id);
      expect(otra.pestanaFijada('e'), isTrue);
      expect(otra.pestanaFijada('c'), isFalse);
      expect(otra.pestanasVerticales, isTrue);
      expect(orden(otra), ['e', 'c', 'd', 'b', 'a']);
    },
  );

  testWidgets('Sin el plugin no hay módulo Pestañas ni fijar o agrupar', (
    p,
  ) async {
    final c = await preparar(p);
    c.configurar('plugin_pestanas', false);
    await p.pumpAndSettle();
    expect(find.byTooltip('Pestañas'), findsNothing);
    await p.tap(
      pestana('c'),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await p.pumpAndSettle();
    expect(find.text('Cerrar las demás'), findsOneWidget);
    expect(find.text('Fijar pestaña'), findsNothing);
    expect(find.text('Mover a grupo'), findsNothing);
    await p.tapAt(Offset.zero);
    await p.pumpAndSettle();
    c.configurar('plugin_pestanas', true);
    await p.pumpAndSettle();
    expect(find.byTooltip('Pestañas'), findsOneWidget);
    expect(p.takeException(), isNull);
  });
}
