import 'dart:math' as math;

import 'package:markdown/markdown.dart' as md;

import 'clave_busqueda.dart';
import 'destino_enlace.dart';
import 'formatos_markdown.dart';
import 'nota.dart';

/// Por qué un enlace interno pide revisión.
enum MotivoRevision {
  /// Ninguna nota del espacio se llama así.
  notaInexistente,

  /// La nota existe, pero no tiene esa sección.
  seccionAusente,

  /// Se puede leer de más de una forma: con las notas «Plan» y «Plan#Hoy»,
  /// `[[Plan#Hoy]]` abre la segunda aunque «Plan» tenga una sección «Hoy».
  lecturaAmbigua,

  /// Varias notas del espacio comparten el título, y el enlace abre la
  /// primera. Los títulos no se repiten al crear, renombrar, mover, importar
  /// ni sincronizar, pero una bóveda puede traerlos así al abrirse.
  tituloRepetido;

  /// Las dos formas de ambigüedad se enseñan juntas.
  bool get ambiguo => this == lecturaAmbigua || this == tituloRepetido;
}

/// Un enlace que pide revisión, con la nota que lo lleva escrito.
class IncidenciaEnlace {
  const IncidenciaEnlace({
    required this.origen,
    required this.enlace,
    required this.motivo,
    required this.titulo,
    this.seccion,
    this.destino,
    this.propia = false,
    this.lecturas = const [],
    this.homonimas = const [],
  });

  final Nota origen;
  final EnlaceEscrito enlace;
  final MotivoRevision motivo;

  /// El título que nadie lleva o, si la nota existe, el suyo.
  final String titulo;

  /// La sección que pide el enlace, si pide alguna.
  final String? seccion;

  /// La nota que abre ahora; ninguna si no existe.
  final Nota? destino;

  /// El enlace no nombra ninguna nota (`[[#Sección]]`): es de la de origen.
  final bool propia;

  /// Con [MotivoRevision.lecturaAmbigua], las otras formas de leerlo que
  /// también llevan a una sección que existe.
  final List<LecturaPosible> lecturas;

  /// Con [MotivoRevision.tituloRepetido], las notas que comparten el título,
  /// con la que abre el enlace la primera.
  final List<Nota> homonimas;
}

/// Una sección a la que también podría llevar un enlace ambiguo. Con [propia]
/// es de la nota de origen.
typedef LecturaPosible = ({Nota nota, String seccion, bool propia});

/// Un destino que se propone para un enlace.
class SugerenciaEnlace {
  const SugerenciaEnlace(this.nota, this.seccion, this.destino);

  final Nota nota;
  final String? seccion;

  /// Lo que se escribe entre los corchetes para llegar a él.
  final String destino;
}

/// Un enlace cambiado, con lo necesario para dejarlo como estaba.
class ReparacionEnlace {
  const ReparacionEnlace(this.nota, this.anterior, this.nuevo);

  /// Identificador de la nota que lo lleva escrito.
  final String nota;
  final EnlaceEscrito anterior;
  final EnlaceEscrito nuevo;
}

typedef ResultadoRevision = ({
  List<IncidenciaEnlace> incidencias,
  bool completo,
});

/// Lo que se deduce de un destino, igual en todas las notas que lo escriben.
typedef _Lectura = ({
  Nota? destino,
  IncidenciaEnlace Function(Nota, EnlaceEscrito)? incidencia,
});

/// Repasa los enlaces internos de las notas de un espacio y dice cuáles no
/// llevan a donde parece: a una nota que no existe, a una sección que la nota
/// no tiene o a un destino ambiguo.
///
/// Recuerda lo que lee. Los enlaces de cada nota dependen solo de su texto,
/// así que editar una obliga a releer esa y no las demás; y mientras no
/// cambie ninguna nota del espacio, volver a preguntar no recorre nada.
class RevisionEnlaces {
  RevisionEnlaces({List<EnlaceEscrito> Function(String fuente)? leer})
    : _leer = leer ?? enlacesDe;

  /// Los enlaces de un texto. Las pruebas lo cambian para contar los textos
  /// que se recorren.
  final List<EnlaceEscrito> Function(String fuente) _leer;

