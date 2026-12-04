// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/adjuntos_sin_uso.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/datos/repositorio_boveda_nativo.dart';
import 'package:notekat/datos/repositorio_boveda_repartida.dart';
import 'package:notekat/dominio/adjunto.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/espacio.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/zona_soltar_adjuntos.dart';
import 'package:notekat/interfaz/edicion/adjuntos_entrantes.dart';
import 'package:notekat/interfaz/modulos/almacen_adjuntos.dart';
import 'package:notekat/sincronizacion/servicio_sincronizacion.dart';
import 'package:notekat/sincronizacion/transporte.dart';

import 'soporte/repositorio_memoria.dart';

final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

Adjunto archivo(String nombre, [String datos = 'datos']) =>
    Adjunto.crear(nombre, Uint8List.fromList(utf8.encode('$nombre $datos')));

Nota nota(String id, String contenido, {bool eliminada = false}) => Nota(
  id: id,
  titulo: id,
  contenido: contenido,
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026),
  eliminada: eliminada,
  espacio: id.startsWith('e1') ? 'e1' : '',
);

class _TransporteMemoria implements TransporteSincronizacion {
  String? contenido;
  @override
  Future<DocumentoRemoto> leer() async => DocumentoRemoto(contenido, null);
  @override
  Future<String?> version() async => null;
  @override
  Future<String?> escribir(String fuente, String? versionAnterior) async {
    contenido = fuente;
    return null;
  }

