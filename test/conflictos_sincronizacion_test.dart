// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/conflictos_sincronizacion.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/resolver_conflictos.dart';
import 'package:notekat/interfaz/modulos/panel_sincronizacion.dart';
import 'package:notekat/sincronizacion/almacen_secreto.dart';
import 'package:notekat/sincronizacion/cuenta_google.dart';
import 'package:notekat/sincronizacion/gestor_sincronizacion.dart';
import 'package:notekat/sincronizacion/servicio_sincronizacion.dart';
import 'package:notekat/sincronizacion/transporte.dart';

import 'soporte/repositorio_memoria.dart';

class _Nube implements TransporteSincronizacion {
  String? contenido;
  var numero = 0;

  @override
  Future<DocumentoRemoto> leer() async =>
      DocumentoRemoto(contenido, contenido == null ? null : '$numero');

  @override
  Future<String?> version() async => contenido == null ? null : '$numero';

  @override
  Future<String?> escribir(String nuevo, String? versionAnterior) async {
    if (versionAnterior != (contenido == null ? null : '$numero')) {
      throw CambioRemoto();
    }
    contenido = nuevo;
    return '${++numero}';
  }

  @override
  void cerrar() {}
}

class _Llavero implements AlmacenSecreto {
  final datos = <String, String>{};
  @override
  Future<String?> leer(String clave) async => datos[clave];
  @override
  Future<void> guardar(String clave, String? valor) async {
    valor == null ? datos.remove(clave) : datos[clave] = valor;
  }
}

class _Cuenta implements CuentaGoogle {
  @override
  bool get disponible => true;
  @override
  Future<void> desconectar() async {}
  @override
  Future<void> recordar(bool valor) async {}
  @override
  Future<String> token({bool renovar = false, bool interactivo = true}) =>
      throw const PermisoGoogleNecesario();
}

Nota _nota(String contenido, {String titulo = 'Compartida', int minuto = 0}) =>
    Nota(
      id: 'compartida',
      titulo: titulo,
      contenido: contenido,
      creadaEl: DateTime(2026),
      modificadaEl: DateTime(2026, 1, 1, 0, minuto),
    );

/// Una bóveda con la pareja que deja la sincronización al chocar dos
/// ediciones: la original con [local] y su copia con [remota].
List<Nota> _conConflicto(
  String local,
  String remota, {
  String tituloRemoto = 'Compartida',
}) {
  final base = _nota('base');
  final mezcla = mezclarNotas(
    [_nota(local, minuto: 1)],
    [_nota(remota, titulo: tituloRemoto, minuto: 2)],
    {base.id: huellaNota(base)},
  );
  expect(mezcla.conflictos, 1);
  return mezcla.notas;
}

