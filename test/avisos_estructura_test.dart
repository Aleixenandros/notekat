// AUD-25: escribir no reconstruye la interfaz entera.
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  test('Cambiar solo el texto no avisa a la estructura', () async {
    final c = ControladorBoveda(
      RepositorioMemoria()
        ..guardada = Boveda(
          notas: [
            Nota(
              id: 'a',
              titulo: 'A',
              contenido: 'Hola',
              creadaEl: DateTime(2026),
              modificadaEl: DateTime(2026),
            ),
          ],
        ),
    );
    await c.inicializar();
    addTearDown(() async {
      await c.guardarPendientes();
      c.dispose();
    });
    var todos = 0;
    var estructura = 0;
    c.addListener(() => todos++);
    c.avisosEstructura.addListener(() => estructura++);

    c.actualizarContenido('a', 'Hola, mundo');
    expect((todos, estructura), (1, 0));

    c.renombrarNota('a', 'B');
    expect((todos, estructura), (2, 1));
    c.cambiarBusqueda('mundo');
    expect((todos, estructura), (3, 2));
    // Tras un cambio de texto, lo siguiente vuelve a avisar.
    c.actualizarContenido('a', 'Otra cosa');
    c.configurar('tema', 'bosque');
    expect((todos, estructura), (5, 3));
  });
}