  /// Letras que se leen de una vez sin retener la interfaz. Cada nota con
  /// enlaces pide analizar sus bloques, que cuesta más que buscar en ella.
  static const tandaHabitual = 60000;

  /// Destinos que se proponen como mucho para un enlace.
  static const maximoSugerencias = 5;

  /// Lo que han de parecerse dos títulos, de 0 a 1, para proponer uno por
  /// otro.
  static const _parecidoMinimo = .7;

  static final _marca = RegExp('(\\d+)');
  static final _marcado = RegExp('\\[\\[(\\d+)[^\\]\\n]*\\]\\]');

  /// Los enlaces de [fuente] que la lectura pinta como tales: los que da
  /// [SintaxisEnlaceInterno.escritos], que ya deja fuera el código en línea y
  /// los bloques cercados, menos los de cualquier otro bloque de código
  /// (sangrado, dentro de una lista o de una cita, una cabecera YAML) y los
  /// de un comentario oculto.
  ///
  /// Para saberlo se cambia el destino de cada uno por una marca y se miran
  /// los bloques del mismo análisis que usa la lectura: lo que queda en un
  /// bloque de código, o no queda, no es un enlace.
  static List<EnlaceEscrito> enlacesDe(String fuente) {
    final escritos = SintaxisEnlaceInterno.escritos(fuente);
    if (escritos.isEmpty) return const [];
    final marcada = StringBuffer();
    var cursor = 0;
    for (var i = 0; i < escritos.length; i++) {
      final enlace = escritos[i];
      marcada
        ..write(fuente.substring(cursor, enlace.inicio))
        // El texto que se lee se deja: su barra parte la celda de una tabla.
        ..write(enlace.hacia('$i'));
      cursor = enlace.fin;
    }
    marcada.write(fuente.substring(cursor));
    final pintados = <int>{};
    void visitar(md.Node nodo) {
      if (nodo is! md.Element) {
        for (final marca in _marcado.allMatches(nodo.textContent)) {
          pintados.add(int.parse(marca[1]!));
        }
      } else if (nodo.tag == NotaIncrustada.etiqueta) {
        final marca = _marca.firstMatch(nodo.attributes['destino'] ?? '');
        if (marca != null) pintados.add(int.parse(marca[1]!));
      } else if (nodo.tag != 'pre') {
        nodo.children?.forEach(visitar);
      }
    }

    FormatosMarkdown.analizarBloques(marcada.toString()).forEach(visitar);
    return [
      for (var i = 0; i < escritos.length; i++)
        if (pintados.contains(i)) escritos[i],
    ];
  }

  /// [fuente] con [enlace] cambiado por [nuevo] y nada más. Nulo si [fuente]
  /// ya no lo tiene escrito en ese sitio.
  static String? sustituir(String fuente, EnlaceEscrito enlace, String nuevo) {
    if (enlace.inicio < 0 ||
        enlace.fin > fuente.length ||
        !fuente.startsWith(enlace.texto, enlace.inicio)) {
      return null;
    }
    return fuente.replaceRange(enlace.inicio, enlace.fin, nuevo);
  }

  /// Cuánto se parecen dos textos, de 0 (nada) a 1 (iguales), sin mirar
  /// mayúsculas ni tildes: por las letras que hay que cambiar para pasar de
  /// uno a otro, o porque uno empieza una palabra del otro («Plan» y «Plan
  /// de viaje»).
  static double parecido(String uno, String otro) {
    final a = claveBusqueda(uno.trim());
    final b = claveBusqueda(otro.trim());
    if (a.isEmpty || b.isEmpty) return 0;
    if (a == b) return 1;
    final (corto, largo) = a.length <= b.length ? (a, b) : (b, a);
    final contenido = corto.length >= 3 && _empiezaPalabra(largo, corto)
        ? _parecidoMinimo + (1 - _parecidoMinimo) * corto.length / largo.length
        : .0;
    // Con más letras de diferencia ya no llega al mínimo: no se cuenta.
    final tope = (largo.length * (1 - _parecidoMinimo)).floor();
    if (largo.length - corto.length > tope) return contenido;
    final distancia = _distancia(a, b, tope);
    return math.max(
      contenido,
      distancia > tope ? .0 : 1 - distancia / largo.length,
    );
  }

