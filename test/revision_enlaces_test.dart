import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/destino_enlace.dart';
import 'package:notekat/dominio/espacio.dart';
import 'package:notekat/dominio/mencion_enlace.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/dominio/revision_enlaces.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

import 'soporte/repositorio_memoria.dart';

Nota nota(
  String id,
  String titulo,
  String contenido, {
  String espacio = '',
  String carpeta = '',
  bool eliminada = false,
}) => Nota(
  id: id,
  titulo: titulo,
  contenido: contenido,
  creadaEl: DateTime(2026),
  modificadaEl: DateTime(2026),
  espacio: espacio,
  carpeta: carpeta,
  eliminada: eliminada,
);

/// La nota de [espacio] que lleva [titulo], como la busca el controlador: sin
/// mayúsculas, fuera de la papelera y, si se repite, la primera.
Nota? Function(String) buscarEn(List<Nota> notas, [String espacio = '']) =>
    (titulo) => notas
        .where(
          (n) =>
              !n.eliminada &&
              n.espacio == espacio &&
              n.titulo.toLowerCase() == titulo.trim().toLowerCase(),
        )
        .firstOrNull;

/// La revisión entera de [espacio], tanda a tanda.
List<IncidenciaEnlace> revisar(
  RevisionEnlaces revision,
  List<Nota> notas, {
  String espacio = '',
  int tanda = RevisionEnlaces.tandaHabitual,
}) {
  while (true) {
    final resultado = revision.revisar(
      notas,
      espacio,
      buscar: buscarEn(notas, espacio),
      tanda: tanda,
    );
    if (resultado.completo) return resultado.incidencias;
  }
}

/// Lo que se escribiría con cada sugerencia.
List<String> destinos(
  RevisionEnlaces revision,
  IncidenciaEnlace incidencia,
) => [
  for (final sugerencia in revision.sugerencias(incidencia)) sugerencia.destino,
];

