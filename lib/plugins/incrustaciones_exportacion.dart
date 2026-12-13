import 'package:markdown/markdown.dart' as md;

import '../dominio/destino_enlace.dart';
import '../dominio/formatos_markdown.dart';
import '../dominio/nota.dart';
import '../idiomas/gestor_idiomas.dart';

/// Busca una nota por su título dentro de un espacio, como la bóveda.
typedef BuscadorNota = Nota? Function(String titulo, String espacio);

/// Qué pasa con una `![[Nota]]` cuando el documento lleva dentro el contenido
/// de sus notas incrustadas.
enum EstadoIncrustacion {
  /// Su contenido sale dentro del documento.
  incluida,

  /// Está dentro de sí misma (A → B → A): queda un enlace que vuelve a donde
  /// ya está.
  retorno,
  sinNota,
  sinSeccion,

  /// Hay demasiadas, una dentro de otra o en total.
  excedida,
}

/// Una nota, o una sección suya, tal como sale en el documento: una de las
/// elegidas para exportar o el contenido de una incrustada.
class ContenidoExportado {
  ContenidoExportado._({
    required this.nota,
    required this.ancla,
    required this.texto,
    this.base = 0,
    int? fin,
  }) : entera = fin == null,
       _fin = fin ?? nota.contenido.length;

  final Nota nota;

  /// El nombre de esta aparición dentro del documento: adonde llevan los
  /// enlaces y lo que distingue sus notas al pie de las de otra. El de una
  /// nota elegida es su identificador; el de una incrustada lleva un punto,
  /// que ningún identificador de nota tiene.
  final String ancla;

  /// El Markdown que se pinta: la nota, o la sección con las definiciones de
  /// las notas al pie que llama.
  final String texto;

  /// Dónde empieza [texto] dentro de la nota.
  final int base;
  final int _fin;

  /// Si es la nota entera y no una sección.
  final bool entera;

  bool get vacio => texto.trim().isEmpty;

  late final List<md.Node> nodos = FormatosMarkdown.analizar(texto);

  static final _adjunto = RegExp(r'adjunto:([a-f0-9]{64})(?![a-f0-9])');

  late final Set<String> idsAdjuntos = entera
      ? nota.idsAdjuntos
      : {for (final adjunto in _adjunto.allMatches(texto)) adjunto[1]!};

  /// Si el encabezado que empieza en [offset] de la nota está aquí.
  bool contiene(int offset) => offset >= base && offset < _fin;

  /// El ancla del título [nodo] de [nodos]; nula si no parte la nota en
  /// secciones.
  String? anclaTitulo(md.Node nodo) {
    final inicio = FormatosMarkdown.inicioTitulo(nodo);
    return inicio == null
        ? null
        : PlanIncrustaciones.anclaSeccion(ancla, base + inicio);
  }
}

/// Una `![[Nota]]` del documento y lo que se hace con ella.
class Incrustacion {
  const Incrustacion._({
    required this.origen,
    required this.destino,
    required this.estado,
    this.nota,
    this.seccion,
    this.contenido,
    this.ancla,
  });

  /// La nota que la lleva escrita.
  final Nota origen;

  /// Lo escrito entre los corchetes, sin el texto alternativo.
  final String destino;
  final EstadoIncrustacion estado;

  /// La nota a la que lleva, si existe.
  final Nota? nota;

  /// La sección pedida, tal como se escribió.
  final String? seccion;

  /// Lo que entra en el documento, si se incluye.
  final ContenidoExportado? contenido;

  /// Adónde vuelve el enlace de retorno.
  final String? ancla;

  /// El título de la nota a la que lleva; si no existe, el de la que se
  /// crearía.
  String get tituloNota => nota?.titulo ?? DestinoEnlace.tituloNuevo(destino);

  /// Como en el recuadro de la lectura: «Nota» o «Nota › Sección».
  String get titulo => seccion == null ? tituloNota : '$tituloNota › $seccion';

  /// Lo que se lee en el documento junto al enlace que queda en su lugar.
  String? get aviso => switch (estado) {
    EstadoIncrustacion.incluida => null,
    EstadoIncrustacion.retorno => t('Ya se muestra más arriba.'),
    EstadoIncrustacion.sinNota => t('«{titulo}» no existe todavía.', {
      'titulo': tituloNota,
    }),
    EstadoIncrustacion.sinSeccion => t(
      '«{titulo}» no tiene ninguna sección «{seccion}».',
      {'titulo': tituloNota, 'seccion': seccion ?? ''},
    ),
    EstadoIncrustacion.excedida => t(
      'Hay demasiadas notas incrustadas una dentro de otra.',
    ),
  };
}

typedef _Eslabon = ({String clave, String ancla});

/// Lo que entra en un documento exportado cuando lleva dentro el contenido de
/// sus notas incrustadas, calculado de una vez: sirve para enseñarlo antes
/// de exportar y es justo lo que después se pinta. Sigue las reglas de la
/// lectura: solo notas del mismo espacio y fuera de la papelera, la sección
/// pedida y nada más, sin círculos y con la misma profundidad.
class PlanIncrustaciones {
  PlanIncrustaciones._(this.notas, this._buscar);

