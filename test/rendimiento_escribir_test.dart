// ignore_for_file: deprecated_member_use
// Medición de AUD-06: lo que cuesta una pulsación con bóvedas de distinto
// tamaño. No comprueba umbrales (dependen del equipo); solo informa. Se
// ejecuta con: NOTEKAT_MEDIR=1 flutter test test/rendimiento_escribir_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idb_shim/idb_client_memory.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/datos/repositorio_boveda_indexeddb.dart';
import 'package:notekat/datos/repositorio_boveda_nativo.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/casillas.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/numeros_linea.dart';

import 'soporte/repositorio_memoria.dart';

final _medir = Platform.environment.containsKey('NOTEKAT_MEDIR');
const _tamanos = [100, 1000];
const _pulsaciones = 40;

Boveda _boveda(int cantidad) => Boveda(
  notas: [
    for (var i = 0; i < cantidad; i++)
      Nota(
        id: 'nota-$i',
        titulo: 'Nota $i',
        contenido: [
          '# Nota $i',
          for (var l = 0; l < 30; l++)
            '- [ ] Línea $l de la nota $i con [[Nota ${(i + 1) % cantidad}]] y **texto**.',
        ].join('\n'),
        creadaEl: DateTime(2026),
        modificadaEl: DateTime(2026),
      ),
  ],
  idSeleccionada: 'nota-0',
);

String _ms(List<int> micros) {
  final orden = [...micros]..sort();
  double p(double q) => orden[((orden.length - 1) * q).round()] / 1000;
  final media = orden.reduce((a, b) => a + b) / orden.length / 1000;
  return 'media ${media.toStringAsFixed(2)} ms · p50 ${p(.5).toStringAsFixed(2)}'
      ' · p95 ${p(.95).toStringAsFixed(2)}';
}

