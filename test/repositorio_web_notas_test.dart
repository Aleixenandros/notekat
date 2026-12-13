import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idb_shim/idb_browser.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/datos/repositorio_boveda_indexeddb.dart';
import 'package:notekat/dominio/adjunto.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/dominio/version_nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/plugins/plugin_exportacion.dart';

Nota _nota(String id, String titulo, [String contenido = '']) => Nota(
  id: id,
  titulo: titulo,
  contenido: contenido,
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026),
);

Adjunto _adjunto(String nombre, String texto) =>
    Adjunto.crear(nombre, Uint8List.fromList(utf8.encode(texto)));

var _bases = 0;

/// Una base recién creada. En el navegador (`flutter test --platform chrome`)
/// es el IndexedDB real, el mismo que usa la aplicación; en las demás
/// plataformas, uno en memoria.
Future<Database> _abrir() async {
  final fabrica = kIsWeb ? idbFactoryWeb : newIdbFactoryMemory();
  final nombre = 'notekat-prueba-${_bases++}';
  await fabrica.deleteDatabase(nombre);
  final base = await abrirBaseDatosBoveda(fabrica, nombre: nombre);
  addTearDown(() async {
    base.close();
    await fabrica.deleteDatabase(nombre);
  });
  return base;
}

/// Escribe un registro tal cual, como lo dejaría un daño en el navegador.
Future<void> _poner(
  Database base,
  String almacen,
  Object clave,
  Object valor,
) async {
  final escritura = base.transaction(almacen, idbModeReadWrite);
  await escritura
      .objectStore(almacen)
      // Los bytes de un adjunto son de solo lectura y el navegador de pruebas
      // no los admite así: va una copia.
      .put(valor is Uint8List ? Uint8List.fromList(valor) : valor, clave);
  await escritura.completed;
}

Future<Object?> _valor(Database base, String almacen, Object clave) async {
  final lectura = base.transaction(almacen, idbModeReadOnly);
  final valor = await lectura.objectStore(almacen).getObject(clave);
  await lectura.completed;
  return valor;
}

/// Las fichas de adjuntos que hay en `vault`.
Future<List<dynamic>> _fichas(Database base) async {
  final vault = jsonDecode(await _valor(base, 'workspace', 'vault') as String);
  return (vault as Map)['attachments'] as List? ?? [];
}

Future<void> _ponerFichas(Database base, List<dynamic> fichas) async {
  final vault = jsonDecode(await _valor(base, 'workspace', 'vault') as String);
  (vault as Map)['attachments'] = fichas;
  await _poner(base, 'workspace', 'vault', jsonEncode(vault));
}

