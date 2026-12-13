// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/mencion_enlace.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  test('Las menciones se encuentran fuera del código y sin el Markdown', () {
    const fuente =
        '# Título\n\n```\n[[Destino]] en código\n```\n\n'
        '- [ ] Revisar [[destino|la otra nota]] mañana con [[Otra]].\n'
        'Y `[[Destino]]` en línea no cuenta, pero [[Destino]] sí.';
    final menciones = SintaxisEnlaceInterno.menciones(fuente, 'Destino');
    expect(menciones, hasLength(2));
    final primera = MencionEnlace.extraer(fuente, menciones.first);
    expect(primera.texto, 'Revisar la otra nota mañana con Otra.');
    expect(
      primera.texto.substring(primera.inicio, primera.fin),
      'la otra nota',
    );
    final segunda = MencionEnlace.extraer(fuente, menciones.last);
    expect(segunda.texto.substring(segunda.inicio, segunda.fin), 'Destino');

    // Una línea larga se recorta alrededor de la mención.
    final larga = '${'palabra ' * 60}[[Destino]]${' final' * 40}';
    final recorte = MencionEnlace.extraer(
      larga,
      SintaxisEnlaceInterno.menciones(larga, 'Destino').single,
    );
    expect(recorte.texto.length, lessThanOrEqualTo(162));
    expect(recorte.texto, startsWith('…'));
    expect(recorte.texto, endsWith('…'));
    expect(recorte.texto.substring(recorte.inicio, recorte.fin), 'Destino');
  });

  group('Un extracto más largo que su tope', () {
    // Cada «letra» es un carácter para quien lee, aunque ocupe varias
    // posiciones: un par sustituto, una familia unida, una bandera, un tono
    // de piel, una tecla o una tilde combinante.
    const letras = {
      'letras': 'a',
      'emojis': '😀',
      'familias': '👨\u200D👩\u200D👧',
      'banderas': '🇪🇸',
      'tonos de piel': '👍🏽',
      'teclas': '1\uFE0F\u20E3',
      'tildes sueltas': 'e\u0301',
    };

    /// Lo que se enseña, sin los puntos suspensivos de los extremos.
    String visible(MencionEnlace mencion) => mencion.texto
        .replaceFirst(RegExp('^…'), '')
        .replaceFirst(RegExp(r'…$'), '');

    void comprobar(MencionEnlace mencion, String linea, String alias) {
      expect(mencion.inicio, inInclusiveRange(0, mencion.fin));
      expect(mencion.fin, lessThanOrEqualTo(mencion.texto.length));
      expect(mencion.texto.length, lessThanOrEqualTo(162));
      // Ningún carácter queda partido: todos están enteros en la línea.
      final enteros = {...linea.characters, '…'};
      expect(enteros.containsAll(mencion.texto.characters), isTrue);
      expect(linea, contains(visible(mencion)));
      // El resaltado es el principio del alias, entero o recortado.
      final resaltado = mencion.texto.substring(mencion.inicio, mencion.fin);
      expect(resaltado, isNotEmpty);
      expect(alias, startsWith(resaltado));
      expect(enteros.containsAll(resaltado.characters), isTrue);
    }

    for (final MapEntry(key: nombre, value: letra) in letras.entries) {
      for (final cantidad in [159, 160, 161, 200]) {
        test('Un alias de $cantidad $nombre se recorta con su resaltado', () {
          final alias = letra * cantidad;
          final fuente = 'Antes\n- Ver [[Plan|$alias]] hoy.\nDespués';
          final offset = SintaxisEnlaceInterno.menciones(fuente, 'Plan').single;
          final mencion = MencionEnlace.extraer(fuente, offset);
          comprobar(mencion, 'Ver $alias hoy.', alias);
          // Se sigue llegando al enlace original.
          expect(mencion.offset, fuente.indexOf('[[Plan|'));
          final resaltado = mencion.texto.substring(
            mencion.inicio,
            mencion.fin,
          );
          if (alias.length <= 160) {
            expect(resaltado, alias);
          } else {
            expect(mencion.texto, endsWith('…'));
            expect(resaltado.length, greaterThan(160 - letra.length));
          }
        });
      }

      test('El corte alrededor de la mención no parte $nombre', () {
        for (final delante in ['', 'x', 'xy']) {
          final fuente = '$delante${letra * 90}[[Destino]]${letra * 90}';
          final mencion = MencionEnlace.extraer(
            fuente,
            fuente.indexOf('[[Destino]]'),
          );
          comprobar(
            mencion,
            '$delante${letra * 90}Destino${letra * 90}',
            'Destino',
          );
          expect(
            mencion.texto.substring(mencion.inicio, mencion.fin),
            'Destino',
          );
        }
      });

      test('Una mención sin enlazar más larga que el tope ($nombre)', () {
        final titulo = letra * 200;
        final fuente = 'Se habla de $titulo aquí.';
        final mencion = MencionEnlace.extraer(
          fuente,
          fuente.indexOf(titulo),
          longitud: titulo.length,
        );
        comprobar(mencion, fuente, titulo);
        expect(mencion.offset, fuente.indexOf(titulo));
      });
    }

    test(
      'Un solo carácter más largo que el tope no deja el extracto vacío',
      () {
        // Una letra con doscientas marcas combinantes es un único carácter.
        final monstruo = 'Z${'\u0301' * 200}';
        final fuente = 'Ver [[Plan|$monstruo y más]] hoy.';
        final mencion = MencionEnlace.extraer(fuente, fuente.indexOf('[['));
        expect(mencion.inicio, inInclusiveRange(0, mencion.fin));
        expect(mencion.fin, lessThanOrEqualTo(mencion.texto.length));
        expect(mencion.texto.substring(mencion.inicio, mencion.fin), monstruo);
      },
    );
  });

  testWidgets('Un enlace con un alias de 200 letras no rompe los detalles', (
    p,
  ) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(1440, 900);
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final relleno = List.generate(60, (i) => 'Párrafo $i.').join('\n\n');
    final origen = '$relleno\n\nMira [[Plan|${'a' * 200}]] y 😀 [[Plan]].';
    Nota nota(String id, String titulo, String contenido) => Nota(
      id: id,
      titulo: titulo,
      contenido: contenido,
      creadaEl: DateTime(2026),
      modificadaEl: DateTime(2026),
    );
    final c = ControladorBoveda(
      RepositorioMemoria()
        ..guardada = Boveda(
          notas: [nota('plan', 'Plan', 'Hola.'), nota('otra', 'Otra', origen)],
          idSeleccionada: 'plan',
        ),
    );
    await c.inicializar();
    addTearDown(c.dispose);
    c.cambiarModoEditor(ModoEditor.editar);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    if (find.text('ENLACES ENTRANTES').evaluate().isEmpty) {
      await p.tap(find.byTooltip('Mostrar detalles'));
      await p.pumpAndSettle();
    }
    expect(p.takeException(), isNull);
    final extracto = find.descendant(
      of: find.byKey(const Key('columna-detalles')),
      matching: find.textContaining('a' * 100, findRichText: true),
    );
    expect(extracto, findsOneWidget);
    await p.tap(extracto);
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.id, 'otra');
    final campo = p.state<EditableTextState>(find.byType(EditableText).last);
    expect(
      campo.textEditingValue.selection.baseOffset,
      origen.indexOf('[[Plan|'),
    );
    expect(p.takeException(), isNull);
  });

  testWidgets('Pulsar una mención abre la nota de origen en ella', (p) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(1400, 900);
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final relleno = List.generate(60, (i) => 'Párrafo $i.').join('\n\n');
    final origen = '$relleno\n\nAquí se cita [[Destino]] por fin.';
    Nota nota(String id, String titulo, String contenido) => Nota(
      id: id,
      titulo: titulo,
      contenido: contenido,
      creadaEl: DateTime(2026),
      modificadaEl: DateTime(2026),
    );
    final c = ControladorBoveda(
      RepositorioMemoria()
        ..guardada = Boveda(
          notas: [
            nota('destino', 'Destino', 'Hola.'),
            nota('origen', 'Origen', origen),
          ],
          idSeleccionada: 'destino',
        ),
    );
    await c.inicializar();
    addTearDown(c.dispose);
    c.cambiarModoEditor(ModoEditor.editar);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    if (find.text('ENLACES ENTRANTES').evaluate().isEmpty) {
      await p.tap(find.byTooltip('Mostrar detalles'));
      await p.pumpAndSettle();
    }
    final frase = find.text(
      'Aquí se cita Destino por fin.',
      findRichText: true,
    );
    expect(frase, findsOneWidget);
    await p.tap(frase);
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.id, 'origen');
    final campo = p.state<EditableTextState>(find.byType(EditableText).last);
    expect(
      campo.textEditingValue.selection.baseOffset,
      origen.indexOf('[[Destino]]'),
    );
    final caret = campo.renderEditable.localToGlobal(
      campo.renderEditable
          .getLocalRectForCaret(
            TextPosition(offset: origen.indexOf('[[Destino]]')),
          )
          .topLeft,
    );
    expect(caret.dy, inInclusiveRange(0, 900));
    expect(p.takeException(), isNull);
  });

  testWidgets('Desde la búsqueda lateral, la nota se abre en la coincidencia', (
    p,
  ) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(1400, 900);
    addTearDown(p.view.reset);
    GestorIdiomas.instancia.actual = 'es';
    final relleno = List.generate(60, (i) => 'Párrafo $i.').join('\n\n');
    final contenido = '$relleno\n\nLa canción del final.';
    final c = ControladorBoveda(
      RepositorioMemoria()
        ..guardada = Boveda(
          notas: [
            Nota(
              id: 'larga',
              titulo: 'Larga',
              contenido: contenido,
              creadaEl: DateTime(2026),
              modificadaEl: DateTime(2026),
            ),
            Nota(
              id: 'otra',
              titulo: 'Otra',
              contenido: 'Nada.',
              creadaEl: DateTime(2026),
              modificadaEl: DateTime(2026),
            ),
          ],
          idSeleccionada: 'otra',
        ),
    );
    await c.inicializar();
    addTearDown(c.dispose);
    // Al escribir, el cursor va a la coincidencia. Leyendo se señala en la
    // lectura: eso lo comprueba busqueda_en_lectura_test.
    c.cambiarModoEditor(ModoEditor.editar);
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    c.cambiarBusqueda('CANCION');
    await p.pumpAndSettle();
    await p.tap(find.text('Larga').first);
    await p.pumpAndSettle();
    expect(c.notaSeleccionada!.id, 'larga');
    final campo = p.state<EditableTextState>(find.byType(EditableText).last);
    expect(
      campo.textEditingValue.selection.baseOffset,
      contenido.indexOf('canción'),
    );
    expect(p.takeException(), isNull);
  });
}
