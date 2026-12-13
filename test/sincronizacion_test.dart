import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/conflictos_sincronizacion.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/sincronizacion/servicio_sincronizacion.dart';
import 'package:notekat/sincronizacion/transporte.dart';
import 'package:notekat/sincronizacion/transporte_carpeta_nativo.dart';

import 'soporte/repositorio_memoria.dart';

Nota nota(String contenido) => Nota(
  id: 'compartida',
  titulo: 'Compartida',
  contenido: contenido,
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026),
);

Nota _suelta(
  String id,
  String titulo,
  String contenido, {
  int dia = 1,
  String espacio = '',
}) => Nota(
  id: id,
  titulo: titulo,
  contenido: contenido,
  creadaEl: DateTime(2026, 1, dia),
  modificadaEl: DateTime(2026, 1, dia),
  espacio: espacio,
);

/// Enlace, sección con alias, nota incrustada y código literal.
const _enlacesAPlan =
    'Ver [[Plan]], [[Plan#Hoy|lo de hoy]], ![[Plan]] y `[[Plan]]`.';

/// Cada dispositivo tiene su «Plan» y una lista que lo enlaza. El de B es
/// posterior.
List<Nota> _notasDeA() => [
  _suelta('plan-a', 'Plan', '## Hoy\n\nEl plan de A'),
  _suelta('lista-a', 'Lista de A', _enlacesAPlan),
];
List<Nota> _notasDeB() => [
  _suelta('plan-b', 'Plan', '## Hoy\n\nEl plan de B', dia: 2),
  _suelta('lista-b', 'Lista de B', _enlacesAPlan, dia: 2),
];

/// A qué notas llevan los enlaces de [id] en este dispositivo.
Set<String?> _destinos(ControladorBoveda controlador, String id) {
  final origen = controlador.notaPorId(id)!;
  return {
    for (final enlace in origen.enlaces)
      controlador.resolverEnlace(enlace, origen: origen)?.nota.id,
  };
}

/// Lo que se compara entre dispositivos: título y texto de cada nota.
Map<String, String> _estado(ControladorBoveda controlador) => {
  for (final nota in controlador.todasLasNotas)
    nota.id: '${nota.titulo}\n${nota.contenido}',
};

/// Dos dispositivos, con un reloj cada uno, sobre una carpeta temporal.
Future<
  ({
    ControladorBoveda a,
    ControladorBoveda b,
    Future<int> Function(ControladorBoveda) sincronizar,
  })
>
_dosDispositivos(List<Nota> deA, List<Nota> deB) async {
  final carpeta = await Directory.systemTemp.createTemp('notekat-homonimos-');
  final a = ControladorBoveda(
    RepositorioMemoria()..guardada = Boveda(notas: deA),
    reloj: () => DateTime(2026, 2, 1),
  );
  final b = ControladorBoveda(
    RepositorioMemoria()..guardada = Boveda(notas: deB),
    reloj: () => DateTime(2026, 2, 2),
  );
  await a.inicializar();
  await b.inicializar();
  addTearDown(() async {
    await a.guardarPendientes();
    await b.guardarPendientes();
    a.dispose();
    b.dispose();
    await carpeta.delete(recursive: true);
  });
  final servicio = ServicioSincronizacion();
  return (
    a: a,
    b: b,
    sincronizar: (ControladorBoveda controlador) => servicio.sincronizar(
      controlador,
      TransporteCarpeta(carpeta.path),
      'homonimos',
    ),
  );
}

