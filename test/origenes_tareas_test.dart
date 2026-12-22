// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion/copia_seguridad.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/tablero_remoto.dart';
import 'package:notekat/dominio/tarea.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/modulos/planificacion/ayuda_formato_origen.dart';
import 'package:notekat/interfaz/modulos/planificacion/panel_origenes.dart';
import 'package:notekat/interfaz/tema_aplicacion.dart';
import 'package:notekat/sincronizacion/almacen_secreto.dart';
import 'package:notekat/sincronizacion/gestor_origenes_tareas.dart';
import 'package:notekat/sincronizacion/transporte_tareas.dart';

import 'soporte/repositorio_memoria.dart';

class _AlmacenMemoria implements AlmacenSecreto {
  final Map<String, String> datos = {};
  @override
  Future<String?> leer(String clave) async => datos[clave];
  @override
  Future<void> guardar(String clave, String? valor) async =>
      valor == null ? datos.remove(clave) : datos[clave] = valor;
}

const _columnas = [
  ColumnaRemota(id: 'pendiente', nombre: 'Pendiente'),
  ColumnaRemota(
    id: 'progreso',
    nombre: 'En progreso',
    estado: EstadoTarea.enCurso,
  ),
  ColumnaRemota(id: 'hecho', nombre: 'Hecho', estado: EstadoTarea.completada),
];

/// Un origen de mentira con sus tareas en memoria.
class _Origen {
  List<TareaRemota> tareas = [
    const TareaRemota(
      id: '1',
      titulo: 'Pintar la fachada',
      columna: 'pendiente',
      grupo: 'Planta baja',
      descripcion: 'Pedir tres presupuestos',
    ),
    const TareaRemota(
      id: '2',
      titulo: 'Cambiar la puerta',
      columna: 'progreso',
      grupo: 'Planta alta',
    ),
  ];
  bool editable = true;
  Object? fallo;
  final List<String> contrasenas = [];
  final List<String> movidas = [];

  /// Si se pone, la siguiente respuesta espera a que se complete.
  Completer<void>? espera;

  TransporteTareas transporte(OrigenTareas origen, String contrasena) {
    contrasenas.add(contrasena);
    return _Transporte(this);
  }
}

class _Transporte implements TransporteTareas {
  _Transporte(this.origen);
  final _Origen origen;

  @override
  Future<TableroRemoto> leer() async {
    final tareas = [...origen.tareas];
    await origen.espera?.future;
    if (origen.fallo case final fallo?) throw fallo;
    return TableroRemoto(
      nombre: 'Obras del local',
      columnas: _columnas,
      tareas: tareas,
      editable: origen.editable,
    );
  }

  @override
  Future<TareaRemota> mover(TareaRemota tarea, String columna) async {
    if (origen.fallo case final fallo?) throw fallo;
    origen.movidas.add('${tarea.id}:${tarea.columna}>$columna');
    final movida = tarea.en(columna);
    origen.tareas = [
      for (final t in origen.tareas) t.id == movida.id ? movida : t,
    ];
    return movida;
  }

  @override
  void cerrar() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  late ControladorBoveda c;
  late _AlmacenMemoria almacen;
  late _Origen remoto;
  late GestorOrigenesTareas g;

  setUp(() async {
    c = ControladorBoveda(RepositorioMemoria());
    await c.inicializar();
    c.configurar('plugin_planificacion', true);
    almacen = _AlmacenMemoria();
    remoto = _Origen();
    g = GestorOrigenesTareas(
      c,
      almacen: almacen,
      crearTransporte: remoto.transporte,
    );
  });
  tearDown(() {
    g.dispose();
    c.dispose();
  });

  Future<String?> anadir({
    String? id,
    String contrasena = 'secreta-1',
    String direccion = 'ejemplo.es/api/tareas',
    String nombre = 'Obras',
    bool recordar = true,
    String? espacio,
  }) => g.guardar(
    id: id,
    nombre: nombre,
    direccion: direccion,
    usuario: 'ana@ejemplo.es',
    contrasena: contrasena,
    recordar: recordar,
    espacio: espacio ?? c.espacioActivo,
  );

  EstadoOrigen estado() => g.estado(g.origenes.single.id);
  String columnaDe(String id) =>
      estado().tablero!.tareas.singleWhere((t) => t.id == id).columna;

