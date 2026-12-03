// ignore_for_file: deprecated_member_use
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/lectura_markdown.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  /// Abre una nota en lectura y recoge lo que llega al portapapeles.
  Future<List<String>> preparar(WidgetTester p, String contenido) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(1280, 800);
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final copiados = <String>[];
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
    final c = ControladorBoveda(RepositorioMemoria());
    await c.inicializar();
    addTearDown(c.dispose);
    c.crearNota(titulo: 'Código', contenido: contenido);
    c.cambiarModoEditor(ModoEditor.leer);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    return copiados;
  }

  /// Centro, en pantalla, de la primera aparición de [texto] en la lectura.
  Offset posicion(WidgetTester p, String texto) {
    // Solo en la lectura: la lista de notas enseña el mismo texto.
    final lectura = find.descendant(
      of: find.byType(MarkdownBody),
      matching: find.byType(RichText),
    );
    for (final caja in lectura.evaluate().map(
      (e) => e.renderObject! as RenderParagraph,
    )) {
      final inicio = caja.text.toPlainText().indexOf(texto);
      if (inicio < 0) continue;
      final mitad = caja.getOffsetForCaret(
        TextPosition(offset: inicio + texto.length ~/ 2),
        Rect.zero,
      );
      return caja.localToGlobal(
        mitad +
            Offset(
              0,
              caja.getFullHeightForCaret(TextPosition(offset: inicio)) / 2,
            ),
      );
    }
    fail('No se muestra «$texto».');
  }

  Future<void> dobleClic(
    WidgetTester p,
    Offset donde, {
    PointerDeviceKind con = PointerDeviceKind.touch,
  }) async {
    await p.tapAt(donde, kind: con);
    await p.pump(const Duration(milliseconds: 80));
    await p.tapAt(donde, kind: con);
    await p.pumpAndSettle();
  }

  testWidgets('Un doble clic copia el código escrito dentro del texto', (
    p,
  ) async {
    final copiados = await preparar(
      p,
      'Ejecuta `flutter run` y después `flutter test` para comprobarlo.',
    );
    await dobleClic(p, posicion(p, 'flutter run'));
    expect(copiados, ['flutter run']);
    expect(find.text('Código copiado.'), findsOneWidget);

    await dobleClic(p, posicion(p, 'flutter test'));
    expect(copiados, ['flutter run', 'flutter test']);

    // El resto del párrafo sigue seleccionando la palabra, sin copiar.
    await dobleClic(p, posicion(p, 'después'));
    expect(copiados, hasLength(2));
  });

  testWidgets('Con ratón, el doble clic copia igual y el texto se selecciona', (
    p,
  ) async {
    const bloque = 'git status\ngit diff';
    final copiados = await preparar(
      p,
      'Lanza `dart format lib` antes.\n\n```\n$bloque\n```\n\nY nada más.',
    );
    const raton = PointerDeviceKind.mouse;
    Iterable<String> seleccionado() => p.allRenderObjects
        .whereType<RenderParagraph>()
        .where((caja) => caja.selections.isNotEmpty)
        .expand(
          (caja) => caja.selections
              .where((s) => !s.isCollapsed)
              .map((s) => s.textInside(caja.text.toPlainText())),
        )
        // Un párrafo con código dentro informa por cada uno de sus tramos.
        .toSet();

    // Se copia el código entero y, como siempre, se selecciona la palabra.
    await dobleClic(p, posicion(p, 'dart format lib'), con: raton);
    expect(copiados, ['dart format lib']);
    expect(seleccionado(), ['format']);
    await dobleClic(p, posicion(p, 'git diff'), con: raton);
    expect(copiados, ['dart format lib', bloque]);
    expect(seleccionado(), contains('diff'));

    // Fuera del código, el doble clic solo selecciona.
    await dobleClic(p, posicion(p, 'nada'), con: raton);
    expect(copiados, hasLength(2));
    expect(seleccionado(), contains('nada'));
    expect(p.takeException(), isNull);
  });

  testWidgets('Un doble clic muy rápido copia; arrastrar o esperar, no', (
    p,
  ) async {
    const bloque = 'make build';
    final copiados = await preparar(
      p,
      'Prueba `npm install` ahora.\n\n```\n$bloque\n```\n\nFin.',
    );
    const raton = PointerDeviceKind.mouse;
    Future<void> clic(Offset donde, {Offset hasta = Offset.zero}) async {
      final gesto = await p.startGesture(donde, kind: raton);
      if (hasta != Offset.zero) await gesto.moveBy(hasta);
      await gesto.up();
    }

    // Sin pausa entre los dos clics.
    final enLinea = posicion(p, 'npm install');
    await clic(enLinea);
    await clic(enLinea);
    await p.pumpAndSettle();
    expect(copiados, ['npm install']);
    final enBloque = posicion(p, bloque);
    await clic(enBloque);
    await clic(enBloque);
    await p.pumpAndSettle();
    expect(copiados, ['npm install', bloque]);
    await p.pump(const Duration(seconds: 1));

    // Dos clics separados no son un doble clic.
    await clic(enLinea);
    await p.pump(const Duration(milliseconds: 600));
    await clic(enLinea);
    await p.pump(const Duration(milliseconds: 600));
    expect(copiados, hasLength(2));

    // Arrastrar dos veces para seleccionar tampoco.
    await clic(enLinea, hasta: const Offset(40, 0));
    await clic(enLinea, hasta: const Offset(40, 0));
    await clic(enBloque, hasta: const Offset(40, 0));
    await clic(enBloque, hasta: const Offset(40, 0));
    await p.pump(const Duration(milliseconds: 600));
    expect(copiados, hasLength(2));

    // Ni el botón secundario.
    for (var i = 0; i < 2; i++) {
      final gesto = await p.startGesture(
        enLinea,
        kind: raton,
        buttons: kSecondaryButton,
      );
      await gesto.up();
    }
    await p.pump(const Duration(milliseconds: 600));
    await p.pumpAndSettle();
    expect(copiados, hasLength(2));
    expect(p.takeException(), isNull);
  });

  testWidgets('Un clic no copia y los enlaces se siguen abriendo', (p) async {
    final copiados = await preparar(p, 'Mira `uno` y [[Otra nota]].');
    await p.tapAt(posicion(p, 'uno'));
    await p.pumpAndSettle();
    expect(copiados, isEmpty);

    await p.tapAt(posicion(p, 'Otra nota'));
    await p.pumpAndSettle();
    expect(find.text('Otra nota'), findsWidgets);
    expect(copiados, isEmpty);
  });

  testWidgets('Un bloque se copia entero con doble clic o con su botón', (
    p,
  ) async {
    const bloque = 'final suma = 1 + 2;\nprint(suma);';
    final copiados = await preparar(
      p,
      'Antes.\n\n```dart\n$bloque\n```\n\nY `suelto` al final.',
    );
    expect(find.byType(BloqueCodigo), findsOneWidget);

    await dobleClic(p, posicion(p, 'print(suma)'));
    expect(copiados, [bloque]);

    // En el margen del bloque también, no solo sobre las letras.
    final caja = p.getRect(find.byType(BloqueCodigo));
    await dobleClic(p, caja.bottomLeft + const Offset(6, -6));
    expect(copiados, [bloque, bloque]);

    await p.tap(find.byKey(const Key('copiar-codigo')));
    await p.pumpAndSettle();
    expect(copiados, [bloque, bloque, bloque]);

    // El código suelto no se confunde con el del bloque.
    await dobleClic(p, posicion(p, 'suelto'));
    expect(copiados.last, 'suelto');
  });

  testWidgets('Arrastrando se selecciona de un párrafo a otro y se copia', (
    p,
  ) async {
    final copiados = await preparar(
      p,
      'Primer párrafo de la nota.\n\n- una lista\n- con dos\n\n'
      '```\nsin = código\n```\n\nÚltimo párrafo.',
    );
    final gesto = await p.startGesture(
      posicion(p, 'Primer'),
      kind: PointerDeviceKind.mouse,
    );
    await p.pump();
    final desde = posicion(p, 'Primer');
    final hasta = posicion(p, 'Último');
    for (var i = 1; i <= 10; i++) {
      await gesto.moveTo(Offset.lerp(desde, hasta, i / 10)!);
      await p.pump(const Duration(milliseconds: 16));
    }
    await gesto.moveTo(hasta + const Offset(120, 0));
    await p.pump();
    await gesto.up();
    await p.pumpAndSettle();
    await p.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await p.sendKeyEvent(LogicalKeyboardKey.keyC);
    await p.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await p.pumpAndSettle();
    expect(copiados, hasLength(1));
    final texto = copiados.single;
    for (final trozo in [
      'párrafo de la nota.',
      'una lista',
      'con dos',
      'sin = código',
      'Último',
    ]) {
      expect(texto, contains(trozo));
    }

    // Ctrl+A se lleva la nota entera.
    await p.tapAt(posicion(p, 'lista'), kind: PointerDeviceKind.mouse);
    await p.pumpAndSettle();
    await p.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await p.sendKeyEvent(LogicalKeyboardKey.keyA);
    await p.sendKeyEvent(LogicalKeyboardKey.keyC);
    await p.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await p.pumpAndSettle();
    expect(copiados.last, startsWith('Primer párrafo'));
    expect(copiados.last.trim(), endsWith('Último párrafo.'));
    expect(p.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
