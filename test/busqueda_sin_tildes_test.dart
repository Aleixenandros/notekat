import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/clave_busqueda.dart';
import 'package:notekat/interfaz/edicion/controlador_texto_nota.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  test('La clave no distingue tildes ni mayúsculas y conserva la eñe', () {
    expect(claveBusqueda('Guía de CAFÉ'), 'guia de cafe');
    expect(claveBusqueda('Año'), 'año');
    // Misma longitud: las posiciones valen en el original.
    const texto = 'Ünïcödé y más';
    expect(claveBusqueda(texto).length, texto.length);
  });

  test('El buscador de notas encuentra con o sin tilde', () async {
    final c = ControladorBoveda(
      RepositorioMemoria()..guardada = const Boveda(notas: []),
    );
    await c.inicializar();
    addTearDown(c.dispose);
    final guia = c.crearNota(titulo: 'Guía de Markdown');
    final mencion = c.crearNota(titulo: 'Otra', contenido: 'Ver la guía.');
    c.crearNota(titulo: 'Nada que ver');
    for (final consulta in ['guia', 'GUÍA', 'guía']) {
      c.busqueda = consulta;
      expect(
        c.notasVisibles.map((n) => n.id),
        unorderedEquals([guia.id, mencion.id]),
        reason: consulta,
      );
    }
  });

  test('En la nota, sin distinguir mayúsculas se marca con o sin tilde', () {
    final texto = ControladorTextoNota(text: 'Una guía y otra Guia.');
    texto.buscar('guia', distinguirMayusculas: false);
    expect(texto.coincidencias.map((r) => r.textInside(texto.text)), [
      'guía',
      'Guia',
    ]);
    texto.buscar('Guia', distinguirMayusculas: true);
    expect(texto.coincidencias.map((r) => r.textInside(texto.text)), ['Guia']);
    texto.dispose();
  });
}
