// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:archive/archive.dart';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/compartir/compartir.dart';
import 'package:notekat/dominio/adjunto.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/apertura_rapida.dart';
import 'package:notekat/interfaz/componentes/compartir_nota.dart';
import 'package:notekat/plugins/registro_plugins.dart';

import 'soporte/repositorio_memoria.dart';

/// Apunta lo que la aplicación entrega al sistema.
class _CompartidorPrueba extends Compartidor {
  _CompartidorPrueba({this.hoja = true, this.archivos = true});
  final bool hoja;
  final bool archivos;
  bool hayCorreo = true;
  Object? fallo;
  final textos = <(String texto, String titulo)>[];
  final enviados = <(String nombre, String tipoMime, Uint8List bytes)>[];
  final correos = <(String asunto, String cuerpo)>[];
  final origenes = <Rect?>[];

  @override
  bool get conHoja => hoja;
  @override
  bool get conArchivos => hoja && archivos;

  @override
  Future<void> texto(
    String texto, {
    required String titulo,
    Rect? origen,
  }) async {
    if (fallo case final error?) throw error;
    textos.add((texto, titulo));
    origenes.add(origen);
  }

  @override
  Future<void> archivo(
    String nombre,
    String tipoMime,
    Uint8List bytes, {
    required String titulo,
    Rect? origen,
  }) async {
    if (fallo case final error?) throw error;
    enviados.add((nombre, tipoMime, bytes));
    origenes.add(origen);
  }

  @override
  Future<bool> correo(String asunto, [String cuerpo = '']) async {
    correos.add((asunto, cuerpo));
    return hayCorreo;
  }
}

