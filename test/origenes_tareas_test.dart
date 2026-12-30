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

const _personas = [
  PersonaRemota(id: '7', nombre: 'María', grupo: 'Taller'),
  PersonaRemota(id: '8', nombre: 'Andrés'),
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

  /// Con esto a `false` es un origen que solo deja mover.
  bool completo = false;
  List<ComentarioRemoto> comentarios = [
    (
      autor: 'María',
      fecha: DateTime(2027, 1, 12, 9, 30),
      texto: 'Va el jueves',
    ),
  ];
  final List<String> cambiadas = [];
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
      campos: origen.completo ? CampoTarea.values.toSet() : const {},
      personas: origen.completo ? _personas : const [],
      conDetalle: origen.completo,
      comentable: origen.completo,
    );
  }

  @override
  Future<DetalleTarea> detalle(String tarea) async {
    final comentarios = [...origen.comentarios];
    await origen.espera?.future;
    if (origen.fallo case final fallo?) throw fallo;
    return DetalleTarea(
      tarea: origen.tareas.singleWhere((t) => t.id == tarea),
      comentarios: comentarios,
      adjuntos: const [(nombre: 'plano.pdf', direccion: null, tamano: 2048)],
    );
  }

  @override
  Future<TareaRemota> cambiar(TareaRemota antes, TareaRemota despues) async {
    if (origen.fallo case final fallo?) throw fallo;
    origen.cambiadas.add(
      '${antes.id}:${antes.cambiosHasta(despues).map((c) => c.name).join(',')}',
    );
    origen.tareas = [
      for (final t in origen.tareas) t.id == despues.id ? despues : t,
    ];
    return despues;
  }

  @override
  Future<void> comentar(String tarea, String texto) async {
    if (origen.fallo case final fallo?) throw fallo;
    origen.comentarios = [
      ...origen.comentarios,
      (autor: 'Ana', fecha: null, texto: texto),
    ];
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

    test('Asigna al momento y, si falla, la deja como estaba', () async {
      remoto.completo = true;
      await anadir();
      final id = g.origenes.single.id;
      TareaRemota tarea() => estado().tablero!.tareas.first;
      final espera = g.cambiar(
        id,
        tarea(),
        tarea().copiar(responsable: () => _personas.first),
      );
      expect(tarea().responsable, 'María');
      expect(
        await g.cambiar(id, tarea(), tarea().copiar(titulo: 'Otro')),
        startsWith('Todavía se está guardando'),
      );
      expect(await espera, isNull);
      expect(remoto.cambiadas, ['1:responsable']);

      remoto.fallo = const ErrorTareas(FalloTareas.rechazado, 422, 'De baja.');
      expect(
        await g.cambiar(id, tarea(), tarea().copiar(responsable: () => null)),
        'De baja.',
      );
      expect(tarea().responsableId, '7');
    });

    test('Si otra persona la cambió antes, se ve lo suyo', () async {
      remoto.completo = true;
      await anadir();
      final tarea = estado().tablero!.tareas.first;
      remoto.fallo = TareaMovidaPorOtro(tarea.copiar(titulo: 'Fachada sur'));
      expect(
        await g.cambiar(
          g.origenes.single.id,
          tarea,
          tarea.copiar(descripcion: 'x'),
        ),
        startsWith('Otra persona ha cambiado «Pintar la fachada»'),
      );
      expect(estado().tablero!.tareas.first.titulo, 'Fachada sur');
      expect(estado().tablero!.tareas.first.descripcion, isNot('x'));
    });

    test('No envía lo que el origen no deja cambiar', () async {
      await anadir();
      final id = g.origenes.single.id;
      final tarea = estado().tablero!.tareas.first;
      expect(
        await g.cambiar(id, tarea, tarea.copiar(titulo: 'Otro')),
        isNotNull,
      );
      expect(await g.comentar(id, '1', 'Hola'), isNull);
      await g.abrirDetalle(id, '1');
      expect(remoto.cambiadas, isEmpty);
      expect(remoto.comentarios, hasLength(1));
      expect(estado().detalle('1').datos, isNull);
    });

    test(
      'Una ficha pedida antes de comentar no esconde el comentario',
      () async {
        remoto.completo = true;
        await anadir();
        final id = g.origenes.single.id;
        final espera = remoto.espera = Completer<void>();
        final lectura = g.abrirDetalle(id, '1');
        await pumpEventQueue();
        expect(await g.comentar(id, '1', ' Ya está '), isNull);
        remoto.espera = null;
        espera.complete();
        await lectura;
        expect(estado().detalle('1').datos!.comentarios!.last.texto, 'Ya está');
        expect(estado().detalle('1').cargando, isFalse);
      },
    );

    test('Una ficha pedida antes de un cambio no lo deshace', () async {
      remoto.completo = true;
      await anadir();
      final id = g.origenes.single.id;
      final vieja = remoto.tareas.first;
      final espera = remoto.espera = Completer<void>();
      final lectura = g.abrirDetalle(id, '1');
      await pumpEventQueue();
      await g.cambiar(id, vieja, vieja.copiar(titulo: 'Fachada sur'));
      remoto
        ..espera = null
        ..tareas = [vieja, remoto.tareas.last];
      espera.complete();
      await lectura;
      expect(estado().tablero!.tareas.first.titulo, 'Fachada sur');
    });

    test('Un comentario que no entra no se pierde', () async {
      remoto.completo = true;
      await anadir();
      final id = g.origenes.single.id;
      estado().detalle('1').borrador = 'Hola';
      remoto.fallo = const ErrorTareas(FalloTareas.conexion);
      expect(await g.comentar(id, '1', 'Hola'), isNotNull);
      expect(estado().detalle('1').borrador, 'Hola');
      expect(estado().detalle('1').enviando, isFalse);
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

    test('Envía solo lo que cambia, con la versión que se veía', () async {
      final vista = TareaRemota(
        id: '12',
        titulo: 'Pintar la fachada',
        columna: 'pendiente',
        prioridad: PrioridadTarea.alta,
        vencimiento: DateTime(2027, 2, 10),
        responsable: 'María',
        responsableId: '7',
        subtareas: const [(id: '4', titulo: 'Presupuesto', hecha: false)],
        version: 31,
      );
      Future<Object?> enviado(TareaRemota despues) async {
        peticiones.clear();
        respuesta = (200, {'tarea': tarea});
        await conRed(() => transporte().cambiar(vista, despues));
        expect(peticiones.single.$1, 'PATCH');
        expect(peticiones.single.$2, '/api/tareas/12');
        return jsonDecode(peticiones.single.$4);
      }

      expect(await enviado(vista.copiar(responsable: () => _personas.last)), {
        'responsable_id': '8',
        'version': 31,
      });
      expect(
        await enviado(
          vista.copiar(
            responsable: () => null,
            vencimiento: () => null,
            prioridad: PrioridadTarea.ninguna,
          ),
        ),
        {
          'responsable_id': null,
          'fecha_limite': null,
          'prioridad': null,
          'version': 31,
        },
      );
      expect(
        await enviado(
          vista.copiar(
            titulo: 'Otra',
            vencimiento: () => DateTime(2027, 3, 4),
            etiquetas: ['a'],
            subtareas: [
              (id: '4', titulo: 'Presupuesto', hecha: true),
              (id: '', titulo: 'Nueva', hecha: false),
            ],
          ),
        ),
        {
          'titulo': 'Otra',
          'fecha_limite': '2027-03-04',
          'etiquetas': ['a'],
          'subtareas': [
            {'id': '4', 'titulo': 'Presupuesto', 'hecha': true},
            {'titulo': 'Nueva', 'hecha': false},
          ],
          'version': 31,
        },
      );
      respuesta = (409, {'tarea': tarea});
      await expectLater(
        conRed(() => transporte().cambiar(vista, vista.copiar(titulo: 'x'))),
        throwsA(isA<TareaMovidaPorOtro>()),
      );
    });

    test('Lee la ficha con sus comentarios y sus adjuntos', () async {
      respuesta = (
        200,
        {
          'tarea': {
            ...tarea,
            'responsable_id': 7,
            'creador': 'Ana',
            'creada': '2027-01-10T08:00:00Z',
            'enlace': 'javascript:alert(1)',
          },
          'comentarios': [
            {'texto': 'Sin firma'},
            {
              'autor': 'María',
              'fecha': '2027-01-12T09:30:00Z',
              'texto': 'Llega el jueves.',
            },
          ],
          'adjuntos': [
            {'nombre': 'a.pdf', 'direccion': 'https://ejemplo.es/a.pdf'},
            {'nombre': 'b.pdf', 'direccion': 'file:///etc/passwd', 'tamano': 9},
          ],
          'personas': [
            {'id': 7, 'nombre': 'María'},
          ],
        },
      );
      final ficha = await conRed(() => transporte().detalle('a/b'));
      expect(peticiones.single.$1, 'GET');
      expect(peticiones.single.$2, '/api/tareas/a%2Fb');
      expect(ficha.tarea.responsableId, '7');
      expect(ficha.tarea.creada, DateTime.utc(2027, 1, 10, 8).toLocal());
      expect(ficha.comentarios!.map((c) => c.autor), ['', 'María']);
      // Solo se abren páginas web.
      expect(ficha.tarea.enlace, isNull);
      expect(ficha.adjuntos.first.direccion?.host, 'ejemplo.es');
      expect(ficha.adjuntos.last.direccion, isNull);
      expect(ficha.personas.single.id, '7');

      respuesta = (200, {'tarea': tarea});
      expect(
        (await conRed(() => transporte().detalle('12'))).comentarios,
        null,
      );
      respuesta = (
        200,
        {
          'tarea': tarea,
          'comentarios': [
            {'autor': 'María'},
          ],
        },
      );
      await expectLater(
        conRed(() => transporte().detalle('12')),
        throwsA(
          isA<ErrorTareas>().having(
            (e) => e.detalle,
            'detalle',
            'comentarios[0].texto',
          ),
        ),
      );
    });

    test('Envía un comentario y sabe si ha entrado', () async {
      Future<void> comentar() =>
          conRed(() => transporte().comentar('12', 'Ya está medida.'));
      for (final buena in [(201, ''), (204, ''), (200, '{}')]) {
        respuesta = buena;
        await comentar();
      }
      expect(peticiones.last.$1, 'POST');
      expect(peticiones.last.$2, '/api/tareas/12/comentarios');
      expect(jsonDecode(peticiones.last.$4), {'texto': 'Ya está medida.'});
      for (final (mala, fallo) in [
        // Una página de entrada con código 200 no es un comentario guardado.
        ((200, '<html></html>'), FalloTareas.noReconocido),
        ((404, '{}'), FalloTareas.noExiste),
        ((405, '{}'), FalloTareas.noReconocido),
        ((422, '{}'), FalloTareas.rechazado),
      ]) {
        respuesta = mala;
        await expectLater(
          comentar(),
          throwsA(isA<ErrorTareas>().having((e) => e.fallo, 'fallo', fallo)),
        );
      }
    });

    test('Sin decir qué ofrece, un origen queda como hasta ahora', () {
      final datos = jsonDecode(ejemploTableroRemoto) as Map<String, dynamic>;
      final completo = TransporteApiTareas.tableroDesde(datos);
      expect(completo.campos, {
        CampoTarea.responsable,
        CampoTarea.prioridad,
        CampoTarea.vencimiento,
      });
      expect(completo.personas.single.nombre, 'María');
      expect(completo.comentable, isTrue);
      final basico = TransporteApiTareas.tableroDesde(
        {...datos}
          ..remove('campos_editables')
          ..remove('personas')
          ..remove('detalle'),
      );
      expect(basico.editable, isTrue);
      expect(basico.campos, isEmpty);
      expect(basico.conDetalle, isFalse);
      // Sin ficha no habría dónde leerlos.
      expect(basico.comentable, isFalse);
      final prioridades = TransporteApiTareas.tableroDesde({
        ...datos,
        'prioridades': ['baja', 'inventada', 'alta'],
      }).prioridades;
      expect(prioridades, [PrioridadTarea.baja, PrioridadTarea.alta]);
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

    Future<void> abrirFicha(WidgetTester p, [Size? tamano]) async {
      remoto.completo = true;
      await anadir();
      await g.abrir(g.origenes.single.id);
      await montar(p, tamano ?? const Size(1280, 900));
      await p.tap(find.text('Pintar la fachada'));
      await p.pumpAndSettle();
    }

    testWidgets('Lee los comentarios y escribe otro', (p) async {
      await abrirFicha(p);
      expect(find.text('Va el jueves'), findsOneWidget);
      expect(find.text('Comentarios · 1'), findsOneWidget);
      expect(find.text('plano.pdf'), findsOneWidget);
      final campo = find.byKey(const Key('comentario-remoto'));
      final enviar = find.byKey(const Key('enviar-comentario'));
      expect(p.widget<FilledButton>(enviar).onPressed, isNull);
      await p.ensureVisible(campo);
      await p.enterText(campo, 'Ya está medida');
      await p.pump();

      // Cerrar la ficha no pierde lo que se estaba escribiendo.
      await p.tap(find.text('Cerrar'));
      await p.pumpAndSettle();
      await p.tap(find.text('Pintar la fachada'));
      await p.pumpAndSettle();
      await p.ensureVisible(enviar);
      await p.tap(enviar);
      await p.pumpAndSettle();
      expect(remoto.comentarios.last.texto, 'Ya está medida');
      expect(find.text('Comentarios · 2'), findsOneWidget);
      expect(p.widget<TextField>(campo).controller!.text, isEmpty);
    });

    testWidgets('Asigna a otra persona y marca una subtarea', (p) async {
      remoto.tareas = [
        remoto.tareas.first.copiar(
          subtareas: [(id: '4', titulo: 'Presupuesto', hecha: false)],
        ),
      ];
      await abrirFicha(p);
      await p.tap(find.byKey(const Key('responsable-remoto')));
      await p.pumpAndSettle();
      await p.enterText(find.byKey(const Key('buscar-persona')), 'andres');
      await p.pumpAndSettle();
      expect(find.byKey(const ValueKey('persona-7')), findsNothing);
      await p.tap(find.byKey(const ValueKey('persona-8')));
      await p.pumpAndSettle();
      expect(remoto.tareas.single.responsableId, '8');

      final subtarea = find.byKey(const ValueKey('subtarea-remota-0'));
      await p.ensureVisible(subtarea);
      await p.tap(subtarea);
      await p.pumpAndSettle();
      expect(remoto.tareas.single.subtareas.single, (
        id: '4',
        titulo: 'Presupuesto',
        hecha: true,
      ));
      final nueva = find.byKey(const Key('nueva-subtarea-remota'));
      await p.ensureVisible(nueva);
      await p.enterText(nueva, 'Comprar pintura');
      await p.testTextInput.receiveAction(TextInputAction.done);
      await p.pumpAndSettle();
      expect(remoto.tareas.single.subtareas, hasLength(2));
      expect(remoto.cambiadas, ['1:responsable', '1:subtareas', '1:subtareas']);
    });

    testWidgets('Se asigna también desde el menú de la tarjeta', (p) async {
      remoto.completo = true;
      await anadir();
      await g.abrir(g.origenes.single.id);
      await montar(p);
      await p.tap(find.byTooltip('Acciones de Pintar la fachada'));
      await p.pumpAndSettle();
      await p.tap(find.text('Asignar a…'));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const ValueKey('persona-7')));
      await p.pumpAndSettle();
      expect(remoto.tareas.first.responsable, 'María');
      expect(find.text('María'), findsOneWidget);
    });

    testWidgets('Tras un choque, al guardar no deshace lo de la otra persona', (
      p,
    ) async {
      await abrirFicha(p);
      await p.tap(find.byKey(const Key('editar-tarea-remota')));
      await p.pumpAndSettle();
      await p.enterText(find.byKey(const Key('titulo-remoto')), 'Fachada sur');
      final suya = remoto.tareas.first.copiar(descripcion: 'Lo suyo');
      remoto.fallo = TareaMovidaPorOtro(suya);
      await p.tap(find.byKey(const Key('guardar-plan')));
      await p.pumpAndSettle();
      expect(find.textContaining('Otra persona ha cambiado'), findsOneWidget);
      remoto.fallo = null;
      await p.tap(find.byKey(const Key('guardar-plan')));
      await p.pumpAndSettle();
      expect(find.byKey(const Key('titulo-remoto')), findsNothing);
      expect(remoto.tareas.first.titulo, 'Fachada sur');
      expect(remoto.tareas.first.descripcion, 'Lo suyo');
      expect(remoto.cambiadas, ['1:titulo']);
    });

    testWidgets('Si la ficha no llega, se dice y se puede reintentar', (
      p,
    ) async {
      remoto.completo = true;
      await anadir();
      await g.abrir(g.origenes.single.id);
      await montar(p);
      remoto.fallo = const ErrorTareas(FalloTareas.conexion);
      await p.tap(find.text('Pintar la fachada'));
      await p.pumpAndSettle();
      expect(
        find.text('No se ha podido conectar con el origen.'),
        findsOneWidget,
      );
      remoto.fallo = null;
      await p.tap(find.text('Reintentar'));
      await p.pumpAndSettle();
      expect(find.text('Va el jueves'), findsOneWidget);
    });

    testWidgets('Un origen que solo deja mover lo dice en la ficha', (p) async {
      await anadir();
      await g.abrir(g.origenes.single.id);
      await montar(p);
      await p.tap(find.text('Pintar la fachada'));
      await p.pumpAndSettle();
      expect(find.byKey(const Key('responsable-remoto')), findsNothing);
      expect(find.byKey(const Key('comentario-remoto')), findsNothing);
      expect(find.textContaining('no ofrece comentarios'), findsOneWidget);
    });

    for (final (ancho, idioma, escala) in [
      (320.0, 'es', 1.0),
      (360.0, 'de', 2.0),
      (700.0, 'de', 2.0),
    ]) {
      testWidgets('La ficha cabe a $ancho en $idioma y al ×$escala', (p) async {
        GestorIdiomas.instancia.actual = idioma;
        addTearDown(() => GestorIdiomas.instancia.actual = 'es');
        p.platformDispatcher.textScaleFactorTestValue = escala;
        addTearDown(p.platformDispatcher.clearTextScaleFactorTestValue);
        remoto.tareas = [
          remoto.tareas.first.copiar(
            responsable: () => _personas.first,
            vencimiento: () => DateTime(2027, 2, 10),
            etiquetas: ['pintura', 'exterior'],
            subtareas: [(id: '', titulo: 'Pedir presupuesto', hecha: true)],
          ),
        ];
        await abrirFicha(p, Size(ancho, 640));
        expect(find.text('Va el jueves'), findsOneWidget);
        await p.ensureVisible(find.byKey(const Key('enviar-comentario')));
        await p.pumpAndSettle();
        expect(p.takeException(), isNull);
      });
    }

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
