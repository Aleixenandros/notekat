// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion/copia_seguridad.dart';
import 'package:notekat/dominio/adjunto.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/espacio.dart';
import 'package:notekat/dominio/evento_calendario.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/dominio/proyecto.dart';
import 'package:notekat/dominio/tarea.dart';
import 'package:notekat/dominio/version_nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/modulos/panel_copia_seguridad.dart';

import 'soporte/repositorio_memoria.dart';
import 'soporte/selector_archivos_memoria.dart';

final _fecha = DateTime.utc(2026, 3, 1, 10);

Nota _nota(
  String id,
  String contenido, {
  bool eliminada = false,
  String espacio = '',
  String carpeta = '',
  DateTime? modificadaEl,
}) => Nota(
  id: id,
  titulo: 'Título $id',
  contenido: contenido,
  creadaEl: _fecha,
  modificadaEl: modificadaEl ?? _fecha,
  eliminada: eliminada,
  espacio: espacio,
  carpeta: carpeta,
);

/// Bytes sin patrón: el ZIP no los puede reducir y quedan tal cual.
Uint8List _aleatorios(int cantidad) {
  final azar = Random(7);
  return Uint8List.fromList(List.generate(cantidad, (_) => azar.nextInt(256)));
}

final _foto = Adjunto.crear('foto.png', _aleatorios(64 * 1024));
final _texto = Adjunto.crear('lista.txt', Uint8List.fromList(utf8.encode('x')));

const _secretos = [
  'ana.secreta',
  'contrasena-super-secreta',
  'ana@example.com',
  'token-calendario-123',
  'cuenta-google-privada',
];

Boveda _bovedaCompleta() => Boveda(
  notas: [
    _nota('n1', 'Uno con ${_foto.markdown}', carpeta: 'Ideas'),
    _nota('n2', 'En la papelera', eliminada: true),
    _nota('n3', 'Del trabajo', espacio: 'trabajo', carpeta: 'Clientes'),
  ],
  carpetas: ['Ideas', 'Vacía'],
  espacios: [
    const Espacio(
      id: 'trabajo',
      nombre: 'Trabajo',
      carpetas: ['Clientes'],
      icono: 'work',
    ),
  ],
  adjuntos: [_foto, _texto],
  historial: {
    'n1': [
      VersionNota(fecha: DateTime.utc(2026, 2), titulo: 'Uno', contenido: 'v2'),
      VersionNota(fecha: DateTime.utc(2026, 1), titulo: 'Uno', contenido: 'v1'),
    ],
  },
  purgadas: {'vieja': DateTime.utc(2025)},
  tareas: [
    Tarea(
      id: 't1',
      titulo: 'Preparar viaje',
      subtareas: [const Tarea(id: 't1a', titulo: 'Maleta')],
      proyecto: 'p1',
      modificadaEl: _fecha,
    ),
    const Tarea(id: 't2', titulo: 'Leer', espacio: 'trabajo'),
  ],
  proyectos: [const Proyecto(id: 'p1', nombre: 'Viaje')],
  hitos: [Hito(id: 'h1', titulo: 'Salida', fecha: _fecha, proyecto: 'p1')],
  eventos: [
    EventoCalendario(
      id: 'e1',
      titulo: 'Cena',
      inicio: _fecha,
      fin: _fecha.add(const Duration(hours: 2)),
      modificadoEl: _fecha,
    ),
  ],
  planEliminado: {'t:borrada': DateTime.utc(2026)},
  preferencias: {
    'tema': 'oscuro',
    'texto_tamano': 17,
    'webdav_url':
        'https://ana.secreta:contrasena-super-secreta@dav.example.com',
    'webdav_usuario': 'ana.secreta',
    'google_drive_correo': 'ana@example.com',
    'sync_token_calendario_abc': 'token-calendario-123',
    'cal_google_id': 'cuenta-google-privada',
    'base_sincronizacion_abc': {'n1': 'huella'},
    'huella_base_sincronizacion_abc': 'huella',
    'ultima_sincronizacion_destino': 'webdav:https://dav.example.com:ana',
  },
);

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