Nota _nota(String titulo, String contenido) => Nota(
  id: 'n',
  titulo: titulo,
  contenido: contenido,
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  group('Texto', () {
    test('lleva el título, que en Notekat se guarda aparte', () {
      expect(
        textoCompartible(_nota('Compra', '- leche\n- pan\n'), const []),
        '# Compra\n\n- leche\n- pan',
      );
      expect(textoCompartible(_nota('Vacía', '  \n'), const []), '# Vacía');
    });

    test('no repite el título si la nota ya empieza por él', () {
      expect(
        textoCompartible(_nota('Acta', '# Acta\n\nAsistentes'), const []),
        '# Acta\n\nAsistentes',
      );
      expect(
        textoCompartible(_nota('Acta', 'acta\nAsistentes'), const []),
        'acta\nAsistentes',
      );
      // Otro encabezado no es el título.
      expect(
        textoCompartible(_nota('Acta', '## Orden del día'), const []),
        '# Acta\n\n## Orden del día',
      );
    });

    test('nombra los adjuntos en lugar de su identificador', () {
      final foto = Adjunto.crear('mi foto (1).png', Uint8List.fromList([1]));
      final texto = textoCompartible(
        _nota('Viaje', 'Mira: ![la playa](${foto.enlace}) y más'),
        [foto],
      );
      expect(
        texto,
        '# Viaje\n\nMira: ![la playa](mi%20foto%20%281%29.png) y más',
      );
      expect(texto, isNot(contains(foto.id)));
    });

    test('varias notas van en orden, separadas por una regla horizontal', () {
      final foto = Adjunto.crear('foto.png', Uint8List.fromList([1]));
      expect(
        textoCompartibleNotas([
          (_nota('Uno', 'Primero'), const []),
          (_nota('Dos', '# Dos\n\n![x](${foto.enlace})'), [foto]),
        ]),
        '# Uno\n\nPrimero\n\n---\n\n# Dos\n\n![x](foto.png)',
      );
      expect(
        textoCompartibleNotas([(_nota('Sola', 'Texto'), const [])]),
        '# Sola\n\nTexto',
      );
    });

    test('el enlace de correo codifica el asunto y el cuerpo', () {
      final enlace = enlaceCorreo('Año nuevo & más', 'Línea 1\nLínea 2 + 3');
      expect(enlace.scheme, 'mailto');
      expect(
        enlace.toString(),
        'mailto:?subject=A%C3%B1o%20nuevo%20%26%20m%C3%A1s'
        '&body=L%C3%ADnea%201%0AL%C3%ADnea%202%20%2B%203',
      );
      expect(
        enlaceCorreo('Solo asunto').toString(),
        'mailto:?subject=Solo%20asunto',
      );
    });
  });

  group('Interfaz', () {
    late List<String> copiados;
    late _CompartidorPrueba compartidor;

    Future<ControladorBoveda> preparar(
      WidgetTester p, {
      bool hoja = true,
      bool archivos = true,
      bool movil = false,
      Size? ventana,
      String contenido = 'Leche y pan',
      String idioma = 'es',
      List<Adjunto> adjuntos = const [],
    }) async {
      p.view.devicePixelRatio = 1;
      p.view.physicalSize =
          ventana ?? (movil ? const Size(390, 844) : const Size(1440, 1000));
      addTearDown(p.view.reset);
      GestorIdiomas.instancia.actual = idioma;
      addTearDown(() => GestorIdiomas.instancia.actual = 'es');
      copiados = [];
      compartidor = _CompartidorPrueba(hoja: hoja, archivos: archivos);
      final anterior = Compartidor.instancia;
      Compartidor.instancia = compartidor;
      addTearDown(() => Compartidor.instancia = anterior);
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
      final repositorio = RepositorioMemoria()
        ..guardada = Boveda(
          notas: [
            Nota(
              id: 'compra',
              titulo: 'Compra',
              contenido: contenido,
              creadaEl: DateTime(2026),
              modificadaEl: DateTime(2026, 1, 2),
            ),
            Nota(
              id: 'otra',
              titulo: 'Otra',
              contenido: 'Otra cosa',
              creadaEl: DateTime(2026),
              modificadaEl: DateTime(2026),
            ),
          ],
          adjuntos: adjuntos,
          idSeleccionada: 'compra',
        );
      final c = ControladorBoveda(repositorio);
      await c.inicializar();
      addTearDown(c.dispose);
      await p.pumpWidget(AplicacionNotekat(controller: c));
      await p.pumpAndSettle();
      return c;
    }

    Future<void> comando(WidgetTester p, String texto) async {
      await p.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await p.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await p.sendKeyEvent(LogicalKeyboardKey.keyP);
      await p.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await p.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await p.pumpAndSettle();
      await p.enterText(find.byKey(const Key('apertura-rapida')), '>$texto');
      await p.pumpAndSettle();
    }

    final boton = find.byTooltip('Compartir');

    testWidgets('El botón de la nota ofrece el texto y los archivos', (
      p,
    ) async {
      await preparar(p);
      expect(boton, findsOneWidget);
      await p.tap(boton);
      await p.pumpAndSettle();
      expect(find.byKey(const Key('compartir-texto')), findsOneWidget);
      for (final formato in ['Markdown', 'HTML', 'PDF', 'ODS']) {
        expect(find.text('Archivo $formato'), findsOneWidget);
      }
      // Con hoja de compartir sobran las salidas de quien no la tiene.
      expect(find.text('Copiar el texto'), findsNothing);
      expect(find.text('Enviar por correo'), findsNothing);

      await p.tap(find.byKey(const Key('compartir-texto')));
      await p.pumpAndSettle();
      expect(compartidor.textos, [('# Compra\n\nLeche y pan', 'Compra')]);
      // En iPad y en Mac la hoja sale del botón pulsado.
      expect(
        compartidor.origenes.single,
        p.getRect(find.byType(BotonCompartir)),
      );
      expect(copiados, isEmpty);
      expect(p.takeException(), isNull);
    });

    testWidgets('Con el menú abierto, la etiqueta flotante no lo tapa', (
      p,
    ) async {
      await preparar(p);
      bool etiqueta() => p
          .widget<TooltipVisibility>(
            find.descendant(
              of: find.byType(BotonCompartir),
              matching: find.byType(TooltipVisibility),
            ),
          )
          .visible;
      expect(etiqueta(), isTrue);
      await p.tap(boton);
      await p.pumpAndSettle();
      expect(etiqueta(), isFalse);
      await p.tapAt(const Offset(700, 900));
      await p.pumpAndSettle();
      expect(find.byKey(const Key('compartir-texto')), findsNothing);
      expect(etiqueta(), isTrue);
      expect(p.takeException(), isNull);
    });

    testWidgets('Un archivo sale con el nombre de la nota y su formato', (
      p,
    ) async {
      await preparar(p);
      await p.tap(boton);
      await p.pumpAndSettle();
      expect(find.text('Archivo Markdown'), findsOneWidget);
      await p.tap(find.byKey(const Key('compartir-markdown')));
      await p.pumpAndSettle();
      final (nombre, tipo, bytes) = compartidor.enviados.single;
      expect(nombre, 'Compra.md');
      expect(tipo, 'text/markdown');
      expect(utf8.decode(bytes), 'Leche y pan');
      expect(compartidor.textos, isEmpty);

      await p.tap(boton);
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('compartir-html')));
      await p.pumpAndSettle();
      expect(compartidor.enviados.last.$1, 'Compra.html');
      expect(compartidor.enviados.last.$2, 'text/html');
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(p.takeException(), isNull);
    });

    testWidgets('Con adjuntos, el archivo los lleva y el texto los nombra', (
      p,
    ) async {
      final foto = Adjunto.crear('playa.png', Uint8List.fromList([1, 2, 3]));
      await preparar(
        p,
        contenido: 'Mira ![la playa](${foto.enlace})',
        adjuntos: [foto],
      );
      await p.tap(boton);
      await p.pumpAndSettle();
      // El menú avisa antes de que saldrá un ZIP.
      expect(find.text('Archivo Markdown (ZIP con adjuntos)'), findsOneWidget);
      await p.tap(find.byKey(const Key('compartir-markdown')));
      await p.pumpAndSettle();
      expect(compartidor.enviados.single.$1, 'Compra.zip');
      expect(compartidor.enviados.single.$2, 'application/zip');

      await p.tap(boton);
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('compartir-texto')));
      await p.pumpAndSettle();
      expect(
        compartidor.textos.single.$1,
        '# Compra\n\nMira ![la playa](playa.png)',
      );
      expect(p.takeException(), isNull);
    });

    testWidgets('Sin archivos que ofrecer, el botón comparte sin preguntar', (
      p,
    ) async {
      final c = await preparar(p, archivos: false);
      await p.tap(boton);
      await p.pumpAndSettle();
      expect(find.byKey(const Key('compartir-texto')), findsNothing);
      expect(compartidor.textos, hasLength(1));

      // Tampoco hay archivos sin el plugin que los genera.
      Compartidor.instancia = compartidor = _CompartidorPrueba();
      c.configurar(RegistroPlugins.exportacion.clavePreferencia, false);
      await p.pumpAndSettle();
      await p.tap(boton);
      await p.pumpAndSettle();
      expect(find.textContaining('Archivo '), findsNothing);
      expect(compartidor.textos, hasLength(1));
      expect(p.takeException(), isNull);
    });

    testWidgets('Sin hoja de compartir se copia o se envía por correo', (
      p,
    ) async {
      await preparar(p, hoja: false);
      await p.tap(boton);
      await p.pumpAndSettle();
      expect(find.byKey(const Key('compartir-texto')), findsNothing);
      expect(find.textContaining('Archivo '), findsNothing);
      await p.tap(find.byKey(const Key('compartir-copiar')));
      await p.pumpAndSettle();
      expect(copiados, ['# Compra\n\nLeche y pan']);
      expect(find.text('Texto de la nota copiado.'), findsOneWidget);

      await p.tap(boton);
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('compartir-correo')));
      await p.pumpAndSettle();
      expect(compartidor.correos, [('Compra', '# Compra\n\nLeche y pan')]);
      // El texto va en el mensaje: no hace falta tocar el portapapeles.
      expect(copiados, hasLength(1));
      expect(compartidor.textos, isEmpty);
      expect(p.takeException(), isNull);
    });

    testWidgets('Una nota larga se copia y el correo se abre vacío', (p) async {
      final largo = List.filled(4000, 'palabra más').join(' ');
      await preparar(p, hoja: false, contenido: largo);
      await p.tap(boton);
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('compartir-correo')));
      await p.pumpAndSettle();
      expect(compartidor.correos, [('Compra', '')]);
      expect(copiados, ['# Compra\n\n$largo']);
      expect(find.textContaining('su texto está copiado'), findsOneWidget);
      expect(p.takeException(), isNull);
    });

    testWidgets('Sin programa de correo se dice', (p) async {
      await preparar(p, hoja: false);
      compartidor.hayCorreo = false;
      await p.tap(boton);
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('compartir-correo')));
      await p.pumpAndSettle();
      expect(
        find.text('No se ha podido abrir el programa de correo.'),
        findsOneWidget,
      );
      expect(p.takeException(), isNull);
    });

    testWidgets('Si el sistema se niega, se dice y no queda nada a medias', (
      p,
    ) async {
      await preparar(p);
      compartidor.fallo = StateError('sin permiso');
      await p.tap(boton);
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('compartir-pdf')));
      await p.pumpAndSettle();
      expect(find.textContaining('No se ha podido compartir.'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);

      compartidor.fallo = null;
      await p.tap(boton);
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('compartir-texto')));
      await p.pumpAndSettle();
      expect(compartidor.textos, hasLength(1));
      expect(p.takeException(), isNull);
    });

    testWidgets('El menú de cada nota comparte esa nota, no la abierta', (
      p,
    ) async {
      final c = await preparar(p);
      await p.tap(
        find.byKey(const ValueKey('nota-otra')),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('menu-compartir')));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('compartir-texto')).last);
      await p.pumpAndSettle();
      expect(compartidor.textos, [('# Otra\n\nOtra cosa', 'Otra')]);
      expect(c.notaSeleccionada!.id, 'compra');

      expect(p.takeException(), isNull);
    });

    group('Varias notas', () {
      const juntas = '# Compra\n\nLeche y pan\n\n---\n\n# Otra\n\nOtra cosa';

      /// Marca las dos notas y abre «Compartir» en su menú contextual.
      Future<void> abrirMenu(WidgetTester p, ControladorBoveda c) async {
        // Marcar otra vez desmarcaría: compartir no toca la selección.
        if (c.notasMarcadas.isEmpty) {
          c
            ..marcarNota('compra')
            ..marcarNota('otra');
          await p.pumpAndSettle();
        }
        await p.tap(
          find.byKey(const ValueKey('nota-otra')),
          buttons: kSecondaryMouseButton,
          kind: PointerDeviceKind.mouse,
        );
        await p.pumpAndSettle();
        expect(
          find.text(t('{cantidad} notas seleccionadas', {'cantidad': 2})),
          findsOneWidget,
        );
        await p.tap(find.byKey(const Key('menu-compartir')));
        await p.pumpAndSettle();
      }

      testWidgets('El texto de todas sale junto, separado por una regla', (
        p,
      ) async {
        final c = await preparar(p);
        await abrirMenu(p, c);
        // Las mismas formas que con una nota.
        for (final formato in ['HTML', 'PDF', 'ODS']) {
          expect(find.text('Archivo $formato'), findsOneWidget);
        }
        // Varias notas en Markdown son varios archivos: van en un ZIP.
        expect(find.text('Archivo Markdown (ZIP)'), findsOneWidget);
        expect(find.text('Copiar el texto'), findsNothing);
        await p.tap(find.byKey(const Key('compartir-texto')).last);
        await p.pumpAndSettle();
        expect(compartidor.textos, [(juntas, '2 notas')]);
        expect(compartidor.origenes.single, isNotNull);
        // Compartir no cambia la selección ni la nota abierta.
        expect(c.notasMarcadas, hasLength(2));
        expect(c.notaSeleccionada!.id, 'compra');
        expect(p.takeException(), isNull);
      });

      testWidgets('Como archivo sale la exportación de varias notas', (
        p,
      ) async {
        final foto = Adjunto.crear('playa.png', Uint8List.fromList([1, 2, 3]));
        final c = await preparar(
          p,
          contenido: 'Mira ![la playa](${foto.enlace})',
          adjuntos: [foto],
        );
        await abrirMenu(p, c);
        expect(
          find.text('Archivo Markdown (ZIP con adjuntos)'),
          findsOneWidget,
        );
        await p.tap(find.byKey(const Key('compartir-markdown')).last);
        await p.pumpAndSettle();
        final (nombre, tipo, bytes) = compartidor.enviados.single;
        expect(nombre, 'Notekat.zip');
        expect(tipo, 'application/zip');
        final nombres = ZipDecoder()
            .decodeBytes(bytes)
            .files
            .map((archivo) => archivo.name)
            .toList();
        expect(nombres, contains('Compra-compra.md'));
        expect(nombres, contains('Otra-otra.md'));
        expect(nombres.where((n) => n.endsWith('playa.png')), hasLength(1));
        expect(compartidor.textos, isEmpty);
        expect(find.byType(LinearProgressIndicator), findsNothing);
        expect(p.takeException(), isNull);
      });

      testWidgets('Sin el plugin de exportación solo se comparte el texto', (
        p,
      ) async {
        final c = await preparar(p);
        c.configurar(RegistroPlugins.exportacion.clavePreferencia, false);
        await p.pumpAndSettle();
        await abrirMenu(p, c);
        expect(find.byKey(const Key('compartir-texto')), findsOneWidget);
        expect(find.textContaining('Archivo '), findsNothing);
        expect(p.takeException(), isNull);
      });

      testWidgets('Sin hoja se copian o se envían por correo', (p) async {
        final c = await preparar(p, hoja: false);
        await abrirMenu(p, c);
        expect(find.byKey(const Key('compartir-texto')), findsNothing);
        expect(find.textContaining('Archivo '), findsNothing);
        await p.tap(find.byKey(const Key('compartir-copiar')).last);
        await p.pumpAndSettle();
        expect(copiados, [juntas]);
        expect(find.text('Texto de las notas copiado.'), findsOneWidget);

        await abrirMenu(p, c);
        await p.tap(find.byKey(const Key('compartir-correo')).last);
        await p.pumpAndSettle();
        expect(compartidor.correos, [('2 notas', juntas)]);
        expect(copiados, hasLength(1));
        expect(p.takeException(), isNull);
      });

      testWidgets('Si no caben en el correo, se copian y se avisa', (p) async {
        final largo = List.filled(4000, 'palabra más').join(' ');
        final c = await preparar(p, hoja: false, contenido: largo);
        await abrirMenu(p, c);
        await p.tap(find.byKey(const Key('compartir-correo')).last);
        await p.pumpAndSettle();
        expect(compartidor.correos, [('2 notas', '')]);
        expect(copiados, ['# Compra\n\n$largo\n\n---\n\n# Otra\n\nOtra cosa']);
        expect(
          find.text(
            'Las notas son largas para abrirlas en el correo: su texto está copiado, pégalo en el mensaje.',
          ),
          findsOneWidget,
        );
        expect(p.takeException(), isNull);
      });

      testWidgets('Está en los cinco idiomas', (p) async {
        for (final (idioma, asunto, copiado) in const [
          ('es', '2 notas', 'Texto de las notas copiado.'),
          ('en', '2 notes', 'Text of the notes copied.'),
          ('fr', '2 notes', 'Texte des notes copié.'),
          ('de', '2 Notizen', 'Text der Notizen kopiert.'),
          ('pt', '2 notas', 'Texto das notas copiado.'),
        ]) {
          final c = await preparar(p, hoja: false, idioma: idioma);
          await abrirMenu(p, c);
          await p.tap(find.byKey(const Key('compartir-copiar')).last);
          await p.pumpAndSettle();
          expect(find.text(copiado), findsOneWidget, reason: idioma);
          await abrirMenu(p, c);
          await p.tap(find.byKey(const Key('compartir-correo')).last);
          await p.pumpAndSettle();
          expect(compartidor.correos.single.$1, asunto, reason: idioma);
          expect(p.takeException(), isNull, reason: idioma);
        }
      });
    });

    testWidgets('Se comparte lo último escrito, aunque no esté guardado', (
      p,
    ) async {
      final c = await preparar(p);
      c.cambiarModoEditor(ModoEditor.editar);
      await p.pumpAndSettle();
      await p.enterText(find.byKey(const Key('markdown-editor')), 'Huevos');
      await p.pump();
      await p.tap(boton);
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('compartir-texto')));
      await p.pumpAndSettle();
      expect(compartidor.textos.single.$1, '# Compra\n\nHuevos');
      expect(p.takeException(), isNull);
    });

    testWidgets('La paleta ofrece las mismas formas con su nombre completo', (
      p,
    ) async {
      await preparar(p);
      await comando(p, 'compartir');
      expect(find.text('Compartir el texto de la nota'), findsOneWidget);
      expect(find.text('Compartir la nota como archivo PDF'), findsOneWidget);
      await comando(p, 'compartir el texto');
      await p.testTextInput.receiveAction(TextInputAction.done);
      await p.pumpAndSettle();
      expect(find.byType(AperturaRapida), findsNothing);
      expect(compartidor.textos, [('# Compra\n\nLeche y pan', 'Compra')]);
      expect(p.takeException(), isNull);
    });

    testWidgets('Sin hoja, la paleta ofrece copiar y el correo', (p) async {
      await preparar(p, hoja: false);
      await comando(p, 'compartir');
      expect(find.text('Compartir el texto de la nota'), findsNothing);
      await comando(p, 'correo');
      expect(find.text('Enviar la nota por correo'), findsOneWidget);
      await comando(p, 'copiar el texto');
      await p.testTextInput.receiveAction(TextInputAction.done);
      await p.pumpAndSettle();
      expect(copiados, ['# Compra\n\nLeche y pan']);
      expect(p.takeException(), isNull);
    });

    testWidgets('En el móvil el botón cabe y comparte', (p) async {
      for (final ancho in [320.0, 360.0, 390.0]) {
        await preparar(p, movil: true, ventana: Size(ancho, 760));
        expect(boton, findsOneWidget, reason: 'a $ancho px');
        expect(p.takeException(), isNull, reason: 'a $ancho px');
        await p.tap(boton);
        await p.pumpAndSettle();
        await p.tap(find.byKey(const Key('compartir-texto')));
        await p.pumpAndSettle();
        expect(compartidor.textos, hasLength(1), reason: 'a $ancho px');
        expect(p.takeException(), isNull, reason: 'a $ancho px');
      }
    });

    testWidgets('En el móvil, compartir desde la lista cierra la bóveda', (
      p,
    ) async {
      await preparar(p, movil: true, hoja: false);
      await p.tap(find.byTooltip('Abrir bóveda'));
      await p.pumpAndSettle();
      await p.longPress(find.byKey(const ValueKey('nota-otra')));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('menu-compartir')));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('compartir-copiar')).last);
      await p.pumpAndSettle();
      expect(copiados, ['# Otra\n\nOtra cosa']);
      expect(find.byType(Drawer), findsNothing);
      expect(find.text('Texto de la nota copiado.'), findsOneWidget);
      expect(p.takeException(), isNull);
    });

    testWidgets('Está en los cinco idiomas', (p) async {
      for (final (idioma, nombre, copiar, copiado) in const [
        ('es', 'Compartir', 'Copiar el texto', 'Texto de la nota copiado.'),
        ('en', 'Share', 'Copy text', 'Note text copied.'),
        ('fr', 'Partager', 'Copier le texte', 'Texte de la note copié.'),
        ('de', 'Teilen', 'Text kopieren', 'Text der Notiz kopiert.'),
        ('pt', 'Partilhar', 'Copiar o texto', 'Texto da nota copiado.'),
      ]) {
        await preparar(p, hoja: false, idioma: idioma);
        await p.tap(find.byTooltip(nombre));
        await p.pumpAndSettle();
        await p.tap(find.text(copiar));
        await p.pumpAndSettle();
        expect(find.text(copiado), findsOneWidget, reason: idioma);
        expect(p.takeException(), isNull, reason: idioma);
      }
    });
  });
}