  group('GestorOrigenesTareas', () {
    test('Guarda el origen sin la contraseña y fuera de las copias', () async {
      expect(await anadir(), isNull);
      expect(g.origenes.single.direccion, 'https://ejemplo.es/api/tareas');
      expect(jsonEncode(c.preferencias), isNot(contains('secreta-1')));
      expect(almacen.datos.values.single, contains('secreta-1'));
      expect(
        CopiaSeguridad.preferenciasPublicas(c.preferencias),
        isNot(contains('origenes_tareas')),
      );
      // Y las tareas ajenas no entran en la bóveda.
      expect(c.tareas.where((t) => t.titulo == 'Pintar la fachada'), isEmpty);
    });

    test('No guarda un origen al que no se puede entrar', () async {
      remoto.fallo = const ErrorTareas(FalloTareas.acceso, 401);
      expect(await anadir(), 'El usuario o la contraseña no son correctos.');
      expect(g.origenes, isEmpty);
      expect(almacen.datos, isEmpty);
    });

    test('La contraseña guardada no se envía a otra dirección', () async {
      await anadir();
      final id = g.origenes.single.id;
      expect(await anadir(id: id, contrasena: ''), isNull);
      remoto.contrasenas.clear();
      expect(
        await anadir(id: id, contrasena: '', direccion: 'https://otra.es'),
        'Escribe el usuario y la contraseña.',
      );
      c.configurar('origenes_tareas', [
        {...g.origenes.single.aJson(), 'direccion': 'https://otra.es'},
      ]);
      final otro = GestorOrigenesTareas(
        c,
        almacen: almacen,
        crearTransporte: remoto.transporte,
      );
      addTearDown(otro.dispose);
      await otro.abrir(id);
      expect(otro.estado(id).faltaContrasena, isTrue);
      expect(remoto.contrasenas, isEmpty);
    });

    test('Mueve al momento y confirma con el origen', () async {
      await anadir();
      final espera = g.mover(
        g.origenes.single.id,
        estado().tablero!.tareas.first,
        'hecho',
      );
      expect(columnaDe('1'), 'hecho');
      expect(await espera, isNull);
      expect(remoto.movidas, ['1:pendiente>hecho']);
      expect(estado().moviendo, isEmpty);
    });

    test('Si falla, la tarjeta vuelve a su sitio', () async {
      await anadir();
      remoto.fallo = const ErrorTareas(FalloTareas.conexion);
      expect(
        await g.mover(
          g.origenes.single.id,
          estado().tablero!.tareas.first,
          'hecho',
        ),
        'No se ha podido conectar con el origen.',
      );
      expect(columnaDe('1'), 'pendiente');
    });

    test('Si otra persona se adelantó, se queda donde ella la puso', () async {
      await anadir();
      final tarea = estado().tablero!.tareas.first;
      remoto.fallo = TareaMovidaPorOtro(tarea.en('progreso'));
      expect(
        await g.mover(g.origenes.single.id, tarea, 'hecho'),
        'Otra persona ya había movido «Pintar la fachada». Ahora está en En progreso.',
      );
      expect(columnaDe('1'), 'progreso');
    });

    test('Una lectura empezada antes de mover no deshace el cambio', () async {
      await anadir();
      final id = g.origenes.single.id;
      final espera = remoto.espera = Completer<void>();
      final lectura = g.actualizar(id);
      await pumpEventQueue();
      await g.mover(id, estado().tablero!.tareas.first, 'hecho');
      remoto.espera = null;
      espera.complete();
      await lectura;
      expect(columnaDe('1'), 'hecho');
      expect(estado().cargando, isFalse);
    });

    test('Una contraseña rechazada se olvida y se vuelve a pedir', () async {
      await anadir();
      remoto.fallo = const ErrorTareas(FalloTareas.acceso, 401);
      await g.abrir(g.origenes.single.id);
      expect(estado().faltaContrasena, isTrue);
      expect(estado().tablero, isNotNull);
      expect(almacen.datos, isEmpty);
    });

    test('Cada origen es de un espacio y no se ve en los demás', () async {
      expect(c.crearEspacio('Trabajo'), isNull);
      final trabajo = c.espacios.singleWhere((e) => e.nombre == 'Trabajo').id;
      c.cambiarEspacio(trabajo);
      await anadir();
      final id = g.origenes.single.id;
      await g.abrir(id);
      expect(g.abierto?.id, id);

      c.cambiarEspacio('');
      expect(g.delEspacio, isEmpty);
      expect(g.abierto, isNull);

      // Al volver sigue abierto, y se puede pasar a otro sin la contraseña.
      c.cambiarEspacio(trabajo);
      expect(g.abierto?.id, id);
      expect(await anadir(id: id, contrasena: '', espacio: ''), isNull);
      expect(g.delEspacio, isEmpty);
      c.cambiarEspacio('');
      expect(g.delEspacio.single.id, id);
    });

    test('Sin su espacio no aparece en otro, pero se conserva', () async {
      c.crearEspacio('Trabajo');
      final trabajo = c.espacios.singleWhere((e) => e.nombre == 'Trabajo').id;
      await anadir(espacio: trabajo);
      c.eliminarEspacio(trabajo, conservar: true);
      expect(g.delEspacio, isEmpty);
      expect(g.origenes, hasLength(1));
    });

    test('Quitarlo borra también su contraseña', () async {
      await anadir();
      await g.quitar(g.origenes.single.id);
      expect(g.origenes, isEmpty);
      expect(almacen.datos, isEmpty);
    });

    test('Tolera preferencias dañadas', () {
      c.configurar('origenes_tareas', [
        3,
        {'id': 'x', 'direccion': 7},
        {'id': 'y', 'direccion': 'https://a.es'},
      ]);
      expect(g.origenes.single.id, 'y');
      expect(g.origenes.single.nombre, 'https://a.es');
    });

    test('Sin nombre se queda el de su tablero', () async {
      await anadir(nombre: ' ');
      expect(g.origenes.single.nombre, 'Obras del local');
    });
  });