Iterable<String> _idsTareas(Iterable<Tarea> tareas) =>
    tareas.expand((t) => [t.id, ..._idsTareas(t.subtareas)]);

/// Vuelve a empaquetar la copia con [cambiar] aplicado a una entrada: el ZIP
/// sigue siendo correcto y solo el manifiesto puede delatarlo.
Uint8List _alterarEntrada(
  Uint8List bytes,
  String nombre,
  Uint8List Function(Uint8List) cambiar,
) {
  final original = ZipDecoder().decodeBytes(bytes);
  final nuevo = Archive();
  for (final archivo in original.files) {
    final datos = archivo.readBytes()!;
    nuevo.addFile(
      ArchiveFile.bytes(
        archivo.name,
        archivo.name == nombre ? cambiar(datos) : datos,
      ),
    );
  }
  return ZipEncoder().encodeBytes(nuevo);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  test('Un cambio durante la restauración no la pisa', () async {
    final origen = await _controlador(_bovedaCompleta());
    final copia = CopiaSeguridad.leer(CopiaSeguridad.crear(origen.instantanea));
    final repositorio = _RepositorioLento();
    final destino = await _controlador(const Boveda(notas: []), repositorio);

    final restauracion = restaurarCopia(destino, copia);
    // La escritura de la copia está en marcha: se edita mientras tanto.
    await repositorio.empezada.future;
    destino.crearNota(titulo: 'Escrita a destiempo');
    repositorio.seguir.complete();
    await restauracion;
    await destino.guardarPendientes();

    // El guardado automático esperó su turno: la copia sigue en el disco.
    final guardada = repositorio.guardada!;
    for (final nota in copia.boveda.notas) {
      expect(guardada.notas.map((n) => n.id), contains(nota.id));
    }
    expect(destino.notaPorId('n1'), isNotNull);
  });

  test('Crea y restaura la bóveda completa en un controlador limpio', () async {
    final origen = await _controlador(_bovedaCompleta());
    final bytes = CopiaSeguridad.crear(origen.instantanea, fecha: _fecha);

    final copia = CopiaSeguridad.leer(bytes);
    expect(copia.fecha, _fecha);
    expect(copia.recuentos, {
      'notas': 2,
      'papelera': 1,
      'espacios': 2,
      'carpetas': 3,
      'tareas': 3,
      'proyectos': 1,
      'hitos': 1,
      'eventos': 1,
      'versiones': 2,
      'adjuntos': 2,
    });

    final repositorio = RepositorioMemoria();
    final destino = await _controlador(const Boveda(notas: []), repositorio);
    await restaurarCopia(destino, copia);

    // Se comprueba lo que queda guardado, no solo lo que hay en memoria.
    final restaurada = repositorio.guardada!;
    final esperada = origen.instantanea;
    String ficha(Nota n) => jsonEncode(n.aJson());
    expect(
      {for (final n in restaurada.notas) n.id: ficha(n)},
      {for (final n in esperada.notas) n.id: ficha(n)},
    );
    expect(restaurada.notas.where((n) => n.eliminada).map((n) => n.id), ['n2']);
    expect(
      {for (final a in restaurada.adjuntos) a.id: a.bytes},
      {_foto.id: _foto.bytes, _texto.id: _texto.bytes},
    );
    expect(destino.versionesDe('n1').map((v) => (v.fecha, v.contenido)), [
      (DateTime.utc(2026, 2), 'v2'),
      (DateTime.utc(2026, 1), 'v1'),
    ]);
    expect(_idsTareas(restaurada.tareas), ['t1', 't1a', 't2']);
    expect(
      jsonEncode(restaurada.tareas.map((t) => t.aJson()).toList()),
      jsonEncode(esperada.tareas.map((t) => t.aJson()).toList()),
    );
    expect(restaurada.proyectos.single.nombre, 'Viaje');
    expect(restaurada.hitos.single.id, 'h1');
    expect(restaurada.eventos.single.titulo, 'Cena');
    expect(restaurada.planEliminado.keys, ['t:borrada']);
    expect(restaurada.purgadas.keys, ['vieja']);
    expect(restaurada.carpetas, ['Ideas', 'Vacía']);
    final trabajo = restaurada.espacios.singleWhere((e) => e.id == 'trabajo');
    expect((trabajo.nombre, trabajo.icono), ('Trabajo', 'work'));
    expect(trabajo.carpetas, ['Clientes']);
    expect(destino.preferencias['tema'], 'oscuro');
    expect(destino.preferencias['texto_tamano'], 17);
    expect(destino.preferencias.containsKey('webdav_usuario'), isFalse);
    expect(
      destino.preferencias.containsKey('base_sincronizacion_abc'),
      isFalse,
    );
  });

  test('Las credenciales y tokens no aparecen en el ZIP', () async {
    final origen = await _controlador(_bovedaCompleta());
    final bytes = CopiaSeguridad.crear(origen.instantanea);
    final zip = ZipDecoder().decodeBytes(bytes);
    expect(zip.files.map((f) => f.name), {
      CopiaSeguridad.archivoManifiesto,
      CopiaSeguridad.archivoBoveda,
      'adjuntos/${_foto.id}',
      'adjuntos/${_texto.id}',
    });
    final todo = latin1.decode([
      ...bytes,
      for (final archivo in zip.files) ...archivo.readBytes()!,
    ]);
    for (final secreto in _secretos) {
      expect(todo.contains(secreto), isFalse, reason: secreto);
    }
    final boveda = jsonDecode(
      utf8.decode(zip.findFile(CopiaSeguridad.archivoBoveda)!.readBytes()!),
    ) as Map;
    expect((boveda['preferencias'] as Map).keys, ['tema', 'texto_tamano']);
    // Los adjuntos van aparte, sin duplicarse en base64 dentro del JSON.
    expect(
      (boveda['attachments'] as List).every(
        (a) => !(a as Map).containsKey('data'),
      ),
      isTrue,
    );
  });

  group('Una copia dañada se rechaza sin tocar la bóveda', () {
    late Uint8List buena;
    late RepositorioMemoria repositorio;
    late ControladorBoveda c;
    late String antes;
    late String guardadaAntes;

    setUp(() async {
      final origen = await _controlador(_bovedaCompleta());
      buena = CopiaSeguridad.crear(origen.instantanea);
      repositorio = RepositorioMemoria();
      c = await _controlador(
        Boveda(notas: [_nota('propia', 'No tocar')]),
        repositorio,
      );
      antes = jsonEncode(c.instantanea.aJson());
      guardadaAntes = jsonEncode(repositorio.guardada!.aJson());
    });

    Future<FalloCopiaSeguridad> rechazo(Uint8List bytes) async {
      final escrituras = repositorio.escrituras;
      late FalloCopiaSeguridad fallo;
      try {
        await restaurarCopia(c, CopiaSeguridad.leer(bytes));
        fail('La copia dañada se ha aceptado.');
      } on FalloCopiaSeguridad catch (error) {
        fallo = error;
      }
      expect(repositorio.escrituras, escrituras);
      expect(jsonEncode(c.instantanea.aJson()), antes);
      expect(jsonEncode(repositorio.guardada!.aJson()), guardadaAntes);
      return fallo;
    }

    test('un byte cambiado en medio del archivo', () async {
      final danada = Uint8List.fromList(buena);
      danada[danada.length ~/ 2] ^= 0xFF;
      final fallo = await rechazo(danada);
      expect(fallo.toString(), contains('adjuntos/${_foto.id}'));
    });

    test('un byte cambiado en una entrada con el ZIP correcto', () async {
      final danada = _alterarEntrada(
        buena,
        CopiaSeguridad.archivoBoveda,
        (datos) => Uint8List.fromList(datos)..[datos.length ~/ 2] ^= 0x01,
      );
      final fallo = await rechazo(danada);
      expect(
        fallo.clave,
        'La suma de comprobación de {archivo} no coincide: la copia está dañada.',
      );
      expect(fallo.valores['archivo'], CopiaSeguridad.archivoBoveda);
    });

    test('un adjunto que falta', () async {
      final original = ZipDecoder().decodeBytes(buena);
      final sinAdjunto = Archive();
      for (final archivo in original.files) {
        if (archivo.name != 'adjuntos/${_texto.id}') {
          sinAdjunto.addFile(archivo);
        }
      }
      final fallo = await rechazo(ZipEncoder().encodeBytes(sinAdjunto));
      expect(fallo.toString(), 'Falta adjuntos/${_texto.id} en la copia.');
    });

    test('un formato más reciente', () async {
      final danada = _alterarEntrada(buena, CopiaSeguridad.archivoManifiesto, (
        datos,
      ) {
        final manifiesto = jsonDecode(utf8.decode(datos)) as Map;
        manifiesto['version'] = CopiaSeguridad.version + 1;
        return Uint8List.fromList(utf8.encode(jsonEncode(manifiesto)));
      });
      final fallo = await rechazo(danada);
      expect(fallo.valores['version'], CopiaSeguridad.version + 1);
    });

    test('un archivo que no es una copia', () async {
      final fallo = await rechazo(
        Uint8List.fromList(utf8.encode('# Una nota')),
      );
      expect(
        fallo.clave,
        'El archivo no es una copia de seguridad de Notekat.',
      );
    });
  });

  test(
    'Restaurar fusiona sin borrar lo que solo está en la bóveda actual',
    () async {
      final copia = CopiaSeguridad.leer(
        CopiaSeguridad.crear(
          Boveda(
            notas: [
              _nota('comun', 'Texto de la copia'),
              _nota('purgada', 'Recuperada'),
            ],
            tareas: [const Tarea(id: 'borrada', titulo: 'Volver')],
          ),
        ),
      );
      final ahora = DateTime.utc(2026, 12, 4);
      final c = await _controlador(
        Boveda(
          notas: [
            _nota('comun', 'Texto actual', modificadaEl: DateTime.utc(2026, 6)),
            _nota('nueva', 'Solo aquí'),
          ],
          purgadas: {'purgada': DateTime.utc(2026, 5)},
          planEliminado: {'t:borrada': DateTime.utc(2026, 5)},
          tareas: [const Tarea(id: 'propia', titulo: 'Mía')],
          preferencias: {'tema': 'claro'},
        ),
      );
      await restaurarCopia(c, copia, reloj: () => ahora);

      final notas = {for (final n in c.instantanea.notas) n.id: n};
      expect(notas.keys, unorderedEquals(['comun', 'nueva', 'purgada']));
      expect(notas['comun']!.contenido, 'Texto de la copia');
      expect(c.versionesDe('comun').first.contenido, 'Texto actual');
      expect(notas['nueva']!.contenido, 'Solo aquí');
      // Lo borrado después de la copia vuelve con fecha nueva para que la
      // sincronización no lo retire otra vez.
      expect(notas['purgada']!.modificadaEl, ahora);
      expect(c.instantanea.purgadas, isEmpty);
      expect(_idsTareas(c.tareas), unorderedEquals(['propia', 'borrada']));
      expect(c.instantanea.planEliminado, isEmpty);
      expect(c.preferencias['tema'], 'claro');
    },
  );

  test('La copia viaja entre hilos para no congelar la ventana', () async {
    final origen = await _controlador(_bovedaCompleta());
    final bytes = await Isolate.run(
      () => CopiaSeguridad.crear(origen.instantanea),
    );
    final (copia, fallo) = await Isolate.run(
      () => CopiaSeguridad.leerSinLanzar(bytes),
    );
    expect(fallo, isNull);
    expect(copia!.boveda.adjuntos.map((a) => a.id), [_foto.id, _texto.id]);
  });

  testWidgets('Opciones crea, rechaza una copia dañada y restaura', (
    tester,
  ) async {
    final anterior = FilePickerPlatform.instance;
    final selector = SelectorArchivosMemoria();
    FilePickerPlatform.instance = selector;
    addTearDown(() => FilePickerPlatform.instance = anterior);
    // Empaquetar y leer van en otro hilo: se deja correr el tiempo real.
    Future<void> esperar(bool Function() listo) async {
      for (var i = 0; i < 500 && !listo(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(listo(), isTrue);
    }

    Future<void> pulsar(String clave) =>
        tester.runAsync(() => tester.tap(find.byKey(Key(clave))));

    final c = await tester.runAsync(
      () => _controlador(Boveda(notas: [_nota('n1', 'Hola')])),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PanelCopiaSeguridad(controlador: c!)),
      ),
    );

    await pulsar('crear-copia-seguridad');
    await esperar(
      () => find.text('Copia de seguridad guardada.').evaluate().isNotEmpty,
    );
    final guardado = selector.archivos.single;
    expect(guardado.nombre, startsWith('notekat-copia-'));
    expect(guardado.tipo, 'application/zip');
    expect(CopiaSeguridad.leer(guardado.bytes).recuentos['notas'], 1);

    final danada = Uint8List.fromList(guardado.bytes)
      ..[guardado.bytes.length ~/ 2] ^= 0xFF;
    selector.seleccionados = [ArchivoSeleccionadoMemoria('copia.zip', danada)];
    await pulsar('restaurar-copia-seguridad');
    await esperar(
      () => find.byKey(const Key('copia-no-valida')).evaluate().isNotEmpty,
    );
    expect(
      find.textContaining('La bóveda actual no se ha modificado.'),
      findsOneWidget,
    );
    await tester.runAsync(() => tester.tap(find.text('Entendido')));
    final boton = find.byKey(const Key('restaurar-copia-seguridad'));
    await esperar(
      () =>
          find.byKey(const Key('copia-no-valida')).evaluate().isEmpty &&
          tester.widget<OutlinedButton>(boton).onPressed != null,
    );
    expect(c.instantanea.notas.single.contenido, 'Hola');

    selector.seleccionados = [
      ArchivoSeleccionadoMemoria(
        'copia.zip',
        CopiaSeguridad.crear(_bovedaCompleta(), fecha: _fecha),
      ),
    ];
    await pulsar('restaurar-copia-seguridad');
    await esperar(
      () => find
          .byKey(const Key('confirmar-restaurar-copia'))
          .evaluate()
          .isNotEmpty,
    );
    expect(find.text('Adjuntos'), findsOneWidget);
    await pulsar('confirmar-restaurar');
    await esperar(
      () => find.textContaining('Copia restaurada').evaluate().isNotEmpty,
    );
    expect(
      c.instantanea.notas.map((n) => n.id),
      unorderedEquals(['n1', 'n2', 'n3']),
    );
    expect(c.notaPorId('n1')!.contenido, startsWith('Uno con'));
    expect(c.versionesDe('n1').first.contenido, 'Hola');
  });
}

/// Detiene la primera escritura hasta que la prueba lo diga.
class _RepositorioLento extends RepositorioMemoria {
  final empezada = Completer<void>();
  final seguir = Completer<void>();

  @override
  Future<void> guardar(Boveda boveda) async {
    if (!empezada.isCompleted && boveda.notas.isNotEmpty) {
      empezada.complete();
      await seguir.future;
    }
    await super.guardar(boveda);
  }
}
