// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/cambios_por_revisar.dart';
import 'package:notekat/aplicacion/conflictos_sincronizacion.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion_notekat.dart';
import 'package:notekat/datos/bovedas_en_disco.dart';
import 'package:notekat/dominio/adjunto.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

import 'soporte/repositorio_memoria.dart';

Nota _nota(String id, String titulo, {String contenido = ''}) => Nota(
  id: id,
  titulo: titulo,
  contenido: contenido,
  creadaEl: DateTime(2026, 1, 1),
  modificadaEl: DateTime(2026, 1, 1),
);

/// Una bóveda en archivos de mentira: entrega los cambios «de fuera» que se
/// le dejan preparados y dice qué adjuntos faltan al abrirla.
class _Disco extends RepositorioMemoria implements BovedaEnDisco {
  CambiosExternos siguientes = const CambiosExternos();
  List<AdjuntoAusente> ausentes = const [];
  List<String> sinLeer = const [];
  final avisos = StreamController<void>.broadcast();

  @override
  Stream<void> get avisosDisco => avisos.stream;

  @override
  bool get hayCambiosSinLeer => false;

  @override
  Future<CambiosExternos> leerCambiosExternos({bool completo = false}) async {
    final cambios = siguientes;
    siguientes = const CambiosExternos();
    return cambios;
  }

  @override
  Future<Boveda?> cargar() async {
    final boveda = guardada;
    if (boveda == null) return null;
    return Boveda.desdeJson(
      jsonDecode(jsonEncode(boveda.aJson())) as Map<String, dynamic>,
      adjuntosAusentes: ausentes,
      // Como el repositorio de verdad, que también los cuenta como no leídos.
      archivosIgnorados: [
        for (final adjunto in ausentes) 'attachments/${adjunto.id}',
        ...sinLeer,
      ],
    );
  }
}

