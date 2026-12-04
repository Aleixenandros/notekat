import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:idb_shim/idb_client_memory.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/datos/control_escritura.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  test(
    'Dos pestañas cambian la misma nota: lo de la segunda queda como copia',
    () async {
      final base = await abrirBaseDatosBoveda(newIdbFactoryMemory());
      addTearDown(base.close);
      final a = RepositorioBovedaWeb(base);
      final b = RepositorioBovedaWeb(base);
      await a.guardar(Boveda(notas: [_nota('n', 'Nota', 'Texto')]));
      await a.cargar();
      await b.cargar();
      await a.guardar(Boveda(notas: [_nota('n', 'Nota', 'Texto +A')]));
      // B se entera antes de guardar, como con el aviso entre pestañas.
      await b.comprobar();
      expect(b.soloLectura, isTrue);
      await expectLater(
        b.guardar(Boveda(notas: [_nota('n', 'Nota', 'Texto +B')])),
        throwsA(isA<ControlPerdido>()),
      );
      final recargada = await RepositorioBovedaWeb(base).cargar();
      expect(
        recargada!.notas.map((n) => '${n.titulo}|${n.contenido}').toList(),
        ['Nota|Texto +A', 'Nota (copia de otra pestaña)|Texto +B'],
      );
    },
  );

  test(
    'Lo escrito mientras falla un guardado por perder el control se aparta',
    () async {
      // Reproducido en Chrome: A y B escriben a la vez en la misma nota. El
      // primer guardado de B coincide con lo de A y no aparta nada; lo que B
      // teclea durante ese intento quedaba solo en memoria.
      final base = await abrirBaseDatosBoveda(newIdbFactoryMemory());
      addTearDown(base.close);
      await RepositorioBovedaWeb(base)
          .guardar(Boveda(notas: [_nota('n', 'Nota', 'Texto')]));
      final a = ControladorBoveda(RepositorioBovedaWeb(base));
      final b = ControladorBoveda(RepositorioBovedaWeb(base));
      await a.inicializar();
      await b.inicializar();

      a.actualizarContenido('n', 'Texto ');
      await a.guardarPendientes();
      // B pone lo mismo que A y, con ese guardado aún en curso, sigue.
      b.actualizarContenido('n', 'Texto ');
      b.actualizarContenido('n', 'Texto +B');
      await b.guardarPendientes();
      expect(b.estadoGuardado, EstadoGuardado.error);
      expect((b.repositorio as ControlEscritura).soloLectura, isTrue);

      final transaccion = base.transaction('workspace', idbModeReadOnly);
      final apartadas = await transaccion
          .objectStore('workspace')
          .getObject('conflicts');
      await transaccion.completed;
      expect(apartadas, isA<String>());
      expect(
        [
          for (final entrada in (jsonDecode(apartadas as String) as Map).values)
            (entrada as Map)['note']['content'],
        ],
        ['Texto +B'],
      );
      final recargada = await RepositorioBovedaWeb(base).cargar();
      expect(
        recargada!.notas.map((n) => n.contenido),
        containsAll(['Texto ', 'Texto +B']),
      );
      a.dispose();
      b.dispose();
    },
  );
}