  static final _letra = RegExp(r'[\p{L}\p{N}]', unicode: true);

  /// Si [parte] está en [texto] al principio de una palabra.
  static bool _empiezaPalabra(String texto, String parte) {
    for (
      var i = texto.indexOf(parte);
      i >= 0;
      i = texto.indexOf(parte, i + 1)
    ) {
      if (i == 0 || !_letra.hasMatch(texto[i - 1])) return true;
    }
    return false;
  }

  /// Letras que hay que poner, quitar o cambiar para pasar de [a] a [b]. Deja
  /// de contar en cuanto pasa de [tope].
  static int _distancia(String a, String b, int tope) {
    var anterior = List<int>.generate(b.length + 1, (i) => i);
    var actual = List<int>.filled(b.length + 1, 0);
    for (var i = 1; i <= a.length; i++) {
      actual[0] = i;
      var minimo = i;
      for (var j = 1; j <= b.length; j++) {
        final cambio = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        actual[j] = math.min(
          math.min(anterior[j] + 1, actual[j - 1] + 1),
          anterior[j - 1] + cambio,
        );
        minimo = math.min(minimo, actual[j]);
      }
      if (minimo > tope) return minimo;
      (anterior, actual) = (actual, anterior);
    }
    return anterior[b.length];
  }

  static final _rompeEnlace = RegExp(r'[\[\]|\r\n]');
  static final _marcasFormato = RegExp(r'[*_`~=\[\]|]');

  /// Un encabezado como se escribe en un enlace: sin marcas de formato ni lo
  /// que rompería el enlace. La sección se sigue reconociendo sin ellas.
  static String _textoSeccion(String encabezado) =>
      encabezado.replaceAll(_marcasFormato, '').trim();

  final _leidas = <String, ({String contenido, List<EnlaceEscrito> enlaces})>{};

  // Lo que sigue vale mientras las notas del espacio sean las mismas.
  var _vistas = const <Nota>[];
  Nota? Function(String titulo) _buscar = (_) => null;
  final _porTitulo = <String, List<Nota>>{};
  final _porNota = <String, List<IncidenciaEnlace>>{};
  final _porDestino = <String, _Lectura>{};
  final _vecinas = <String, Set<String>>{};
  final _parecidas = <String, List<({Nota nota, double parecido})>>{};
  var _sugeridas = Expando<List<SugerenciaEnlace>>();
  ResultadoRevision? _ultimo;

  bool _mismas(List<Nota> notas) {
    if (notas.length != _vistas.length) return false;
    for (var i = 0; i < notas.length; i++) {
      if (!identical(notas[i], _vistas[i])) return false;
    }
    return true;
  }

  List<EnlaceEscrito>? _recordados(Nota nota) {
    final leida = _leidas[nota.id];
    if (leida == null || leida.contenido != nota.contenido) return null;
    // El mismo texto en otra copia, tras volver a cargar la nota: se guarda
    // la nueva para que la próxima comparación no tenga que recorrerlas.
    if (!identical(leida.contenido, nota.contenido)) {
      _leidas[nota.id] = (contenido: nota.contenido, enlaces: leida.enlaces);
    }
    return leida.enlaces;
  }

