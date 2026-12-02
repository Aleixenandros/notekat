// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/modulos/panel_modulo_plugin.dart';
import 'package:notekat/plugins/paquetes/fichas_integradas.dart';
import 'package:notekat/plugins/paquetes/manifiesto_plugin.dart';
import 'package:notekat/plugins/paquetes/paquete_plugin.dart';

import 'soporte/repositorio_memoria.dart';
import 'soporte/selector_archivos_memoria.dart';

const moduloRecetas =
    '<modulo id="recetas" icono="cocina" etiqueta="receta" carpeta="Recetas" '
    'plantilla="m/receta.md"><titulo>Recetas</titulo>'
    '<titulo idioma="en">Recipes</titulo>'
    '<descripcion>Lo que cocino.</descripcion></modulo>';

String ficha({String id = 'recetario', String contenido = moduloRecetas}) =>
    '<plugin formato="1" id="$id" version="1.0.0">'
    '<nombre>Recetario</nombre><autor>Ana</autor>'
    '<contenido>$contenido</contenido></plugin>';

Uint8List zip(String xml, {Map<String, String>? archivos}) {
  final paquete = Archive()..addFile(ArchiveFile.string('plugin.xml', xml));
  for (final a
      in (archivos ??
              {'m/receta.md': '# {{titulo}}\n\nIngredientes\n\n{{fecha}}'})
          .entries) {
    paquete.addFile(ArchiveFile.string(a.key, a.value));
  }
  return Uint8List.fromList(ZipEncoder().encode(paquete));
}

PaquetePlugin paquete({
  String id = 'recetario',
  String contenido = moduloRecetas,
  Map<String, String>? archivos,
}) => PaquetePlugin.leer(
  zip(
    ficha(id: id, contenido: contenido),
    archivos: archivos,
  ),
);

