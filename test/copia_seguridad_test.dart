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
import 'package:notekat/dominio/destino_enlace.dart';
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
  String? titulo,
}) => Nota(
  id: id,
  titulo: titulo ?? 'Título $id',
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

CopiaSeguridad _copiaDe(Boveda boveda) =>
    CopiaSeguridad.leer(CopiaSeguridad.crear(boveda));

/// A qué nota lleva cada enlace de [id], como lo resuelve la aplicación.
Map<String, String?> _destinos(ControladorBoveda c, String id) {
  final origen = c.notaPorId(id)!;
  return {
    for (final enlace in origen.enlaces)
      enlace: DestinoEnlace.resolver(
        enlace,
        (titulo) => c.notaPorTitulo(titulo, espacio: origen.espacio),
        origen: origen,
      )?.nota.id,
  };
}

Iterable<String> _activas(ControladorBoveda c, [String espacio = '']) => c
    .todasLasNotas
    .where((n) => !n.eliminada && n.espacio == espacio)
    .map((n) => n.titulo);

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

  group('Restaurar deja siempre una vuelta atrás', () {
    // El reloj de este dispositivo iba atrasado: su nota es de enero y todas
    // las versiones de la copia, de marzo.
    final enero = DateTime.utc(2026, 1, 10);
    List<VersionNota> versiones(int anio, int mes, String texto) => [
      for (var dia = 20; dia > 10; dia--)
        VersionNota(
          fecha: DateTime.utc(anio, mes, dia),
          titulo: 'Título plan',
          contenido: '$texto $dia',
        ),
    ];
    CopiaSeguridad copiaLlena() => CopiaSeguridad.leer(
      CopiaSeguridad.crear(
        Boveda(
          notas: [
            _nota('plan', 'OTRO', modificadaEl: DateTime.utc(2026, 3, 21)),
          ],
          historial: {'plan': versiones(2026, 3, 'Marzo')},
        ),
      ),
    );
    Future<ControladorBoveda> reabrir(RepositorioMemoria repositorio) async {
      final c = ControladorBoveda(repositorio);
      await c.inicializar();
      return c;
    }

    List<(DateTime, String)> fichas(ControladorBoveda c) => [
      for (final v in c.versionesDe('plan')) (v.fecha, v.contenido),
    ];

    test('con el historial de la copia lleno y más reciente', () async {
      final repositorio = RepositorioMemoria();
      final c = await _controlador(
        Boveda(notas: [_nota('plan', 'BASE', modificadaEl: enero)]),
        repositorio,
      );
      await restaurarCopia(c, copiaLlena());

      var reabierta = await reabrir(repositorio);
      expect(reabierta.notaPorId('plan')!.contenido, 'OTRO');
      final primera = fichas(reabierta);
      expect(primera, hasLength(VersionNota.maximo));
      // Conserva su fecha: no se finge que el texto es de ahora.
      expect(primera, contains((enero, 'BASE')));

      // Repetirla no añade versiones ni se lleva la que permite volver.
      await restaurarCopia(reabierta, copiaLlena());
      reabierta = await reabrir(repositorio);
      expect(fichas(reabierta), primera);
      expect(primera.toSet(), hasLength(primera.length));

      final base = reabierta
          .versionesDe('plan')
          .singleWhere((v) => v.contenido == 'BASE');
      reabierta.restaurarVersion('plan', base);
      expect(reabierta.notaPorId('plan')!.contenido, 'BASE');
    });

    test('con los dos historiales llenos y el reloj adelantado', () async {
      // Las versiones de aquí se anotaron con el reloj en 2027.
      final repositorio = RepositorioMemoria();
      final c = await _controlador(
        Boveda(
          notas: [_nota('plan', 'BASE', modificadaEl: enero)],
          historial: {'plan': versiones(2027, 5, 'Local')},
        ),
        repositorio,
      );
      await restaurarCopia(c, copiaLlena());

      var reabierta = await reabrir(repositorio);
      final primera = fichas(reabierta);
      expect(primera, hasLength(VersionNota.maximo));
      expect(primera.first, (enero, 'BASE'));
      // Lo que ya había aquí no cede su sitio a las versiones de la copia,
      // que siguen en el ZIP.
      expect(primera.skip(1).every((v) => v.$2.startsWith('Local')), isTrue);

      await restaurarCopia(reabierta, copiaLlena());
      reabierta = await reabrir(repositorio);
      expect(fichas(reabierta), primera);
    });

    test('y seguir escribiendo no expulsa el texto sustituido', () async {
      final c = await _controlador(
        Boveda(notas: [_nota('plan', 'BASE', modificadaEl: enero)]),
      );
      await restaurarCopia(c, copiaLlena());
      c.actualizarContenido('plan', 'OTRO y algo más');
      final textos = c.versionesDe('plan').map((v) => v.contenido);
      expect(textos, hasLength(VersionNota.maximo));
      expect(textos, containsAll(['OTRO', 'BASE']));
    });

    test('sin repetir una versión que ya estaba en los dos lados', () async {
      final comunes = versiones(2026, 3, 'Marzo').take(3).toList();
      final c = await _controlador(
        Boveda(
          notas: [_nota('plan', 'BASE', modificadaEl: enero)],
          historial: {'plan': comunes},
        ),
      );
      await restaurarCopia(c, copiaLlena());
      final resultado = fichas(c);
      expect(resultado, hasLength(VersionNota.maximo));
      expect(resultado.toSet(), hasLength(VersionNota.maximo));
      expect(resultado.take(4), [
        (enero, 'BASE'),
        for (final v in comunes) (v.fecha, v.contenido),
      ]);
    });
  });

  group('Restaurar sobre notas con el mismo título', () {
    final ahora = DateTime.utc(2026, 12, 12);
    Boveda aqui() => Boveda(
      notas: [
        _nota('plan-aqui', 'El plan de aquí', titulo: 'Plan'),
        _nota('diario', 'Hoy toca [[Plan]].', titulo: 'Diario'),
      ],
    );
    CopiaSeguridad otra() => _copiaDe(
      Boveda(
        notas: [
          _nota(
            'plan-copia',
            'El plan de la copia\n\n## Hoy\n\nComprar.',
            titulo: 'Plan',
          ),
          _nota(
            'lista',
            'Ver [[Plan]], [[Plan#Hoy|lo de hoy]], ![[Plan]] y `[[Plan]]`.',
            titulo: 'Lista',
          ),
        ],
      ),
    );
    String notasGuardadas(RepositorioMemoria repositorio) => jsonEncode({
      'notas': [for (final n in repositorio.guardada!.notas) n.aJson()],
      'historial': {
        for (final e in repositorio.guardada!.historial.entries)
          e.key: [for (final v in e.value) v.aJson()],
      },
    });

    test(
      'se conservan las dos y cada enlace sigue llegando a la suya',
      () async {
        final repositorio = RepositorioMemoria();
        final c = await _controlador(aqui(), repositorio);
        final plan = await restaurarCopia(c, otra(), reloj: () => ahora);

        expect(
          _activas(c),
          unorderedEquals(['Plan', 'Diario', 'Plan (2)', 'Lista']),
        );
        expect(c.notaPorTitulo('Plan')!.id, 'plan-aqui');
        expect(c.notaPorTitulo('Plan (2)')!.id, 'plan-copia');
        // Alias, sección e incrustación se conservan; el código no se toca.
        expect(
          c.notaPorId('lista')!.contenido,
          'Ver [[Plan (2)]], [[Plan (2)#Hoy|lo de hoy]], ![[Plan (2)]] y '
          '`[[Plan]]`.',
        );
        expect(_destinos(c, 'lista'), {
          'Plan (2)': 'plan-copia',
          'Plan (2)#Hoy': 'plan-copia',
        });
        expect(c.notaPorId('diario')!.contenido, 'Hoy toca [[Plan]].');
        expect(_destinos(c, 'diario'), {'Plan': 'plan-aqui'});
        expect(c.notaPorId('plan-aqui')!.contenido, 'El plan de aquí');
        expect(
          c.notaPorId('plan-copia')!.contenido,
          startsWith('El plan de la'),
        );

        // El resumen dice lo mismo antes de confirmar.
        expect(
          plan.renombradas.map((r) => (r.tituloEnCopia, r.despues.titulo)),
          [('Plan', 'Plan (2)')],
        );
        expect(plan.nuevas.map((r) => r.despues.id), ['lista']);
        expect(plan.sustituidas, isEmpty);
        expect(plan.sinCambios, isEmpty);
        expect(plan.enlacesPorRevisar, isEmpty);

        // Y sigue así al volver a abrir la bóveda.
        final reabierta = ControladorBoveda(repositorio);
        await reabierta.inicializar();
        expect(_destinos(reabierta, 'lista').values.toSet(), {'plan-copia'});
        expect(_destinos(reabierta, 'diario'), {'Plan': 'plan-aqui'});
      },
    );

    test('restaurar el mismo ZIP otra vez no crea más copias', () async {
      final repositorio = RepositorioMemoria();
      final c = await _controlador(aqui(), repositorio);
      await restaurarCopia(c, otra(), reloj: () => ahora);
      final antes = notasGuardadas(repositorio);

      final plan = await restaurarCopia(
        c,
        otra(),
        reloj: () => ahora.add(const Duration(days: 1)),
      );
      expect(notasGuardadas(repositorio), antes);
      expect(_activas(c), hasLength(4));
      expect(_destinos(c, 'lista').values.toSet(), {'plan-copia'});
      // La colisión se sigue enseñando, con el mismo nombre.
      expect(plan.renombradas.map((r) => (r.tituloEnCopia, r.despues.titulo)), [
        ('Plan', 'Plan (2)'),
      ]);
      expect(plan.nuevas, isEmpty);
      expect(plan.sustituidas, isEmpty);
      expect(plan.sinCambios.map((r) => r.despues.id), ['lista']);
    });

    test(
      'si la nota ya está aquí con otro nombre libre, lo conserva',
      () async {
        final c = await _controlador(
          Boveda(
            notas: [
              _nota('c', 'Texto', titulo: 'Agenda'),
              _nota('otra', 'Otro plan', titulo: 'Plan'),
              _nota('x', '[[Agenda]] y [[Plan]]', titulo: 'De aquí'),
            ],
          ),
        );
        final plan = await restaurarCopia(
          c,
          _copiaDe(
            Boveda(
              notas: [
                _nota('c', 'Texto', titulo: 'Plan'),
                _nota('y', 'Según [[Plan|el plan]].', titulo: 'De la copia'),
              ],
            ),
          ),
          reloj: () => ahora,
        );
        expect(c.notaPorId('c')!.titulo, 'Agenda');
        expect(c.notaPorId('otra')!.titulo, 'Plan');
        expect(c.notaPorId('y')!.contenido, 'Según [[Agenda|el plan]].');
        expect(_destinos(c, 'y'), {'Agenda': 'c'});
        expect(c.notaPorId('x')!.contenido, '[[Agenda]] y [[Plan]]');
        expect(_destinos(c, 'x'), {'Agenda': 'c', 'Plan': 'otra'});
        expect(
          plan.renombradas.map((r) => (r.tituloEnCopia, r.despues.titulo)),
          [('Plan', 'Agenda')],
        );
      },
    );

    test('si la copia le cambia el título a una nota, los enlaces de aquí la siguen', () async {
      final c = await _controlador(
        Boveda(
          notas: [
            _nota('c', 'Texto', titulo: 'Agenda'),
            _nota(
              'x',
              'Mira [[Agenda]] y [[Agenda#Hoy|hoy]].',
              titulo: 'De aquí',
              modificadaEl: DateTime.utc(2026, 5),
            ),
          ],
        ),
      );
      final plan = await restaurarCopia(
        c,
        _copiaDe(
          Boveda(
            notas: [
              _nota('c', 'Texto', titulo: 'Plan'),
              _nota('y', 'Según [[Plan]].', titulo: 'De la copia'),
            ],
          ),
        ),
        reloj: () => ahora,
      );
      expect(c.notaPorId('c')!.titulo, 'Plan');
      final x = c.notaPorId('x')!;
      expect(x.contenido, 'Mira [[Plan]] y [[Plan#Hoy|hoy]].');
      expect(x.modificadaEl, ahora);
      expect(_destinos(c, 'x'), {'Plan': 'c', 'Plan#Hoy': 'c'});
      expect(_destinos(c, 'y'), {'Plan': 'c'});
      // El texto que tenía queda en su historial, con su fecha.
      final version = c.versionesDe('x').first;
      expect(version.contenido, 'Mira [[Agenda]] y [[Agenda#Hoy|hoy]].');
      expect(version.fecha, DateTime.utc(2026, 5));
      expect(plan.enlacesSeguidos.map((r) => r.despues.id), ['x']);
      expect(plan.sustituidas.map((r) => r.despues.id), ['c']);
      expect(plan.renombradas, isEmpty);
      expect(plan.enlacesPorRevisar, isEmpty);
    });

    test('otro espacio y la papelera no cuentan como repetidos', () async {
      final c = await _controlador(
        Boveda(
          notas: [
            _nota('aqui', 'Principal', titulo: 'Plan'),
            _nota('tirada', 'En la papelera', titulo: 'Idea', eliminada: true),
          ],
        ),
      );
      final plan = await restaurarCopia(
        c,
        _copiaDe(
          Boveda(
            notas: [
              _nota('trabajo', 'Del trabajo', titulo: 'Plan', espacio: 't'),
              _nota('idea', 'Viva', titulo: 'Idea'),
              _nota('borrada', 'Borrada', titulo: 'Plan', eliminada: true),
            ],
            espacios: [const Espacio(id: 't', nombre: 'Trabajo')],
          ),
        ),
      );
      expect(plan.renombradas, isEmpty);
      expect(c.notaPorId('trabajo')!.titulo, 'Plan');
      expect(c.notaPorId('idea')!.titulo, 'Idea');
      expect(c.notaPorId('borrada')!.titulo, 'Plan');
      expect(_activas(c), unorderedEquals(['Plan', 'Idea']));
      expect(_activas(c, 't'), ['Plan']);
    });

    test('un título repetido dentro de la copia también se separa', () async {
      final c = await _controlador(const Boveda(notas: []));
      final plan = await restaurarCopia(
        c,
        _copiaDe(
          Boveda(
            notas: [
              _nota('uno', 'Primero', titulo: 'Plan'),
              _nota('dos', 'Segundo', titulo: 'plan'),
              _nota('lista', '[[Plan]]', titulo: 'Lista'),
            ],
          ),
        ),
      );
      // Los enlaces llevaban a la primera, y allí siguen.
      expect(c.notaPorId('uno')!.titulo, 'Plan');
      expect(c.notaPorId('dos')!.titulo, 'plan (2)');
      expect(_destinos(c, 'lista'), {'Plan': 'uno'});
      expect(plan.renombradas.map((r) => r.despues.id), ['dos']);
    });

    test('el número propuesto salta los que ya están ocupados', () async {
      final c = await _controlador(
        Boveda(
          notas: [
            _nota('a', 'A', titulo: 'Plan'),
            _nota('b', 'B', titulo: 'Plan (2)'),
          ],
        ),
      );
      await restaurarCopia(
        c,
        _copiaDe(Boveda(notas: [_nota('z', 'Z', titulo: 'Plan')])),
      );
      expect(c.notaPorId('z')!.titulo, 'Plan (3)');
    });

    test('avisa del enlace que no puede seguir llegando a su nota', () {
      // «Plan#Hoy» era una sección de «Plan»; la copia trae una nota que se
      // llama justo así y se pone delante.
      final plan = planearRestauracion(
        Boveda(
          notas: [
            _nota('plan', '## Hoy\n\nNada.', titulo: 'Plan'),
            _nota('x', 'Ver [[Plan#Hoy]] y [[Plan]].', titulo: 'De aquí'),
          ],
        ),
        Boveda(notas: [_nota('literal', 'Otra cosa', titulo: 'Plan#Hoy')]),
        ahora: ahora,
      );
      expect(plan.enlacesPorRevisar.map((e) => (e.nota.id, e.enlace)), [
        ('x', 'Plan#Hoy'),
      ]);
    });
  });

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
