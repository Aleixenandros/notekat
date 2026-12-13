// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idb_shim/idb_client_memory.dart';
import 'package:notekat/aplicacion/control_pestanas.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/datos/control_escritura.dart';
import 'package:notekat/datos/repositorio_boveda_indexeddb.dart';
import 'package:notekat/dominio/adjunto.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

import 'soporte/repositorio_memoria.dart';

/// Las pestañas de un mismo navegador: cada aviso llega a todas menos a la
/// que lo envía, como con BroadcastChannel.
class _Navegador {
  final canales = <_CanalPrueba>[];
  _CanalPrueba canal() => _CanalPrueba(this).._alta();
}

class _CanalPrueba implements CanalPestanas {
  _CanalPrueba(this.navegador);
  final _Navegador navegador;
  final _avisos = StreamController<void>.broadcast();
  void _alta() => navegador.canales.add(this);

  @override
  Stream<void> get avisos => _avisos.stream;

  @override
  void avisar() {
    for (final otro in navegador.canales) {
      if (otro != this) otro._avisos.add(null);
    }
  }

  @override
  void cerrar() => navegador.canales.remove(this);
}

/// Una pestaña sin IndexedDB para probar la interfaz sin esperas reales.
class _RepositorioPestana extends RepositorioMemoria
    with ChangeNotifier
    implements ControlEscritura {
  bool _soloLectura = false;
  bool tomado = false;

  @override
  bool get soloLectura => _soloLectura;

  void perder() {
    _soloLectura = true;
    notifyListeners();
  }

  @override
  Future<Boveda?> cargar() async {
    _soloLectura = false;
    notifyListeners();
    return super.cargar();
  }

  @override
  Future<void> guardar(Boveda boveda) async {
    if (_soloLectura) throw const ControlPerdido();
    await super.guardar(boveda);
  }

  @override
  Future<void> comprobar() async {}

  @override
  Future<void> tomarControl([Boveda? pendiente]) async => tomado = true;
}

Nota _nota(String id, String titulo, [String contenido = '']) => Nota(
  id: id,
  titulo: titulo,
  contenido: contenido,
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026),
);

