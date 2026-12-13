// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion/copia_seguridad.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/modulos/panel_copia_seguridad.dart';
import 'package:notekat/sincronizacion/almacen_secreto.dart';
import 'package:notekat/sincronizacion/cuenta_google.dart';
import 'package:notekat/sincronizacion/gestor_sincronizacion.dart';
import 'package:notekat/sincronizacion/transporte.dart';

import 'soporte/repositorio_memoria.dart';
import 'soporte/selector_archivos_memoria.dart';

final _fecha = DateTime.utc(2026, 3, 1, 10);

Nota _nota(String id, String titulo, String contenido) => Nota(
  id: id,
  titulo: titulo,
  contenido: contenido,
  creadaEl: _fecha,
  modificadaEl: _fecha,
);

const _conSincronizacion = {
  'plugin_sincronizacion': true,
  'tipo_sincronizacion': 'webdav',
  'webdav_url': 'https://nas.example/notas',
};

/// Detiene la próxima escritura o lectura hasta que la prueba lo diga.
class _RepositorioRetenido extends RepositorioMemoria {
  Completer<void>? _escribiendo;
  Completer<void>? _seguirEscritura;
  Completer<void>? _leyendo;
  Completer<void>? _seguirLectura;

  /// Se completa cuando la siguiente escritura queda detenida.
  Future<void> retenerEscritura() {
    _seguirEscritura = Completer<void>();
    return (_escribiendo = Completer<void>()).future;
  }

  void soltarEscritura() => _seguirEscritura!.complete();

  Future<void> retenerLectura() {
    _seguirLectura = Completer<void>();
    return (_leyendo = Completer<void>()).future;
  }

  void soltarLectura() => _seguirLectura!.complete();

  @override
  Future<void> guardar(Boveda boveda) async {
    if (_escribiendo case final aviso? when !aviso.isCompleted) {
      aviso.complete();
      await _seguirEscritura!.future;
    }
    await super.guardar(boveda);
  }

  @override
  Future<Boveda?> cargar() async {
    if (_leyendo case final aviso? when !aviso.isCompleted) {
      aviso.complete();
      await _seguirLectura!.future;
    }
    return super.cargar();
  }
}

/// Destino de sincronización en memoria, retardado a voluntad. Se retiene la
/// lectura y no el envío: toda sincronización lee, pero solo envía si tiene
/// algo que el destino no tenga ya.
class _Nube implements TransporteSincronizacion {
  String? contenido;
  var numero = 0;
  var lecturas = 0;
  var escrituras = 0;
  Completer<void>? _leyendo;
  Completer<void>? _seguir;

  /// Se completa cuando la siguiente lectura queda detenida.
  Future<void> retener() {
    _seguir = Completer<void>();
    return (_leyendo = Completer<void>()).future;
  }

  void soltar() => _seguir!.complete();

  @override
  Future<DocumentoRemoto> leer() async {
    lecturas++;
    if (_leyendo case final aviso? when !aviso.isCompleted) {
      aviso.complete();
      await _seguir!.future;
    }
    return DocumentoRemoto(contenido, contenido == null ? null : '$numero');
  }

  @override
  Future<String?> version() async => contenido == null ? null : '$numero';

  @override
  Future<String?> escribir(String nuevo, String? versionAnterior) async {
    contenido = nuevo;
    escrituras++;
    return '${++numero}';
  }

  @override
  void cerrar() {}
}

