import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:idb_shim/idb_client_memory.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/datos/repositorio_boveda_indexeddb.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

Nota _nota(String id, String titulo, [String contenido = '']) => Nota(
  id: id,
  titulo: titulo,
  contenido: contenido,
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026),
);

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
  setUpAll(() => GestorIdiomas.instancia.cargar());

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
}