Future<ControladorBoveda> _controlador(List<Nota> notas) async {
  final c = ControladorBoveda(
    RepositorioMemoria()..guardada = Boveda(notas: notas),
  );
  await c.inicializar();
  addTearDown(() async {
    await c.guardarPendientes();
    c.dispose();
  });
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await GestorIdiomas.instancia.cargar();
    GestorIdiomas.instancia.actual = 'es';
  });

  group('Parejas en conflicto', () {
    test('Se reconocen por el id y la marca del título de la copia', () {
      final notas = _conConflicto('local', 'remota');
      final parejas = parejasEnConflicto(notas);
      expect(parejas, hasLength(1));
      expect(parejas.single.original.contenido, 'local');
      expect(parejas.single.copia.contenido, 'remota');
      expect(tituloSinConflicto(parejas.single.copia), 'Compartida');

      final copia = parejas.single.copia;
      // Renombrada, en la papelera o sin original deja de estar pendiente.
      expect(
        parejasEnConflicto([notas.first, copia.copiar(titulo: 'Otra')]),
        isEmpty,
      );
      expect(
        parejasEnConflicto([notas.first, copia.copiar(eliminada: true)]),
        isEmpty,
      );
      expect(parejasEnConflicto([copia]), isEmpty);
      // Un id con forma de UUID no es una copia si no existe su «original».
      expect(
        parejasEnConflicto([
          _nota('x').copiar(titulo: 'Algo (conflicto 0123ab)'),
          Nota(
            id: '8a1c2f3e-1d2c-4b5a-9e8f-0123abcdef45',
            titulo: 'Algo (conflicto 0123ab)',
            contenido: '',
            creadaEl: DateTime(2026),
            modificadaEl: DateTime(2026),
          ),
        ]),
        isEmpty,
      );
    });

    test('La mezcla con marcas conserva lo común una vez', () {
      final mezcla = mezclaConMarcas(
        'a\nb\nc\nd',
        'a\nB\nc\nd\ne',
        etiquetaLocal: 'Local',
        etiquetaRemota: 'Remota',
      );
      expect(
        mezcla,
        'a\n<<<<<<< Local\nb\n=======\nB\n>>>>>>> Remota\nc\nd\n'
        '<<<<<<< Local\n=======\ne\n>>>>>>> Remota',
      );
      expect(tieneMarcasDeConflicto(mezcla), isTrue);
      expect(tieneMarcasDeConflicto('a\n== b ==\n<<< c'), isFalse);
      expect(
        mezclaConMarcas(
          'igual',
          'igual',
          etiquetaLocal: 'L',
          etiquetaRemota: 'R',
        ),
        'igual',
      );
    });
  });

  group('Resoluciones', () {
    test('Conservar la local: la remota pasa al historial', () async {
      final c = await _controlador(_conConflicto('local', 'remota'));
      final pareja = conflictosPendientes(c).single;
      resolverConflicto(c, pareja, ResolucionConflicto.local);
      expect(c.notaPorId('compartida')!.contenido, 'local');
      expect(c.versionesDe('compartida').map((v) => v.contenido), ['remota']);
      expect(c.notaPorId(pareja.copia.id)!.eliminada, isTrue);
      expect(conflictosPendientes(c), isEmpty);
    });

    test(
      'Conservar la remota: la local pasa al historial y se recupera el título',
      () async {
        final c = await _controlador(
          _conConflicto('local', 'remota', tituloRemoto: 'Nuevo nombre'),
        );
        final pareja = conflictosPendientes(c).single;
        resolverConflicto(c, pareja, ResolucionConflicto.remota);
        final nota = c.notaPorId('compartida')!;
        expect(nota.contenido, 'remota');
        expect(nota.titulo, 'Nuevo nombre');
        expect(c.versionesDe('compartida').first.contenido, 'local');
        expect(c.notaPorId(pareja.copia.id)!.eliminada, isTrue);
        expect(conflictosPendientes(c), isEmpty);
      },
    );

    test('Guardar una combinación: las dos pasan al historial', () async {
      final c = await _controlador(_conConflicto('local', 'remota'));
      final pareja = conflictosPendientes(c).single;
      resolverConflicto(
        c,
        pareja,
        ResolucionConflicto.combinada,
        contenido: 'local y remota',
      );
      expect(c.notaPorId('compartida')!.contenido, 'local y remota');
      expect(c.versionesDe('compartida').map((v) => v.contenido), [
        'local',
        'remota',
      ]);
      expect(c.notaPorId(pareja.copia.id)!.eliminada, isTrue);
      // La copia sigue en la papelera, con su texto: no se borra.
      expect(c.notaPorId(pareja.copia.id)!.contenido, 'remota');
    });

    test('Conservar ambas: la copia pierde la marca y nada cambia', () async {
      final c = await _controlador(_conConflicto('local', 'remota'));
      final pareja = conflictosPendientes(c).single;
      resolverConflicto(c, pareja, ResolucionConflicto.ambas);
      expect(c.notaPorId('compartida')!.contenido, 'local');
      final copia = c.notaPorId(pareja.copia.id)!;
      expect(copia.contenido, 'remota');
      expect(copia.eliminada, isFalse);
      expect(copia.titulo, 'Compartida (2)');
      expect(c.versionesDe('compartida'), isEmpty);
      expect(conflictosPendientes(c), isEmpty);
    });
  });

  group('Repetir la sincronización', () {
    /// Dos dispositivos chocan al editar la misma nota. Devuelve el que ha
    /// encontrado el conflicto (B), el otro (A) y cómo sincronizar cada uno.
    Future<
      ({
        ControladorBoveda a,
        ControladorBoveda b,
        Future<int> Function(ControladorBoveda) sincronizar,
      })
    >
    chocar() async {
      final nube = _Nube();
      final servicio = ServicioSincronizacion();
      final a = await _controlador([_nota('base')]);
      final b = await _controlador(const []);
      Future<int> sincronizar(ControladorBoveda c) =>
          servicio.sincronizar(c, nube, 'memoria');
      await sincronizar(a);
      await sincronizar(b);
      a.actualizarContenido('compartida', 'texto de A');
      b.actualizarContenido('compartida', 'texto de B');
      expect(await sincronizar(a), 0);
      expect(await sincronizar(b), 1);
      return (a: a, b: b, sincronizar: sincronizar);
    }

    for (final (resolucion, esperado) in [
      (ResolucionConflicto.local, 'texto de B'),
      (ResolucionConflicto.remota, 'texto de A'),
      (ResolucionConflicto.combinada, 'A y B'),
      (ResolucionConflicto.ambas, 'texto de B'),
    ]) {
      test('${resolucion.name}: no vuelve a crear la copia', () async {
        final (:a, :b, :sincronizar) = await chocar();
        final pareja = conflictosPendientes(b).single;
        resolverConflicto(b, pareja, resolucion, contenido: 'A y B');
        final notas = b.todasLasNotas.length;
        for (var i = 0; i < 3; i++) {
          expect(await sincronizar(b), 0);
          expect(await sincronizar(a), 0);
        }
        for (final c in [a, b]) {
          expect(c.todasLasNotas, hasLength(notas));
          expect(conflictosPendientes(c), isEmpty);
          expect(c.notaPorId('compartida')!.contenido, esperado);
          expect(
            c.notaPorId(pareja.copia.id)!.eliminada,
            resolucion != ResolucionConflicto.ambas,
          );
        }
      });
    }

    test(
      'El mismo conflicto resuelto igual en dos dispositivos no crea otro',
      () async {
        final (:a, :b, :sincronizar) = await chocar();
        // A recibe también la pareja.
        expect(await sincronizar(a), 0);
        expect(conflictosPendientes(a), hasLength(1));
        resolverConflicto(
          a,
          conflictosPendientes(a).single,
          ResolucionConflicto.remota,
        );
        resolverConflicto(
          b,
          conflictosPendientes(b).single,
          ResolucionConflicto.remota,
        );
        final notas = b.todasLasNotas.length;
        for (var i = 0; i < 2; i++) {
          expect(await sincronizar(a), 0);
          expect(await sincronizar(b), 0);
        }
        for (final c in [a, b]) {
          expect(c.todasLasNotas, hasLength(notas));
          expect(conflictosPendientes(c), isEmpty);
          expect(c.notaPorId('compartida')!.contenido, 'texto de A');
        }
      },
    );
  });

  group('Interfaz', () {
    Future<ControladorBoveda> preparar(
      WidgetTester probador, {
      required Size tamano,
      List<Nota>? notas,
    }) async {
      probador.view.devicePixelRatio = 1;
      probador.view.physicalSize = tamano;
      addTearDown(probador.view.reset);
      final c = ControladorBoveda(
        RepositorioMemoria()
          ..guardada = Boveda(
            notas:
                notas ??
                _conConflicto('igual\nlínea local', 'igual\nlínea remota'),
          ),
      );
      await c.inicializar();
      addTearDown(c.dispose);
      await probador.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => revisarConflictos(context, c),
                  child: const Text('Abrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await probador.tap(find.text('Abrir'));
      await probador.pumpAndSettle();
      return c;
    }

    for (final movil in [false, true]) {
      testWidgets(
        'Cancelar conserva las dos copias (${movil ? 'móvil' : 'escritorio'})',
        (probador) async {
          final c = await preparar(
            probador,
            tamano: movil ? const Size(390, 844) : const Size(1440, 1000),
          );
          expect(
            find.byKey(const Key('conflicto-pantalla-completa')),
            movil ? findsOneWidget : findsNothing,
          );
          expect(find.text('− línea local'), findsOneWidget);
          expect(find.text('+ línea remota'), findsOneWidget);
          final antes = [...c.todasLasNotas];
          await probador.tap(
            find.byKey(Key(movil ? 'conflicto-cerrar' : 'conflicto-cancelar')),
          );
          await probador.pumpAndSettle();
          expect(find.byType(DialogoConflicto), findsNothing);
          expect(c.todasLasNotas, antes);
          expect(conflictosPendientes(c), hasLength(1));
          expect(c.versionesDe('compartida'), isEmpty);
          expect(probador.takeException(), isNull);
        },
      );
    }

    testWidgets('En móvil se elige una versión a pantalla completa', (
      probador,
    ) async {
      final c = await preparar(probador, tamano: const Size(390, 844));
      await probador.tap(find.byKey(const Key('vista-conflicto-remota')));
      await probador.pumpAndSettle();
      expect(find.text('línea remota'), findsOneWidget);
      await probador.tap(find.byKey(const Key('conflicto-remota')));
      await probador.pumpAndSettle();
      expect(c.notaPorId('compartida')!.contenido, 'igual\nlínea remota');
      expect(conflictosPendientes(c), isEmpty);
      expect(find.textContaining('historial de la nota'), findsOneWidget);
      expect(probador.takeException(), isNull);
    });

    testWidgets(
      'Desde el panel: sincronizar, revisar y guardar una combinación',
      (probador) async {
        probador.view.devicePixelRatio = 1;
        probador.view.physicalSize = const Size(1440, 1000);
        addTearDown(probador.view.reset);
        final nube = _Nube();
        final a = await _controlador([_nota('uno\ndos\ntres')]);
        a
          ..configurar('plugin_sincronizacion', true)
          ..configurar('tipo_sincronizacion', 'webdav')
          ..configurar('webdav_url', 'https://nas.example/notas');
        final gestor = GestorSincronizacion(
          a,
          almacen: _Llavero(),
          cuenta: _Cuenta(),
          crearTransporte: () => nube,
          pausaReintento: Duration.zero,
        );
        addTearDown(gestor.dispose);
        await gestor.sincronizar();
        final b = await _controlador(const []);
        final servicio = ServicioSincronizacion();
        await servicio.sincronizar(b, nube, 'otro');
        a.actualizarContenido('compartida', 'uno\ndos de A\ntres');
        b.actualizarContenido('compartida', 'uno\ndos de B\ntres');
        await servicio.sincronizar(b, nube, 'otro');

        await probador.pumpWidget(
          MaterialApp(
            home: Scaffold(body: PanelSincronizacion(gestor: gestor)),
          ),
        );
        expect(find.byKey(const Key('revisar-conflictos')), findsNothing);
        await probador.tap(find.text('Sincronizar ahora'));
        await probador.pumpAndSettle();
        expect(find.text('Conflictos por revisar: 1'), findsOneWidget);
        await probador.tap(find.byKey(const Key('revisar-conflictos')));
        await probador.pumpAndSettle();
        expect(find.byType(DialogoConflicto), findsOneWidget);
        expect(find.text('− dos de A'), findsOneWidget);
        expect(find.text('+ dos de B'), findsOneWidget);

        await probador.tap(find.byKey(const Key('vista-conflicto-combinar')));
        await probador.pumpAndSettle();
        final editor = find.byKey(const Key('conflicto-editor'));
        expect(
          probador.widget<TextField>(editor).controller!.text,
          'uno\n<<<<<<< Local\ndos de A\n=======\ndos de B\n'
          '>>>>>>> Remota\ntres',
        );
        expect(find.textContaining('Aún quedan marcas'), findsOneWidget);
        await probador.enterText(editor, 'uno\ndos de A y de B\ntres');
        await probador.pumpAndSettle();
        expect(find.textContaining('Aún quedan marcas'), findsNothing);
        await probador.tap(find.byKey(const Key('conflicto-guardar')));
        await probador.pumpAndSettle();

        expect(find.byType(DialogoConflicto), findsNothing);
        expect(
          a.notaPorId('compartida')!.contenido,
          'uno\ndos de A y de B\ntres',
        );
        expect(a.versionesDe('compartida').take(2).map((v) => v.contenido), [
          'uno\ndos de A\ntres',
          'uno\ndos de B\ntres',
        ]);
        expect(find.byKey(const Key('revisar-conflictos')), findsNothing);
        // Al volver a sincronizar no reaparece.
        await probador.tap(find.text('Sincronizar ahora'));
        await probador.pumpAndSettle();
        expect(find.byKey(const Key('revisar-conflictos')), findsNothing);
        expect(conflictosPendientes(a), isEmpty);
        expect(probador.takeException(), isNull);
      },
    );

    testWidgets('El aviso de una sincronización ofrece revisar', (
      probador,
    ) async {
      final c = await _controlador(_conConflicto('local', 'remota'));
      c
        ..configurar('plugin_sincronizacion', true)
        ..configurar('tipo_sincronizacion', 'webdav')
        ..configurar('webdav_url', 'https://nas.example/notas');
      final gestor = GestorSincronizacion(
        c,
        almacen: _Llavero(),
        cuenta: _Cuenta(),
        crearTransporte: _Nube.new,
        pausaReintento: Duration.zero,
      );
      addTearDown(gestor.dispose);
      await probador.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  await gestor.sincronizar();
                  if (context.mounted) avisarSincronizacion(context, gestor);
                },
                child: const Text('Sincronizar'),
              ),
            ),
          ),
        ),
      );
      await probador.tap(find.text('Sincronizar'));
      await probador.pumpAndSettle();
      expect(find.textContaining('Sincronización completada'), findsOneWidget);
      await probador.tap(find.text('Revisar'));
      await probador.pumpAndSettle();
      expect(find.byType(DialogoConflicto), findsOneWidget);
      await probador.tap(find.byKey(const Key('conflicto-local')));
      await probador.pumpAndSettle();
      expect(c.notaPorId('compartida')!.contenido, 'local');
      expect(conflictosPendientes(c), isEmpty);
    });
  });
}