class _Llavero implements AlmacenSecreto {
  @override
  Future<String?> leer(String clave) async => null;
  @override
  Future<void> guardar(String clave, String? valor) async {}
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

Future<ControladorBoveda> _controlador(
  Boveda boveda, [
  RepositorioMemoria? repositorio,
]) async {
  final c = ControladorBoveda(
    (repositorio ?? RepositorioMemoria())..guardada = boveda,
  );
  await c.inicializar();
  return c;
}

GestorSincronizacion _gestor(ControladorBoveda c, _Nube nube) =>
    GestorSincronizacion(
      c,
      almacen: _Llavero(),
      cuenta: _Cuenta(),
      crearTransporte: () => nube,
      pausaReintento: Duration.zero,
    );

/// Una señal que no llega hace fallar la prueba enseguida en vez de dejarla
/// esperando.
extension _SinColgarse<T> on Future<T> {
  Future<T> get pronto => timeout(const Duration(seconds: 15));
}

/// Todo texto que se puede recuperar: el de cada nota y el de su historial.
Set<String> _textos(ControladorBoveda c) => {
  for (final nota in c.todasLasNotas) ...[
    nota.contenido,
    for (final version in c.versionesDe(nota.id)) version.contenido,
  ],
};

Set<String> _textosGuardados(RepositorioMemoria repositorio) => {
  for (final nota in repositorio.guardada!.notas) nota.contenido,
  for (final versiones in repositorio.guardada!.historial.values)
    for (final version in versiones) version.contenido,
};

/// Empaquetar y leer van en otro hilo: se deja correr el tiempo real.
Future<void> _esperar(WidgetTester tester, bool Function() listo) async {
  for (var i = 0; i < 500 && !listo(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(listo(), isTrue);
}

Future<void> _pulsar(WidgetTester tester, String clave) async {
  await tester.ensureVisible(find.byKey(Key(clave)));
  await tester.pump();
  await tester.runAsync(() => tester.tap(find.byKey(Key(clave))));
}

String _recuento(WidgetTester tester, String grupo) =>
    tester.widget<Text>(find.byKey(Key('recuento-restaurar-$grupo'))).data!;

/// La animación arranca en el primer fotograma: hace falta otro para que
/// termine de abrirse o de cerrarse lo que se ha pulsado.
Future<void> _asentar(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _desplegar(WidgetTester tester, String grupo) async {
  await _pulsar(tester, 'restaurar-$grupo');
  await _asentar(tester);
}

bool _puedeConfirmar(WidgetTester tester) =>
    tester
        .widget<FilledButton>(find.byKey(const Key('confirmar-restaurar')))
        .onPressed !=
    null;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  late SelectorArchivosMemoria selector;
  setUp(() {
    final anterior = FilePickerPlatform.instance;
    selector = SelectorArchivosMemoria();
    FilePickerPlatform.instance = selector;
    addTearDown(() => FilePickerPlatform.instance = anterior);
  });

  Future<void> abrirResumen(
    WidgetTester tester,
    ControladorBoveda c,
    Boveda copia, {
    GestorSincronizacion? gestor,
  }) async {
    selector.seleccionados = [
      ArchivoSeleccionadoMemoria('copia.zip', CopiaSeguridad.crear(copia)),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PanelCopiaSeguridad(controlador: c, sincronizacion: gestor),
        ),
      ),
    );
    await _pulsar(tester, 'restaurar-copia-seguridad');
    await _esperar(
      tester,
      () => find
          .byKey(const Key('confirmar-restaurar-copia'))
          .evaluate()
          .isNotEmpty,
    );
  }

  group('El resumen antes de restaurar', () {
    Boveda aqui() => Boveda(
      notas: [
        _nota('igual', 'Igual', 'Mismo texto'),
        _nota('cambia', 'Cambia', 'Texto de aquí'),
        _nota('plan-aqui', 'Plan', 'El plan de aquí'),
      ],
    );
    Boveda copia() => Boveda(
      notas: [
        _nota('igual', 'Igual', 'Mismo texto'),
        _nota('cambia', 'Cambia', 'Texto de la copia'),
        _nota('plan-copia', 'Plan', 'El plan de la copia'),
        _nota('lista', 'Lista', 'Ver [[Plan]].'),
      ],
    );

    testWidgets('agrupa las notas, enseña los títulos repetidos con el nombre '
        'propuesto y compara los textos', (tester) async {
      final c = (await tester.runAsync(() => _controlador(aqui())))!;
      await abrirResumen(tester, c, copia());

      expect(_recuento(tester, 'nuevas'), '1');
      expect(_recuento(tester, 'sustituidas'), '1');
      expect(_recuento(tester, 'renombradas'), '1');
      expect(_recuento(tester, 'sin-cambios'), '1');

      // Plegados no ocupan sitio; al desplegarlos se ve cada nota.
      expect(find.text('Lista'), findsNothing);
      await _desplegar(tester, 'nuevas');
      expect(find.text('Lista'), findsOneWidget);
      await _desplegar(tester, 'renombradas');
      expect(find.text('Plan → Plan (2)'), findsOneWidget);
      await _desplegar(tester, 'sin-cambios');
      expect(find.text('Igual'), findsOneWidget);
      await _desplegar(tester, 'sustituidas');
      expect(find.text('Cambia'), findsOneWidget);

      // El mismo visor de diferencias del historial y de los conflictos.
      await _pulsar(tester, 'comparar-cambia');
      await _asentar(tester);
      expect(find.byKey(const Key('comparar-restauracion')), findsOneWidget);
      expect(find.text('− Texto de aquí'), findsOneWidget);
      expect(find.text('+ Texto de la copia'), findsOneWidget);
      await tester.tap(find.text('Cerrar'));
      await _asentar(tester);
      expect(find.byKey(const Key('comparar-restauracion')), findsNothing);

      await tester.runAsync(() => tester.tap(find.text('Cancelar')));
      await _esperar(
        tester,
        () => find
            .byKey(const Key('confirmar-restaurar-copia'))
            .evaluate()
            .isEmpty,
      );
    });

    testWidgets('cabe en un teléfono', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final c = (await tester.runAsync(() => _controlador(aqui())))!;
      await abrirResumen(tester, c, copia());
      for (final grupo in ['nuevas', 'sustituidas', 'renombradas']) {
        await _desplegar(tester, grupo);
      }
      expect(find.text('Plan → Plan (2)'), findsOneWidget);
      await _pulsar(tester, 'comparar-cambia');
      await _asentar(tester);
      expect(find.text('+ Texto de la copia'), findsOneWidget);
      await tester.tap(find.text('Cerrar'));
      await _asentar(tester);
      await tester.runAsync(() => tester.tap(find.text('Cancelar')));
      await _esperar(
        tester,
        () => find
            .byKey(const Key('confirmar-restaurar-copia'))
            .evaluate()
            .isEmpty,
      );
    });

    testWidgets('al cancelar, incluso tras guardar la copia previa, la bóveda '
        'queda idéntica', (tester) async {
      final repositorio = RepositorioMemoria();
      final c = (await tester.runAsync(
        () => _controlador(aqui(), repositorio),
      ))!;
      final antes = jsonEncode(c.instantanea.aJson());
      final guardadaAntes = jsonEncode(repositorio.guardada!.aJson());
      final escrituras = repositorio.escrituras;
      await abrirResumen(tester, c, copia());

      await _pulsar(tester, 'guardar-copia-previa');
      await _esperar(
        tester,
        () => find.text('Copia previa guardada.').evaluate().isNotEmpty,
      );
      // La copia previa lleva la bóveda de ahora, no la que se va a restaurar.
      final previa = CopiaSeguridad.leer(selector.archivos.single.bytes);
      expect(
        previa.boveda.notas.map((n) => (n.id, n.contenido)),
        aqui().notas.map((n) => (n.id, n.contenido)),
      );

      await tester.runAsync(() => tester.tap(find.text('Cancelar')));
      final boton = find.byKey(const Key('restaurar-copia-seguridad'));
      await _esperar(
        tester,
        () => tester.widget<OutlinedButton>(boton).onPressed != null,
      );
      expect(jsonEncode(c.instantanea.aJson()), antes);
      expect(jsonEncode(repositorio.guardada!.aJson()), guardadaAntes);
      expect(repositorio.escrituras, escrituras);
      expect(find.textContaining('Copia restaurada'), findsNothing);
    });

    testWidgets('se rehace si la bóveda cambia mientras se mira y, tras '
        'confirmar, los recuentos son los de lo aplicado', (tester) async {
      final repositorio = RepositorioMemoria();
      final c = (await tester.runAsync(
        () => _controlador(aqui(), repositorio),
      ))!;
      await abrirResumen(tester, c, copia());
      expect(_recuento(tester, 'sustituidas'), '1');
      expect(_recuento(tester, 'sin-cambios'), '1');

      await tester.runAsync(() async {
        c.actualizarContenido('igual', 'Editada mientras miro');
        await c.guardarPendientes();
      });
      await tester.pump();
      expect(_recuento(tester, 'nuevas'), '1');
      expect(_recuento(tester, 'sustituidas'), '2');
      expect(_recuento(tester, 'renombradas'), '1');
      expect(_recuento(tester, 'sin-cambios'), '0');

      await _pulsar(tester, 'confirmar-restaurar');
      await _esperar(
        tester,
        () => find.textContaining('Copia restaurada').evaluate().isNotEmpty,
      );
      expect(
        find.textContaining(
          'Nuevas: 1. Sustituidas: 2. Renombradas: 1. Sin cambios: 0.',
        ),
        findsOneWidget,
      );
      // Una nueva, dos con el texto de la copia y el suyo en el historial, y
      // la del título repetido con el nombre que se propuso.
      final guardadas = {for (final n in repositorio.guardada!.notas) n.id: n};
      expect(guardadas['lista']!.contenido, 'Ver [[Plan (2)]].');
      expect(guardadas['cambia']!.contenido, 'Texto de la copia');
      expect(c.versionesDe('cambia').first.contenido, 'Texto de aquí');
      expect(guardadas['igual']!.contenido, 'Mismo texto');
      expect(c.versionesDe('igual').first.contenido, 'Editada mientras miro');
      expect(guardadas['plan-copia']!.titulo, 'Plan (2)');
      expect(guardadas['plan-aqui']!.titulo, 'Plan');
      expect(guardadas, hasLength(5));
    });
  });