  @override
  void cerrar() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await GestorIdiomas.instancia.cargar();
    GestorIdiomas.instancia.actual = 'es';
  });

  test(
    'Las imágenes pegadas se nombran por su formato y respetan los límites',
    () async {
      expect(extensionImagen(png), 'png');
      expect(extensionImagen(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0])), 'jpg');
      expect(extensionImagen(Uint8List.fromList(utf8.encode('BM....'))), 'bmp');
      expect(extensionImagen(Uint8List.fromList(utf8.encode('texto'))), isNull);
      final fecha = DateTime(2026, 3, 4, 5, 6, 7);
      expect(nombreCaptura(fecha, 'png'), 'Captura 2026-03-04 05.06.07.png');
      final pegada = await imagenPegada(png, fecha);
      expect(pegada!.bytes, png);
      expect(Adjunto.crear(pegada.nombre, pegada.bytes).esImagen, isTrue);
      expect(await imagenPegada(Uint8List.fromList([1, 2, 3]), fecha), isNull);

      // Una captura idéntica reutiliza la copia guardada.
      final guardada = Adjunto.crear('antes.png', png);
      final lote = LoteAdjuntos([guardada])
        ..anadir(pegada.nombre, pegada.bytes, reutilizarIgual: true)
        ..anadir('otra.png', pegada.bytes);
      expect(lote.nuevos.first.id, guardada.id);
      expect(lote.nuevos.last.id, isNot(guardada.id));

      expect(
        () => LoteAdjuntos.comprobarTamano(Adjunto.maximoBytes + 1),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'mensaje',
            'El archivo supera el límite de 100 MB.',
          ),
        ),
      );
    },
  );

  test('Libera solo lo que no usan las notas, la papelera ni el historial, y borra su archivo', () async {
    final carpeta = await Directory.systemTemp.createTemp('notekat-liberar-');
    addTearDown(() => carpeta.delete(recursive: true));
    final usado = archivo('usado.txt');
    final enPapelera = archivo('papelera.txt');
    final enHistorial = archivo('historial.txt');
    final efimero = archivo('efimero.txt');
    final suelto = archivo('suelto.txt');
    await RepositorioBovedaNativo(carpeta).guardar(
      Boveda(
        notas: [
          nota('activa', usado.markdown),
          nota('borrada', enPapelera.markdown, eliminada: true),
          nota('versiones', enHistorial.markdown),
          nota('pasajera', 'Texto'),
        ],
        adjuntos: [usado, enPapelera, enHistorial, efimero, suelto],
      ),
    );
    final c = ControladorBoveda(RepositorioBovedaNativo(carpeta));
    await c.inicializar();
    addTearDown(c.dispose);
    // La versión anterior conserva la referencia.
    c.actualizarContenido('versiones', 'Ya sin archivo');
    // Escrito y borrado en el mismo tramo: no queda en el historial.
    c.actualizarContenido('pasajera', 'Texto ${efimero.markdown}');
    c.actualizarContenido('pasajera', 'Texto');
    expect(c.versionesDe('versiones').single.contenido, enHistorial.markdown);

    expect(c.adjuntosSinUso.map((a) => a.id).toSet(), {efimero.id, suelto.id});
    // Cada archivo cuenta una sola vez.
    expect(
      bytesAdjuntos([...c.adjuntosSinUso, suelto]),
      efimero.bytes.length + suelto.bytes.length,
    );
    expect(c.liberarAdjuntos(c.adjuntos.map((a) => a.id)), 2);
    expect(c.adjuntosSinUso, isEmpty);
    expect(c.adjuntosLiberados, {efimero.id, suelto.id});
    await c.guardarPendientes();

    File binario(Adjunto a) => File('${carpeta.path}/attachments/${a.id}');
    expect(binario(suelto).existsSync(), isFalse);
    expect(binario(efimero).existsSync(), isFalse);
    for (final conservado in [usado, enPapelera, enHistorial]) {
      expect(binario(conservado).existsSync(), isTrue);
    }
    final reabierta = await RepositorioBovedaNativo(carpeta).cargar();
    expect(reabierta!.adjuntos.map((a) => a.id).toSet(), {
      usado.id,
      enPapelera.id,
      enHistorial.id,
    });
    expect(
      reabierta.preferencias[claveAdjuntosLiberados],
      containsAll([efimero.id, suelto.id]),
    );
  });

  test(
    'Una bóveda repartida retira el archivo liberado de cada carpeta',
    () async {
      final principal = await Directory.systemTemp.createTemp('notekat-p-');
      final externa = await Directory.systemTemp.createTemp('notekat-e-');
      addTearDown(() => principal.delete(recursive: true));
      addTearDown(() => externa.delete(recursive: true));
      final propio = archivo('propio.txt');
      final comun = archivo('comun.txt');
      final repositorio = RepositorioBovedaRepartida(
        RepositorioBovedaNativo(principal),
        {'e1': RepositorioBovedaNativo(externa)},
        activos: {'e1'},
      );
      final espacios = [const Espacio(id: 'e1', nombre: 'Externo')];
      await repositorio.guardar(
        Boveda(
          notas: [
            nota('e1-nota', '${propio.markdown}\n${comun.markdown}'),
            nota('aqui', comun.markdown),
          ],
          espacios: espacios,
          adjuntos: [propio, comun],
        ),
      );
      final enExterna = File('${externa.path}/attachments/${propio.id}');
      expect(enExterna.existsSync(), isTrue);
      await repositorio.guardar(
        Boveda(
          notas: [
            nota('e1-nota', comun.markdown),
            nota('aqui', comun.markdown),
          ],
          espacios: espacios,
          adjuntos: [comun],
        ),
      );
      expect(enExterna.existsSync(), isFalse);
      expect(
        File('${externa.path}/attachments/${comun.id}').existsSync(),
        isTrue,
      );
      expect(
        File('${principal.path}/attachments/${comun.id}').existsSync(),
        isTrue,
      );
    },
  );

  test(
    'La sincronización no devuelve lo liberado salvo que una nota lo use',
    () async {
      final a = ControladorBoveda(
        RepositorioMemoria()..guardada = const Boveda(notas: []),
      );
      final b = ControladorBoveda(
        RepositorioMemoria()..guardada = const Boveda(notas: []),
      );
      await a.inicializar();
      await b.inicializar();
      addTearDown(() async {
        await a.guardarPendientes();
        await b.guardarPendientes();
        a.dispose();
        b.dispose();
      });
      final transporte = _TransporteMemoria();
      final servicio = ServicioSincronizacion();
      Future<int> sincronizar(ControladorBoveda c) =>
          servicio.sincronizar(c, transporte, 'prueba');
      final suelto = archivo('suelto.txt');
      a.registrarAdjuntos([suelto]);
      await sincronizar(a);
      await sincronizar(b);
      expect(b.adjuntoPorId(suelto.id), isNotNull);

      expect(a.liberarAdjuntos([suelto.id]), 1);
      await sincronizar(a);
      await sincronizar(a);
      expect(a.adjuntoPorId(suelto.id), isNull);
      // La copia compartida lo conserva: otro dispositivo puede usarlo.
      expect(transporte.contenido, contains(suelto.id));
      // Este dispositivo queda al día, sin cambios pendientes.
      expect(
        a.preferencias['huella_${ServicioSincronizacion.claveBase('prueba')}'],
        huellaCompartida(a.instantanea),
      );
      expect(b.adjuntoPorId(suelto.id), isNotNull);

      // Si otro dispositivo vuelve a usarlo, regresa.
      b.crearNota(titulo: 'Recupera', contenido: suelto.markdown);
      await sincronizar(b);
      await sincronizar(a);
      expect(a.adjuntoPorId(suelto.id)!.bytes, suelto.bytes);
    },
  );

  group('Editor', () {
    Future<ControladorBoveda> preparar(
      WidgetTester probador, {
      RepositorioMemoria? repositorio,
    }) async {
      probador.view.devicePixelRatio = 1;
      probador.view.physicalSize = const Size(1400, 900);
      addTearDown(probador.view.reset);
      final c = ControladorBoveda(repositorio ?? RepositorioMemoria());
      await c.inicializar();
      addTearDown(c.dispose);
      if (repositorio == null) {
        c.crearNota(titulo: 'Capturas', contenido: 'Antes\n\nDespués');
      }
      await probador.pumpWidget(AplicacionNotekat(controller: c));
      await probador.pumpAndSettle();
      return c;
    }

    void portapapeles(
      WidgetTester probador, {
      String? texto,
      Uint8List? imagen,
    }) {
      final anterior = lectorImagenPortapapeles;
      lectorImagenPortapapeles = () async => imagen;
      addTearDown(() => lectorImagenPortapapeles = anterior);
      probador.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (llamada) async => switch (llamada.method) {
          'Clipboard.getData' => texto == null ? null : {'text': texto},
          'Clipboard.hasStrings' => {'value': texto != null},
          _ => null,
        },
      );
      addTearDown(
        () => probador.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
    }

    Future<void> pegar(WidgetTester probador) async {
      await probador.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await probador.sendKeyEvent(LogicalKeyboardKey.keyV);
      await probador.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await probador.pumpAndSettle();
    }

    Finder imagenes() =>
        find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage);

    testWidgets(
      'Pegar una captura la adjunta en el cursor y se ve al leer y al reabrir',
      (probador) async {
        final repositorio = RepositorioMemoria();
        final c = await preparar(probador, repositorio: repositorio);
        c.crearNota(titulo: 'Capturas', contenido: 'Antes\n\nDespués');
        c.cambiarModoEditor(ModoEditor.editar);
        await probador.pumpAndSettle();
        portapapeles(probador, imagen: png);
        final campo = find.byKey(const Key('markdown-editor'));
        await probador.tap(campo);
        await probador.pumpAndSettle();
        final editable = probador.widget<TextField>(campo).controller!;
        editable.selection = const TextSelection.collapsed(offset: 5);
        await pegar(probador);

        final adjunto = c.adjuntos.single;
        expect(adjunto.nombre, startsWith('Captura '));
        expect(adjunto.esImagen, isTrue);
        expect(
          c.notaSeleccionada!.contenido,
          'Antes\n\n${adjunto.markdown}\n\n\n\nDespués',
        );
        // La misma captura otra vez no ocupa más.
        await pegar(probador);
        expect(c.adjuntos, hasLength(1));

        c.cambiarModoEditor(ModoEditor.leer);
        await probador.pumpAndSettle();
        expect(imagenes(), findsNWidgets(2));
        await c.guardarPendientes();

        // Con texto en el portapapeles se pega el texto, como siempre.
        c.cambiarModoEditor(ModoEditor.editar);
        await probador.pumpAndSettle();
        portapapeles(probador, texto: 'hola', imagen: png);
        await probador.tap(campo);
        await probador.pumpAndSettle();
        editable.selection = const TextSelection.collapsed(offset: 0);
        await pegar(probador);
        expect(c.notaSeleccionada!.contenido, startsWith('holaAntes'));
        expect(c.adjuntos, hasLength(1));
        await c.guardarPendientes();

        await probador.pumpWidget(const SizedBox());
        final otra = ControladorBoveda(repositorio);
        await otra.inicializar();
        addTearDown(otra.dispose);
        otra.seleccionarNota(c.notaSeleccionada!.id);
        otra.cambiarModoEditor(ModoEditor.leer);
        await probador.pumpWidget(AplicacionNotekat(controller: otra));
        await probador.pumpAndSettle();
        expect(otra.adjuntoPorId(adjunto.id)!.bytes, png);
        expect(imagenes(), findsNWidgets(2));
        expect(probador.takeException(), isNull);
      },
    );

    testWidgets(
      'Soltar archivos en la nota los adjunta; en la columna sigue importando Markdown',
      (probador) async {
        final c = await preparar(probador);
        final carpeta = Directory.systemTemp.createTempSync('notekat-soltar-');
        addTearDown(() => carpeta.deleteSync(recursive: true));
        final foto = File('${carpeta.path}/foto.png')..writeAsBytesSync(png);
        final texto = File('${carpeta.path}/Apuntes.md')
          ..writeAsStringSync('# Apuntes');
        final grande = File('${carpeta.path}/grande.bin')..createSync();
        (grande.openSync(
          mode: FileMode.write,
        )..truncateSync(Adjunto.maximoBytes + 1)).closeSync();

        Future<void> canal(String metodo, Object datos) =>
            probador.binding.defaultBinaryMessenger.handlePlatformMessage(
              'desktop_drop',
              const StandardMethodCodec().encodeMethodCall(
                MethodCall(metodo, datos),
              ),
              (_) {},
            );
        Future<void> soltar(Offset punto, List<String> rutas) async {
          await canal('entered', [punto.dx, punto.dy]);
          await canal('updated', [punto.dx, punto.dy]);
          await probador.pump();
          await probador.runAsync(() async {
            await canal('performOperation', rutas);
            await Future<void>.delayed(const Duration(milliseconds: 200));
          });
          await probador.pumpAndSettle();
        }

        final nota = c.notaSeleccionada!;
        final enNota = probador.getCenter(find.byType(ZonaSoltarAdjuntos));
        await canal('entered', [enNota.dx, enNota.dy]);
        await canal('updated', [enNota.dx, enNota.dy]);
        await probador.pump();
        expect(find.byKey(const Key('zona-soltar-adjuntos')), findsOneWidget);
        expect(find.byKey(const Key('zona-soltar')), findsNothing);
        await canal('exited', <double>[]);
        await probador.pump();

        await soltar(enNota, [foto.path, texto.path]);
        expect(c.adjuntos.map((a) => a.nombre), ['foto.png', 'Apuntes.md']);
        expect(
          c.notaPorId(nota.id)!.idsAdjuntos,
          c.adjuntos.map((a) => a.id).toSet(),
        );
        expect(c.todasLasNotas.where((n) => n.titulo == 'Apuntes'), isEmpty);

        await soltar(enNota, [grande.path]);
        expect(
          find.text('El archivo supera el límite de 100 MB.'),
          findsOneWidget,
        );
        expect(c.adjuntos, hasLength(2));

        final contenido = c.notaPorId(nota.id)!.contenido;
        final columna = probador.getCenter(
          find.byKey(const Key('columna-boveda')),
        );
        await soltar(columna, [texto.path]);
        expect(
          c.todasLasNotas.where((n) => n.titulo == 'Apuntes'),
          hasLength(1),
        );
        expect(c.notaPorId(nota.id)!.contenido, contenido);
        expect(c.adjuntos, hasLength(2));
        expect(probador.takeException(), isNull);
      },
    );
  });

  testWidgets('Almacenamiento muestra lo ocupado y libera con vista previa', (
    probador,
  ) async {
    final c = ControladorBoveda(RepositorioMemoria());
    await c.inicializar();
    addTearDown(c.dispose);
    final usado = archivo('usado.txt');
    final suelto = archivo('suelto.txt', 'mucho más contenido');
    c.registrarAdjuntos([usado, suelto]);
    c.crearNota(titulo: 'Una', contenido: usado.markdown);
    c.crearNota(titulo: 'Dos', contenido: usado.markdown);
    await probador.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AlmacenAdjuntos(controlador: c)),
      ),
    );
    final total = usado.bytes.length + suelto.bytes.length;
    expect(find.text('2 adjuntos ocupan $total B.'), findsOneWidget);
    expect(
      find.text(
        'Se pueden recuperar ${suelto.bytes.length} B de 1 adjuntos sin usar.',
      ),
      findsOneWidget,
    );
    await probador.tap(find.text('Liberar adjuntos sin usar'));
    await probador.pumpAndSettle();
    expect(find.text('suelto.txt'), findsOneWidget);
    expect(find.text('usado.txt'), findsNothing);
    await probador.tap(find.text('Cancelar'));
    await probador.pumpAndSettle();
    expect(c.adjuntos, hasLength(2));

    await probador.tap(find.text('Liberar adjuntos sin usar'));
    await probador.pumpAndSettle();
    await probador.tap(find.byKey(const Key('confirmar-liberar-adjuntos')));
    await probador.pumpAndSettle();
    expect(c.adjuntos.single.id, usado.id);
    expect(
      find.text('Se han liberado 1 adjuntos (${suelto.bytes.length} B).'),
      findsOneWidget,
    );
    expect(find.text('Todos los adjuntos están en uso.'), findsOneWidget);
    final boton = probador.widget<OutlinedButton>(
      find.ancestor(
        of: find.text('Liberar adjuntos sin usar'),
        matching: find.byWidgetPredicate((w) => w is OutlinedButton),
      ),
    );
    expect(boton.onPressed, isNull);
  });
}