Future<ControladorBoveda> controlador(
  List<Nota> notas, {
  List<Espacio> espacios = const [],
  DateTime Function()? reloj,
}) async {
  final c = ControladorBoveda(
    RepositorioMemoria()
      ..guardada = Boveda(
        notas: notas,
        espacios: espacios,
        idSeleccionada: notas.first.id,
      ),
    reloj: reloj,
  );
  await c.inicializar();
  addTearDown(c.dispose);
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());

  group('Qué enlaces piden revisión', () {
    test('Un enlace a una nota que no existe se señala con su frase y '
        'propone los títulos parecidos', () {
      final notas = [
        nota('o', 'Origen', '- Revisar el [[Plan de viage|plan]] mañana.'),
        nota('p', 'Plan de viaje', 'Texto.'),
        nota('q', 'Planes', 'Texto.'),
        nota('r', 'Recetas', 'Texto.'),
      ];
      final revision = RevisionEnlaces();
      final incidencia = revisar(revision, notas).single;
      expect(incidencia.motivo, MotivoRevision.notaInexistente);
      expect(incidencia.origen.id, 'o');
      expect(incidencia.titulo, 'Plan de viage');
      expect(incidencia.destino, isNull);
      expect(incidencia.enlace.texto, '[[Plan de viage|plan]]');
      expect(incidencia.enlace.inicio, notas.first.contenido.indexOf('[['));
      // La frase de origen, sin el Markdown y con el enlace señalado.
      final frase = MencionEnlace.extraer(
        incidencia.origen.contenido,
        incidencia.enlace.inicio,
      );
      expect(frase.texto, 'Revisar el plan mañana.');
      expect(frase.texto.substring(frase.inicio, frase.fin), 'plan');
      // Solo lo que se parece, y lo más parecido primero.
      expect(destinos(revision, incidencia), ['Plan de viaje']);
    });

    test('Un título igual salvo por las tildes es el más parecido', () {
      final notas = [
        nota('o', 'Origen', 'Ver [[cancion]] y [[Reunion lunes]].'),
        nota('a', 'Canciones', ''),
        nota('b', 'Canción', ''),
        nota('c', 'Reunión del lunes', ''),
        nota('d', 'Reuniones', ''),
      ];
      final revision = RevisionEnlaces();
      final [cancion, reunion] = revisar(revision, notas);
      expect(destinos(revision, cancion), ['Canción', 'Canciones']);
      expect(destinos(revision, reunion), ['Reunión del lunes']);
    });

    test('A igual parecido, antes las vecinas de la nota de origen', () {
      // «Plan A» y «Plan B» se parecen lo mismo a «Plan C»; «Origen» ya
      // enlaza a «Plan B», y «Plan A» va antes por orden alfabético.
      final notas = [
        nota('o', 'Origen', 'Sigue en [[Plan B]] y en [[Plan C]].'),
        nota('a', 'Plan A', ''),
        nota('b', 'Plan B', ''),
        nota('x', 'Otra', 'También va a [[Plan C]].'),
      ];
      final revision = RevisionEnlaces();
      final [deOrigen, deOtra] = revisar(revision, notas);
      expect(deOrigen.origen.id, 'o');
      expect(destinos(revision, deOrigen), ['Plan B', 'Plan A']);
      expect(destinos(revision, deOtra), ['Plan A', 'Plan B']);
    });

    test('Cada sección ausente se señala y propone los encabezados reales de '
        'la nota, sin marcas, y la nota entera', () {
      final notas = [
        nota('o', 'Origen', 'Mira [[Plan#Presupesto]] y [[Plan#resumen]].'),
        nota(
          'p',
          'Plan',
          '# Resumen\n\nTexto.\n\n## **Presupuesto**\n\n'
              'Fechas clave\n------------\n\n```\n# No es título\n```\n',
        ),
      ];
      final revision = RevisionEnlaces();
      // `[[Plan#resumen]]` encuentra «# Resumen»: no pide revisión.
      final incidencia = revisar(revision, notas).single;
      expect(incidencia.motivo, MotivoRevision.seccionAusente);
      expect(incidencia.titulo, 'Plan');
      expect(incidencia.seccion, 'Presupesto');
      expect(incidencia.destino!.id, 'p');
      expect(incidencia.propia, isFalse);
      expect(incidencia.enlace.texto, '[[Plan#Presupesto]]');
      expect(destinos(revision, incidencia), [
        'Plan#Presupuesto',
        'Plan#Resumen',
        'Plan#Fechas clave',
        'Plan',
      ]);
    });

    test('`[[#Sección]]` se revisa en la propia nota', () {
      final notas = [
        nota('o', 'Origen', '# Uno\n\nVe a [[#Dos]] o a [[#uno]].\n\n## Tres'),
      ];
      final revision = RevisionEnlaces();
      final incidencia = revisar(revision, notas).single;
      expect(incidencia.motivo, MotivoRevision.seccionAusente);
      expect(incidencia.propia, isTrue);
      expect(incidencia.destino!.id, 'o');
      expect(incidencia.seccion, 'Dos');
      // En la propia nota no se propone quitar la sección.
      expect(destinos(revision, incidencia), ['#Uno', '#Tres']);
    });

    test('Si la nota que no existe pedía una sección, se conserva donde la '
        'nota propuesta la tiene', () {
      final notas = [
        nota('o', 'Origen', '![[Plan de viage#Hoy]]'),
        nota('a', 'Plan de viaje', '# Hoy\n\nTexto.'),
        nota('b', 'Plan de viajes', '# Mañana\n\nTexto.'),
      ];
      final revision = RevisionEnlaces();
      final incidencia = revisar(revision, notas).single;
      expect(incidencia.motivo, MotivoRevision.notaInexistente);
      expect(incidencia.titulo, 'Plan de viage');
      expect(incidencia.seccion, 'Hoy');
      expect(incidencia.enlace.incrustada, isTrue);
      expect(destinos(revision, incidencia), [
        'Plan de viaje#Hoy',
        'Plan de viajes',
      ]);
    });

    test('Con las notas «Plan» y «Plan#Hoy», `[[Plan#Hoy]]` es ambiguo si '
        '«Plan» tiene esa sección', () {
      List<Nota> notas(String plan) => [
        nota('o', 'Origen', 'Hoy toca [[Plan#Hoy|esto]].'),
        nota('p', 'Plan', plan),
        nota('h', 'Plan#Hoy', 'Otra nota.'),
      ];
      // Sin esa sección solo hay una lectura que valga.
      expect(revisar(RevisionEnlaces(), notas('# Mañana')), isEmpty);

      final revision = RevisionEnlaces();
      final conSeccion = notas('# Hoy\n\nTexto.');
      final incidencia = revisar(revision, conSeccion).single;
      expect(incidencia.motivo, MotivoRevision.lecturaAmbigua);
      expect(incidencia.motivo.ambiguo, isTrue);
      // Gana el título entero, como al abrir el enlace.
      expect(incidencia.destino!.id, 'h');
      expect(incidencia.seccion, isNull);
      expect(incidencia.lecturas.single.nota.id, 'p');
      expect(incidencia.lecturas.single.seccion, 'Hoy');
      // La otra lectura se escribe de forma que sea ella la que gane.
      final sugerida = revision.sugerencias(incidencia).single;
      expect(sugerida.destino, 'Plan #Hoy');
      final llega = DestinoEnlace.resolver(
        sugerida.destino,
        buscarEn(conSeccion),
      )!;
      expect(llega.nota.id, 'p');
      expect(llega.seccion, 'Hoy');
      // Y una vez escrita así deja de ser ambigua.
      final reparada = [
        conSeccion[0].copiar(
          contenido: RevisionEnlaces.sustituir(
            conSeccion[0].contenido,
            incidencia.enlace,
            incidencia.enlace.hacia(sugerida.destino),
          ),
        ),
        ...conSeccion.skip(1),
      ];
      expect(reparada.first.contenido, 'Hoy toca [[Plan #Hoy|esto]].');
      expect(revisar(revision, reparada), isEmpty);
    });

    test('Una nota llamada «#Hoy» hace ambiguo `[[#Hoy]]` donde hay una '
        'sección «Hoy»', () {
      final notas = [
        nota('o', 'Origen', '# Hoy\n\nSube a [[#Hoy]].'),
        nota('h', '#Hoy', 'Otra nota.'),
        nota('x', 'Sin sección', 'Sube a [[#Hoy]].'),
      ];
      final revision = RevisionEnlaces();
      // En «Sin sección» solo puede ser la nota «#Hoy».
      final incidencia = revisar(revision, notas).single;
      expect(incidencia.origen.id, 'o');
      expect(incidencia.motivo, MotivoRevision.lecturaAmbigua);
      expect(incidencia.destino!.id, 'h');
      expect(incidencia.lecturas.single.propia, isTrue);
      expect(destinos(revision, incidencia), ['# Hoy']);
      final llega = DestinoEnlace.resolver(
        '# Hoy',
        buscarEn(notas),
        origen: notas.first,
      )!;
      expect((llega.nota.id, llega.seccion), ('o', 'Hoy'));
    });

    test('Varias notas con el mismo título, también si solo cambian las '
        'mayúsculas, hacen ambiguo el enlace', () {
      final notas = [
        nota('o', 'Origen', 'Ver [[ideas]] y [[Otra]].'),
        nota('a', 'Ideas', 'Primera.', carpeta: 'Trabajo'),
        nota('b', 'IDEAS', 'Segunda.', carpeta: 'Casa'),
        nota('c', 'Otra', ''),
      ];
      final revision = RevisionEnlaces();
      final incidencia = revisar(revision, notas).single;
      expect(incidencia.motivo, MotivoRevision.tituloRepetido);
      expect(incidencia.motivo.ambiguo, isTrue);
      expect(incidencia.titulo, 'Ideas');
      // El enlace abre la primera; las demás van detrás.
      expect(incidencia.destino!.id, 'a');
      expect([for (final una in incidencia.homonimas) una.id], ['a', 'b']);
      // Ningún texto de enlace distingue una de otra: no hay qué proponer.
      expect(revision.sugerencias(incidencia), isEmpty);
    });

    test('Lo que lleva a donde dice no pide revisión', () {
      final notas = [
        nota(
          'o',
          'Origen',
          '[[Plan]], [[plan|otro texto]], [[Plan#Hoy]], [[C#]], '
              '[[C##Tipos]], [[#Aquí]] y [[|solo texto]].\n\n# Aquí\n\n'
              '![[Plan#hoy]]\n',
        ),
        nota('p', 'Plan', '# Hoy\n\nTexto.'),
        nota('c', 'C#', 'Tipos\n=====\n'),
      ];
      expect(revisar(RevisionEnlaces(), notas), isEmpty);
    });

    test('No se revisan los enlaces que están dentro de código', () {
      const contenido =
          '---\ntitle: "[[Yaml]]"\n---\n\n'
          'Texto con `[[En línea]]` y [[Fuera]].\n\n'
          '```\n[[Cercado]]\n```\n\n'
          '~~~dart\n[[Con virgulillas]]\n~~~\n\n'
          'Párrafo.\n\n'
          '    [[Sangrado]]\n'
          '\t[[Con tabulador]]\n\n'
          '- Elemento\n\n'
          '  ```\n  [[Cercado en lista]]\n  ```\n\n'
          '      [[Sangrado en lista]]\n\n'
          '  [[Texto de la lista]]\n\n'
          '> ```\n> [[Cercado en cita]]\n> ```\n>\n'
          '> [[En cita]]\n\n'
          '<!-- [[Oculto]] -->\n\n'
          '| a | b |\n|---|---|\n| [[En tabla\\|texto]] | x |\n';
      final incidencias = revisar(RevisionEnlaces(), [
        nota('o', 'Origen', contenido),
      ]);
      expect(
        [for (final incidencia in incidencias) incidencia.titulo],
        ['Fuera', 'Texto de la lista', 'En cita', 'En tabla'],
      );
      // Cada uno, con su sitio exacto en el texto.
      for (final incidencia in incidencias) {
        expect(
          contenido.substring(incidencia.enlace.inicio, incidencia.enlace.fin),
          incidencia.enlace.texto,
        );
      }
      expect(incidencias.last.enlace.alias, r'\|texto');
    });

    test('No se revisan ni se proponen notas de otro espacio ni de la '
        'papelera', () {
      final notas = [
        nota('o', 'Origen', 'Ver [[Plan de viage]] y [[Trabajo]].'),
        // Las dos se llaman casi igual que lo que se busca.
        nota('fuera', 'Plan de viaje', '[[Roto]]', espacio: 'otro'),
        nota('borrada', 'Plan de viajes', '[[Roto]]', eliminada: true),
        nota('t', 'Trabajo', '[[Roto en otro]]', espacio: 'otro'),
      ];
      final revision = RevisionEnlaces();
      final incidencias = revisar(revision, notas);
      // «Trabajo» solo existe en el otro espacio: aquí no existe.
      expect(
        [for (final incidencia in incidencias) incidencia.titulo],
        ['Plan de viage', 'Trabajo'],
      );
      expect(incidencias.every((i) => i.origen.id == 'o'), isTrue);
      for (final incidencia in incidencias) {
        expect(revision.sugerencias(incidencia), isEmpty);
      }
      // En el otro espacio se ve lo suyo, y tampoco se propone lo de aquí.
      final enOtro = revisar(revision, notas, espacio: 'otro');
      expect(
        [for (final incidencia in enOtro) incidencia.titulo],
        ['Roto', 'Roto en otro'],
      );
      expect(
        [for (final incidencia in enOtro) incidencia.origen.id],
        ['fuera', 't'],
      );
    });

    test('Primero las notas que no existen, después las secciones y al '
        'final lo ambiguo', () {
      final notas = [
        nota('o', 'Origen', '[[Dos]] [[Plan#Nada]] [[Nadie]] [[Plan#Hoy]]'),
        nota('p', 'Plan', '# Hoy'),
        nota('h', 'Plan#Hoy', ''),
        nota('d1', 'Dos', ''),
        nota('d2', 'dos', ''),
        nota('z', 'Zeta', '[[Nadie]]'),
      ];
      final incidencias = revisar(RevisionEnlaces(), notas);
      expect(
        [for (final i in incidencias) (i.motivo, i.origen.id)],
        [
          (MotivoRevision.notaInexistente, 'o'),
          (MotivoRevision.notaInexistente, 'z'),
          (MotivoRevision.seccionAusente, 'o'),
          (MotivoRevision.tituloRepetido, 'o'),
          (MotivoRevision.lecturaAmbigua, 'o'),
        ],
      );
    });
  });

  group('Reparar un enlace', () {
    test('Conserva el alias, la sección que sigue valiendo y la '
        'incrustación, y solo toca el enlace elegido', () {
      const contenido =
          'Uno: [[Viejo|mi alias]].\n\n'
          '![[Viejo#Hoy|alias]]\n\n'
          'Otro igual: [[Viejo|mi alias]] y `[[Viejo|mi alias]]`.\n\n'
          '| a |\n|---|\n| [[Viejo\\|en tabla]] |\n';
      final notas = [
        nota('o', 'Origen', contenido),
        nota('n', 'Viejos', '# Hoy\n\nTexto.'),
      ];
      final revision = RevisionEnlaces();
      final incidencias = revisar(revision, notas);
      expect(incidencias, hasLength(4));
      final [primero, incrustado, repetido, enTabla] = incidencias;

      // El segundo de los dos iguales: el primero no se toca.
      var reparado = RevisionEnlaces.sustituir(
        contenido,
        repetido.enlace,
        repetido.enlace.hacia(destinos(revision, repetido).single),
      )!;
      expect(
        reparado,
        contenido.replaceFirst(
          'Otro igual: [[Viejo|mi alias]]',
          'Otro igual: [[Viejos|mi alias]]',
        ),
      );
      expect(primero.enlace.texto, repetido.enlace.texto);
      expect(primero.enlace.inicio, isNot(repetido.enlace.inicio));

      // La incrustación sigue siéndolo y conserva sección y alias.
      expect(incrustado.enlace.incrustada, isTrue);
      expect(destinos(revision, incrustado), ['Viejos#Hoy']);
      reparado = RevisionEnlaces.sustituir(
        contenido,
        incrustado.enlace,
        incrustado.enlace.hacia('Viejos#Hoy'),
      )!;
      expect(
        reparado,
        contenido.replaceFirst('![[Viejo#Hoy|alias]]', '![[Viejos#Hoy|alias]]'),
      );

      // En una tabla la barra sigue protegida.
      reparado = RevisionEnlaces.sustituir(
        contenido,
        enTabla.enlace,
        enTabla.enlace.hacia('Viejos'),
      )!;
      expect(reparado, endsWith('| [[Viejos\\|en tabla]] |\n'));
      expect(reparado.length, contenido.length + 1);
    });

    test('Si la nota ya no tiene el enlace en su sitio, no se cambia nada', () {
      const antes = 'Ver [[Viejo]].';
      final enlace = SintaxisEnlaceInterno.escritos(antes).single;
      expect(RevisionEnlaces.sustituir(antes, enlace, '[[Nuevo]]'), isNotNull);
      for (final ahora in [
        'Mira, ver [[Viejo]].',
        'Ver [[Otro]].',
        'Ver',
        '',
      ]) {
        expect(RevisionEnlaces.sustituir(ahora, enlace, '[[Nuevo]]'), isNull);
      }
    });

    test('El controlador repara, deja la versión anterior en el historial y '
        'deshacer devuelve el texto exacto', () async {
      const antes =
          'Uno [[Viejo|alias]] y dos [[Viejo|alias]].\r\n\r\n'
          '  ![[Viejo#Hoy]]  \n\tFinal con espacios   ';
      final c = await controlador([
        nota('o', 'Origen', antes),
        nota('n', 'Viejos', '# Hoy'),
      ]);
      final revision = RevisionEnlaces();
      final hallado = c.revisarEnlaces(revision);
      expect(hallado.completo, isTrue);
      final segundo = hallado.incidencias[1];
      final sugerida = revision.sugerencias(segundo).single;
      final reparacion = c.repararEnlace(
        'o',
        segundo.enlace,
        sugerida.destino,
      )!;
      const despues =
          'Uno [[Viejo|alias]] y dos [[Viejos|alias]].\r\n\r\n'
          '  ![[Viejo#Hoy]]  \n\tFinal con espacios   ';
      expect(c.notaPorId('o')!.contenido, despues);
      expect(c.versionesDe('o').first.contenido, antes);
      // La revisión se pone al día: quedan los otros dos.
      expect(c.revisarEnlaces(revision).incidencias, hasLength(2));

      expect(c.deshacerReparacion(reparacion), isTrue);
      expect(c.notaPorId('o')!.contenido, antes);
      expect(c.revisarEnlaces(revision).incidencias, hasLength(3));
      // Ya deshecho, no hay nada que deshacer.
      expect(c.deshacerReparacion(reparacion), isFalse);
      expect(c.notaPorId('o')!.contenido, antes);
    });

    test('Deshacer no pisa lo que se ha escrito después', () async {
      final c = await controlador([
        nota('o', 'Origen', 'Ver [[Viejo]] hoy.'),
        nota('n', 'Viejos', ''),
      ]);
      final revision = RevisionEnlaces();
      IncidenciaEnlace incidencia() =>
          c.revisarEnlaces(revision).incidencias.single;

      // Lo escrito detrás del enlace se conserva al deshacer.
      var reparacion = c.repararEnlace('o', incidencia().enlace, 'Viejos')!;
      c.actualizarContenido('o', 'Ver [[Viejos]] hoy. Y mañana.');
      expect(c.deshacerReparacion(reparacion), isTrue);
      expect(c.notaPorId('o')!.contenido, 'Ver [[Viejo]] hoy. Y mañana.');

      // Si el enlace ya no está en su sitio, no se toca nada.
      reparacion = c.repararEnlace('o', incidencia().enlace, 'Viejos')!;
      c.actualizarContenido('o', 'Mira: ver [[Viejos]] hoy. Y mañana.');
      expect(c.deshacerReparacion(reparacion), isFalse);
      expect(
        c.notaPorId('o')!.contenido,
        'Mira: ver [[Viejos]] hoy. Y mañana.',
      );

      // Tampoco se repara un enlace que ya no está, ni en la papelera.
      final enlace = SintaxisEnlaceInterno.escritos('Ver [[Viejo]] hoy.')
          .single;
      expect(c.repararEnlace('o', enlace, 'Viejos'), isNull);
      expect(c.repararEnlace('no-existe', enlace, 'Viejos'), isNull);
      c.actualizarContenido('o', 'Ver [[Viejo]] hoy.');
      c.enviarPapelera('o');
      expect(c.repararEnlace('o', enlace, 'Viejos'), isNull);
      expect(c.notaPorId('o')!.contenido, 'Ver [[Viejo]] hoy.');
    });

    test('El controlador revisa solo el espacio que se le pide, con su '
        'índice de títulos', () async {
      final c = await controlador(
        [
          nota('o', 'Origen', 'Ver [[Plan de viage]], [[Dos]] y [[Plan#Hoy]].'),
          nota('p', 'Plan', '# Hoy'),
          nota('h', 'Plan#Hoy', ''),
          // Una bóveda puede traer títulos repetidos: abre el primero.
          nota('d1', 'Dos', ''),
          nota('d2', 'dos', ''),
          nota('v', 'Plan de viaje', '[[Origen]] y [[Roto]]', espacio: 'e'),
          nota('b', 'Plan de viajes', '[[Roto]]', eliminada: true),
        ],
        espacios: [const Espacio(id: 'e', nombre: 'Otro')],
      );
      final revision = RevisionEnlaces();
      final incidencias = c.revisarEnlaces(revision).incidencias;
      expect(
        [for (final i in incidencias) (i.motivo, i.titulo)],
        [
          (MotivoRevision.notaInexistente, 'Plan de viage'),
          (MotivoRevision.tituloRepetido, 'Dos'),
          (MotivoRevision.lecturaAmbigua, 'Plan#Hoy'),
        ],
      );
      // Lo mismo que abre el controlador al pulsar cada enlace.
      final origen = c.notaPorId('o')!;
      expect(c.resolverEnlace('Plan de viage', origen: origen), isNull);
      expect(c.resolverEnlace('Dos', origen: origen)!.nota.id, 'd1');
      expect(incidencias[1].destino!.id, 'd1');
      expect(c.resolverEnlace('Plan#Hoy', origen: origen)!.nota.id, 'h');
      expect(incidencias[2].destino!.id, 'h');
      // Ni la del otro espacio ni la de la papelera se proponen, aunque
      // son las que más se parecen.
      expect(
        [for (final s in revision.sugerencias(incidencias.first)) s.nota.id],
        ['p'],
      );

      // El otro espacio, por su nombre: «Origen» no existe allí.
      final enOtro = c.revisarEnlaces(revision, espacio: 'e').incidencias;
      expect([for (final i in enOtro) i.titulo], ['Origen', 'Roto']);
      expect(enOtro.every((i) => i.origen.id == 'v'), isTrue);
    });
  });

  group('La revisión recuerda lo que lee', () {
    late List<String> leidos;
    List<EnlaceEscrito> contar(String fuente) {
      leidos.add(fuente);
      return RevisionEnlaces.enlacesDe(fuente);
    }

    setUp(() => leidos = []);

    test('Cada texto se lee una vez mientras no cambie, y sin cambios no se '
        'vuelve a clasificar nada', () {
      final revision = RevisionEnlaces(leer: contar);
      var notas = [
        nota('a', 'A', 'Va a [[Nadie]].'),
        nota('b', 'B', 'Va a [[A]].'),
        nota('c', 'C', 'Va a [[B#Nada]].'),
      ];
      ResultadoRevision pedir() =>
          revision.revisar(notas, '', buscar: buscarEn(notas));
      final primero = pedir();
      expect(primero.completo, isTrue);
      expect(primero.incidencias, hasLength(2));
      expect(leidos, hasLength(3));

      // Las mismas notas: ni se lee ni se rehace la lista.
      expect(identical(pedir(), primero), isTrue);
      expect(leidos, hasLength(3));

      // Cambia el texto de una: solo se lee ese.
      notas = [
        notas[0],
        notas[1].copiar(contenido: '# Nada\n\n[[A]]'),
        notas[2],
      ];
      final segundo = pedir();
      expect(leidos.skip(3), ['# Nada\n\n[[A]]']);
      // Y lo que dependía de ella se pone al día: «B» ya tiene esa sección.
      expect(segundo.incidencias.single.titulo, 'Nadie');

      // Lo que no toca el texto no obliga a leer, pero sí a mirar de nuevo:
      // con otro título, los enlaces a «A» dejan de llegar.
      notas = [notas[0].copiar(titulo: 'Alfa'), notas[1], notas[2]];
      final tercero = pedir();
      expect(leidos, hasLength(4));
      expect([for (final i in tercero.incidencias) i.titulo], ['Nadie', 'A']);

      // Una nota que se va y vuelve se lee de nuevo.
      final sinUltima = notas.take(2).toList();
      revision.revisar(sinUltima, '', buscar: buscarEn(sinUltima));
      expect(leidos, hasLength(4));
      pedir();
      expect(leidos.skip(4), [notas[2].contenido]);
    });

    test('Lo que no cabe en una tanda queda para la siguiente', () {
      final revision = RevisionEnlaces(leer: contar);
      // Cien letras cada una.
      final notas = [
        for (var i = 0; i < 10; i++)
          nota('n$i', 'N$i', '[[Nadie]] ${'x' * 90}'),
      ];
      ResultadoRevision pedir() =>
          revision.revisar(notas, '', buscar: buscarEn(notas), tanda: 250);
      var hallado = pedir();
      expect(hallado.completo, isFalse);
      expect(
        [for (final i in hallado.incidencias) i.origen.id],
        ['n0', 'n1', 'n2'],
      );
      var tandas = 1;
      while (!hallado.completo) {
        hallado = pedir();
        tandas++;
      }
      expect(tandas, 4);
      expect(hallado.incidencias, hasLength(10));
      expect(leidos, hasLength(10));
    });

    test('Las vecinas que se conocen en una tanda posterior ordenan también '
        'lo que ya se había propuesto', () {
      // «Plan B» enlaza a «Origen», pero se lee después que ella.
      final notas = [
        nota('o', 'Origen', 'Sigue en [[Plan C]].'),
        nota('a', 'Plan A', ''),
        nota('b', 'Plan B', 'Viene de [[Origen]].'),
      ];
      final revision = RevisionEnlaces();
      ResultadoRevision pedir() =>
          revision.revisar(notas, '', buscar: buscarEn(notas), tanda: 1);
      var hallado = pedir();
      expect(hallado.completo, isFalse);
      final incidencia = hallado.incidencias.single;
      expect(destinos(revision, incidencia), ['Plan A', 'Plan B']);
      while (!hallado.completo) {
        hallado = pedir();
      }
      expect(hallado.incidencias.single, same(incidencia));
      expect(destinos(revision, incidencia), ['Plan B', 'Plan A']);
      // Ya completa, se recuerdan.
      expect(
        revision.sugerencias(incidencia),
        same(revision.sugerencias(incidencia)),
      );
    });

    test('Una nota sin enlaces no pide analizar sus bloques', () {
      expect(RevisionEnlaces.enlacesDe('# Título\n\n    código\n'), isEmpty);
      expect(RevisionEnlaces.enlacesDe(''), isEmpty);
    });
  });

  group('Parecido entre títulos', () {
    test('Iguales sin tildes ni mayúsculas, uno dentro de otro o con pocas '
        'letras de diferencia', () {
      expect(RevisionEnlaces.parecido('Canción', 'cancion'), 1);
      expect(RevisionEnlaces.parecido('', 'Plan'), 0);
      final contenida = RevisionEnlaces.parecido('Plan', 'Plan de viaje');
      final errata = RevisionEnlaces.parecido('Plan de viage', 'Plan de viaje');
      final lejana = RevisionEnlaces.parecido('Ideas', 'Tareas');
      expect(errata, greaterThan(contenida));
      expect(contenida, greaterThan(.7));
      expect(lejana, 0);
      // En mitad de una palabra no cuenta.
      expect(RevisionEnlaces.parecido('Ana', 'Banana'), 0);
      expect(
        RevisionEnlaces.parecido('Reunión', 'Reuniones'),
        RevisionEnlaces.parecido('Reuniones', 'Reunión'),
      );
    });
  });
}
