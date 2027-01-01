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
import 'package:notekat/interfaz/componentes/elementos_comunes.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(GestorIdiomas.instancia.cargar);
  setUp(() => GestorIdiomas.instancia.actual = 'es');

  Nota nota(String id, String contenido, {bool plantilla = false}) => Nota(
    id: id,
    titulo: id,
    contenido: contenido,
    creadaEl: DateTime(2026),
    modificadaEl: DateTime(2026),
    plantilla: plantilla,
  );

  Future<ControladorBoveda> abrir([List<Nota> notas = const []]) async {
    final c = ControladorBoveda(
      RepositorioMemoria()
        ..guardada = Boveda(
          notas: notas,
          idSeleccionada: notas.firstOrNull?.id,
        ),
      reloj: () => DateTime(2027, 3, 10, 9, 5),
    );
    await c.inicializar();
    addTearDown(c.dispose);
    return c;
  }

  group('Casillas de una nota', () {
    test('cuenta las hechas sin las de los bloques de código', () {
      expect(nota('a', 'Nada que marcar').casillas, (hechas: 0, total: 0));
      expect(
        nota(
          'a',
          '- [x] Pan\r\n- [ ] Leche\r\n  1. [X] Dentro\r\n> - [ ] En cita\r\n'
              '```\n- [ ] Código\n```\n[ ] Suelta\n- [ ]\n',
        ).casillas,
        (hechas: 2, total: 4),
      );
    });
  });

  group('Plantillas', () {
    test('se guarda solo si lo es, y las notas de antes se leen igual', () {
      final normal = nota('a', 'Texto');
      expect(normal.aJson().containsKey('isTemplate'), isFalse);
      expect(Nota.desdeJson(normal.aJson()).plantilla, isFalse);
      final plantilla = Nota.desdeJson(normal.copiar(plantilla: true).aJson());
      expect(plantilla.plantilla, isTrue);
      expect(plantilla.copiar(titulo: 'Otra').plantilla, isTrue);
    });

    test(
      'la nota nueva lleva la fecha puesta y no es otra plantilla',
      () async {
        final c = await abrir([
          nota('Acta {{fecha}}', '# {{titulo}}\n\n- [ ] Orden del día\n'),
        ]);
        expect(c.plantillas, isEmpty);
        c.marcarPlantilla('Acta {{fecha}}', true);
        expect(c.plantillas.single.id, 'Acta {{fecha}}');

        final nueva = c.crearNotaDePlantilla('Acta {{fecha}}')!;
        expect(nueva.titulo, 'Acta 2027-03-10');
        expect(
          c.notaPorId(nueva.id)!.contenido,
          '# Acta 2027-03-10\n\n- [ ] Orden del día\n',
        );
        expect(c.notaPorId(nueva.id)!.plantilla, isFalse);
        // Otra el mismo día no se queda con el mismo nombre.
        expect(
          c.crearNotaDePlantilla('Acta {{fecha}}')!.titulo,
          isNot(nueva.titulo),
        );
        expect(c.plantillas, hasLength(1));

        c.enviarPapelera('Acta {{fecha}}');
        expect(c.plantillas, isEmpty);
        expect(c.crearNotaDePlantilla('Acta {{fecha}}'), isNull);
      },
    );
  });

  testWidgets('Del menú de la nota sale una plantilla, y de ella otra nota', (
    p,
  ) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(1440, 1000);
    addTearDown(p.view.reset);
    final c = await abrir([
      nota('Lista', '- [x] Pan\n- [ ] Leche'),
      nota('Hecha', '- [x] Todo'),
      nota('Otra', 'Sin casillas'),
    ]);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();

    Finder cuenta(String id) => find.descendant(
      of: find.byKey(ValueKey('nota-$id')),
      matching: find.byType(CuentaCasillas),
    );
    expect(
      find.descendant(of: cuenta('Lista'), matching: find.text('1/2')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: cuenta('Hecha'), matching: find.text('1/1')),
      findsOneWidget,
    );
    expect(cuenta('Otra'), findsNothing);
    final semantica = p.ensureSemantics();
    expect(
      find.bySemanticsLabel(RegExp('1 de 2 casillas hechas')),
      findsWidgets,
    );
    semantica.dispose();

    await p.tap(
      find.byKey(const ValueKey('nota-Lista')),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await p.pumpAndSettle();
    await p.tap(find.byKey(const Key('usar-plantilla')));
    await p.pumpAndSettle();
    expect(c.notaPorId('Lista')!.plantilla, isTrue);
    // Las casillas de una plantilla no son cosas por hacer.
    expect(cuenta('Lista'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('nota-Lista')),
        matching: find.byIcon(iconoPlantilla),
      ),
      findsOneWidget,
    );

    await p.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await p.sendKeyEvent(LogicalKeyboardKey.keyP);
    await p.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await p.pumpAndSettle();
    await p.enterText(find.byKey(const Key('apertura-rapida')), '>con lista');
    await p.pumpAndSettle();
    final comando = find.text('Nueva nota con «Lista»');
    expect(comando, findsOneWidget);
    await p.tap(comando);
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.id, isNot('Lista'));
    expect(c.notaSeleccionada!.contenido, '- [x] Pan\n- [ ] Leche');
    expect(c.notaSeleccionada!.plantilla, isFalse);
    expect(p.takeException(), isNull);
    await p.pumpWidget(const SizedBox());
    await p.pump(const Duration(seconds: 5));
  });
}