/// Solo cuenta: copiar la bóveda entera, como [RepositorioMemoria], costaría
/// más que lo que se quiere medir.
class _RepositorioContador extends RepositorioMemoria {
  @override
  Future<void> guardar(Boveda boveda) async {
    await Future<void>.value();
    escrituras++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  // Se alternan los tamaños en el mismo proceso para que el calentamiento del
  // compilador no favorezca a ninguno.
  testWidgets('Interfaz: escribir con 100 y 1.000 notas', skip: !_medir, (
    probador,
  ) async {
    probador.view.physicalSize = const Size(1440, 900);
    probador.view.devicePixelRatio = 1;
    addTearDown(probador.view.reset);
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    for (final cantidad in [..._tamanos, ..._tamanos]) {
      final repositorio = _RepositorioContador()..guardada = _boveda(cantidad);
      final controlador = ControladorBoveda(repositorio);
      await controlador.inicializar();
      controlador.cambiarModoEditor(ModoEditor.editar);
      await probador.pumpWidget(
        AplicacionNotekat(key: ObjectKey(controlador), controller: controlador),
      );
      await probador.pumpAndSettle();
      var avisos = 0;
      controlador.addListener(() => avisos++);
      var reconstruidos = 0;
      debugOnRebuildDirtyWidget = (_, _) => reconstruidos++;
      final editor = find.byKey(const Key('markdown-editor'));
      var texto = controlador.notaPorId('nota-0')!.contenido;
      // Calentar el compilador antes de medir.
      for (var i = 0; i < 10; i++) {
        texto += 'x';
        await probador.enterText(editor, texto);
        await probador.pump();
      }
      await probador.pumpAndSettle();
      avisos = 0;
      reconstruidos = 0;
      final escriturasPrevias = repositorio.escrituras;
      final cambios = <int>[];
      final fotogramas = <int>[];
      final reloj = Stopwatch();
      for (var i = 0; i < _pulsaciones; i++) {
        texto += 'x';
        reloj
          ..reset()
          ..start();
        await probador.enterText(editor, texto);
        cambios.add(reloj.elapsedMicroseconds);
        reloj
          ..reset()
          ..start();
        await probador.pump();
        fotogramas.add(reloj.elapsedMicroseconds);
      }
      await probador.pumpAndSettle();
      final escrituras = repositorio.escrituras - escriturasPrevias;
      debugOnRebuildDirtyWidget = null;
      // ignore: avoid_print
      print(
        'AUD-06 interfaz $cantidad notas: cambio ${_ms(cambios)}; '
        'fotograma ${_ms(fotogramas)}; '
        '${(avisos / _pulsaciones).toStringAsFixed(1)} avisos y '
        '${(reconstruidos / _pulsaciones).toStringAsFixed(0)} '
        'widgets reconstruidos por pulsación; $escrituras guardados.',
      );
      await probador.pumpWidget(const SizedBox());
      controlador.dispose();
    }
  });

  for (final cantidad in _tamanos) {
    test(
      'Web: guardar una pulsación con $cantidad notas',
      skip: !_medir,
      () async {
        final base = await abrirBaseDatosBoveda(newIdbFactoryMemory());
        addTearDown(base.close);
        await RepositorioBovedaWeb(base).guardar(_boveda(cantidad));
        final repositorio = RepositorioBovedaWeb(base);
        final controlador = ControladorBoveda(repositorio);
        await controlador.inicializar();
        final tiempos = <int>[];
        final reloj = Stopwatch();
        var texto = controlador.notaPorId('nota-0')!.contenido;
        for (var i = 0; i < _pulsaciones; i++) {
          texto += 'x';
          reloj
            ..reset()
            ..start();
          controlador.actualizarContenido('nota-0', texto);
          await controlador.guardarPendientes();
          reloj.stop();
          tiempos.add(reloj.elapsedMicroseconds);
        }
        final transaccion = base.transactionList([
          'workspace',
          'notes',
        ], 'readonly');
        final vault = await transaccion
            .objectStore('workspace')
            .getObject('vault');
        final nota = await transaccion.objectStore('notes').getObject('nota-0');
        await transaccion.completed;
        // Por guardado se escriben `vault` y la nota que ha cambiado.
        final bytes =
            utf8.encode(vault as String).length +
            utf8.encode(nota as String).length;
        // ignore: avoid_print
        print(
          'AUD-06 web $cantidad notas: ${_ms(tiempos)} por cambio y guardado; '
          '${(bytes / 1024).toStringAsFixed(1)} KiB por guardado.',
        );
        controlador.dispose();
      },
    );

    test(
      'Escritorio: guardar una pulsación con $cantidad notas',
      skip: !_medir,
      () async {
        final carpeta = await Directory.systemTemp.createTemp('aud06');
        addTearDown(() => carpeta.delete(recursive: true));
        await RepositorioBovedaNativo(carpeta).guardar(_boveda(cantidad));
        final controlador = ControladorBoveda(RepositorioBovedaNativo(carpeta));
        await controlador.inicializar();
        Map<String, (DateTime, int)> estado() => {
          for (final f in carpeta.listSync(recursive: true).whereType<File>())
            f.path: (f.lastModifiedSync(), f.lengthSync()),
        };
        final tiempos = <int>[];
        final reloj = Stopwatch();
        var texto = controlador.notaPorId('nota-0')!.contenido;
        var bytes = 0;
        var archivos = 0;
        for (var i = 0; i < _pulsaciones; i++) {
          final antes = estado();
          // La marca de tiempo del sistema de archivos puede ir por segundos.
          await Future<void>.delayed(const Duration(milliseconds: 2));
          texto += 'x';
          reloj
            ..reset()
            ..start();
          controlador.actualizarContenido('nota-0', texto);
          await controlador.guardarPendientes();
          reloj.stop();
          tiempos.add(reloj.elapsedMicroseconds);
          for (final MapEntry(:key, :value) in estado().entries) {
            if (antes[key] != value) {
              archivos++;
              bytes += value.$2;
            }
          }
        }
        // ignore: avoid_print
        print(
          'AUD-06 escritorio $cantidad notas: ${_ms(tiempos)} por cambio y '
          'guardado; ${(archivos / _pulsaciones).toStringAsFixed(1)} archivos '
          'y ${bytes ~/ _pulsaciones ~/ 1024} KiB escritos por guardado.',
        );
        controlador.dispose();
      },
    );
  }

  // AUD-40: el repaso completo, al volver a la ventana, lee todos los
  // archivos para ver los cambios que conservan tamaño y fecha.
  test('Escritorio: repasar todos los archivos', skip: !_medir, () async {
    for (final cantidad in [..._tamanos, ..._tamanos]) {
      final carpeta = await Directory.systemTemp.createTemp('aud40');
      await RepositorioBovedaNativo(carpeta).guardar(_boveda(cantidad));
      final repositorio = RepositorioBovedaNativo(carpeta);
      await repositorio.cargar();
      final tiempos = <int>[];
      final reloj = Stopwatch();
      for (var i = 0; i < 10; i++) {
        reloj
          ..reset()
          ..start();
        final cambios = await repositorio.leerCambiosExternos(completo: true);
        reloj.stop();
        expect(cambios.vacios, isTrue);
        tiempos.add(reloj.elapsedMicroseconds);
      }
      // Con un archivo cambiado sin tocar su tamaño ni su fecha.
      final archivo = File('${carpeta.path}/notes/Principal/Nota 0.md');
      final fecha = await archivo.lastModified();
      final texto = await archivo.readAsString();
      await archivo.writeAsString(texto.replaceFirst('Línea 0', 'Linea_0'));
      await archivo.setLastModified(fecha);
      reloj
        ..reset()
        ..start();
      final cambios = await repositorio.leerCambiosExternos(completo: true);
      reloj.stop();
      expect(cambios.modificadas.single.id, 'nota-0');
      final bytes = carpeta
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.md'))
          .fold(0, (suma, f) => suma + f.lengthSync());
      // ignore: avoid_print
      print(
        'AUD-40 repaso completo de $cantidad notas '
        '(${(bytes / 1024 / 1024).toStringAsFixed(1)} MiB): ${_ms(tiempos)} '
        'sin cambios; ${(reloj.elapsedMicroseconds / 1000).toStringAsFixed(2)} '
        'ms con una nota cambiada.',
      );
      await repositorio.cerrar();
      await carpeta.delete(recursive: true);
    }
  });

  // Marcar una casilla en la lectura de una nota larga.
  test('Casillas: marcar en notas largas', skip: !_medir, () {
    for (final cantidad in [100, 1000, 100, 1000]) {
      final texto = [
        for (var i = 0; i < cantidad; i++) ...[
          '## Bloque $i',
          '- [ ] Tarea $i con **texto**',
          '  - [x] Subtarea $i',
          '',
        ],
      ].join('\n');
      final tiempos = <int>[];
      for (final indice in [0, cantidad, 2 * cantidad - 1]) {
        final reloj = Stopwatch()..start();
        expect(Casillas.alternar(texto, indice), isNotNull);
        tiempos.add(reloj.elapsedMicroseconds);
      }
      // ignore: avoid_print
      print(
        'Casillas ${2 * cantidad}: principio, mitad y final ${_ms(tiempos)}',
      );
    }
  });

  // Pintar los números de línea al final de una nota larga.
  testWidgets('Números de línea en notas largas', skip: !_medir, (p) async {
    p.view.physicalSize = const Size(1440, 900);
    p.view.devicePixelRatio = 1;
    addTearDown(p.view.reset);
    for (final cantidad in [500, 5000, 500, 5000]) {
      final c = ControladorBoveda(
        RepositorioMemoria()
          ..guardada = Boveda(
            notas: [
              Nota(
                id: 'larga',
                titulo: 'Larga',
                contenido: [
                  for (var i = 0; i < cantidad; i++)
                    'Línea $i con algo de texto',
                ].join('\n'),
                creadaEl: DateTime(2026),
                modificadaEl: DateTime(2026),
              ),
            ],
            idSeleccionada: 'larga',
          ),
      );
      await c.inicializar();
      c.cambiarModoEditor(ModoEditor.editar);
      c.configurar('numeros_linea', true);
      await p.pumpWidget(AplicacionNotekat(key: ObjectKey(c), controller: c));
      await p.pumpAndSettle();
      final editable = p.allRenderObjects
          .whereType<RenderEditable>()
          .firstWhere((e) => e.plainText.startsWith('Línea 0'));
      final alto = editable.size.height;
      final tiempos = <int>[];
      for (var i = 0; i < 20; i++) {
        final reloj = Stopwatch()..start();
        final lineas = lineasTexto(
          editable,
          desde: alto - 800,
          hasta: alto,
        ).toList();
        tiempos.add(reloj.elapsedMicroseconds);
        expect(lineas.last.numero, cantidad);
      }
      // ignore: avoid_print
      print('Números de línea $cantidad líneas, al final: ${_ms(tiempos)}');
      await p.pumpWidget(const SizedBox());
      c.dispose();
    }
  });
}