const _huella =
    'abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());
  setUp(() => GestorIdiomas.instancia.actual = 'es');
  tearDown(() => GestorIdiomas.instancia.actual = 'es');

  Future<(ControladorBoveda, _Disco)> abrir(
    List<Nota> notas, {
    List<AdjuntoAusente> ausentes = const [],
    List<String> sinLeer = const [],
  }) async {
    final disco = _Disco()
      ..guardada = Boveda(notas: notas)
      ..ausentes = ausentes
      ..sinLeer = sinLeer;
    final c = ControladorBoveda(disco);
    await c.inicializar();
    return (c, disco);
  }

  /// Otra aplicación escribe «Plan» mientras aquí hay cambios sin guardar.
  Future<void> llegaDeFuera(
    ControladorBoveda c,
    _Disco disco, {
    String texto = 'FUERA',
    Set<String> borradas = const {},
  }) async {
    disco.siguientes = CambiosExternos(
      modificadas: [_nota('a1', 'Plan', contenido: texto)],
      enConflicto: const {'a1'},
      desaparecidas: borradas,
    );
    await c.traerCambiosExternos();
  }

  test('La copia de un cambio externo se reconoce en los cinco idiomas, '
      'también con el título numerado', () {
    final original = _nota('a1', 'Plan');
    for (final codigo in GestorIdiomas.disponibles.keys) {
      GestorIdiomas.instancia.actual = codigo;
      final titulo = t('{titulo} (cambio externo)', {'titulo': 'Plan'});
      for (final rotulo in [titulo, '$titulo (2)']) {
        final copia = _nota(idCopiaExterna('a1', _huella), rotulo);
        final pareja = parejasEnConflicto([original, copia]).single;
        expect(pareja.externa, isTrue, reason: '$codigo: $rotulo');
        expect(pareja.original.id, 'a1');
        expect(tituloSinConflicto(copia), 'Plan', reason: '$codigo: $rotulo');
      }
    }
    // Sin la marca, o con la nota original en la papelera, ya no hay pareja.
    final copia = _nota(idCopiaExterna('a1', _huella), 'Plan de otro día');
    expect(parejasEnConflicto([original, copia]), isEmpty);
    expect(
      parejasEnConflicto([
        original.copiar(eliminada: true),
        _nota(idCopiaExterna('a1', _huella), 'Plan (cambio externo)'),
      ]),
      isEmpty,
    );
    // Las de sincronizar siguen siendo de sincronizar.
    final remota = _nota('a1-abcdef012345', 'Plan (conflicto abcdef)');
    expect(parejasEnConflicto([original, remota]).single.externa, isFalse);
  });

  test('El mismo texto de fuera no deja dos copias, ni vuelve a aparecer '
      'después de revisarlo', () async {
    final (c, disco) = await abrir([_nota('a1', 'Plan', contenido: 'BASE')]);
    c.actualizarContenido('a1', 'AQUI');

    await llegaDeFuera(c, disco);
    await llegaDeFuera(c, disco);

    final pareja = conflictosPendientes(c, externas: true).single;
    expect(pareja.original.contenido, 'AQUI');
    expect(pareja.copia.contenido, 'FUERA');
    expect(pareja.copia.titulo, 'Plan (cambio externo)');
    expect(conflictosPendientes(c), isEmpty);
    expect(c.notasActivas, hasLength(2));

    // Se queda la de aquí: la copia va a la papelera y no se repite.
    resolverConflicto(c, pareja, ResolucionConflicto.local);
    expect(conflictosPendientes(c, externas: true), isEmpty);
    await llegaDeFuera(c, disco);
    expect(c.notasActivas.single.contenido, 'AQUI');
    expect(c.avisosDisco.value?.copias, ['Plan']);

    // Otro texto de fuera sí es otra copia.
    await llegaDeFuera(c, disco, texto: 'FUERA, OTRA VEZ');
    expect(
      conflictosPendientes(c, externas: true).single.copia.contenido,
      'FUERA, OTRA VEZ',
    );
  });

  test('Conservar las dos quita la marca de la copia externa', () async {
    final (c, disco) = await abrir([_nota('a1', 'Plan', contenido: 'BASE')]);
    c.actualizarContenido('a1', 'AQUI');
    await llegaDeFuera(c, disco);

    final pareja = conflictosPendientes(c, externas: true).single;
    resolverConflicto(c, pareja, ResolucionConflicto.ambas);

    expect(conflictosPendientes(c, externas: true), isEmpty);
    expect(c.notasActivas.map((nota) => nota.titulo).toSet(), {
      'Plan',
      'Plan (2)',
    });
  });

  test('Lo pendiente se cuenta una vez y separa este dispositivo de la '
      'copia remota', () async {
    const ausente = AdjuntoAusente(id: 'f1', nombre: 'foto.png', tamano: 10);
    final (c, disco) = await abrir(
      [
        _nota('a1', 'Plan', contenido: 'BASE'),
        _nota('b2', 'Borrada fuera'),
        _nota('c3', 'Compartida', contenido: 'Local'),
        _nota(
          'c3-abcdef012345',
          'Compartida (conflicto abcdef)',
          contenido: 'Remota',
        ),
      ],
      ausentes: const [ausente],
      sinLeer: const ['notes/Principal/rota.md'],
    );
    expect(CambiosPorRevisar.de(c).total, 3);
    c.actualizarContenido('a1', 'AQUI');

    await llegaDeFuera(c, disco, borradas: {'b2'});

    final cambios = CambiosPorRevisar.de(c);
    expect(cambios.copiasExternas.single.original.id, 'a1');
    expect(cambios.borradasFuera.single.id, 'b2');
    expect(cambios.adjuntosAusentes.single.nombre, 'foto.png');
    // El adjunto que falta no sale además entre los archivos sin leer.
    expect(cambios.archivosSinLeer, ['notes/Principal/rota.md']);
    expect(cambios.conflictos.single.original.id, 'c3');
    expect(cambios.locales, 4);
    expect(cambios.remotos, 1);
    expect(cambios.total, 5);

    // Recuperar la nota o darlo por visto lo retira de la lista.
    c.darPorVistasBorradasFuera();
    expect(CambiosPorRevisar.de(c).borradasFuera, isEmpty);
    expect(c.notaPorId('b2')!.eliminada, isTrue);
  });

  testWidgets('Con una copia, un borrado y un adjunto ausente, la cabecera '
      'los cuenta y el diálogo enseña los tres con su acción', (
    probador,
  ) async {
    probador.view.devicePixelRatio = 1;
    probador.view.physicalSize = const Size(1280, 800);
    addTearDown(probador.view.reset);
    final semantica = probador.ensureSemantics();
    const ausente = AdjuntoAusente(id: 'f1', nombre: 'foto.png', tamano: 10);
    final (c, disco) = await abrir(
      [_nota('a1', 'Plan', contenido: 'BASE'), _nota('b2', 'Borrada fuera')],
      ausentes: const [ausente],
    );
    addTearDown(c.dispose);
    await probador.pumpWidget(AplicacionNotekat(controller: c));
    await probador.pumpAndSettle();
    final acceso = find.byKey(const Key('cambios-por-revisar'));
    // Al abrir ya consta el adjunto que falta.
    expect(find.bySemanticsLabel('Cambios por revisar: 1'), findsOneWidget);

    c.actualizarContenido('a1', 'AQUI');
    await llegaDeFuera(c, disco, borradas: {'b2'});
    await probador.pumpAndSettle();

    // El aviso temporal dice los dos motivos, no solo el primero.
    final aviso = find.byType(SnackBar);
    expect(
      find.descendant(
        of: aviso,
        matching: find.textContaining('ha cambiado aquí y en otra aplicación'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: aviso,
        matching: find.textContaining('se ha borrado fuera de Notekat'),
      ),
      findsOneWidget,
    );
    // Y cuando desaparece, el acceso de la cabecera sigue ahí.
    await probador.pump(const Duration(seconds: 8));
    await probador.pumpAndSettle();
    expect(aviso, findsNothing);
    expect(acceso, findsOneWidget);
    expect(
      find.descendant(of: acceso, matching: find.text('Cambios por revisar')),
      findsOneWidget,
    );
    expect(find.descendant(of: acceso, matching: find.text('3')), findsOne);
    expect(find.bySemanticsLabel('Cambios por revisar: 3'), findsOneWidget);
    // Ocupa el alto de la cabecera, como sus demás botones.
    expect(probador.getSize(acceso).height, greaterThanOrEqualTo(36));

    // Se llega con el teclado y se abre con Intro.
    Focus.of(
      probador.element(
        find.descendant(of: acceso, matching: find.byIcon(Icons.rule)),
      ),
    ).requestFocus();
    await probador.pump();
    await probador.sendKeyEvent(LogicalKeyboardKey.enter);
    await probador.pumpAndSettle();
    final dialogo = find.byKey(const Key('dialogo-cambios-por-revisar'));
    expect(dialogo, findsOneWidget);
    Finder en(Key motivo, String accion) => find.descendant(
      of: find.byKey(motivo),
      matching: find.ancestor(
        of: find.text(accion),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
    );
    expect(find.text('En este dispositivo'), findsOneWidget);
    expect(find.text('Copia remota'), findsNothing);
    expect(en(const Key('revisar-copias'), 'Comparar'), findsOneWidget);
    expect(en(const Key('revisar-borradas'), 'Ver papelera'), findsOneWidget);
    expect(en(const Key('revisar-adjuntos'), 'Reintentar'), findsOneWidget);
    expect(find.textContaining('«foto.png»'), findsOneWidget);
    expect(find.textContaining('«Borrada fuera»'), findsOneWidget);

    // Con el tabulador se alcanza «Comparar», que abre el comparador.
    final comparar = en(const Key('revisar-copias'), 'Comparar');
    bool enfocado() =>
        Focus.of(probador.element(find.text('Comparar'))).hasPrimaryFocus;
    for (var i = 0; i < 12 && !enfocado(); i++) {
      await probador.sendKeyEvent(LogicalKeyboardKey.tab);
      await probador.pump();
    }
    expect(enfocado(), isTrue);
    expect(comparar, findsOneWidget);
    await probador.sendKeyEvent(LogicalKeyboardKey.enter);
    await probador.pumpAndSettle();
    expect(find.text('Resolver conflicto'), findsOneWidget);
    expect(find.text('Conservar la externa'), findsOneWidget);
    expect(
      find.text('La versión que llegó del otro dispositivo.'),
      findsNothing,
    );
    await probador.tap(find.byKey(const Key('conflicto-local')));
    await probador.pumpAndSettle();
    // Resuelta, deja de estar en la lista; lo demás sigue.
    expect(find.byKey(const Key('revisar-copias')), findsNothing);
    expect(find.byKey(const Key('revisar-borradas')), findsOneWidget);

    // «Reintentar» vuelve a leer: el adjunto ya está en su sitio.
    disco.ausentes = const [];
    await probador.tap(en(const Key('revisar-adjuntos'), 'Reintentar'));
    await probador.pumpAndSettle();
    expect(find.byKey(const Key('revisar-adjuntos')), findsNothing);
    expect(c.adjuntosAusentes, isEmpty);

    // «Ver papelera» cierra y lleva a ella; el borrado sigue contado.
    await probador.tap(en(const Key('revisar-borradas'), 'Ver papelera'));
    await probador.pumpAndSettle();
    expect(dialogo, findsNothing);
    expect(c.filtro, FiltroNotas.papelera);
    expect(find.bySemanticsLabel('Cambios por revisar: 1'), findsOneWidget);

    // Dado por visto, el acceso desaparece.
    await probador.tap(acceso);
    await probador.pumpAndSettle();
    await probador.tap(find.byKey(const Key('revisar-borradas-entendido')));
    await probador.pumpAndSettle();
    expect(find.text('No queda nada por revisar.'), findsOneWidget);
    await probador.tap(find.text('Cerrar'));
    await probador.pumpAndSettle();
    expect(acceso, findsNothing);
    semantica.dispose();
  });

  testWidgets('En un teléfono el acceso se queda en icono y número, con su '
      'nombre para el lector de pantalla', (probador) async {
    probador.view.devicePixelRatio = 1;
    probador.view.physicalSize = const Size(360, 640);
    addTearDown(probador.view.reset);
    final semantica = probador.ensureSemantics();
    final (c, _) = await abrir(
      [_nota('a1', 'Plan')],
      ausentes: const [
        AdjuntoAusente(id: 'f1', nombre: 'foto.png', tamano: 10),
        AdjuntoAusente(id: 'f2', nombre: 'plano.pdf', tamano: 20),
      ],
    );
    addTearDown(c.dispose);
    await probador.pumpWidget(AplicacionNotekat(controller: c));
    await probador.pumpAndSettle();

    final acceso = find.byKey(const Key('cambios-por-revisar'));
    expect(find.descendant(of: acceso, matching: find.text('2')), findsOne);
    expect(
      find.descendant(of: acceso, matching: find.text('Cambios por revisar')),
      findsNothing,
    );
    expect(find.bySemanticsLabel('Cambios por revisar: 2'), findsOneWidget);
    expect(probador.getSize(acceso).width, greaterThanOrEqualTo(48));
    // La cabecera del teléfono mide 44: el botón la ocupa entera.
    expect(probador.getSize(acceso).height, greaterThanOrEqualTo(44));
    expect(probador.takeException(), isNull);

    await probador.tap(acceso);
    await probador.pumpAndSettle();
    expect(find.text('Faltan los archivos de 2 adjuntos.'), findsOneWidget);
    expect(find.textContaining('plano.pdf'), findsOneWidget);
    expect(probador.takeException(), isNull);
    semantica.dispose();
  });
}
