// ignore_for_file: deprecated_member_use
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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
    for (final caja in p.allRenderObjects.whereType<RenderEditable>()) {
      final inicio = caja.text!.toPlainText().indexOf(texto);
      if (inicio < 0) continue;
      final rect = caja.getLocalRectForCaret(
        TextPosition(offset: inicio + texto.length ~/ 2),
      );
      return caja.localToGlobal(rect.center);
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
        .whereType<RenderEditable>()
        .where((caja) => !(caja.selection?.isCollapsed ?? true))
        .map((caja) => caja.selection!.textInside(caja.text!.toPlainText()));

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
}