  /// Los enlaces de las notas de [espacio] que piden revisión: primero los
  /// que van a una nota que no existe, después los de una sección ausente y
  /// al final los ambiguos; dentro de cada grupo, en el orden de [notas].
  ///
  /// Solo se miran las notas de ese espacio que no están en la papelera.
  /// [buscar] da la nota de ese espacio que lleva un título, como al abrir
  /// un enlace. De lo que no tenía recordado lee hasta llegar a [tanda]
  /// letras: si quedan notas por leer, `completo` es falso y al pedirlo otra
  /// vez sigue con ellas.
  ResultadoRevision revisar(
    Iterable<Nota> notas,
    String espacio, {
    required Nota? Function(String titulo) buscar,
    int tanda = tandaHabitual,
  }) {
    final suyas = [
      for (final nota in notas)
        if (!nota.eliminada && nota.espacio == espacio) nota,
    ];
    _buscar = buscar;
    if (!_mismas(suyas)) {
      _vistas = suyas;
      _ultimo = null;
      _porNota.clear();
      _porDestino.clear();
      _vecinas.clear();
      _parecidas.clear();
      _sugeridas = Expando();
      _porTitulo.clear();
      for (final nota in suyas) {
        (_porTitulo[nota.titulo.toLowerCase()] ??= []).add(nota);
      }
      // Lo de las notas que ya no están no se guarda.
      final vigentes = {for (final nota in suyas) nota.id};
      _leidas.removeWhere((id, _) => !vigentes.contains(id));
    } else if (_ultimo case final ultimo?) {
      return ultimo;
    }
    final grupos = [for (var i = 0; i < 3; i++) <IncidenciaEnlace>[]];
    var leidas = 0;
    var completo = true;
    for (final nota in suyas) {
      var halladas = _porNota[nota.id];
      if (halladas == null) {
        var enlaces = _recordados(nota);
        if (enlaces == null) {
          // Al menos una por tanda, para acabar siempre.
          if (leidas > 0 && leidas >= tanda) {
            completo = false;
            continue;
          }
          // Una nota vacía también cuenta.
          leidas += nota.contenido.length + 1;
          enlaces = _leer(nota.contenido);
          _leidas[nota.id] = (contenido: nota.contenido, enlaces: enlaces);
        }
        halladas = _porNota[nota.id] = _revisarNota(nota, enlaces);
      }
      for (final incidencia in halladas) {
        grupos[math.min(incidencia.motivo.index, 2)].add(incidencia);
      }
    }
    final resultado = (
      incidencias: List<IncidenciaEnlace>.unmodifiable(grupos.expand((g) => g)),
      completo: completo,
    );
    if (completo) _ultimo = resultado;
    return resultado;
  }

  List<IncidenciaEnlace> _revisarNota(
    Nota origen,
    List<EnlaceEscrito> enlaces,
  ) {
    final halladas = <IncidenciaEnlace>[];
    for (final enlace in enlaces) {
      final destino = enlace.destino;
      // `[[|texto]]` no nombra nada: abre la propia nota.
      if (destino.isEmpty) continue;
      // Lo que empieza por «#» puede ser una sección de la nota de origen.
      final lectura = destino.startsWith('#')
          ? _leerDestino(destino, origen)
          : _porDestino[destino] ??= _leerDestino(destino, origen);
      final abre = lectura.destino;
      if (abre != null && abre.id != origen.id) {
        // Las que se enlazan son vecinas, como alrededor de una en el mapa.
        (_vecinas[origen.id] ??= {}).add(abre.id);
        (_vecinas[abre.id] ??= {}).add(origen.id);
      }
      final incidencia = lectura.incidencia?.call(origen, enlace);
      if (incidencia != null) halladas.add(incidencia);
    }
    return halladas;
  }