  /// [buscar] dice qué nota tiene un título en un espacio. Aunque devuelva
  /// una de la papelera o de otro espacio, aquí no entra.
  factory PlanIncrustaciones.componer(List<Nota> notas, BuscadorNota buscar) {
    final plan = PlanIncrustaciones._(List.unmodifiable(notas), buscar);
    for (final nota in notas) {
      final raiz = ContenidoExportado._(
        nota: nota,
        ancla: nota.id,
        texto: nota.contenido,
      );
      plan.raices.add(raiz);
      plan._articulos.putIfAbsent(nota.id, () => raiz);
      plan._porTitulo.putIfAbsent(nota.titulo.trim().toLowerCase(), () => raiz);
    }
    for (final raiz in plan.raices) {
      plan._componer(raiz, [(clave: raiz.nota.id, ancla: raiz.ancla)]);
    }
    return plan;
  }

  /// Hasta cuántas notas, una dentro de otra, contando la que se exporta.
  /// Las mismas que en la lectura.
  static const profundidad = 4;

  /// Con muchas notas que incrustan muchas, el documento crecería sin fin.
  static const maximoIncluidas = 200;

  static final _linea = RegExp(r'^ {0,3}!\[\[', multiLine: true);

  /// Si alguna de [notas] puede llevar una `![[Nota]]`, sin analizarlas: una
  /// criba barata antes de [PlanIncrustaciones.componer].
  static bool puedeHaber(Iterable<Nota> notas) =>
      notas.any((nota) => _linea.hasMatch(nota.contenido));

  /// El ancla del encabezado que empieza en [offset] de la nota que está en
  /// el documento con el ancla [aparicion].
  static String anclaSeccion(String aparicion, int offset) =>
      '$aparicion.s$offset';

  /// Las notas elegidas para exportar.
  final List<Nota> notas;
  final BuscadorNota _buscar;

  /// El contenido de cada una de [notas], en su orden.
  final raices = <ContenidoExportado>[];

  /// Todas las `![[Nota]]`, en el orden del documento.
  final incrustaciones = <Incrustacion>[];

  final _porNodo = Map<md.Element, Incrustacion>.identity();
  final _articulos = <String, ContenidoExportado>{};
  final _porTitulo = <String, ContenidoExportado>{};
  final _apariciones = <String, List<ContenidoExportado>>{};
  var _total = 0;

  /// Lo que se hace con la incrustada [nodo] de alguno de los contenidos.
  Incrustacion? de(md.Element nodo) => _porNodo[nodo];

  /// Todo lo que se pinta: las notas elegidas y lo incrustado en ellas.
  Iterable<ContenidoExportado> get contenidos => [
    ...raices,
    for (final incrustacion in incrustaciones) ?incrustacion.contenido,
  ];

  /// Las notas, o las secciones, que entran con su contenido, sin repetir y
  /// en el orden en que aparecen.
  late final List<Incrustacion> incluidas = () {
    final vistas = <String>{};
    return [
      for (final incrustacion in incrustaciones)
        if (incrustacion.contenido case final dentro?)
          if (vistas.add(
            dentro.entera ? dentro.nota.id : '${dentro.nota.id}#${dentro.base}',
          ))
            incrustacion,
    ];
  }();

  /// Las que no entran: falta la nota o la sección, vuelven a una que ya
  /// está o hay demasiadas.
  List<Incrustacion> get avisos => [
    for (final incrustacion in incrustaciones)
      if (incrustacion.contenido == null) incrustacion,
  ];

  /// Los adjuntos de todo lo que se pinta.
  late final Set<String> idsAdjuntos = {
    for (final contenido in contenidos) ...contenido.idsAdjuntos,
  };

  /// Los adjuntos que entran solo por lo incrustado: los de las notas
  /// elegidas ya viajaban.
  late final Set<String> adjuntosArrastrados = idsAdjuntos.difference({
    for (final raiz in raices) ...raiz.idsAdjuntos,
  });

  void _componer(ContenidoExportado contenido, List<_Eslabon> cadena) {
    if (!_linea.hasMatch(contenido.texto)) return;
    void recorrer(List<md.Node>? nodos) {
      for (final nodo in nodos ?? const <md.Node>[]) {
        if (nodo is! md.Element) continue;
        if (nodo.tag != NotaIncrustada.etiqueta) {
          recorrer(nodo.children);
          continue;
        }
        final incrustacion = _resolver(
          nodo.attributes['destino'] ?? '',
          contenido.nota,
          cadena,
        );
        _porNodo[nodo] = incrustacion;
        incrustaciones.add(incrustacion);
        if (incrustacion.contenido case final dentro?) {
          (_apariciones[dentro.nota.id] ??= []).add(dentro);
          _componer(dentro, [
            ...cadena,
            (clave: _clave(dentro), ancla: dentro.ancla),
          ]);
        }
      }
    }

    recorrer(contenido.nodos);
  }

  static String _clave(ContenidoExportado contenido) => contenido.entera
      ? contenido.nota.id
      : '${contenido.nota.id}#${contenido.base}';