  group('TransporteApiTareas', () {
    late HttpServer servidor;
    late List<(String, String, String?, String)> peticiones;
    late (int, Object) respuesta;
    const tarea = {
      'id': 12,
      'titulo': 'Pintar la fachada',
      'descripcion': null,
      'columna': 'pendiente',
      'prioridad': 'alta',
      'fecha_limite': '2027-02-10',
      'responsable': 'María',
      'grupo': 'Planta baja',
      'etiquetas': ['pintura'],
      'subtareas': [
        {'titulo': 'Presupuesto', 'hecha': true},
      ],
    };

    // Las pruebas de widgets cortan la red; aquí hace falta la de verdad.
    Future<T> conRed<T>(Future<T> Function() cuerpo) =>
        HttpOverrides.runWithHttpOverrides(cuerpo, _RedReal());

    setUp(() async {
      peticiones = [];
      servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      servidor.listen((req) async {
        peticiones.add((
          req.method,
          req.uri.path,
          req.headers.value('authorization'),
          await utf8.decoder.bind(req).join(),
        ));
        if (respuesta.$1 == 302) {
          req.response.headers.set('location', '/otro');
        }
        req.response
          ..statusCode = respuesta.$1
          ..headers.contentType = ContentType.json
          ..write(
            respuesta.$2 is String ? respuesta.$2 : jsonEncode(respuesta.$2),
          );
        await req.response.close();
      });
    });
    tearDown(() => servidor.close(force: true));

    TransporteApiTareas transporte() => TransporteApiTareas(
      'http://127.0.0.1:${servidor.port}/api/tareas',
      'ana@ejemplo.es',
      'contraseña:con ñ',
    );

    test('Lee el tablero con el usuario y la contraseña', () async {
      respuesta = (
        200,
        {
          'tablero': {'id': 'local', 'nombre': 'Obras del local'},
          'puede_modificar': true,
          'columnas': [
            {'id': 'pendiente', 'nombre': 'Pendiente', 'tareas': 1},
            {'id': 'revision', 'nombre': 'En revisión', 'tipo': 'en_revision'},
          ],
          'tareas': [tarea],
        },
      );
      final tablero = await conRed(() => transporte().leer());
      expect(peticiones.single.$2, '/api/tareas');
      expect(
        utf8.decode(base64Decode(peticiones.single.$3!.substring(6))),
        'ana@ejemplo.es:contraseña:con ñ',
      );
      expect(tablero.editable, isTrue);
      expect(tablero.columnas.last.estado, EstadoTarea.enRevision);
      final leida = tablero.tareas.single;
      expect(leida.id, '12');
      expect(leida.vencimiento, DateTime(2027, 2, 10));
      expect(leida.prioridad, PrioridadTarea.alta);
      expect(leida.grupo, 'Planta baja');
      expect(leida.subtareas.single.hecha, isTrue);
    });

    test('Pinta los estados que traiga el origen, sean los que sean', () {
      Map<String, dynamic> con(List<Map<String, Object>> columnas) => {
        'tablero': {'nombre': 'Obras'},
        'columnas': columnas,
        'tareas': <Object>[],
      };
      List<EstadoTarea> estados(List<Map<String, Object>> columnas) => [
        for (final c in TransporteApiTareas.tableroDesde(
          con(columnas),
        ).columnas)
          c.estado,
      ];
      // Sin `tipo`, por su sitio.
      expect(
        estados([
          for (final n in ['A', 'B', 'C']) {'id': n, 'nombre': n},
        ]),
        [EstadoTarea.pendiente, EstadoTarea.enCurso, EstadoTarea.completada],
      );
      expect(
        estados([
          {'id': 1, 'nombre': 'Ideas', 'tipo': 'inicial'},
          {'id': 2, 'nombre': 'Por hacer', 'tipo': 'inicial'},
          {'id': 3, 'nombre': 'Parada', 'tipo': 'bloqueado'},
          {'id': 4, 'nombre': 'Probando', 'tipo': 'en_revision'},
          {'id': 5, 'nombre': 'Rara', 'tipo': 'otra_cosa'},
          {'id': 6, 'nombre': 'Entregada', 'tipo': 'completado'},
          {'id': 7, 'nombre': 'Archivada', 'tipo': 'completado'},
        ]),
        [
          EstadoTarea.pendiente,
          EstadoTarea.pendiente,
          EstadoTarea.bloqueada,
          EstadoTarea.enRevision,
          EstadoTarea.enCurso,
          EstadoTarea.completada,
          EstadoTarea.completada,
        ],
      );
    });

    test('El ejemplo de la ayuda vale y es el de la guía', () {
      final tablero = TransporteApiTareas.tableroDesde(
        jsonDecode(ejemploTableroRemoto) as Map<String, dynamic>,
      );
      expect(tablero.columnas, hasLength(3));
      expect(tablero.tareas.last.grupo, 'Planta baja');
      expect(
        File('documentacion/origen_de_tareas.md').readAsStringSync(),
        contains(ejemploTableroRemoto),
      );
    });

    test('Dice qué campo no cuadra', () {
      String? campo(void Function(Map<String, dynamic>) estropear) {
        final datos = jsonDecode(ejemploTableroRemoto) as Map<String, dynamic>;
        estropear(datos);
        try {
          TransporteApiTareas.tableroDesde(datos);
        } on ErrorTareas catch (error) {
          expect(error.fallo, FalloTareas.noReconocido);
          return error.detalle;
        }
        return null;
      }

      expect(campo((d) => d.remove('columnas')), 'columnas');
      expect(campo((d) => d['columnas'] = <Object>[]), 'columnas');
      expect(
        campo((d) => (d['columnas'] as List)[1].remove('nombre')),
        'columnas[1].nombre',
      );
      expect(
        campo((d) => (d['tareas'] as List)[0]['columna'] = 'otra'),
        'tareas[0].columna',
      );
      expect(
        campo((d) => (d['tareas'] as List)[1]['etiquetas'] = 'una'),
        'tareas[1].etiquetas',
      );
      expect(
        GestorOrigenesTareas.describir(
          const ErrorTareas(FalloTareas.noReconocido, 200, 'columnas'),
        ),
        contains('«columnas»'),
      );
    });

    test('Si no admite el cambio, se ve el motivo que da el origen', () async {
      const vista = TareaRemota(id: '12', titulo: 'x', columna: 'progreso');
      Future<String> motivo(Object cuerpo) async {
        respuesta = (422, cuerpo);
        try {
          await conRed(() => transporte().mover(vista, 'hecho'));
        } catch (error) {
          return GestorOrigenesTareas.describir(error);
        }
        fail('Tenía que fallar');
      }

      expect(
        await motivo({'message': 'Antes hay que revisarla.'}),
        'Antes hay que revisarla.',
      );
      expect(await motivo('{}'), 'El origen no ha aceptado el cambio.');
    });

    test('Vale la dirección del tablero, o solo la del sitio', () {
      for (final (escrita, pedida) in [
        ('https://ejemplo.es/api/tareas', 'https://ejemplo.es/api/tareas'),
        (' ejemplo.es/obras/tablero ', 'https://ejemplo.es/obras/tablero'),
        ('ejemplo.es', 'https://ejemplo.es/api/tareas'),
        ('https://ejemplo.es:8443/', 'https://ejemplo.es:8443/api/tareas'),
      ]) {
        final origen = OrigenTareas.desdeJson({
          'id': 'x',
          'direccion': OrigenTareas.normalizar(escrita),
        })!;
        expect(origen.direccionTablero, pedida, reason: escrita);
      }
    });

    test('Mueve diciendo de dónde y reconoce el conflicto', () async {
      const vista = TareaRemota(id: '12', titulo: 'x', columna: 'progreso');
      respuesta = (200, {'tarea': tarea});
      final movida = await conRed(() => transporte().mover(vista, 'pendiente'));
      expect(movida.columna, 'pendiente');
      expect(peticiones.single.$1, 'PATCH');
      expect(peticiones.single.$2, '/api/tareas/12');
      expect(jsonDecode(peticiones.single.$4), {
        'columna': 'pendiente',
        'desde': 'progreso',
      });
      respuesta = (409, {'message': 'x', 'tarea': tarea});
      await expectLater(
        conRed(() => transporte().mover(vista, 'hecho')),
        throwsA(
          isA<TareaMovidaPorOtro>().having(
            (e) => e.actual.columna,
            'columna',
            'pendiente',
          ),
        ),
      );
    });

    test('Distingue los fallos y no sigue redirecciones', () async {
      Future<FalloTareas> fallo(int codigo, [Object cuerpo = '{}']) async {
        respuesta = (codigo, cuerpo);
        try {
          await conRed(() => transporte().leer());
        } on ErrorTareas catch (error) {
          return error.fallo;
        }
        fail('Tenía que fallar con $codigo');
      }

      expect(await fallo(401), FalloTareas.acceso);
      expect(await fallo(403), FalloTareas.permiso);
      expect(await fallo(404), FalloTareas.noReconocido);
      expect(await fallo(429), FalloTareas.espera);
      expect(await fallo(500), FalloTareas.conexion);
      expect(await fallo(200, '<html></html>'), FalloTareas.noReconocido);
      peticiones.clear();
      expect(await fallo(302), FalloTareas.noReconocido);
      expect(peticiones, hasLength(1));
    });

    test('No envía la contraseña sin cifrar fuera de este equipo', () {
      expect(
        () => TransporteApiTareas('http://ejemplo.es', 'a', 'b'),
        throwsA(
          isA<ErrorTareas>().having(
            (e) => e.fallo,
            'fallo',
            FalloTareas.inseguro,
          ),
        ),
      );
    });
  });