  /// A dónde lleva [destino] escrito en [origen] y, si pide revisión, por
  /// qué. Las lecturas se prueban en el orden de [DestinoEnlace.lecturas] y
  /// vale la primera cuya nota existe, como al abrir el enlace.
  _Lectura _leerDestino(String destino, Nota origen) {
    final lecturas = DestinoEnlace.lecturas(destino);
    Nota? de(LecturaDestino lectura) =>
        lectura.nota.isEmpty ? origen : _buscar(lectura.nota);
    final elegida = lecturas.indexWhere((lectura) => de(lectura) != null);
    if (elegida < 0) {
      final limpio = destino.trim();
      final titulo = DestinoEnlace.tituloNuevo(destino);
      final seccion = titulo == limpio
          ? null
          : limpio.substring(limpio.lastIndexOf('#') + 1).trim();
      return (
        destino: null,
        incidencia: (origen, enlace) => IncidenciaEnlace(
          origen: origen,
          enlace: enlace,
          motivo: MotivoRevision.notaInexistente,
          titulo: titulo,
          seccion: seccion,
        ),
      );
    }
    final lectura = lecturas[elegida];
    final nota = de(lectura)!;
    final propia = lectura.nota.isEmpty;
    final seccion = lectura.seccion;
    final homonimas = propia
        ? const <Nota>[]
        : _porTitulo[lectura.nota.toLowerCase()] ?? const <Nota>[];
    if (homonimas.length > 1) {
      final todas = List<Nota>.unmodifiable([
        nota,
        for (final otra in homonimas)
          if (!identical(otra, nota)) otra,
      ]);
      return (
        destino: nota,
        incidencia: (origen, enlace) => IncidenciaEnlace(
          origen: origen,
          enlace: enlace,
          motivo: MotivoRevision.tituloRepetido,
          titulo: nota.titulo,
          seccion: seccion,
          destino: nota,
          homonimas: todas,
        ),
      );
    }
    if (seccion != null && DestinoEnlace.encabezado(nota, seccion) == null) {
      return (
        destino: nota,
        incidencia: (origen, enlace) => IncidenciaEnlace(
          origen: origen,
          enlace: enlace,
          motivo: MotivoRevision.seccionAusente,
          titulo: nota.titulo,
          seccion: seccion,
          destino: nota,
          propia: propia,
        ),
      );
    }
    // Las lecturas que no ganan pero también llegarían a una sección.
    final otras = List<LecturaPosible>.unmodifiable([
      for (final otra in lecturas.skip(elegida + 1))
        if (de(otra) case final suya?
            when DestinoEnlace.encabezado(suya, otra.seccion!) != null)
          (nota: suya, seccion: otra.seccion!, propia: otra.nota.isEmpty),
    ]);
    if (otras.isEmpty) return (destino: nota, incidencia: null);
    return (
      destino: nota,
      incidencia: (origen, enlace) => IncidenciaEnlace(
        origen: origen,
        enlace: enlace,
        motivo: MotivoRevision.lecturaAmbigua,
        titulo: nota.titulo,
        seccion: seccion,
        destino: nota,
        propia: propia,
        lecturas: otras,
      ),
    );
  }

  /// A dónde podría llevar el enlace de [incidencia], lo más probable
  /// primero y hasta [maximoSugerencias]. Solo notas del espacio revisado que
  /// no están en la papelera, y cada destino se comprueba: escrito en la nota
  /// de origen, lleva a esa nota y a esa sección.
  ///
  /// - Nota que no existe: las de título parecido; a igual parecido, antes
  ///   las vecinas de la nota de origen (las que enlaza o la enlazan). Si el
  ///   enlace pedía una sección y la nota propuesta la tiene, la conserva.
  /// - Sección ausente: los encabezados de la nota, los más parecidos antes,
  ///   y la nota entera.
  /// - Lectura ambigua: las otras lecturas, escritas de forma que ganen.
  /// - Título repetido: ninguna; no hay forma de escribir cuál de ellas es.
  ///
  /// La [incidencia] ha de ser de la última revisión.
  List<SugerenciaEnlace> sugerencias(IncidenciaEnlace incidencia) {
    final recordadas = _sugeridas[incidencia];
    if (recordadas != null) return recordadas;
    final sugeridas = List<SugerenciaEnlace>.unmodifiable(
      switch (incidencia.motivo) {
        MotivoRevision.notaInexistente => _notasParecidas(incidencia),
        MotivoRevision.seccionAusente => _seccionesDe(incidencia),
        MotivoRevision.lecturaAmbigua => [
          for (final otra in incidencia.lecturas)
            if (_escribir(
                  otra.propia ? '' : otra.nota.titulo,
                  otra.seccion,
                  incidencia.origen,
                  otra.nota,
                )
                case final destino?)
              SugerenciaEnlace(otra.nota, otra.seccion, destino),
        ],
        MotivoRevision.tituloRepetido => const <SugerenciaEnlace>[],
      },
    );
    // Mientras queden notas por leer no se conocen todas las vecinas, y el
    // orden aún puede cambiar: no se da por bueno.
    if (_ultimo != null) _sugeridas[incidencia] = sugeridas;
    return sugeridas;
  }