Nota nota(
  String id,
  String contenido, {
  String carpeta = '',
  String espacio = '',
  bool eliminada = false,
  int dia = 1,
}) => Nota(
  id: id,
  titulo: 'Nota $id',
  contenido: contenido,
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026, 1, dia),
  carpeta: carpeta,
  espacio: espacio,
  eliminada: eliminada,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  test('Un módulo se declara en plugin.xml y no se pierde al exportar', () {
    final leido = paquete();
    final modulo = leido.manifiesto.modulos.single;
    expect(modulo.id, 'recetas');
    expect(modulo.icono, 'cocina');
    expect(modulo.etiqueta, 'receta');
    expect(modulo.carpeta, 'Recetas');
    expect(modulo.tituloEn('es'), 'Recetas');
    expect(modulo.tituloEn('en'), 'Recipes');
    expect(modulo.descripcionEn('en'), 'Lo que cocino.');
    expect(leido.archivos.keys, ['m/receta.md']);

    final copia = PaquetePlugin.leer(leido.aZip());
    expect(copia.manifiesto.aXml(), leido.manifiesto.aXml());
    expect(copia.archivos, leido.archivos);
    final guardado = PaquetePlugin.desdeJson(
      jsonDecode(jsonEncode(leido.aJson())),
    )!;
    expect(guardado.manifiesto.modulos.single.carpeta, 'Recetas');

    // La almohadilla se admite; sin plantilla, el módulo no necesita archivos.
    final suelto = paquete(
      contenido:
          '<modulo id="ideas" etiqueta="#idea"><titulo>Ideas</titulo></modulo>',
      archivos: const {},
    );
    expect(suelto.manifiesto.modulos.single.etiqueta, 'idea');
    expect(suelto.archivos, isEmpty);
    expect(
      ModuloInstalado(suelto, suelto.manifiesto.modulos.single).plantilla,
      '',
    );
  });

  test('Rechaza los módulos mal descritos', () {
    void falla(String contenido, {Map<String, String>? archivos, String? con}) {
      expect(
        () => paquete(contenido: contenido, archivos: archivos),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'mensaje',
            con == null ? anything : contains(con),
          ),
        ),
      );
    }

    String modulo(String atributos, {String titulo = 'Recetas'}) =>
        '<modulo $atributos><titulo>$titulo</titulo></modulo>';
    falla(modulo('id="recetas"'), con: 'una etiqueta o una carpeta');
    falla(modulo('etiqueta="receta"'));
    falla(modulo('id="Mal Id" etiqueta="receta"'));
    falla(modulo('id="recetas" etiqueta="receta"', titulo: ''));
    falla(modulo('id="recetas" etiqueta="dos palabras"'), con: 'no es válida');
    falla(modulo('id="recetas" carpeta="A//B"'), con: 'no es válida');
    falla(modulo('id="recetas" carpeta=" Recetas"'), con: 'no es válida');
    falla(
      modulo('id="igual" etiqueta="x"') + modulo('id="igual" etiqueta="y"'),
      con: 'describe mal',
    );
    // La plantilla tiene que venir en el paquete y quedarse dentro de él.
    falla(
      modulo('id="recetas" etiqueta="receta" plantilla="m/receta.md"'),
      archivos: const {},
      con: 'Faltan archivos',
    );
    falla(
      modulo('id="recetas" etiqueta="receta" plantilla="m/receta.md"'),
      archivos: const {'m/receta.md': '  '},
      con: 'Faltan archivos',
    );
    falla(
      modulo('id="recetas" etiqueta="receta" plantilla="../receta.md"'),
      archivos: const {'../receta.md': 'x'},
    );
    falla(
      [
        for (var i = 0; i <= ModuloPlugin.maximoPorPlugin; i++)
          modulo('id="m$i" etiqueta="x$i"'),
      ].join(),
      con: 'demasiados módulos',
    );
    // Un módulo no es cosa de los plugins de Notekat.
    expect(
      () => ManifiestoPlugin.leer(
        '<plugin formato="1" id="exportacion" version="1.0.0" tipo="integrado">'
        '<nombre>X</nombre><autor>A</autor>'
        '<contenido>${modulo('id="ideas" etiqueta="x"')}</contenido></plugin>',
      ),
      throwsFormatException,
    );
  });

  test('Reúne por etiqueta, por carpeta o por ambas', () {
    const porEtiqueta = ModuloPlugin(id: 'a', titulo: 'A', etiqueta: 'receta');
    const porCarpeta = ModuloPlugin(id: 'b', titulo: 'B', carpeta: 'Recetas');
    const ambos = ModuloPlugin(
      id: 'c',
      titulo: 'C',
      etiqueta: 'receta',
      carpeta: 'Recetas',
    );
    final etiquetada = nota('1', 'Arroz #Receta');
    final anidada = nota('2', 'Flan #receta/postres');
    final parecida = nota('3', 'No es #recetario ni `#receta`');
    final enCarpeta = nota('4', 'Sopa', carpeta: 'recetas');
    final enSubcarpeta = nota('5', 'Pan', carpeta: 'Recetas/Masas');
    final vecina = nota('6', 'Otra', carpeta: 'Recetas viejas');
    final suelta = nota('7', 'Nada');

    expect(
      [etiquetada, anidada, parecida, enCarpeta, suelta].map(porEtiqueta.reune),
      [true, true, false, false, false],
    );
    expect(
      [
        etiquetada,
        enCarpeta,
        enSubcarpeta,
        vecina,
        suelta,
      ].map(porCarpeta.reune),
      [false, true, true, false, false],
    );
    expect([etiquetada, enSubcarpeta, parecida, vecina].map(ambos.reune), [
      true,
      true,
      false,
      false,
    ]);
  });

  group('Controlador', () {
    Future<ControladorBoveda> abrir({
      List<Nota> notas = const [],
      List<String> carpetas = const [],
    }) async {
      final c = ControladorBoveda(
        RepositorioMemoria()
          ..guardada = Boveda(notas: notas, carpetas: carpetas),
        reloj: () => DateTime(2026, 3, 4, 5, 6),
      );
      await c.inicializar();
      addTearDown(c.dispose);
      return c;
    }

    test('Los módulos son los de los plugins activos', () async {
      final c = await abrir();
      expect(c.modulosImportados, isEmpty);
      c.importarPlugin(paquete());
      c.importarPlugin(
        paquete(
          id: 'diario',
          contenido: '<modulo id="suenos" etiqueta="sueño"><titulo>Sueños</titulo></modulo>',
          archivos: const {},
        ),
      );
      expect(c.modulosImportados.map((m) => m.clave), [
        'plugin:recetario/recetas',
        'plugin:diario/suenos',
      ]);
      c.configurar(PluginsInstalados.claveActivo('recetario'), false);
      expect(c.modulosImportados.map((m) => m.modulo.id), ['suenos']);
      c.desinstalarPlugin('diario');
      expect(c.modulosImportados, isEmpty);
    });

    test(
      'La nota nueva nace en la carpeta del módulo y con su plantilla',
      () async {
        // La carpeta ya existe con otras mayúsculas: se reutiliza.
        final c = await abrir(carpetas: ['recetas']);
        c.importarPlugin(paquete());
        final instalado = c.modulosImportados.single;
        final creada = c.crearNotaDeModulo(instalado, 'Paella');
        expect(creada.titulo, 'Paella');
        expect(creada.carpeta, 'recetas');
        expect(creada.contenido, '# Paella\n\nIngredientes\n\n2026-03-04');
        expect(c.notaSeleccionada!.id, creada.id);
        expect(c.carpetas, ['recetas']);
        expect(c.notasDeModulo(instalado.modulo).map((n) => n.id), [creada.id]);

        // El título repetido se distingue, también dentro de la plantilla.
        final otra = c.crearNotaDeModulo(instalado, 'Paella');
        expect(otra.titulo, 'Paella (2)');
        expect(otra.contenido, startsWith('# Paella (2)'));
        expect(c.crearNotaDeModulo(instalado, '  ').titulo, 'Sin título');
      },
    );

    test('La carpeta del módulo se crea, con sus antecesoras', () async {
      final c = await abrir(carpetas: ['Casa']);
      c.importarPlugin(
        paquete(
          contenido: '<modulo id="rec" carpeta="casa/Cocina/Recetas"><titulo>R</titulo></modulo>',
          archivos: const {},
        ),
      );
      final creada = c.crearNotaDeModulo(c.modulosImportados.single, 'Flan');
      expect(creada.carpeta, 'Casa/Cocina/Recetas');
      expect(creada.contenido, isEmpty);
      expect(c.carpetas, ['Casa', 'Casa/Cocina', 'Casa/Cocina/Recetas']);
    });

    test('Sin carpeta, la etiqueta se añade solo si hace falta', () async {
      final c = await abrir();
      String modulo(String plantilla) =>
          '<modulo id="rec" etiqueta="receta"$plantilla><titulo>R</titulo></modulo>';
      // Sin plantilla: la etiqueta va delante y se escribe debajo.
      c.importarPlugin(paquete(contenido: modulo(''), archivos: const {}));
      var creada = c.crearNotaDeModulo(c.modulosImportados.single, 'Uno');
      expect(creada.contenido, '#receta\n\n');
      expect(creada.carpeta, isEmpty);

      // Con una plantilla que no la lleva: al final.
      c.importarPlugin(
        paquete(
          contenido: modulo(' plantilla="m/r.md"'),
          archivos: const {'m/r.md': '# {{titulo}}\n'},
        ),
      );
      creada = c.crearNotaDeModulo(c.modulosImportados.single, 'Dos');
      expect(creada.contenido, '# Dos\n\n#receta\n');

      // Si la plantilla ya la lleva, no se repite.
      c.importarPlugin(
        paquete(
          contenido: modulo(' plantilla="m/r.md"'),
          archivos: const {'m/r.md': '#Receta/pendiente\n\n{{titulo}}'},
        ),
      );
      creada = c.crearNotaDeModulo(c.modulosImportados.single, 'Tres');
      expect(creada.contenido, '#Receta/pendiente\n\nTres');
      expect(c.notasDeModulo(c.modulosImportados.single.modulo), hasLength(3));
    });

    test('Solo reúne lo vivo del espacio activo, lo último antes', () async {
      final c = await abrir(
        notas: [
          nota('vieja', '#receta', dia: 1),
          nota('nueva', '#receta', dia: 9),
          nota('papelera', '#receta', eliminada: true, dia: 5),
          nota('ajena', 'Nada', dia: 6),
        ],
      );
      c.importarPlugin(paquete());
      final modulo = c.modulosImportados.single.modulo;
      expect(c.notasDeModulo(modulo).map((n) => n.id), ['nueva', 'vieja']);
      expect(c.crearEspacio('Trabajo'), isNull);
      expect(c.espacioActivo, isNot(''));
      expect(c.notasDeModulo(modulo), isEmpty);
      final creada = c.crearNotaDeModulo(c.modulosImportados.single, 'Allí');
      expect(creada.espacio, c.espacioActivo);
      expect(c.carpetasDe(c.espacioActivo), ['Recetas']);
      c.cambiarEspacio('');
      expect(c.notasDeModulo(modulo).map((n) => n.id), ['nueva', 'vieja']);
      expect(c.carpetas, isEmpty);
    });
  });

  group('Interfaz', () {
    late SelectorArchivosMemoria selector;

    Future<ControladorBoveda> abrir(
      WidgetTester p, {
      Size tamano = const Size(1440, 1000),
      List<PaquetePlugin> plugins = const [],
      List<Nota> notas = const [],
      String idioma = 'es',
    }) async {
      final anterior = FilePickerPlatform.instance;
      selector = SelectorArchivosMemoria();
      FilePickerPlatform.instance = selector;
      addTearDown(() => FilePickerPlatform.instance = anterior);
      p.view.devicePixelRatio = 1;
      p.view.physicalSize = tamano;
      addTearDown(p.view.reset);
      GestorIdiomas.instancia.actual = idioma;
      addTearDown(() => GestorIdiomas.instancia.actual = 'es');
      await p.runAsync(FichasIntegradas.cargar);
      final c = ControladorBoveda(
        RepositorioMemoria()..guardada = Boveda(notas: notas),
      );
      await c.inicializar();
      addTearDown(c.dispose);
      plugins.forEach(c.importarPlugin);
      await p.pumpWidget(AplicacionNotekat(controller: c));
      await p.pumpAndSettle();
      return c;
    }

    final boton = find.byKey(const ValueKey('modulo-plugin:recetario/recetas'));
    final panel = find.byType(PanelModuloPlugin);
    Finder enPanel(Finder buscado) =>
        find.descendant(of: panel, matching: buscado);

    testWidgets('Importar un plugin deja su módulo en la barra lateral', (
      p,
    ) async {
      final c = await abrir(p);
      expect(boton, findsNothing);
      await p.tap(find.byTooltip('Opciones'));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('opciones-plugins')));
      await p.pumpAndSettle();
      await p.runAsync(() => Future<void>.delayed(Duration.zero));
      await p.pumpAndSettle();
      selector.seleccionados = [
        ArchivoSeleccionadoMemoria('p.zip', zip(ficha())),
      ];
      await p.tap(find.byKey(const Key('importar-plugin')));
      await p.pumpAndSettle();
      // Antes de aceptar se ve qué módulo trae y qué reúne.
      expect(
        find.textContaining(
          'Recetas: Reúne las notas con la etiqueta #receta y las de la '
          'carpeta «Recetas».',
        ),
        findsOneWidget,
      );
      await p.tap(find.byKey(const Key('confirmar-importar-plugin')));
      await p.pumpAndSettle();
      expect(boton, findsOneWidget);
      expect(
        find.text('Plugin importado. «Recetas» ya está entre los módulos.'),
        findsOneWidget,
      );
      await p.tap(find.widgetWithText(SnackBarAction, 'Abrir'));
      await p.pumpAndSettle();

      expect(panel, findsOneWidget);
      expect(enPanel(find.text('Recetas')), findsOneWidget);
      expect(enPanel(find.text('Lo que cocino.')), findsOneWidget);
      expect(
        enPanel(find.text('Todavía no hay notas en este módulo.')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('modulo-buscar')), findsNothing);

      // La nota nueva pide el título y se abre lista para escribir.
      await p.tap(find.byKey(const Key('modulo-nueva-nota')));
      await p.pumpAndSettle();
      await p.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Paella',
      );
      await p.testTextInput.receiveAction(TextInputAction.done);
      await p.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(panel, findsNothing);
      final creada = c.notaSeleccionada!;
      expect(creada.titulo, 'Paella');
      expect(creada.carpeta, 'Recetas');
      expect(
        creada.contenido,
        matches(r'^# Paella\n\nIngredientes\n\n\d{4}-\d\d-\d\d$'),
      );
      expect(c.modoEditor, ModoEditor.editar);

      // De vuelta en el módulo, la nota está y se abre al pulsarla.
      c.crearNota(titulo: 'Compra', contenido: 'Sin etiqueta');
      await p.pumpAndSettle();
      await p.tap(boton);
      await p.pumpAndSettle();
      expect(find.byKey(ValueKey('modulo-nota-${creada.id}')), findsOneWidget);
      expect(enPanel(find.text('Compra')), findsNothing);
      // El extracto no repite el título con el que empieza la plantilla.
      expect(enPanel(find.textContaining('Ingredientes')), findsOneWidget);
      expect(enPanel(find.textContaining('Paella Ingredientes')), findsNothing);
      await p.tap(enPanel(find.text('Paella')));
      await p.pumpAndSettle();
      expect(panel, findsNothing);
      expect(c.notaSeleccionada!.id, creada.id);

      // Las acciones de la nota también están en su tarjeta.
      await p.tap(boton);
      await p.pumpAndSettle();
      await p.tap(
        find.byKey(ValueKey('modulo-nota-${creada.id}')),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await p.pumpAndSettle();
      await p.tap(find.widgetWithText(MenuItemButton, 'Mover a la papelera'));
      await p.pumpAndSettle();
      expect(c.notaPorId(creada.id)!.eliminada, isTrue);
      expect(
        enPanel(find.text('Todavía no hay notas en este módulo.')),
        findsOneWidget,
      );
      expect(p.takeException(), isNull);
    });

    testWidgets('Al desactivar el plugin, su módulo se retira', (p) async {
      final c = await abrir(p, plugins: [paquete()]);
      await p.tap(boton);
      await p.pumpAndSettle();
      expect(panel, findsOneWidget);
      c.configurar(PluginsInstalados.claveActivo('recetario'), false);
      await p.pumpAndSettle();
      expect(boton, findsNothing);
      expect(panel, findsNothing);
      expect(p.takeException(), isNull);
      c.configurar(PluginsInstalados.claveActivo('recetario'), true);
      await p.pumpAndSettle();
      expect(boton, findsOneWidget);
    });

    testWidgets('Con muchas notas se puede buscar dentro del módulo', (
      p,
    ) async {
      await abrir(
        p,
        plugins: [paquete()],
        notas: [
          for (var i = 1; i <= 7; i++)
            nota('$i', i == 3 ? 'Lentejas #receta' : 'Arroz #receta', dia: i),
        ],
      );
      await p.tap(boton);
      await p.pumpAndSettle();
      expect(enPanel(find.byType(Card)), findsNWidgets(7));
      // La última modificada va la primera.
      expect(
        p.getTopLeft(find.byKey(const ValueKey('modulo-nota-7'))).dy,
        lessThan(p.getTopLeft(find.byKey(const ValueKey('modulo-nota-1'))).dy),
      );
      await p.enterText(find.byKey(const Key('modulo-buscar')), 'lentejas');
      await p.pumpAndSettle();
      expect(enPanel(find.byType(Card)), findsOneWidget);
      expect(find.byKey(const ValueKey('modulo-nota-3')), findsOneWidget);
      await p.enterText(find.byKey(const Key('modulo-buscar')), 'zzz');
      await p.pumpAndSettle();
      expect(
        enPanel(find.text('Ninguna nota coincide con la búsqueda.')),
        findsOneWidget,
      );
      await p.tap(find.byTooltip('Limpiar búsqueda'));
      await p.pumpAndSettle();
      expect(enPanel(find.byType(Card)), findsNWidgets(7));
      expect(p.takeException(), isNull);
    });

    testWidgets('El módulo sale con su título en el idioma de la aplicación', (
      p,
    ) async {
      await abrir(p, plugins: [paquete()], idioma: 'en');
      expect(find.byTooltip('Recipes'), findsOneWidget);
      await p.tap(boton);
      await p.pumpAndSettle();
      expect(enPanel(find.text('Recipes')), findsOneWidget);
      expect(
        enPanel(
          find.text(
            'Gathers the notes tagged #receta and those in the “Recetas” folder.',
          ),
        ),
        findsOneWidget,
      );
      expect(p.takeException(), isNull);
    });

    testWidgets('Se abre desde los comandos', (p) async {
      await abrir(p, plugins: [paquete()]);
      await p.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await p.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await p.sendKeyEvent(LogicalKeyboardKey.keyP);
      await p.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await p.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await p.pumpAndSettle();
      await p.enterText(find.byKey(const Key('apertura-rapida')), '>recetas');
      await p.pumpAndSettle();
      await p.testTextInput.receiveAction(TextInputAction.done);
      await p.pumpAndSettle();
      expect(panel, findsOneWidget);
      expect(p.takeException(), isNull);
    });

    testWidgets('En el móvil está en el menú de módulos', (p) async {
      final c = await abrir(
        p,
        tamano: const Size(390, 844),
        plugins: [paquete()],
        notas: [nota('1', 'Arroz #receta')],
      );
      expect(boton, findsNothing);
      await p.tap(find.byTooltip('Módulos'));
      await p.pumpAndSettle();
      await p.tap(find.text('Recetas').last);
      await p.pumpAndSettle();
      expect(panel, findsOneWidget);
      expect(find.byKey(const ValueKey('modulo-nota-1')), findsOneWidget);
      await p.tap(find.byKey(const Key('modulo-nueva-nota')));
      await p.pumpAndSettle();
      await p.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Sopa',
      );
      await p.tap(find.widgetWithText(FilledButton, 'Guardar'));
      await p.pumpAndSettle();
      expect(panel, findsNothing);
      expect(c.notaSeleccionada!.titulo, 'Sopa');
      expect(p.takeException(), isNull);
    });

    testWidgets('Muchos módulos no desbordan la barra lateral', (p) async {
      await abrir(
        p,
        tamano: const Size(1200, 420),
        plugins: [
          for (final id in ['uno', 'dos'])
            paquete(
              id: id,
              contenido: [
                for (var i = 0; i < ModuloPlugin.maximoPorPlugin; i++)
                  '<modulo id="m$i" etiqueta="e$i"><titulo>$id $i</titulo></modulo>',
              ].join(),
              archivos: const {},
            ),
        ],
      );
      expect(p.takeException(), isNull);
      // La ayuda y las opciones siguen a mano.
      await p.tap(find.byTooltip('Opciones'));
      await p.pumpAndSettle();
      expect(find.byKey(const Key('opciones-plugins')), findsOneWidget);
      // El último módulo se alcanza desplazando la barra.
      final ultimo = find.byKey(const ValueKey('modulo-plugin:dos/m7'));
      await p.ensureVisible(ultimo);
      await p.pumpAndSettle();
      await p.tap(ultimo);
      await p.pumpAndSettle();
      expect(enPanel(find.text('dos 7')), findsOneWidget);
      expect(p.takeException(), isNull);
    });

    testWidgets('Crear plugin puede incluir un módulo', (p) async {
      final c = await abrir(p);
      c.crearNota(titulo: 'Base', contenido: '# {{titulo}}\n\n#receta');
      await p.pumpAndSettle();
      await p.tap(find.byTooltip('Opciones'));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('opciones-plugins')));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('crear-plugin')));
      await p.pumpAndSettle();
      await p.enterText(find.byKey(const Key('plugin-nombre')), 'Recetario');
      await p.enterText(find.byKey(const Key('plugin-autor')), 'Ana');
      await p.tap(find.byKey(const Key('plugin-lista-Módulo')));
      await p.pumpAndSettle();
      await p.enterText(
        find.byKey(const Key('plugin-modulo-titulo')),
        'Recetas de Íñigo',
      );
      await p.pumpAndSettle();
      // Con título y sin nada que reunir, el módulo no sirve.
      await p.tap(find.byKey(const Key('crear-plugin-aceptar')));
      await p.pumpAndSettle();
      expect(
        find.text('Un módulo necesita una etiqueta o una carpeta.'),
        findsOneWidget,
      );
      await p.enterText(
        find.byKey(const Key('plugin-modulo-etiqueta')),
        '#receta',
      );
      await p.enterText(
        find.byKey(const Key('plugin-modulo-carpeta')),
        ' Cocina / Recetas ',
      );
      final icono = find.byKey(const ValueKey('plugin-modulo-icono-cocina'));
      await p.ensureVisible(icono);
      await p.pumpAndSettle();
      await p.tap(icono);
      await p.pumpAndSettle();
      await p.ensureVisible(find.byKey(const Key('plugin-modulo-plantilla')));
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('plugin-modulo-plantilla')));
      await p.pumpAndSettle();
      await p.tap(find.text('Base').last);
      await p.pumpAndSettle();
      await p.tap(find.byKey(const Key('crear-plugin-aceptar')));
      await p.pumpAndSettle();

      final creado = PaquetePlugin.leer(selector.archivos.single.bytes);
      final modulo = creado.manifiesto.modulos.single;
      expect(modulo.id, 'recetas-de-inigo');
      expect(modulo.titulo, 'Recetas de Íñigo');
      expect(modulo.etiqueta, 'receta');
      expect(modulo.carpeta, 'Cocina/Recetas');
      expect(modulo.icono, 'cocina');
      expect(creado.manifiesto.aportes, isEmpty);
      expect(creado.archivos, {modulo.plantilla: '# {{titulo}}\n\n#receta'});
      expect(p.takeException(), isNull);
    });
  });
}