  group('Restaurar mientras se sincroniza', () {
    late _RepositorioRetenido repositorio;
    late ControladorBoveda c;
    late GestorSincronizacion g;
    late _Nube nube;

    // La misma nota, editada en otro equipo y distinta en la copia: las dos
    // ediciones deben poder recuperarse pase lo que pase.
    const remota = 'Editada en otro equipo';
    const restaurada = 'Texto de la copia';
    Boveda copia() => Boveda(
      notas: [
        _nota('comun', 'Común', restaurada),
        _nota('copia', 'De la copia', 'Solo en la copia'),
      ],
    );

    /// Deja este dispositivo ya sincronizado y, después, la edición y la
    /// nota nueva que otro equipo ha subido al destino.
    Future<void> preparar() async {
      repositorio = _RepositorioRetenido();
      c = await _controlador(
        Boveda(
          notas: [_nota('comun', 'Común', 'Texto')],
          preferencias: _conSincronizacion,
        ),
        repositorio,
      );
      nube = _Nube();
      g = _gestor(c, nube);
      await g.sincronizar();
      final datos = jsonDecode(nube.contenido!) as Map<String, dynamic>;
      final notas = datos['notes'] as List;
      (notas.single as Map)
        ..['content'] = remota
        ..['updatedAt'] = _fecha.add(const Duration(days: 1)).toIso8601String();
      notas.add(
        _nota('remota', 'De otro equipo', 'Solo en el otro equipo').aJson(),
      );
      nube
        ..contenido = jsonEncode(datos)
        ..numero += 1
        ..lecturas = 0
        ..escrituras = 0;
    }

    Future<void> ceder() async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    Future<void> comprobarTodo() async {
      await c.guardarPendientes();
      // En memoria y en el disco está lo mismo: nada quedó a medias.
      expect(
        repositorio.guardada!.notas.map((n) => n.id).toSet(),
        c.todasLasNotas.map((n) => n.id).toSet(),
      );
      expect(
        c.todasLasNotas.map((n) => n.id),
        containsAll(['comun', 'copia', 'remota']),
      );
      expect(_textos(c), containsAll([remota, restaurada]));
      expect(_textosGuardados(repositorio), containsAll([remota, restaurada]));
      expect(c.errorLectura, isNull);
    }

    test(
      'sincronizar mientras se escribe la copia espera a la relectura',
      () async {
        await preparar();
        final escribiendo = repositorio.retenerEscritura();
        final restauracion = g.sinSincronizar(
          () => restaurarCopia(
            c,
            CopiaSeguridad(boveda: copia(), fecha: _fecha, versionNotekat: ''),
          ),
        );
        await escribiendo.pronto;
        final sincronizacion = g.sincronizar();
        await ceder();
        expect(nube.lecturas, 0, reason: 'la sincronización espera');
        repositorio.soltarEscritura();
        await restauracion.pronto;
        await sincronizacion.pronto;
        expect(nube.escrituras, 1);
        expect(nube.contenido, contains('Solo en la copia'));
        await comprobarTodo();
      },
    );

    test('sincronizar mientras se relee la bóveda también espera', () async {
      await preparar();
      final leyendo = repositorio.retenerLectura();
      final restauracion = g.sinSincronizar(
        () => restaurarCopia(
          c,
          CopiaSeguridad(boveda: copia(), fecha: _fecha, versionNotekat: ''),
        ),
      );
      await leyendo.pronto;
      final sincronizacion = g.sincronizar();
      await ceder();
      expect(nube.lecturas, 0, reason: 'la sincronización espera');
      repositorio.soltarLectura();
      await restauracion.pronto;
      await sincronizacion.pronto;
      await comprobarTodo();
    });

    test(
      'restaurar con una sincronización en marcha espera a que termine',
      () async {
        await preparar();
        final recibiendo = nube.retener();
        final sincronizacion = g.sincronizar();
        await recibiendo.pronto;
        final escrituras = repositorio.escrituras;
        final restauracion = g.sinSincronizar(
          () => restaurarCopia(
            c,
            CopiaSeguridad(boveda: copia(), fecha: _fecha, versionNotekat: ''),
          ),
        );
        await ceder();
        expect(repositorio.escrituras, escrituras, reason: 'restaurar espera');
        expect(c.notaPorId('copia'), isNull);
        nube.soltar();
        await sincronizacion.pronto;
        final plan = await restauracion.pronto;
        // La copia se aplica sobre lo que dejó la sincronización: lo recibido
        // pasa al historial de la nota.
        expect(plan.sustituidas.single.antes!.contenido, remota);
        expect(c.notaPorId('comun')!.contenido, restaurada);
        expect(c.versionesDe('comun').first.contenido, remota);
        await comprobarTodo();
      },
    );

    test(
      'si la restauración falla, la sincronización deja de esperar',
      () async {
        await preparar();
        await expectLater(
          g.sinSincronizar<void>(() => throw StateError('fallo')),
          throwsStateError,
        );
        await g.sincronizar();
        expect(nube.lecturas, 1);
        expect(c.notaPorId('remota'), isNotNull);
      },
    );

    testWidgets('la automática no arranca durante la restauración y vuelve a '
        'tener su espera al terminar', (tester) async {
      await preparar();
      // Al abrir recibe lo del otro equipo y no le queda nada por enviar.
      await g.iniciar();
      expect(c.notaPorId('remota'), isNotNull);
      expect(nube.escrituras, 0);

      final fin = Completer<void>();
      final tarea = g.sinSincronizar(() async {
        c.crearNota(titulo: 'Durante la restauración');
        await fin.future;
      });
      await tester.pump(const Duration(minutes: 6));
      expect(nube.escrituras, 0, reason: 'nada se envía mientras tanto');
      fin.complete();
      await tarea;
      await tester.pump(const Duration(seconds: 31));
      await tester.pump(const Duration(seconds: 1));
      expect(nube.escrituras, 1);
      expect(nube.contenido, contains('Durante la restauración'));

      g.dispose();
      await c.guardarPendientes();
      c.dispose();
    });

    testWidgets('con la confirmación abierta, una sincronización en marcha '
        'retiene el botón y rehace el resumen', (tester) async {
      await tester.runAsync(preparar);
      // La copia trae la nota común como está aquí: de momento, sin cambios.
      final deLaCopia = Boveda(
        notas: [
          _nota('comun', 'Común', 'Texto'),
          _nota('copia', 'De la copia', 'Solo en la copia'),
        ],
      );
      await abrirResumen(tester, c, deLaCopia, gestor: g);
      expect(_recuento(tester, 'sin-cambios'), '1');
      expect(_recuento(tester, 'sustituidas'), '0');
      expect(_puedeConfirmar(tester), isTrue);

      // Arranca una sincronización y el destino tarda en responder.
      late Future<void> sincronizacion;
      await tester.runAsync(() async {
        final recibiendo = nube.retener();
        sincronizacion = g.sincronizar();
        await recibiendo.pronto;
      });
      await tester.pump();
      expect(_puedeConfirmar(tester), isFalse);
      expect(
        find.byKey(const Key('restaurar-espera-sincronizacion')),
        findsOneWidget,
      );

      await tester.runAsync(() async {
        nube.soltar();
        await sincronizacion.pronto;
      });
      await tester.pump();
      // Ha llegado la edición del otro equipo: la copia ya no coincide.
      expect(c.notaPorId('comun')!.contenido, remota);
      expect(_puedeConfirmar(tester), isTrue);
      expect(
        find.byKey(const Key('restaurar-espera-sincronizacion')),
        findsNothing,
      );
      expect(_recuento(tester, 'sin-cambios'), '0');
      expect(_recuento(tester, 'sustituidas'), '1');

      await _pulsar(tester, 'confirmar-restaurar');
      await _esperar(
        tester,
        () => find.textContaining('Copia restaurada').evaluate().isNotEmpty,
      );
      expect(
        find.textContaining(
          'Nuevas: 1. Sustituidas: 1. Renombradas: 0. Sin cambios: 0.',
        ),
        findsOneWidget,
      );
      // Las dos ediciones siguen: la de la copia en la nota y la recibida,
      // en su historial.
      expect(c.notaPorId('comun')!.contenido, 'Texto');
      expect(c.versionesDe('comun').first.contenido, remota);
      await tester.runAsync(c.guardarPendientes);
      expect(
        repositorio.guardada!.notas.map((n) => n.id),
        unorderedEquals(['comun', 'copia', 'remota']),
      );
      expect(_textosGuardados(repositorio), containsAll([remota, 'Texto']));
    });

    testWidgets('desde Opciones, sincronizar mientras se escribe la copia '
        'espera a que se relea', (tester) async {
      await tester.runAsync(preparar);
      await abrirResumen(tester, c, copia(), gestor: g);

      late Future<void> escribiendo;
      await tester.runAsync(() async {
        escribiendo = repositorio.retenerEscritura();
      });
      await _pulsar(tester, 'confirmar-restaurar');
      late Future<void> sincronizacion;
      await tester.runAsync(() async {
        await escribiendo.pronto;
        sincronizacion = g.sincronizar();
        await ceder();
      });
      expect(nube.lecturas, 0, reason: 'la sincronización espera');
      await tester.runAsync(() async {
        repositorio.soltarEscritura();
        await sincronizacion.pronto;
      });
      await _esperar(
        tester,
        () => find.textContaining('Copia restaurada').evaluate().isNotEmpty,
      );
      expect(nube.escrituras, 1);
      await tester.runAsync(comprobarTodo);
    });
  });
}