void main() {
  group('Notas con el mismo título en dos dispositivos', () {
    for (final empiezaA in [true, false]) {
      final orden = empiezaA ? 'A, B, A, B' : 'B, A, B, A';
      test(
        'Cada enlace sigue llevando a la nota de su dispositivo ($orden)',
        () async {
          final (:a, :b, :sincronizar) = await _dosDispositivos(
            _notasDeA(),
            _notasDeB(),
          );
          final turnos = empiezaA ? [a, b, a, b] : [b, a, b, a];
          var conflictos = 0;
          for (final turno in turnos) {
            conflictos += await sincronizar(turno);
          }
          // Nada que revisar: cada enlace tiene un único destino posible.
          expect(conflictos, 0);
          for (final dispositivo in [a, b]) {
            expect(dispositivo.todasLasNotas, hasLength(4));
            expect(_destinos(dispositivo, 'lista-a'), {'plan-a'});
            expect(_destinos(dispositivo, 'lista-b'), {'plan-b'});
            // Conserva el título la más antigua, sincronice quien sincronice.
            expect(dispositivo.notaPorId('plan-a')!.titulo, 'Plan');
            expect(dispositivo.notaPorId('plan-b')!.titulo, 'Plan (2)');
            expect(dispositivo.notaPorId('lista-a')!.contenido, _enlacesAPlan);
            // Alias, sección e incrustación siguen; el código no se toca.
            expect(
              dispositivo.notaPorId('lista-b')!.contenido,
              'Ver [[Plan (2)]], [[Plan (2)#Hoy|lo de hoy]], ![[Plan (2)]] '
              'y `[[Plan]]`.',
            );
          }
          expect(_estado(a), _estado(b));
          // Repetir no cambia los sufijos ni duplica notas.
          final antes = _estado(a);
          for (final turno in [...turnos, ...turnos.reversed]) {
            expect(await sincronizar(turno), 0);
          }
          expect(_estado(a), antes);
          expect(_estado(b), antes);
        },
      );
    }

    /// Los dos comparten «Índice», que enlaza una «Plan» que aún no existe, y
    /// cada uno crea la suya sin sincronizar. La de A es anterior.
    Future<
      ({
        ControladorBoveda a,
        ControladorBoveda b,
        Future<int> Function(ControladorBoveda) sincronizar,
        String planA,
        String planB,
      })
    >
    dosPlanesParaUnEnlace() async {
      final (:a, :b, :sincronizar) = await _dosDispositivos([
        _suelta('indice', 'Índice', 'Pendiente: [[Plan]]'),
      ], []);
      await sincronizar(a);
      await sincronizar(b);
      return (
        a: a,
        b: b,
        sincronizar: sincronizar,
        planA: a.crearNota(titulo: 'Plan', contenido: 'El plan de A').id,
        planB: b.crearNota(titulo: 'Plan', contenido: 'El plan de B').id,
      );
    }

    for (final empiezaA in [true, false]) {
      final orden = empiezaA ? 'A, B, A, B' : 'B, A, B, A';
      test(
        'Un enlace con dos destinos posibles queda para revisar ($orden)',
        () async {
          final (:a, :b, :sincronizar, :planA, :planB) =
              await dosPlanesParaUnEnlace();
          final turnos = empiezaA ? [a, b, a, b] : [b, a, b, a];
          var conflictos = 0;
          for (final turno in turnos) {
            conflictos += await sincronizar(turno);
          }
          // Lo comunica una vez, el dispositivo que lo encuentra.
          expect(conflictos, 1);
          for (final dispositivo in [a, b]) {
            expect(dispositivo.notaPorId(planA)!.titulo, 'Plan');
            expect(dispositivo.notaPorId(planB)!.titulo, 'Plan (2)');
            // El texto no se toca: el enlace queda en la más antigua…
            expect(
              dispositivo.notaPorId('indice')!.contenido,
              'Pendiente: [[Plan]]',
            );
            expect(_destinos(dispositivo, 'indice'), {planA});
            // …y la otra lectura, en una copia que se revisa como un conflicto.
            final pareja = conflictosPendientes(dispositivo).single;
            expect(pareja.original.id, 'indice');
            expect(pareja.copia.contenido, 'Pendiente: [[Plan (2)]]');
            expect(_destinos(dispositivo, pareja.copia.id), {planB});
          }
          expect(_estado(a), _estado(b));
          final antes = _estado(a);
          for (final turno in [...turnos, ...turnos.reversed]) {
            expect(await sincronizar(turno), 0);
          }
          expect(_estado(a), antes);
          expect(_estado(b), antes);
        },
      );
    }

    test(
      'Lo ya revisado en un dispositivo no se vuelve a preguntar en el otro',
      () async {
        final (:a, :b, :sincronizar, :planA, :planB) =
            await dosPlanesParaUnEnlace();
        await sincronizar(b);
        expect(await sincronizar(a), 1);
        // A se queda con su lectura y vacía la papelera antes de que B vuelva.
        final pareja = conflictosPendientes(a).single;
        resolverConflicto(a, pareja, ResolucionConflicto.local);
        a.eliminarDefinitivamente([pareja.copia.id]);
        expect(await sincronizar(a), 0);
        expect(await sincronizar(b), 0);
        expect(await sincronizar(a), 0);
        for (final dispositivo in [a, b]) {
          expect(dispositivo.todasLasNotas, hasLength(3));
          expect(conflictosPendientes(dispositivo), isEmpty);
          expect(_destinos(dispositivo, 'indice'), {planA});
          expect(dispositivo.notaPorId(planB)!.titulo, 'Plan (2)');
        }
        expect(_estado(a), _estado(b));
      },
    );

    for (final empiezaA in [true, false]) {
      final orden = empiezaA ? 'A, B, A, B' : 'B, A, B, A';
      for (final conTitulos in [true, false]) {
        final caso = conTitulos ? '' : ', recién actualizado';
        test('La nota que pasa a llamarse como otra nueva del otro dispositivo '
            'no se lleva sus enlaces ($orden$caso)', () async {
          final (:a, :b, :sincronizar) = await _dosDispositivos([
            _suelta('borrador', 'Borrador', 'Ya compartida'),
          ], []);
          await sincronizar(a);
          await sincronizar(b);
          if (!conTitulos) {
            // Una versión anterior no guardaba los títulos de la copia.
            final clave =
                'titulos_${ServicioSincronizacion.claveBase('homonimos')}';
            a.configurar(clave, null);
            b.configurar(clave, null);
          }
          expect(a.renombrarNota('borrador', 'Plan'), isNull);
          final planB = b.crearNota(titulo: 'Plan', contenido: 'El de B').id;
          final listaB = b.crearNota(titulo: 'Lista', contenido: '[[Plan]]').id;
          var conflictos = 0;
          for (final turno in empiezaA ? [a, b, a, b] : [b, a, b, a]) {
            conflictos += await sincronizar(turno);
          }
          expect(conflictos, 0);
          for (final dispositivo in [a, b]) {
            expect(dispositivo.notaPorId('borrador')!.titulo, 'Plan');
            expect(dispositivo.notaPorId(planB)!.titulo, 'Plan (2)');
            expect(dispositivo.notaPorId(listaB)!.contenido, '[[Plan (2)]]');
            expect(_destinos(dispositivo, listaB), {planB});
          }
          expect(_estado(a), _estado(b));
        });
      }
    }

    test('El enlace escrito en un dispositivo sigue a la nota que el otro ha '
        'renombrado', () async {
      final (:a, :b, :sincronizar) = await _dosDispositivos([
        _suelta('plan', 'Plan', '## Hoy\n\nEl plan'),
      ], []);
      await sincronizar(a);
      await sincronizar(b);
      expect(a.renombrarNota('plan', 'Agenda'), isNull);
      final lista = b
          .crearNota(titulo: 'Lista', contenido: 'Ver [[Plan#Hoy|hoy]]')
          .id;
      var conflictos = 0;
      for (final turno in [b, a, b]) {
        conflictos += await sincronizar(turno);
      }
      expect(conflictos, 0);
      for (final dispositivo in [a, b]) {
        expect(dispositivo.notaPorId('plan')!.titulo, 'Agenda');
        expect(
          dispositivo.notaPorId(lista)!.contenido,
          'Ver [[Agenda#Hoy|hoy]]',
        );
        expect(_destinos(dispositivo, lista), {'plan'});
      }
    });

    /// Título y texto de cada nota de una mezcla.
    Map<String, String> mezcladas(ResultadoMezcla mezcla) => {
      for (final nota in mezcla.notas)
        nota.id: '${nota.titulo}\n${nota.contenido}',
    };

    test('La mezcla da lo mismo la haga quien la haga', () {
      final aqui = mezclarNotas(_notasDeA(), _notasDeB(), const {});
      final alli = mezclarNotas(_notasDeB(), _notasDeA(), const {});
      expect(aqui.conflictos, 0);
      expect(alli.conflictos, 0);
      expect(mezcladas(aqui), mezcladas(alli));
      expect(mezcladas(aqui)['plan-b'], startsWith('Plan (2)\n'));
      // Lo mezclado ya no cambia al mezclarlo otra vez.
      final base = {for (final nota in aqui.notas) nota.id: huellaNota(nota)};
      final otraVez = mezclarNotas(aqui.notas, alli.notas, base);
      expect(otraVez.conflictos, 0);
      expect(mezcladas(otraVez), mezcladas(aqui));
    });

    test('El sufijo es el primero libre y la nota se enlaza a sí misma', () {
      final mezcla = mezclarNotas(
        [
          _suelta('plan-a', 'Plan', 'A'),
          _suelta('otra', 'Plan (2)', 'Ya se llamaba así'),
          _suelta('lista-a', 'Lista', '[[Plan (2)]] y [[Plan]]'),
        ],
        [_suelta('plan-b', 'plan', 'Volver a [[Plan#Hoy]]', dia: 2)],
        const {},
      );
      expect(mezcladas(mezcla), {
        'plan-a': 'Plan\nA',
        'otra': 'Plan (2)\nYa se llamaba así',
        'lista-a': 'Lista\n[[Plan (2)]] y [[Plan]]',
        'plan-b': 'plan (3)\nVolver a [[plan (3)#Hoy]]',
      });
    });

    test('Una nota con el mismo título en otro espacio no cuenta', () {
      final mezcla = mezclarNotas(
        [
          _suelta('plan-a', 'Plan', 'A'),
          _suelta('lista-a', 'Lista', '[[Plan]]'),
        ],
        [
          _suelta('plan-b', 'Plan', 'B', dia: 2, espacio: 'trabajo'),
          _suelta('lista-b', 'Lista', '[[Plan]]', dia: 2, espacio: 'trabajo'),
        ],
        const {},
      );
      expect(mezcla.conflictos, 0);
      expect(mezcladas(mezcla), {
        'plan-a': 'Plan\nA',
        'lista-a': 'Lista\n[[Plan]]',
        'plan-b': 'Plan\nB',
        'lista-b': 'Lista\n[[Plan]]',
      });
    });

    test('Un título con «#» no se confunde con una sección', () {
      final mezcla = mezclarNotas(
        [_suelta('plan-a', 'Plan', 'A')],
        [
          _suelta('plan-b', 'Plan', 'B', dia: 2),
          _suelta('hoy', 'Plan#Hoy', 'Una nota, no una sección', dia: 2),
          _suelta(
            'lista-b',
            'Lista',
            '[[Plan]], [[Plan#Hoy|hoy]], [[Plan#Mañana]] y [[C#]]',
            dia: 2,
          ),
        ],
        const {},
      );
      expect(
        mezcladas(mezcla)['lista-b'],
        'Lista\n[[Plan (2)]], [[Plan#Hoy|hoy]], [[Plan (2)#Mañana]] y [[C#]]',
      );
    });

    test('El título que cambia en otro dispositivo no rompe el enlace que se '
        'acaba de escribir en este', () {
      final plan = _suelta('plan', 'Plan', 'El plan');
      final lista = _suelta('lista', 'Lista', 'Sin enlaces');
      final base = {plan.id: huellaNota(plan), lista.id: huellaNota(lista)};
      final mezcla = mezclarNotas(
        [plan, lista.copiar(contenido: 'Ver [[Plan#Hoy|hoy]]')],
        [plan.copiar(titulo: 'Agenda'), lista],
        base,
      );
      expect(mezcla.conflictos, 0);
      expect(mezcladas(mezcla), {
        'plan': 'Agenda\nEl plan',
        'lista': 'Lista\nVer [[Agenda#Hoy|hoy]]',
      });
    });

    test('El enlace a una nota que el otro dispositivo ha eliminado o llevado '
        'a otro espacio sigue al título', () {
      final vieja = _suelta('vieja', 'Plan', 'La de antes');
      final lista = _suelta('lista', 'Lista', '[[Plan]]');
      final base = {vieja.id: huellaNota(vieja), lista.id: huellaNota(lista)};
      for (final ausente in [
        vieja.copiar(eliminada: true),
        vieja.copiar(espacio: 'trabajo'),
      ]) {
        for (final aqui in [lista, lista.copiar(contenido: '[[Plan]] y más')]) {
          final mezcla = mezclarNotas(
            [vieja, aqui],
            [ausente, lista, _suelta('nueva', 'Plan', 'La de ahora', dia: 2)],
            base,
          );
          expect(mezcla.conflictos, 0);
          expect(mezcla.notas, hasLength(3));
          expect(mezcladas(mezcla)['lista'], 'Lista\n${aqui.contenido}');
          expect(mezcladas(mezcla)['nueva'], 'Plan\nLa de ahora');
        }
      }
    });

    test('Una mezcla repetida no vuelve a avisar de lo mismo', () {
      final plan = _suelta('plan', 'Plan', 'El plan');
      final lista = _suelta('lista', 'Lista', 'Ver [[Plan]]');
      final primera = mezclarNotas(
        [plan, lista],
        [plan.copiar(titulo: 'Plan|B')],
        {plan.id: huellaNota(plan)},
      );
      expect(primera.conflictos, 1);
      // Como al terminar de enviar: lo de aquí contra lo ya mezclado.
      final segunda = mezclarNotas(
        [plan, lista],
        primera.notas,
        {plan.id: huellaNota(plan), lista.id: huellaNota(lista)},
      );
      expect(segunda.conflictos, 0);
      expect(mezcladas(segunda), mezcladas(primera));
    });

    test('Si el título nuevo no cabe en un enlace, el texto no se toca y se '
        'avisa', () {
      final plan = _suelta('plan', 'Plan', 'El plan');
      final mezcla = mezclarNotas(
        [plan, _suelta('lista', 'Lista', 'Ver [[Plan]]')],
        [plan.copiar(titulo: 'Plan|B')],
        {plan.id: huellaNota(plan)},
      );
      expect(mezcla.conflictos, 1);
      expect(mezcladas(mezcla), {
        'plan': 'Plan|B\nEl plan',
        'lista': 'Lista\nVer [[Plan]]',
      });
    });
  });

  test(
    'El renombrado y borrado de carpetas se propagan sin perder notas',
    () async {
      final carpeta = await Directory.systemTemp.createTemp(
        'notekat-carpetas-',
      );
      final a = ControladorBoveda(
        RepositorioMemoria()
          ..guardada = Boveda(
            notas: [nota('Conservar').copiar(carpeta: 'Origen')],
            carpetas: ['Origen', 'Vacía'],
          ),
      );
      final b = ControladorBoveda(
        RepositorioMemoria()..guardada = const Boveda(notas: []),
      );
      await a.inicializar();
      await b.inicializar();
      addTearDown(() async {
        await a.guardarPendientes();
        await b.guardarPendientes();
        a.dispose();
        b.dispose();
        await carpeta.delete(recursive: true);
      });
      final servicio = ServicioSincronizacion();
      Future<int> sincronizar(ControladorBoveda controlador) =>
          servicio.sincronizar(
            controlador,
            TransporteCarpeta(carpeta.path),
            'carpetas',
          );
      await sincronizar(a);
      await sincronizar(b);
      a.renombrarCarpeta('Origen', 'Renombrada');
      a.eliminarCarpeta('Vacía');
      await sincronizar(a);
      await sincronizar(b);
      expect(b.carpetas, ['Renombrada']);
      expect(b.notas.single.carpeta, 'Renombrada');
      b.eliminarCarpeta('Renombrada');
      await sincronizar(b);
      await sincronizar(a);
      expect(a.carpetas, isEmpty);
      expect(a.notas.single.carpeta, '');
      expect(a.notas.single.contenido, 'Conservar');
    },
  );

  test(
    'La mezcla propaga cambios remotos sin perder ediciones concurrentes',
    () {
      final base = nota('base');
      final remota = nota('remota');
      final local = nota('local');
      final huellas = {base.id: huellaNota(base)};
      expect(
        mezclarNotas([base], [remota], huellas).notas.single.contenido,
        'remota',
      );
      expect(
        mezclarNotas([local], [base], huellas).notas.single.contenido,
        'local',
      );
      final conflicto = mezclarNotas([local], [remota], huellas);
      expect(conflicto.conflictos, 1);
      expect(
        conflicto.notas.map((n) => n.contenido),
        containsAll(['local', 'remota']),
      );
      expect(
        mezclarNotas(conflicto.notas, [remota], huellas).notas,
        hasLength(2),
      );
    },
  );

  test('WebDAV real usa autorización y precondiciones; no sobrescribe un ETag nuevo', () async {
    final servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    String? contenido;
    var version = 0;
    servidor.listen((peticion) async {
      expect(peticion.uri.path, '/boveda/notekat-boveda.json');
      expect(
        peticion.headers.value('authorization'),
        'Basic ${base64Encode(utf8.encode('ana:secreto'))}',
      );
      if (peticion.method == 'GET') {
        peticion.response.statusCode = contenido == null ? 404 : 200;
        if (contenido != null) {
          peticion.response.headers.set('etag', '"$version"');
          peticion.response.write(contenido);
        }
      } else {
        final nueva = await utf8.decoder.bind(peticion).join();
        final coincide = contenido == null
            ? peticion.headers.value('if-none-match') == '*'
            : peticion.headers.value('if-match') == '"$version"';
        if (!coincide) {
          peticion.response.statusCode = 412;
        } else {
          contenido = nueva;
          version++;
          peticion.response.statusCode = 201;
        }
      }
      await peticion.response.close();
    });
    final transporte = TransporteWebDav(
      'http://127.0.0.1:${servidor.port}/boveda',
      'ana',
      'secreto',
    );
    addTearDown(() async {
      transporte.cerrar();
      await servidor.close(force: true);
    });
    expect((await transporte.leer()).contenido, isNull);
    await transporte.escribir('uno', null);
    final remoto = await transporte.leer();
    expect(remoto.contenido, 'uno');
    version++;
    await expectLater(
      transporte.escribir('dos', remoto.version),
      throwsA(isA<DioException>()),
    );
    expect(contenido, 'uno');
  });

  test(
    'Dos bóvedas intercambian notas por carpeta y conservan conflictos',
    () async {
      final carpeta = await Directory.systemTemp.createTemp('notekat-sync-');
      final almacenamientoA = RepositorioMemoria()
        ..guardada = Boveda(notas: [nota('base')]);
      final almacenamientoB = RepositorioMemoria()
        ..guardada = const Boveda(notas: []);
      final a = ControladorBoveda(almacenamientoA);
      final b = ControladorBoveda(almacenamientoB);
      await a.inicializar();
      await b.inicializar();
      final servicio = ServicioSincronizacion();
      Future<int> sincronizar(ControladorBoveda c) =>
          servicio.sincronizar(c, TransporteCarpeta(carpeta.path), 'prueba');
      addTearDown(() async {
        await a.guardarPendientes();
        await b.guardarPendientes();
        a.dispose();
        b.dispose();
        await carpeta.delete(recursive: true);
      });
      await sincronizar(a);
      await sincronizar(b);
      expect(b.notas.single.contenido, 'base');
      a.actualizarContenido('compartida', 'desde A');
      await sincronizar(a);
      await sincronizar(b);
      expect(b.notas.single.contenido, 'desde A');
      a.actualizarContenido('compartida', 'conflicto A');
      b.actualizarContenido('compartida', 'conflicto B');
      await sincronizar(a);
      expect(await sincronizar(b), 1);
      expect(
        b.notas.map((n) => n.contenido),
        containsAll(['conflicto A', 'conflicto B']),
      );
      expect(
        jsonDecode(
          await File('${carpeta.path}/notekat-boveda.json').readAsString(),
        )['preferencias'],
        isEmpty,
      );
    },
  );
}