  Nota? _nota(String titulo, Nota origen) {
    final nota = _buscar(titulo, origen.espacio);
    return nota == null || nota.eliminada || nota.espacio != origen.espacio
        ? null
        : nota;
  }

  Incrustacion _resolver(String destino, Nota origen, List<_Eslabon> cadena) {
    Incrustacion queda(
      EstadoIncrustacion estado, {
      Nota? nota,
      String? seccion,
      String? ancla,
    }) => Incrustacion._(
      origen: origen,
      destino: destino,
      estado: estado,
      nota: nota,
      seccion: seccion,
      ancla: ancla,
    );
    final resuelto = DestinoEnlace.resolver(
      destino,
      (titulo) => _nota(titulo, origen),
      origen: origen,
    );
    if (resuelto == null) return queda(EstadoIncrustacion.sinNota);
    final nota = resuelto.nota;
    final seccion = resuelto.seccion;
    final tramo = seccion == null
        ? null
        : DestinoEnlace.tramoSeccion(nota, seccion);
    if (seccion != null && tramo == null) {
      return queda(EstadoIncrustacion.sinSeccion, nota: nota, seccion: seccion);
    }
    // Como en la lectura: una nota no se incluye dentro de sí misma, solo
    // otra sección suya, y esa tampoco dentro de la propia sección.
    _Eslabon? donde(bool Function(String clave) es) =>
        cadena.where((eslabon) => es(eslabon.clave)).firstOrNull;
    final String? vuelta;
    if (tramo == null) {
      vuelta = donde(
        (clave) => clave == nota.id || clave.startsWith('${nota.id}#'),
      )?.ancla;
    } else {
      final misma = donde((clave) => clave == '${nota.id}#${tramo.inicio}');
      final entera = cadena.length > 1
          ? donde((clave) => clave == nota.id)
          : null;
      vuelta =
          misma?.ancla ??
          (entera == null ? null : anclaSeccion(entera.ancla, tramo.inicio));
    }
    if (vuelta != null) {
      return queda(
        EstadoIncrustacion.retorno,
        nota: nota,
        seccion: seccion,
        ancla: vuelta,
      );
    }
    if (cadena.length >= profundidad || _total >= maximoIncluidas) {
      return queda(EstadoIncrustacion.excedida, nota: nota, seccion: seccion);
    }
    return Incrustacion._(
      origen: origen,
      destino: destino,
      estado: EstadoIncrustacion.incluida,
      nota: nota,
      seccion: seccion,
      contenido: ContenidoExportado._(
        nota: nota,
        ancla: '${nota.id}.i${++_total}',
        texto: tramo == null ? nota.contenido : _seccion(nota, tramo),
        base: tramo?.inicio ?? 0,
        fin: tramo?.fin,
      ),
    );
  }

  /// La sección y, detrás, las notas al pie definidas fuera de ella: las que
  /// no llama se descartan al analizarla.
  static String _seccion(Nota nota, ({int inicio, int fin}) tramo) {
    final texto = nota.contenido.substring(tramo.inicio, tramo.fin).trimRight();
    if (!texto.contains('[^')) return texto;
    return [
      texto,
      for (final definicion in FormatosMarkdown.definicionesPie(nota.contenido))
        if (definicion.inicio < tramo.inicio || definicion.inicio >= tramo.fin)
          nota.contenido
              .substring(definicion.inicio, definicion.fin)
              .trimRight(),
    ].join('\n\n');
  }

  /// El ancla del documento a la que lleva el enlace [destino] escrito en
  /// [desde]: `[[Nota]]`, `[[Nota#Sección]]` o `[[#Sección]]`. Nula si eso no
  /// está en el archivo. Una sección lleva a su encabezado; si la nota está
  /// entera pero no tiene esa sección, a su principio.
  String? ancla(String destino, ContenidoExportado desde) {
    final resuelto = DestinoEnlace.resolver(
      destino,
      (titulo) => _nota(titulo, desde.nota),
      origen: desde.nota,
    );
    if (resuelto == null) {
      // Una nota elegida que la bóveda no da por su título, como las de la
      // papelera: por el título, igual que sin incluir el contenido.
      for (final lectura in DestinoEnlace.lecturas(destino)) {
        if (lectura.nota.isEmpty) continue;
        final raiz = _porTitulo[lectura.nota.toLowerCase()];
        if (raiz != null) return raiz.ancla;
      }
      return null;
    }
    final id = resuelto.nota.id;
    // Primero donde se está, después la nota elegida y por último lo
    // incrustado, en su orden.
    final apariciones = [
      if (desde.nota.id == id) desde,
      ?_articulos[id],
      ...?_apariciones[id],
    ];
    if (resuelto.seccion case final seccion?) {
      for (final aparicion in apariciones) {
        final offset = DestinoEnlace.encabezado(
          aparicion.nota,
          seccion,
        )?.offset;
        if (offset != null && aparicion.contiene(offset)) {
          return anclaSeccion(aparicion.ancla, offset);
        }
      }
    }
    return apariciones
        .where((aparicion) => aparicion.entera)
        .firstOrNull
        ?.ancla;
  }
}
