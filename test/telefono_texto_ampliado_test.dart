// En un teléfono con el texto del sistema ampliado, la búsqueda de notas y
// el mapa de ideas caben enteros, con el teclado guardado y en pantalla.
// ignore_for_file: deprecated_member_use
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/apertura_rapida.dart';
import 'package:notekat/interfaz/componentes/vista_mapa.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await GestorIdiomas.instancia.cargar();
    for (final (nombre, ruta) in [
      ('Inter', 'recursos/fuentes/Inter.ttf'),
      ('JetBrainsMono', 'recursos/fuentes/JetBrainsMono.ttf'),
    ]) {
      final bytes = File(ruta).readAsBytesSync();
      await (FontLoader(
        nombre,
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });
  tearDown(() => GestorIdiomas.instancia.actual = 'es');

  const alto = 640.0;
  const teclado = 280.0;
  const notas = 14;

  Future<ControladorBoveda> preparar(WidgetTester p, String idioma) async {
    GestorIdiomas.instancia.actual = idioma;
    final c = ControladorBoveda(RepositorioMemoria());
    await c.inicializar();
    addTearDown(c.dispose);
    c.configurar('idioma', idioma);
    c.anadirCarpeta('Una carpeta de nombre largo/Otra dentro de ella');
    for (var i = 0; i < notas; i++) {
      c.crearNota(
        titulo: 'Una nota con un título larguísimo número $i',
        contenido:
            'Empieza con unas cuantas palabras antes de la zarzamora buscada '
            'y sigue con otras tantas después. [[Bienvenido a Notekat]]',
        enCarpeta: i.isEven
            ? 'Una carpeta de nombre largo/Otra dentro de ella'
            : '',
      );
    }
    c.cambiarModoEditor(ModoEditor.leer);
    return c;
  }

  for (final idioma in ['es', 'de']) {
    for (final ancho in [320.0, 360.0, 390.0]) {
      testWidgets('La búsqueda y el mapa caben con el texto ampliado: '
          '$idioma, ${ancho.toInt()} px', (p) async {
        p.view.devicePixelRatio = 1;
        p.view.physicalSize = Size(ancho, alto);
        addTearDown(p.view.reset);
        addTearDown(p.platformDispatcher.clearAllTestValues);
        final c = await preparar(p, idioma);
        await p.pumpWidget(AplicacionNotekat(controller: c));
        await p.pumpAndSettle();

        final errores = <String>[];
        Future<void> asentar(String donde) async {
          final anterior = FlutterError.onError;
          FlutterError.onError = (detalle) => errores.add(
            '$donde: ${detalle.exceptionAsString().split('\n').first} '
            '${detalle.toString().split('\n').where((l) => l.contains('.dart:')).take(1).join()}',
          );
          await p.pumpAndSettle();
          FlutterError.onError = anterior;
        }

        // Lo que no cabe se anota y se dice todo junto al final.
        void anotar(bool cabe, String que) {
          if (!cabe) errores.add(que);
        }

        final paleta = find.byType(AperturaRapida);
        final lista = find.descendant(
          of: paleta,
          matching: find.byType(ListView),
        );
        final filas = find.descendant(
          of: lista,
          matching: find.byType(InkWell),
        );

        /// La paleta queda entera sobre el teclado, sus filas no pierden
        /// texto por abajo y desplazando se llega a la última.
        Future<void> comprobarPaleta(
          String donde, {
          required bool conTeclado,
          String? ultima,
        }) async {
          final zona = Rect.fromLTWH(
            0,
            0,
            ancho,
            alto - (conTeclado ? teclado : 0),
          );
          final caja = p.getRect(
            find.descendant(of: paleta, matching: find.byType(Material)).first,
          );
          anotar(
            zona.expandToInclude(caja) == zona,
            '$donde: la paleta $caja se sale de $zona',
          );
          final visto = p.getRect(lista);
          anotar(
            caja.expandToInclude(visto) == caja,
            '$donde: la lista $visto se sale de la paleta $caja',
          );
          void comprobarFilas(String cuando) {
            expect(filas, findsWidgets, reason: donde);
            for (final fila in filas.evaluate()) {
              final hueco = p.getRect(find.byWidget(fila.widget));
              for (final texto
                  in find
                      .descendant(
                        of: find.byWidget(fila.widget),
                        matching: find.byType(Text),
                      )
                      .evaluate()) {
                final rect = p.getRect(find.byWidget(texto.widget));
                anotar(
                  rect.top >= hueco.top && rect.bottom <= hueco.bottom,
                  '$donde, $cuando: el texto $rect se sale de su fila $hueco',
                );
              }
            }
          }

          comprobarFilas('al principio');
          // Hasta la última: cabe entera en lo que se ve de la lista.
          final recorrido = Scrollable.of(p.element(filas.first)).position;
          recorrido.jumpTo(recorrido.maxScrollExtent);
          await asentar('$donde, al final');
          comprobarFilas('al final');
          if (ultima == null) return;
          final fin = p.getRect(
            find.ancestor(
              of: find.descendant(of: lista, matching: find.text(ultima)),
              matching: find.byType(InkWell),
            ),
          );
          anotar(
            visto.expandToInclude(fin) == visto &&
                caja.expandToInclude(fin) == caja,
            '$donde: la última fila $fin no cabe en la lista $visto',
          );
        }

        for (final escala in [1.0, 1.5, 2.0]) {
          p.platformDispatcher.textScaleFactorTestValue = escala;
          for (final conTeclado in [false, true]) {
            final donde =
                '${(escala * 100).toInt()} %, '
                '${conTeclado ? 'con teclado' : 'sin teclado'}';
            p.view.viewInsets = FakeViewPadding(
              bottom: conTeclado ? teclado : 0,
            );

            // El mapa: el rótulo de cada nota cabe en su nodo.
            c.mostrarMapa(true);
            await asentar('$donde, mapa');
            expect(find.byType(VistaMapa), findsOneWidget, reason: donde);
            for (final nota in c.notasActivas) {
              final nodo = find.byKey(ValueKey('nodo-${nota.id}'));
              final rotulo = find.descendant(
                of: nodo,
                matching: find.byType(Text),
              );
              final caja = p.renderObject<RenderBox>(nodo);
              final texto = p.renderObject<RenderBox>(rotulo);
              final sobra =
                  caja.localToGlobal(Offset(0, caja.size.height)).dy -
                  texto.localToGlobal(Offset(0, texto.size.height)).dy;
              anotar(
                sobra > -.01,
                '$donde: el rótulo de «${nota.titulo}» se sale de su nodo '
                '(${sobra.toStringAsFixed(1)})',
              );
            }

            // La búsqueda, abierta sobre el mapa: todas las notas.
            await p.tap(find.byKey(const Key('movil-buscar')));
            await asentar('$donde, buscar');
            expect(paleta, findsOneWidget, reason: donde);
            await comprobarPaleta(
              '$donde, buscar',
              conTeclado: conTeclado,
              ultima: c.notasActivas.last.titulo,
            );
            // Por una palabra del contenido: cada fila lleva además el
            // fragmento y la carpeta.
            await p.enterText(
              find.byKey(const Key('apertura-rapida')),
              'zarzamora',
            );
            await asentar('$donde, fragmentos');
            final halladas = c.notasActivas
                .where((n) => n.contenido.contains('zarzamora'))
                .toList();
            expect(halladas, hasLength(notas));
            await comprobarPaleta(
              '$donde, fragmentos',
              conTeclado: conTeclado,
              ultima: halladas.last.titulo,
            );
            // Los comandos, con su fila más baja y la tecla de su atajo.
            await p.tap(find.byKey(const Key('alternar-comandos')));
            await asentar('$donde, comandos');
            await comprobarPaleta('$donde, comandos', conTeclado: conTeclado);
            // Sin resultados, el aviso también cabe.
            await p.enterText(
              find.byKey(const Key('apertura-rapida')),
              'zzzzzz',
            );
            await asentar('$donde, sin resultados');
            final aviso = find.text(t('No se han encontrado notas.'));
            expect(aviso, findsOneWidget, reason: donde);
            anotar(
              p.getRect(aviso).bottom <= alto - (conTeclado ? teclado : 0),
              '$donde: el aviso de que no hay notas no cabe',
            );
            await p.sendKeyEvent(LogicalKeyboardKey.escape);
            await asentar('$donde, cerrar');
            expect(paleta, findsNothing, reason: donde);
            c.mostrarMapa(false);
            await asentar('$donde, notas');
          }
        }
        p.view.resetViewInsets();
        expect(errores, isEmpty, reason: errores.join('\n'));
      }, variant: TargetPlatformVariant.only(TargetPlatform.android));
    }
  }
}