  group('Interfaz', () {
    Future<void> montar(
      WidgetTester p, [
      Size tamano = const Size(1280, 760),
    ]) async {
      p.view.physicalSize = tamano;
      p.view.devicePixelRatio = 1;
      addTearDown(p.view.reset);
      await p.pumpWidget(
        MaterialApp(
          theme: TemaAplicacion.build(Brightness.light),
          home: Scaffold(
            body: PanelOrigenes(
              gestor: g,
              propias: (alAnadirOrigen) => TextButton(
                onPressed: alAnadirOrigen,
                child: const Text('Las propias'),
              ),
            ),
          ),
        ),
      );
      await p.pumpAndSettle();
    }

    testWidgets('Añade un origen, lo abre y mueve una tarjeta', (p) async {
      await montar(p);
      expect(find.text('Las propias'), findsOneWidget);
      expect(find.byKey(const Key('origen-propias')), findsNothing);
      await p.tap(find.text('Las propias'));
      await p.pumpAndSettle();
      await p.enterText(
        find.byKey(const Key('origen-direccion')),
        'ejemplo.es/api/tareas',
      );
      await p.enterText(
        find.byKey(const Key('origen-usuario')),
        'ana@ejemplo.es',
      );
      await p.enterText(find.byKey(const Key('origen-contrasena')), 'secreta');
      await p.tap(find.byKey(const Key('guardar-origen')));
      await p.pumpAndSettle();
      expect(find.text('Las propias'), findsNothing);
      expect(find.text('Pendiente · 1'), findsOneWidget);

      final destino = find.byKey(const ValueKey('columna-remota-hecho'));
      final gesto = await p.startGesture(
        p.getCenter(find.text('Pintar la fachada')),
      );
      // En una pantalla táctil, el arrastre pide mantener pulsado.
      await p.pump(const Duration(milliseconds: 350));
      await gesto.moveBy(const Offset(30, 10));
      await gesto.moveTo(p.getCenter(destino));
      await p.pump();
      await gesto.up();
      await p.pumpAndSettle();
      expect(remoto.movidas, ['1:pendiente>hecho']);
      expect(find.text('Hecho · 1'), findsOneWidget);
    });

    testWidgets('Con solo consulta no se puede mover', (p) async {
      remoto.editable = false;
      await anadir();
      await g.abrir(g.origenes.single.id);
      await montar(p);
      expect(find.byType(Draggable<TareaRemota>), findsNothing);
      expect(find.textContaining('Solo lectura'), findsOneWidget);
    });

    testWidgets('En el teléfono se cambia el estado desde la ficha', (p) async {
      await anadir();
      await g.abrir(g.origenes.single.id);
      await montar(p, const Size(390, 780));
      await p.tap(find.text('Pintar la fachada'));
      await p.pumpAndSettle();
      expect(find.text('Pedir tres presupuestos'), findsOneWidget);
      await p.tap(find.byKey(const ValueKey('estado-remoto-pendiente')));
      await p.pumpAndSettle();
      await p.tap(find.text('En progreso').last);
      await p.pumpAndSettle();
      expect(remoto.movidas, ['1:pendiente>progreso']);
      expect(p.takeException(), isNull);
    });

    testWidgets('Busca y filtra por entidad', (p) async {
      await anadir();
      await g.abrir(g.origenes.single.id);
      await montar(p);
      await p.enterText(find.byKey(const Key('buscar-origen')), 'FACHADA');
      await p.pumpAndSettle();
      expect(find.text('Pintar la fachada'), findsOneWidget);
      expect(find.text('Cambiar la puerta'), findsNothing);
    });

    testWidgets('Al añadirlo se puede ver el formato y su ejemplo', (p) async {
      await montar(p);
      await p.tap(find.text('Las propias'));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('ayuda-formato')));
      await p.pumpAndSettle();
      expect(find.text(ejemploTableroRemoto), findsOneWidget);
      expect(p.takeException(), isNull);
    });

