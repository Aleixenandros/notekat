// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/clave_busqueda.dart';
import 'package:notekat/dominio/coincidencias_busqueda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/panel_boveda.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(GestorIdiomas.instancia.cargar);
  setUp(() => GestorIdiomas.instancia.actual = 'es');

  Future<ControladorBoveda> boveda([DateTime Function()? reloj]) async {
    final c = ControladorBoveda(RepositorioMemoria());
    addTearDown(c.dispose);
    await c.inicializar();
    return c;
  }

  List<String> titulos(ControladorBoveda c) => [
    for (final nota in c.notasVisibles) nota.titulo,
  ];

  group('Letras de otros idiomas', () {
    test('se encuentran escribiendo la más parecida', () {
      expect(claveBusqueda('Łódź, Ørsted y İzmir'), 'lodz, orsted y izmir');
      expect(claveBusqueda('Niño, Çeşme'), 'niño, çesme');
      for (final (busca, texto) in const [
        ('strasse', 'La Straße nueva'),
        ('straße', 'La Strasse nueva'),
        ('oeuvre', 'Mi Œuvre'),
        ('aegir', 'El Ægir'),
      ]) {
        final tramo = coincidenciasEn(texto, palabrasBusqueda(busca)).single;
        expect(tramo.inicio, 3, reason: busca);
        expect(
          tramo.fin,
          texto.indexOf(' ', 3) < 0 ? texto.length : texto.indexOf(' ', 3),
        );
      }
    });

    test('la lista de notas las usa', () async {
      final c = await boveda();
      c.crearNota(titulo: 'Viaje', contenido: 'Friedrichstraße 12');
      c.cambiarBusqueda('friedrichstrasse');
      expect(titulos(c), ['Viaje']);
    });
  });

  test('Por relevancia, primero lo que se llama así', () async {
    final c = await boveda();
    c.crearNota(titulo: 'Luz del local', contenido: 'Nada más.');
    c.crearNota(titulo: 'Luz', contenido: 'Corta.');
    c.crearNota(titulo: 'Compras', contenido: '## Luz\n\nBombillas.');
    c.crearNota(titulo: 'Diario', contenido: 'Se fue la luz.');
    c.cambiarOrdenNotas(OrdenNotas.relevancia);
    c.cambiarBusqueda('LUZ');
    expect(titulos(c).take(4), ['Luz', 'Luz del local', 'Compras', 'Diario']);
    c.cambiarBusqueda('');
    // Sin búsqueda, las últimas tocadas.
    expect(titulos(c).first, 'Diario');
  });

  group('Etiquetas', () {
    test('se renombran con las que llevan dentro y sin tocar el código', () {
      const texto =
          '#obra y #obra/planos, no #obrador ni #obra-vieja ni a#obra\n'
          '`#obra`\n\n```\n#obra\n```\n#obra';
      expect(
        EtiquetasNota.renombrar(texto, 'obra', 'casa'),
        '#casa y #casa/planos, no #obrador ni #obra-vieja ni a#obra\n'
        '`#obra`\n\n```\n#obra\n```\n#casa',
      );
    });

    test('en todas las notas, el filtro y las búsquedas guardadas', () async {
      final c = await boveda();
      final a = c.crearNota(titulo: 'A', contenido: '#obra');
      final b = c.crearNota(titulo: 'B', contenido: '#obra/planos');
      c.crearNota(titulo: 'C', contenido: 'nada');
      c.cambiarFiltro(FiltroNotas.todas, conEtiqueta: 'obra');
      expect(titulos(c), unorderedEquals(['A', 'B']));
      expect(c.guardarBusqueda('Obras'), isNull);
      expect(c.renombrarEtiqueta('obra', '#casa nueva'), isNotNull);
      expect(c.renombrarEtiqueta('obra', '  '), isNotNull);
      expect(c.renombrarEtiqueta('obra', '#casa'), isNull);
      expect(c.notaPorId(a.id)!.contenido, '#casa');
      expect(c.notaPorId(b.id)!.contenido, '#casa/planos');
      expect(c.tag, 'casa');
      expect(c.busquedasGuardadas.single.etiqueta, 'casa');
      expect(titulos(c), unorderedEquals(['A', 'B']));
      // Lo anterior se puede recuperar.
      expect(c.versionesDe(a.id).first.contenido, '#obra');
    });
  });

  test('Las notas nuevas empiezan con su plantilla', () async {
    final c = await boveda();
    c.configurar('nota_plantilla', '# {{titulo}}\n\n');
    c.crearNota(titulo: 'Origen', contenido: '[[Nueva]]');
    c.abrirEnlaceInterno('Nueva');
    expect(c.notaSeleccionada!.contenido, '# Nueva\n\n');
    // Lo que ya trae su texto no la usa, ni lo que no se crea a mano.
    expect(
      c.crearNota(titulo: 'X', contenido: 'y', conPlantilla: true).contenido,
      'y',
    );
    expect(c.crearNota(titulo: 'Z').contenido, '');
  });

  group('Fusionar notas', () {
    test(
      'une el texto, manda las demás a la papelera y sigue los enlaces',
      () async {
        final c = await boveda();
        final plan = c.crearNota(
          titulo: 'Plan',
          contenido: 'Mira [[Luz]] y [[Suelo#Precio]].',
        );
        final luz = c.crearNota(titulo: 'Luz', contenido: 'Dos focos.');
        final suelo = c.crearNota(
          titulo: 'Suelo',
          contenido: '## Precio\n\nCaro. Ver [[Luz|la luz]].',
        );
        final otra = c.crearNota(
          titulo: 'Otra',
          contenido: '[[Luz]], `[[Luz]]`, [[Suelo#Precio]] y\n\n![[Luz]]',
        );
        c.fusionarNotas([plan.id, luz.id, suelo.id], plan.id);
        expect(
          c.notaPorId(plan.id)!.contenido,
          'Mira [[#Luz|Luz]] y [[#Precio|Suelo#Precio]].\n\n'
          '# Luz\n\nDos focos.\n\n'
          '# Suelo\n\n## Precio\n\nCaro. Ver [[#Luz|la luz]].\n',
        );
        expect(
          c.notaPorId(otra.id)!.contenido,
          '[[Plan#Luz|Luz]], `[[Luz]]`, [[Plan#Precio|Suelo#Precio]] y\n\n'
          '![[Plan#Luz]]',
        );
        expect(c.notaPorId(luz.id)!.eliminada, isTrue);
        expect(c.notaPorId(suelo.id)!.eliminada, isTrue);
        expect(c.notaSeleccionada!.id, plan.id);
        // Cada enlace sigue llevando a algún sitio.
        for (final enlace in c.notaPorId(otra.id)!.enlaces) {
          final destino = c.resolverEnlace(
            enlace,
            origen: c.notaPorId(otra.id),
          );
          expect(destino?.nota.id, plan.id, reason: enlace);
        }
        expect(
          c.versionesDe(plan.id).first.contenido,
          startsWith('Mira [[Luz]]'),
        );
      },
    );

    test('con una sola nota no hace nada', () async {
      final c = await boveda();
      final a = c.crearNota(titulo: 'A', contenido: 'a');
      c.fusionarNotas([a.id], a.id);
      expect(c.notaPorId(a.id)!.contenido, 'a');
    });
  });

  testWidgets('La etiqueta se renombra desde su menú', (p) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(1280, 900);
    addTearDown(p.view.reset);
    final c = await boveda();
    // La fila solo dibuja las que caben: que no haya otras delante.
    c.enviarNotasPapelera([for (final nota in c.notasActivas) nota.id]);
    final a = c.crearNota(titulo: 'A', contenido: '#obra');
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    await p.tap(
      find.descendant(
        of: find.byType(PanelBoveda),
        matching: find.text('ETIQUETAS'),
      ),
    );
    await p.pumpAndSettle();
    await p.tap(
      find.byKey(const ValueKey('etiqueta-obra')),
      buttons: kSecondaryButton,
    );
    await p.pumpAndSettle();
    await p.tap(find.byKey(const Key('renombrar-etiqueta')));
    await p.pumpAndSettle();
    await p.enterText(find.byType(TextField).last, 'casa');
    await p.tap(find.text('Guardar'));
    await p.pumpAndSettle();
    expect(c.notaPorId(a.id)!.contenido, '#casa');
    expect(p.takeException(), isNull);
  });

  testWidgets('Varias notas se fusionan desde la selección', (p) async {
    p.view.devicePixelRatio = 1;
    p.view.physicalSize = const Size(1280, 900);
    addTearDown(p.view.reset);
    final c = await boveda();
    final a = c.crearNota(titulo: 'Primera', contenido: 'uno');
    final b = c.crearNota(titulo: 'Segunda', contenido: 'dos');
    await p.pumpWidget(AplicacionNotekat(controller: c));
    await p.pumpAndSettle();
    c.marcarNota(a.id);
    c.marcarNota(b.id);
    await p.pumpAndSettle();
    await p.tap(
      find.byKey(ValueKey('nota-${a.id}')),
      buttons: kSecondaryButton,
    );
    await p.pumpAndSettle();
    await p.tap(find.byKey(const Key('fusionar-notas')));
    await p.pumpAndSettle();
    await p.tap(find.byKey(ValueKey('fusionar-${b.id}')));
    await p.pumpAndSettle();
    expect(c.notaPorId(b.id)!.contenido, 'dos\n\n# Primera\n\nuno\n');
    expect(c.notaPorId(a.id)!.eliminada, isTrue);
    expect(p.takeException(), isNull);
  });
}