  List<SugerenciaEnlace> _notasParecidas(IncidenciaEnlace incidencia) {
    final origen = incidencia.origen;
    final vecinas = _vecinas[origen.id] ?? const <String>{};
    final parecidas = _parecidas[incidencia.titulo.toLowerCase()] ??= [
      for (final nota in _vistas)
        if (parecido(incidencia.titulo, nota.titulo) case final cuanto
            when cuanto >= _parecidoMinimo)
          (nota: nota, parecido: cuanto),
    ];
    final ordenadas =
        [
          for (final parecida in parecidas)
            if (parecida.nota.id != origen.id) parecida,
        ]..sort((a, b) {
          final orden = b.parecido.compareTo(a.parecido);
          if (orden != 0) return orden;
          final cerca = vecinas.contains(a.nota.id) ? 0 : 1;
          final lejos = vecinas.contains(b.nota.id) ? 0 : 1;
          if (cerca != lejos) return cerca - lejos;
          return a.nota.titulo.toLowerCase().compareTo(
            b.nota.titulo.toLowerCase(),
          );
        });
    final sugeridas = <SugerenciaEnlace>[];
    for (final (:nota, parecido: _) in ordenadas) {
      if (sugeridas.length == maximoSugerencias) break;
      final pedida = incidencia.seccion;
      final seccion =
          pedida != null && DestinoEnlace.encabezado(nota, pedida) != null
          ? pedida
          : null;
      final destino = _escribir(nota.titulo, seccion, origen, nota);
      if (destino != null) {
        sugeridas.add(SugerenciaEnlace(nota, seccion, destino));
      }
    }
    return sugeridas;
  }

  List<SugerenciaEnlace> _seccionesDe(IncidenciaEnlace incidencia) {
    final nota = incidencia.destino!;
    final titulo = incidencia.propia ? '' : nota.titulo;
    final vistas = <String>{};
    // Si un encabezado se repite, el enlace llega al primero.
    final secciones =
        [
          for (final encabezado in nota.encabezados)
            if (_textoSeccion(encabezado.text) case final texto
                when vistas.add(DestinoEnlace.claveSeccion(texto)))
              (
                texto: texto,
                parecido: parecido(
                  DestinoEnlace.claveSeccion(incidencia.seccion!),
                  DestinoEnlace.claveSeccion(texto),
                ),
                orden: vistas.length,
              ),
        ]..sort((a, b) {
          final orden = b.parecido.compareTo(a.parecido);
          return orden != 0 ? orden : a.orden - b.orden;
        });
    final sugeridas = <SugerenciaEnlace>[];
    for (final seccion in secciones) {
      if (sugeridas.length == maximoSugerencias) break;
      final destino = _escribir(titulo, seccion.texto, incidencia.origen, nota);
      if (destino != null) {
        sugeridas.add(SugerenciaEnlace(nota, seccion.texto, destino));
      }
    }
    // Sin sección: la nota entera, que es lo que el enlace abre ahora. En la
    // propia nota no tendría sentido.
    if (!incidencia.propia) {
      final destino = _escribir(titulo, null, incidencia.origen, nota);
      if (destino != null) sugeridas.add(SugerenciaEnlace(nota, null, destino));
    }
    return sugeridas;
  }

  /// Lo que hay que escribir en [origen] entre los corchetes para llegar a
  /// la nota [esperada] (con [titulo], vacío si es la propia) y a su
  /// [seccion]. Si otra nota se quedaría con la forma habitual («Plan#Hoy» es
  /// también una nota), se separa la almohadilla, que es otra forma de
  /// escribir lo mismo. Nulo si ninguna llega.
  String? _escribir(
    String titulo,
    String? seccion,
    Nota origen,
    Nota esperada,
  ) {
    final formas = seccion == null
        ? [titulo]
        : [
            '$titulo#$seccion',
            '$titulo #$seccion',
            '$titulo# $seccion',
            '$titulo # $seccion',
          ];
    for (final forma in formas.map((forma) => forma.trim())) {
      if (forma.isEmpty || forma.contains(_rompeEnlace)) continue;
      final llega = DestinoEnlace.resolver(forma, _buscar, origen: origen);
      if (llega == null || !identical(llega.nota, esperada)) continue;
      final mismaSeccion = seccion == null
          ? llega.seccion == null
          : llega.seccion != null &&
                DestinoEnlace.claveSeccion(llega.seccion!) ==
                    DestinoEnlace.claveSeccion(seccion) &&
                DestinoEnlace.encabezado(esperada, llega.seccion!) != null;
      if (mismaSeccion) return forma;
    }
    return null;
  }
}