    testWidgets('Se añade desde «Nuevo» y desde Opciones', (p) async {
      p.view.physicalSize = const Size(1280, 760);
      p.view.devicePixelRatio = 1;
      addTearDown(p.view.reset);
      await p.pumpWidget(AplicacionNotekat(controller: c));
      await p.pumpAndSettle();
      await p.tap(find.byTooltip('Tareas'));
      await p.pumpAndSettle();
      // Sin orígenes, el módulo queda como estaba.
      expect(find.byKey(const Key('vista-tablero')), findsOneWidget);
      expect(find.byKey(const Key('origen-propias')), findsNothing);
      await p.tap(find.byKey(const Key('nuevo-plan')));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('menu-nuevo-origen')));
      await p.pumpAndSettle();
      expect(find.byKey(const Key('origen-direccion')), findsOneWidget);
      await p.tap(find.text('Cancelar'));
      await p.pumpAndSettle();
      await p.tap(find.byTooltip('Opciones'));
      await p.pumpAndSettle();
      await p.tap(find.text('Tareas avanzadas'));
      await p.pumpAndSettle();
      await p.ensureVisible(find.byKey(const Key('anadir-origen')));
      await p.tap(find.byKey(const Key('anadir-origen')));
      await p.pumpAndSettle();
      expect(find.byKey(const Key('origen-direccion')), findsOneWidget);
    });
  });
}

class _RedReal extends HttpOverrides {}