/// Lo que hay en cada almacén, sin pasar por el repositorio.
Future<(Map<String, dynamic>, Map<String, String>)> _leer(Database base) async {
  final transaccion = base.transactionList([
    'workspace',
    'notes',
  ], idbModeReadOnly);
  final vault = await transaccion.objectStore('workspace').getObject('vault');
  final almacen = transaccion.objectStore('notes');
  final notas = <String, String>{
    for (final id in await almacen.getAllKeys())
      id as String: await almacen.getObject(id) as String,
  };
  await transaccion.completed;
  return (Map<String, dynamic>.from(jsonDecode(vault as String) as Map), notas);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // El navegador de pruebas no sirve los catálogos: allí cada texto sale tal
  // como está escrito, en castellano.
  setUpAll(() async {
    if (!kIsWeb) await GestorIdiomas.instancia.cargar();
  });

  test(
    'Una bóveda de la versión 3 se abre y pasa sus notas al almacén',
    () async {
      final fabrica = newIdbFactoryMemory();
      // Como la dejaba Notekat 0.9: todas las notas dentro de `vault`.
      final antigua = await fabrica.open(
        'notekat',
        version: 3,
        onUpgradeNeeded: (event) {
          event.database
            ..createObjectStore('workspace')
            ..createObjectStore('attachments')
            ..createObjectStore('history');
        },
      );
      final escritura = antigua.transaction('workspace', idbModeReadWrite);
      await escritura
          .objectStore('workspace')
          .put(
            jsonEncode(
              Boveda(notas: [_nota('z', 'Zeta', 'Uno'), _nota('a', 'A', 'Dos')])
                  .aJson(),
            ),
            'vault',
          );
      await escritura.objectStore('workspace').put(7, 'revision');
      await escritura.completed;
      antigua.close();

      final base = await abrirBaseDatosBoveda(fabrica);
      addTearDown(base.close);
      final controlador = ControladorBoveda(RepositorioBovedaWeb(base));
      await controlador.inicializar();
      expect(controlador.todasLasNotas.map((n) => n.titulo), ['Zeta', 'A']);

      controlador.actualizarContenido('z', 'Uno más');
      await controlador.guardarPendientes();
      expect(controlador.estadoGuardado, EstadoGuardado.guardado);
      final (vault, notas) = await _leer(base);
      expect(vault.containsKey('notes'), isFalse);
      expect(notas.keys, unorderedEquals(['z', 'a']));
      expect(jsonDecode(notas['z']!)['content'], 'Uno más');
      // Al recargar se conserva el orden, aunque el almacén ordene por clave.
      final recargada = await RepositorioBovedaWeb(base).cargar();
      expect(recargada!.notas.map((n) => n.titulo), ['Zeta', 'A']);
      controlador.dispose();
    },
  );

  test('Guardar solo escribe la nota que cambia', () async {
    final base = await abrirBaseDatosBoveda(newIdbFactoryMemory());
    addTearDown(base.close);
    await RepositorioBovedaWeb(
      base,
    ).guardar(Boveda(notas: [_nota('a', 'A', 'Uno'), _nota('b', 'B', 'Dos')]));
    final controlador = ControladorBoveda(RepositorioBovedaWeb(base));
    await controlador.inicializar();
    controlador.actualizarContenido('a', 'Uno bis');
    await controlador.guardarPendientes();
    // Se cambia por detrás la otra nota: si se reescribiera, volvería.
    final escritura = base.transaction('notes', idbModeReadWrite);
    await escritura
        .objectStore('notes')
        .put(jsonEncode(_nota('b', 'B', 'Marca').aJson()), 'b');
    await escritura.completed;
    controlador.actualizarContenido('a', 'Uno tris');
    await controlador.guardarPendientes();
    final (_, notas) = await _leer(base);
    expect(jsonDecode(notas['a']!)['content'], 'Uno tris');
    expect(jsonDecode(notas['b']!)['content'], 'Marca');
    controlador.dispose();
  });

  test(
    'Lo que sale de la bóveda sale del almacén; lo ilegible se queda',
    () async {
      final base = await abrirBaseDatosBoveda(newIdbFactoryMemory());
      addTearDown(base.close);
      await RepositorioBovedaWeb(base).guardar(
        Boveda(notas: [_nota('a', 'A'), _nota('b', 'B'), _nota('c', 'C')]),
      );
      final danada = base.transaction('notes', idbModeReadWrite);
      await danada.objectStore('notes').put('{no es json', 'c');
      await danada.completed;

      final repositorio = RepositorioBovedaWeb(base);
      final cargada = await repositorio.cargar();
      expect(cargada!.notas.map((n) => n.id), ['a', 'b']);
      expect(cargada.archivosIgnorados, ['notes/c']);
      await repositorio.guardar(
        Boveda(notas: [_nota('a', 'A')], purgadas: {'b': DateTime(2026)}),
      );
      final (_, notas) = await _leer(base);
      expect(notas.keys, unorderedEquals(['a', 'c']));
      expect(notas['c'], '{no es json');
    },
  );

  test(
    'Una nota con la fecha dañada se aparta: el resto se abre y se exporta',
    () async {
      final base = await _abrir();
      final adjunto = _adjunto('plano.txt', 'Plano');
      await RepositorioBovedaWeb(base).guardar(
        Boveda(
          notas: [
            _nota('sana', 'Sana', 'Texto ${adjunto.enlace}'),
            _nota('rota', 'Rota', 'Lo que había'),
          ],
          adjuntos: [adjunto],
        ),
      );
      // JSON válido, pero la fecha no lo es.
      final entera = _nota('rota', 'Rota', 'Lo que había').aJson();
      final danada = jsonEncode({...entera, 'updatedAt': 'ayer'});
      await _poner(base, 'notes', 'rota', danada);

      final controlador = ControladorBoveda(RepositorioBovedaWeb(base));
      addTearDown(controlador.dispose);
      await controlador.inicializar();
      expect(controlador.errorLectura, isNull);
      expect(controlador.todasLasNotas.map((n) => n.id), ['sana']);
      expect(controlador.adjuntos.single.bytes, adjunto.bytes);
      // El aviso dice qué registro es y, como aún se lee, de qué nota.
      expect(controlador.archivosIgnorados, ['notes/rota · Rota']);
      final exportada = await const PluginExportacion().exportar(
        controlador.todasLasNotas,
        FormatoExportacion.markdown,
        adjuntos: controlador.adjuntos,
      );
      expect(exportada.nombre, 'Sana.zip');

      // Guardar otra cosa no toca el registro apartado.
      controlador.actualizarContenido('sana', 'Más texto ${adjunto.enlace}');
      await controlador.guardarPendientes();
      expect(controlador.estadoGuardado, EstadoGuardado.guardado);
      expect(await _valor(base, 'notes', 'rota'), danada);

      // Reparado el registro, la siguiente carga lo incorpora.
      await _poner(base, 'notes', 'rota', jsonEncode(entera));
      final reparada = (await RepositorioBovedaWeb(base).cargar())!;
      expect(reparada.archivosIgnorados, isEmpty);
      expect(
        reparada.notas.map((n) => n.id),
        unorderedEquals(['sana', 'rota']),
      );
      expect(
        reparada.notas.singleWhere((n) => n.id == 'rota').contenido,
        'Lo que había',
      );
      expect(
        reparada.notas.singleWhere((n) => n.id == 'sana').contenido,
        startsWith('Más texto'),
      );
    },
  );

  test(
    'Un registro de nota con campos de otro tipo se aparta sin tocarlo',
    () async {
      final sana = _nota('a', 'A', 'Sigue aquí');
      final entera = _nota('c', 'C').aJson();
      final variantes = <String, Object>{
        'el título es un número': jsonEncode({...entera, 'title': 7}),
        'falta la fecha de creación': jsonEncode(
          {...entera}..remove('createdAt'),
        ),
        'la fecha no es un texto': jsonEncode({...entera, 'updatedAt': 2026}),
        'favorita no es un booleano': jsonEncode({
          ...entera,
          'isFavorite': 'sí',
        }),
        'el contenido es una lista': jsonEncode({...entera, 'content': []}),
        'lleva el identificador de otra': jsonEncode({...entera, 'id': 'a'}),
        'el identificador no es válido': jsonEncode({...entera, 'id': 'c/a'}),
        'el espacio no es válido': jsonEncode({...entera, 'space': '../x'}),
        'el JSON es una lista': jsonEncode(['c']),
        'el registro no es un texto': 7,
      };
      for (final MapEntry(key: caso, value: dano) in variantes.entries) {
        final base = await _abrir();
        await RepositorioBovedaWeb(base)
            .guardar(Boveda(notas: [sana, _nota('c', 'C')]));
        await _poner(base, 'notes', 'c', dano);

        final repositorio = RepositorioBovedaWeb(base);
        final cargada = (await repositorio.cargar())!;
        expect(cargada.notas.map((n) => n.id), ['a'], reason: caso);
        expect(
          cargada.archivosIgnorados.single,
          startsWith('notes/c'),
          reason: caso,
        );
        await repositorio.guardar(
          Boveda(notas: [sana.copiar(contenido: 'Cambiada')]),
        );
        expect(await _valor(base, 'notes', 'c'), dano, reason: caso);
        final otra = (await RepositorioBovedaWeb(base).cargar())!;
        expect(otra.notas.single.contenido, 'Cambiada', reason: caso);
        expect(otra.archivosIgnorados, hasLength(1), reason: caso);
      }
    },
  );

  test(
    'La nota que vuelve con su identificador ocupa el registro dañado',
    () async {
      final base = await _abrir();
      await RepositorioBovedaWeb(base)
          .guardar(Boveda(notas: [_nota('a', 'A'), _nota('c', 'C', 'Texto')]));
      await _poner(
        base,
        'notes',
        'c',
        jsonEncode({..._nota('c', 'C', 'Texto').aJson(), 'updatedAt': 'ayer'}),
      );

      final repositorio = RepositorioBovedaWeb(base);
      final cargada = (await repositorio.cargar())!;
      expect(cargada.archivosIgnorados, ['notes/c · C']);
      // Como al restaurar una copia de seguridad que la contiene.
      await repositorio.guardar(
        Boveda(notas: [...cargada.notas, _nota('c', 'C', 'De la copia')]),
      );
      final reparada = (await RepositorioBovedaWeb(base).cargar())!;
      expect(reparada.archivosIgnorados, isEmpty);
      expect(reparada.notas.map((n) => n.contenido), ['', 'De la copia']);
    },
  );

  test(
    'Un registro con una clave que no es un texto se deja como está',
    () async {
      final base = await _abrir();
      await RepositorioBovedaWeb(base)
          .guardar(Boveda(notas: [_nota('a', 'A')]));
      final suelto = jsonEncode(_nota('b', 'B').aJson());
      await _poner(base, 'notes', 7, suelto);

      final repositorio = RepositorioBovedaWeb(base);
      final cargada = (await repositorio.cargar())!;
      expect(cargada.notas.map((n) => n.id), ['a']);
      expect(cargada.archivosIgnorados, ['notes/7 · B']);
      await repositorio.guardar(Boveda(notas: [_nota('a', 'A', 'Cambiada')]));
      expect(await _valor(base, 'notes', 7), suelto);
    },
  );

  test(
    'Un adjunto con un byte cambiado se aparta y su ficha se conserva',
    () async {
      final base = await _abrir();
      final sano = _adjunto('sano.txt', 'Sano');
      final roto = _adjunto('roto.txt', 'Roto');
      await RepositorioBovedaWeb(base).guardar(
        Boveda(
          notas: [
            _nota('a', 'A', 'Con ${sano.enlace}'),
            _nota('b', 'B', 'Con ${roto.enlace}'),
          ],
          adjuntos: [sano, roto],
        ),
      );
      final danados = Uint8List.fromList(roto.bytes);
      danados[0] ^= 1;
      await _poner(base, 'attachments', roto.id, danados);

      final controlador = ControladorBoveda(RepositorioBovedaWeb(base));
      addTearDown(controlador.dispose);
      await controlador.inicializar();
      expect(controlador.errorLectura, isNull);
      expect(controlador.todasLasNotas.map((n) => n.id), ['a', 'b']);
      expect(controlador.adjuntos.single.bytes, sano.bytes);
      // El aviso dice qué registro es y cómo se llama el archivo.
      expect(controlador.archivosIgnorados, [
        'attachments/${roto.id} · roto.txt',
      ]);
      final exportada = await const PluginExportacion().exportar(
        [controlador.notaPorId('a')!],
        FormatoExportacion.markdown,
        adjuntos: controlador.adjuntos,
      );
      expect(exportada.nombre, 'A.zip');

      // Guardar otra cosa conserva la ficha y los datos tal como estaban.
      controlador.actualizarContenido('a', 'Cambiada ${sano.enlace}');
      await controlador.guardarPendientes();
      expect(controlador.estadoGuardado, EstadoGuardado.guardado);
      expect(
        await _fichas(base),
        unorderedEquals([
          sano.aJson(incluirDatos: false),
          roto.aJson(incluirDatos: false),
        ]),
      );
      expect(await _valor(base, 'attachments', roto.id), danados);

      // Con sus datos de vuelta, la siguiente carga lo incorpora sin volver
      // a adjuntarlo, y la ficha no queda repetida.
      await _poner(base, 'attachments', roto.id, roto.bytes);
      final repositorio = RepositorioBovedaWeb(base);
      final reparada = (await repositorio.cargar())!;
      expect(reparada.archivosIgnorados, isEmpty);
      expect(
        reparada.adjuntos.map((a) => a.id),
        unorderedEquals([sano.id, roto.id]),
      );
      await repositorio.guardar(reparada);
      expect(await _fichas(base), hasLength(2));
      expect(await _valor(base, 'attachments', roto.id), roto.bytes);
    },
  );

  test(
    'Una ficha de adjunto que no cuadra con sus datos se aparta sin tocarla',
    () async {
      final sano = _adjunto('sano.txt', 'Sano');
      final roto = _adjunto('roto.txt', 'Roto entero');
      final ficha = roto.aJson(incluirDatos: false);
      final enteros = roto.bytes;
      // De cada variante, la ficha y los datos que quedan guardados.
      final variantes = <String, (Object?, Object?)>{
        'la ficha dice otro tamaño': ({...ficha, 'size': 1}, enteros),
        'faltan bytes al final': (ficha, enteros.sublist(0, 4)),
        'la ficha dice otro nombre': ({...ficha, 'name': 'otro.txt'}, enteros),
        'el nombre es un número': ({...ficha, 'name': 7}, enteros),
        'falta el tamaño': ({...ficha}..remove('size'), enteros),
        'los datos no son bytes': (ficha, 'texto'),
        'no quedan datos': (ficha, null),
        'el identificador es un número': ({...ficha, 'id': 7}, enteros),
        'el identificador no es una huella': ({...ficha, 'id': 'x'}, enteros),
        'la ficha no es un objeto': ('roto.txt', enteros),
      };
      for (final MapEntry(key: caso, value: (danada, datos))
          in variantes.entries) {
        final base = await _abrir();
        await RepositorioBovedaWeb(base).guardar(
          Boveda(
            notas: [
              _nota('a', 'A', 'Con ${sano.enlace}'),
              _nota('b', 'B', 'Con ${roto.enlace}'),
            ],
            adjuntos: [sano, roto],
          ),
        );
        await _ponerFichas(base, [sano.aJson(incluirDatos: false), danada]);
        if (datos == null) {
          final borrado = base.transaction('attachments', idbModeReadWrite);
          await borrado.objectStore('attachments').delete(roto.id);
          await borrado.completed;
        } else {
          await _poner(base, 'attachments', roto.id, datos);
        }

        final repositorio = RepositorioBovedaWeb(base);
        final cargada = (await repositorio.cargar())!;
        expect(cargada.notas.map((n) => n.id), ['a', 'b'], reason: caso);
        expect(cargada.adjuntos.single.bytes, sano.bytes, reason: caso);
        expect(
          cargada.archivosIgnorados.single,
          startsWith('attachments/'),
          reason: caso,
        );
        await repositorio.guardar(
          Boveda(
            notas: [
              _nota('a', 'A', 'Cambiada ${sano.enlace}'),
              _nota('b', 'B', 'Con ${roto.enlace}'),
            ],
            adjuntos: cargada.adjuntos,
          ),
        );
        expect(
          await _fichas(base),
          unorderedEquals([sano.aJson(incluirDatos: false), danada]),
          reason: caso,
        );
        expect(await _valor(base, 'attachments', roto.id), datos, reason: caso);
        expect(
          await _valor(base, 'attachments', sano.id),
          sano.bytes,
          reason: caso,
        );
      }
    },
  );

  test('Liberar un adjunto lo borra; el apartado se queda', () async {
    final base = await _abrir();
    final sano = _adjunto('sano.txt', 'Sano');
    final roto = _adjunto('roto.txt', 'Roto');
    await RepositorioBovedaWeb(base).guardar(
      Boveda(
        notas: [_nota('b', 'B', 'Con ${roto.enlace}')],
        adjuntos: [sano, roto],
      ),
    );
    await _poner(base, 'attachments', roto.id, 'dañado');

    final repositorio = RepositorioBovedaWeb(base);
    final cargada = (await repositorio.cargar())!;
    expect(cargada.adjuntos.single.id, sano.id);
    // Sin el que estaba sano, como al liberarlo en Almacenamiento.
    await repositorio.guardar(Boveda(notas: cargada.notas));
    expect(await _valor(base, 'attachments', sano.id), isNull);
    expect(await _valor(base, 'attachments', roto.id), 'dañado');
    expect(await _fichas(base), [roto.aJson(incluirDatos: false)]);
    final otra = (await RepositorioBovedaWeb(base).cargar())!;
    expect(otra.adjuntos, isEmpty);
    expect(otra.archivosIgnorados, ['attachments/${roto.id} · roto.txt']);
  });

  test('Volver a adjuntar el archivo repara el adjunto apartado', () async {
    final base = await _abrir();
    final roto = _adjunto('roto.txt', 'Roto');
    final nota = _nota('b', 'B', 'Con ${roto.enlace}');
    await RepositorioBovedaWeb(base)
        .guardar(Boveda(notas: [nota], adjuntos: [roto]));
    await _poner(base, 'attachments', roto.id, Uint8List.fromList([1, 2, 3]));

    final repositorio = RepositorioBovedaWeb(base);
    expect((await repositorio.cargar())!.adjuntos, isEmpty);
    await repositorio.guardar(
      Boveda(notas: [nota], adjuntos: [_adjunto('roto.txt', 'Roto')]),
    );
    expect(await _valor(base, 'attachments', roto.id), roto.bytes);
    expect(await _fichas(base), [roto.aJson(incluirDatos: false)]);
    final reparada = (await RepositorioBovedaWeb(base).cargar())!;
    expect(reparada.adjuntos.single.id, roto.id);
    expect(reparada.archivosIgnorados, isEmpty);
  });

  test(
    'Una copia apartada dañada no impide abrir las demás y se conserva',
    () async {
      final base = await _abrir();
      final plano = _adjunto('plano.txt', 'Plano');
      await RepositorioBovedaWeb(base)
          .guardar(Boveda(notas: [_nota('a', 'A')]));
      await _poner(base, 'attachments', plano.id, plano.bytes);
      final danadas = {
        'mala': {
          'note': {..._nota('mala', 'Mala').aJson(), 'createdAt': 'nunca'},
        },
        'rara': {'note': _nota('rara', 'Rara').aJson(), 'attachments': 'x'},
        'suelta': 7,
      };
      await _poner(
        base,
        'workspace',
        'conflicts',
        jsonEncode({
          'buena': {
            'note': _nota('buena', 'Buena', plano.enlace).aJson(),
            'attachments': [plano.aJson(incluirDatos: false)],
          },
          ...danadas,
        }),
      );

      final repositorio = RepositorioBovedaWeb(base);
      final cargada = (await repositorio.cargar())!;
      expect(cargada.notas.map((n) => n.id), ['a', 'buena']);
      expect(cargada.adjuntos.single.id, plano.id);
      expect(cargada.archivosIgnorados, [
        'workspace/conflicts/mala · Mala',
        'workspace/conflicts/rara · Rara',
        'workspace/conflicts/suelta',
      ]);
      // La copia sana entra en la bóveda; las otras siguen apartadas.
      await repositorio.guardar(cargada);
      expect(
        jsonDecode(await _valor(base, 'workspace', 'conflicts') as String),
        danadas,
      );
      expect(await _valor(base, 'attachments', plano.id), plano.bytes);
    },
  );

  test(
    'Un historial dañado no impide abrir la bóveda ni el de las demás notas',
    () async {
      final version = VersionNota(
        fecha: DateTime(2026),
        titulo: 'Antes',
        contenido: 'Lo anterior',
      );
      final danos = <Object>[
        '{no es json',
        jsonEncode([
          {'date': 'ayer', 'title': 'Antes', 'content': 'Lo anterior'},
        ]),
        jsonEncode({'date': 7}),
        7,
      ];
      for (final dano in danos) {
        final base = await _abrir();
        final notas = [_nota('a', 'A'), _nota('b', 'B')];
        await RepositorioBovedaWeb(base).guardar(
          Boveda(
            notas: notas,
            historial: {
              'a': [version],
              'b': [version],
            },
          ),
        );
        await _poner(base, 'history', 'b', dano);

        final repositorio = RepositorioBovedaWeb(base);
        final cargada = (await repositorio.cargar())!;
        expect(cargada.notas, hasLength(2), reason: '$dano');
        expect(cargada.historial.keys, ['a'], reason: '$dano');
        expect(cargada.historial['a']!.single.contenido, 'Lo anterior');
        // Guardar otra cosa no lo toca.
        await repositorio.guardar(
          Boveda(
            notas: [_nota('a', 'A', 'Cambiada'), notas.last],
            historial: cargada.historial,
          ),
        );
        expect(await _valor(base, 'history', 'b'), dano, reason: '$dano');
      }
    },
  );
}