void main() {
  setUpAll(() => GestorIdiomas.instancia.cargar());
  late Database base;
  late _Navegador navegador;

  // Todas las pestañas abren la misma base. La de memoria se comparte por
  // nombre y cerrarla la cierra para todas, así que se abre una sola vez.
  setUp(() async {
    base = await abrirBaseDatosBoveda(newIdbFactoryMemory());
    navegador = _Navegador();
  });
  tearDown(() => base.close());

  RepositorioBovedaWeb pestana({bool conCanal = true}) =>
      RepositorioBovedaWeb(base, canal: conCanal ? navegador.canal() : null);

  /// Lo que vería una pestaña nueva al recargar la página.
  Future<List<String>> titulosAlRecargar() async {
    final boveda = await pestana(conCanal: false).cargar();
    return boveda!.notas.map((nota) => nota.titulo).toList();
  }

  /// La bóveda tal como está escrita, sin las copias apartadas.
  Future<List<String>> titulosGuardados() async {
    final transaccion = base.transactionList([
      'workspace',
      'notes',
    ], idbModeReadOnly);
    final vault = await transaccion.objectStore('workspace').getObject('vault');
    final notas = transaccion.objectStore('notes');
    final titulos = [
      for (final id
          in (jsonDecode(vault as String) as Map)['noteOrder'] as List)
        (jsonDecode(await notas.getObject(id as String) as String)
                as Map)['title']
            as String,
    ];
    await transaccion.completed;
    return titulos;
  }

  test('Una pestaña cargada antes no pisa lo que guardó otra', () async {
    final a = pestana(conCanal: false);
    final b = pestana(conCanal: false);
    final base = Boveda(notas: [_nota('comun', 'Común')]);
    await a.guardar(base);
    expect(await a.cargar(), isNotNull);
    expect(await b.cargar(), isNotNull);

    await a.guardar(Boveda(notas: [...base.notas, _nota('a', 'De A')]));
    // Sin aviso entre pestañas, la comprobación dentro de la transacción basta.
    expect(b.soloLectura, isFalse);
    await expectLater(
      b.guardar(Boveda(notas: [...base.notas, _nota('b', 'De B', 'Texto')])),
      throwsA(isA<ControlPerdido>()),
    );
    expect(b.soloLectura, isTrue);
    expect(a.soloLectura, isFalse);

    expect(await titulosGuardados(), ['Común', 'De A']);
    // Lo de B no se pierde: queda apartado y aparece al recargar.
    expect(await titulosAlRecargar(), ['Común', 'De A', 'De B']);
  });

  test('Dos pestañas se relevan sin perder ninguna nota', () async {
    final repositorioA = pestana();
    final a = ControladorBoveda(repositorioA);
    await a.inicializar();
    final repositorioB = pestana();
    final b = ControladorBoveda(repositorioB);
    await b.inicializar();
    final iniciales = a.todasLasNotas.length;

    a.crearNota(titulo: 'De A', contenido: 'Escrita en A');
    await a.guardarPendientes();
    expect(a.estadoGuardado, EstadoGuardado.guardado);
    // B se entera por el canal antes de aceptar más texto.
    await pumpEventQueue();
    expect(repositorioB.soloLectura, isTrue);
    expect(repositorioA.soloLectura, isFalse);

    // Si aun así cambia algo, no escribe la bóveda: lo aparta.
    b.crearNota(titulo: 'De B', contenido: 'Escrita en B');
    await b.guardarPendientes();
    expect(b.estadoGuardado, EstadoGuardado.error);
    expect(await titulosGuardados(), isNot(contains('De B')));

    await tomarControlPestana(b);
    expect(repositorioB.soloLectura, isFalse);
    expect(b.estadoGuardado, EstadoGuardado.guardado);
    expect(
      b.todasLasNotas.map((nota) => nota.titulo),
      containsAll(['De A', 'De B']),
    );
    await pumpEventQueue();
    expect(repositorioA.soloLectura, isTrue);

    b.crearNota(titulo: 'Otra de B', contenido: 'Tras el relevo');
    await b.guardarPendientes();
    expect(b.estadoGuardado, EstadoGuardado.guardado);

    // A ya no puede escribir; lo que intente queda apartado.
    a.crearNota(titulo: 'Tarde en A', contenido: 'Sin permiso');
    await a.guardarPendientes();
    expect(a.estadoGuardado, EstadoGuardado.error);

    final guardados = await titulosGuardados();
    expect(guardados, containsAll(['De A', 'De B', 'Otra de B']));
    expect(guardados, hasLength(iniciales + 3));
    final alRecargar = await titulosAlRecargar();
    expect(
      alRecargar,
      containsAll(['De A', 'De B', 'Otra de B', 'Tarde en A']),
    );
    expect(alRecargar, hasLength(iniciales + 4));
  });

  test(
    'Una nota cambiada en las dos pestañas se conserva como copia',
    () async {
      final a = pestana(conCanal: false);
      final b = pestana(conCanal: false);
      final adjunto = Adjunto.crear(
        'plano.txt',
        Uint8List.fromList(utf8.encode('Plano de B')),
      );
      await a.guardar(Boveda(notas: [_nota('comun', 'Común', 'Original')]));
      await a.cargar();
      await b.cargar();
      await a.guardar(Boveda(notas: [_nota('comun', 'Común', 'Versión de A')]));

      final deB = Boveda(
        notas: [_nota('comun', 'Común', 'Versión de B ${adjunto.enlace}')],
        adjuntos: [adjunto],
      );
      for (var intento = 0; intento < 2; intento++) {
        await expectLater(b.guardar(deB), throwsA(isA<ControlPerdido>()));
      }

      final nueva = pestana(conCanal: false);
      final boveda = (await nueva.cargar())!;
      final original = boveda.notas.singleWhere((n) => n.id == 'comun');
      expect(original.contenido, 'Versión de A');
      // Repetir el intento no duplica la copia.
      final copia = boveda.notas.singleWhere((n) => n.id != 'comun');
      expect(copia.titulo, contains('Común'));
      expect(copia.titulo, isNot('Común'));
      expect(copia.contenido, startsWith('Versión de B'));
      expect(boveda.adjuntos.single.id, adjunto.id);

      // Al guardarse dentro de la bóveda, la copia deja de estar apartada.
      await nueva.guardar(boveda);
      final otra = pestana(conCanal: false);
      expect((await otra.cargar())!.notas, hasLength(2));
      expect(await titulosGuardados(), hasLength(2));
    },
  );

  test(
    'Tomar el control lee lo vigente y quita el permiso a la otra',
    () async {
      final a = pestana();
      final b = pestana();
      await a.guardar(Boveda(notas: [_nota('comun', 'Común')]));
      await a.cargar();
      await b.cargar();

      await b.tomarControl();
      await pumpEventQueue();
      expect(a.soloLectura, isTrue);
      // Hasta volver a cargar, B tampoco escribe lo que tiene en memoria.
      expect(b.soloLectura, isTrue);
      await expectLater(
        b.guardar(Boveda(notas: const [])),
        throwsA(isA<ControlPerdido>()),
      );
      await b.cargar();
      expect(b.soloLectura, isFalse);
      await b.guardar(
        Boveda(notas: [_nota('comun', 'Común'), _nota('b', 'B')]),
      );
      await expectLater(
        a.guardar(Boveda(notas: const [])),
        throwsA(isA<ControlPerdido>()),
      );
      expect(await titulosGuardados(), ['Común', 'B']);
    },
  );

  testWidgets('Sin el control no se escribe y se ofrece tomarlo', (
    probador,
  ) async {
    GestorIdiomas.instancia.actual = 'es';
    probador.view.devicePixelRatio = 1;
    probador.view.physicalSize = const Size(1280, 800);
    addTearDown(probador.view.reset);
    final repositorio = _RepositorioPestana();
    final c = ControladorBoveda(repositorio);
    await c.inicializar();
    addTearDown(c.dispose);
    c.crearNota(titulo: 'Abierta', contenido: 'Texto');
    await probador.pumpWidget(AplicacionNotekat(controller: c));
    await probador.pumpAndSettle();
    final aviso = find.byKey(const Key('aviso-solo-lectura'));
    final editor = find.byKey(const Key('markdown-editor'));
    expect(aviso, findsNothing);
    expect(probador.widget<TextField>(editor).readOnly, isFalse);

    repositorio.perder();
    await probador.pumpAndSettle();
    expect(aviso, findsOneWidget);
    expect(find.text('Tomar el control'), findsOneWidget);
    expect(probador.widget<TextField>(editor).readOnly, isTrue);

    await probador.tap(find.byKey(const Key('tomar-control')));
    await probador.pumpAndSettle();
    expect(repositorio.tomado, isTrue);
    expect(aviso, findsNothing);
    expect(probador.widget<TextField>(editor).readOnly, isFalse);
  });

  testWidgets('El aviso al abrir dice qué registro está dañado', (
    probador,
  ) async {
    GestorIdiomas.instancia.actual = 'es';
    probador.view.devicePixelRatio = 1;
    probador.view.physicalSize = const Size(1280, 800);
    addTearDown(probador.view.reset);
    // IndexedDB necesita esperas reales; la interfaz, no.
    final leida = await probador.runAsync(() async {
      await pestana(
        conCanal: false,
      ).guardar(Boveda(notas: [_nota('sana', 'Sana'), _nota('rota', 'Rota')]));
      final dano = base.transaction('notes', idbModeReadWrite);
      await dano
          .objectStore('notes')
          .put(
            jsonEncode({..._nota('rota', 'Rota').aJson(), 'updatedAt': 'ayer'}),
            'rota',
          );
      await dano.completed;
      return pestana(conCanal: false).cargar();
    });
    final c = ControladorBoveda(_RepositorioPestana()..guardada = leida);
    await c.inicializar();
    addTearDown(c.dispose);
    await probador.pumpWidget(AplicacionNotekat(controller: c));
    await probador.pumpAndSettle();
    expect(find.text('Sana'), findsWidgets);
    expect(
      find.text('No se han podido leer 1 archivos de la bóveda.'),
      findsOneWidget,
    );

    await probador.tap(find.text('Ver'));
    await probador.pumpAndSettle();
    expect(find.text('Archivos sin leer'), findsOneWidget);
    expect(find.text('notes/rota · Rota'), findsOneWidget);
  });
}
