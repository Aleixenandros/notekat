// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/plugins/ajustes_casillas.dart';
import 'package:notekat/plugins/plugin_casillas.dart';
import 'package:notekat/plugins/registro_plugins.dart';

import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  group('RegistroPlugins y PluginCasillas', () {
    test('Registro central conoce los plugins integrados y sus valores por defecto', () {
      expect(RegistroPlugins.integrados.map((p) => p.identificador).toList(), [
        'sincronizacion',
        'exportacion',
        'casillas',
        'calendario',
        'planificacion',
        'pestanas',
      ]);
      expect(RegistroPlugins.habilitado('pestanas', const {}), isFalse);
      expect(RegistroPlugins.habilitado('exportacion', const {}), isTrue);
      expect(RegistroPlugins.habilitado('sincronizacion', const {}), isFalse);
      expect(RegistroPlugins.habilitado('casillas', const {}), isFalse);
      expect(RegistroPlugins.habilitado('calendario', const {}), isFalse);
      expect(RegistroPlugins.habilitado('desconocido', const {}), isFalse);
    });

    test('Extrae casillas omitiendo bloques de código y papelera', () {
      final activa = Nota(
        id: 'n1',
        titulo: 'Plan',
        carpeta: 'Trabajo',
        creadaEl: DateTime(2026),
        modificadaEl: DateTime(2026),
        contenido:
            '# Plan\n'
            '- [ ] Revisar diseño\n'
            '  * [x] Subtarea hecha\n'
            '1. [X] Ordenada hecha\n'
            '> - [ ] En cita\n'
            '```markdown\n'
            '- [ ] Dentro de código\n'
            '```\n'
            '~~~\n'
            '- [ ] Dentro de virgulillas\n'
            '~~~\n'
            '+ [ ] Última pendiente',
      );
      final papelera = Nota(
        id: 'n2',
        titulo: 'Vieja',
        eliminada: true,
        creadaEl: DateTime(2026),
        modificadaEl: DateTime(2026),
        contenido: '- [ ] No debe aparecer',
      );

      final todas = const PluginCasillas().extraer([activa, papelera]);
      expect(todas.map((c) => c.texto).toList(), [
        'Revisar diseño',
        'Subtarea hecha',
        'Ordenada hecha',
        'En cita',
        'Última pendiente',
      ]);
      expect(todas.map((c) => c.linea).toList(), [2, 3, 4, 5, 12]);
      expect(todas.map((c) => c.marcada).toList(), [
        false,
        true,
        true,
        false,
        false,
      ]);

      final pendientes = const PluginCasillas().extraer([
        activa,
        papelera,
      ], incluirCompletadas: false);
      expect(pendientes.length, 3);

      // Alternar marca y desmarca exactamente la casilla indicada.
      final marcada = const PluginCasillas().alternar(
        activa.contenido,
        todas.first,
      );
      expect(marcada, contains('- [x] Revisar diseño'));
      expect(marcada, contains('+ [ ] Última pendiente'));

      final desmarcada = const PluginCasillas().alternar(
        activa.contenido,
        todas[2],
      );
      expect(desmarcada, contains('1. [ ] Ordenada hecha'));

      expect(
        const PluginCasillas().alternar('texto corto', todas.last),
        isNull,
      );
    });

    test('AjustesCasillas tolera valores ausentes o de tipo inesperado', () {
      final defecto = AjustesCasillas.desde(const {});
      expect(defecto.agruparPorNota, isTrue);
      expect(defecto.mostrarCompletadas, isFalse);

      final corruptos = AjustesCasillas.desde(const {
        'cas_agrupar': 'si',
        'cas_completadas': 123,
      });
      expect(corruptos.agruparPorNota, isTrue);
      expect(corruptos.mostrarCompletadas, isFalse);
    });
  });

  group('Interfaz de PluginCasillas', () {
    Future<ControladorBoveda> preparar(
      WidgetTester p, {
      Size tamano = const Size(1280, 760),
    }) async {
      p.view.devicePixelRatio = 1;
      p.view.physicalSize = tamano;
      addTearDown(p.view.reset);
      GestorIdiomas.instancia.actual = 'es';
      final c = ControladorBoveda(RepositorioMemoria());
      await c.inicializar();
      addTearDown(c.dispose);
      await p.pumpWidget(AplicacionNotekat(controller: c));
      await p.pumpAndSettle();
      return c;
    }

    testWidgets(
      'Activar, marcar casillas, abrir línea y desactivar sin perder datos',
      (p) async {
        final c = await preparar(p);
        final nota = c.crearNota(
          titulo: 'Lista de viaje',
          contenido:
              'Preparativos\n'
              '- [ ] Pasaporte\n'
              '```\n'
              '- [ ] Bloque de código\n'
              '```\n'
              '- [x] Billetes',
        );
        await p.pumpAndSettle();

        // Desactivado por defecto: no aparece en la barra lateral.
        expect(find.byTooltip('Casillas'), findsNothing);

        // Activar en Opciones → Plugins.
        await p.tap(find.byTooltip('Opciones'));
        await p.pumpAndSettle();
        await p.tap(find.byKey(const Key('opciones-plugins')));
        await p.pumpAndSettle();
        final activar = find.byKey(const Key('activar-plugin-casillas'));
        await p.ensureVisible(activar);
        await p.pumpAndSettle();
        await p.tap(activar);
        await p.pumpAndSettle();

        expect(c.casillasHabilitadas, isTrue);
        expect(find.byKey(const Key('opciones-casillas')), findsOneWidget);
        expect(find.byTooltip('Casillas'), findsOneWidget);

        // Configurar agrupación desde Opciones → Casillas.
        final configurar = find.byKey(const Key('configurar-casillas'));
        await p.ensureVisible(configurar);
        await p.pumpAndSettle();
        await p.tap(configurar);
        await p.pumpAndSettle();
        expect(find.byKey(const ValueKey('cas_agrupar')), findsOneWidget);

        // Abrir el módulo de Casillas.
        await p.tap(find.byTooltip('Casillas'));
        await p.pumpAndSettle();
        expect(find.text('Pasaporte'), findsOneWidget);
        expect(find.text('Bloque de código'), findsNothing);
        expect(find.text('Billetes'), findsNothing);

        // Abrir la nota en la línea de la casilla.
        await p.tap(find.text('Pasaporte'));
        await p.pumpAndSettle();
        expect(c.notaSeleccionada?.id, nota.id);
        expect(c.modoEditor, ModoEditor.editar);
        final campo = p.widget<TextField>(
          find.byKey(const Key('markdown-editor')),
        );
        expect(campo.controller!.selection.baseOffset, 'Preparativos\n'.length);

        // Volver a Casillas y marcarla directamente.
        await p.tap(find.byTooltip('Casillas'));
        await p.pumpAndSettle();
        final filaPasaporte = find.byKey(
          ValueKey('casilla-indice-${nota.id}-2'),
        );
        await p.tap(
          find.descendant(of: filaPasaporte, matching: find.byType(Checkbox)),
        );
        await p.pumpAndSettle();
        expect(c.notaPorId(nota.id)!.contenido, contains('- [x] Pasaporte'));

        // Desactivar el plugin: desaparece pero la nota conserva los cambios.
        await p.tap(find.byTooltip('Opciones'));
        await p.pumpAndSettle();
        await p.tap(find.byKey(const Key('opciones-plugins')));
        await p.pumpAndSettle();
        await p.ensureVisible(activar);
        await p.pumpAndSettle();
        await p.tap(activar);
        await p.pumpAndSettle();
        expect(find.byTooltip('Casillas'), findsNothing);
        expect(find.byKey(const Key('opciones-casillas')), findsNothing);
        expect(c.notaPorId(nota.id)!.contenido, contains('- [x] Pasaporte'));
        expect(p.takeException(), isNull);
      },
    );

    testWidgets('En móvil aparece en Módulos al activarse', (p) async {
      final c = await preparar(p, tamano: const Size(390, 800));
      c.configurar('plugin_casillas', true);
      c.crearNota(titulo: 'Móvil', contenido: '- [ ] Comprobar vista');
      await p.pumpAndSettle();

      await p.tap(find.byTooltip('Módulos'));
      await p.pumpAndSettle();
      await p.tap(find.text('Casillas').last);
      await p.pumpAndSettle();

      expect(find.text('Comprobar vista'), findsOneWidget);
      expect(p.takeException(), isNull);
    });
  });
}
