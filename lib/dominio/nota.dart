import 'package:markdown/markdown.dart' as md;

import 'casillas.dart';
import 'color_resaltado.dart';
import 'destino_enlace.dart';
import 'formatos_markdown.dart';

/// Lo que se deduce del contenido se calcula una vez por nota. Las notas no
/// cambian: al editarlas se sustituyen por otra, que empieza sin nada anotado.
final _palabras = Expando<int>();
final _etiquetas = Expando<List<String>>();
final _enlaces = Expando<List<String>>();
final _adjuntos = Expando<Set<String>>();
final _encabezados = Expando<List<({String text, int level, int offset})>>();
final _extractos = Expando<String>();
final _casillas = Expando<({int hechas, int total})>();

class Nota {
  const Nota({
    required this.id,
    required this.titulo,
    required this.contenido,
    required this.creadaEl,
    required this.modificadaEl,
    this.carpeta = '',
    this.favorita = false,
    this.eliminada = false,
    this.espacio = '',
    this.plantilla = false,
  });

  final String id;
  final String titulo;
  final String contenido;
  final DateTime creadaEl;
  final DateTime modificadaEl;
  final String carpeta;
  final bool favorita;
  final bool eliminada;

  /// Identificador del espacio; vacío en el principal.
  final String espacio;

  /// De ella nacen otras: se ofrece al crear una nota con plantilla.
  final bool plantilla;

  int get numeroPalabras =>
      _palabras[this] ??= RegExp(r'\S+').allMatches(contenido).length;

  List<String> get etiquetas => _etiquetas[this] ??= List.unmodifiable(
    RegExp(r'(?:^|\s)#([\p{L}\p{N}_/-]+)', unicode: true)
        .allMatches(_sinCodigo(contenido))
        .map((match) => match[1]!)
        .toSet()
        .toList()
      ..sort(),
  );

  List<String> get enlaces => _enlaces[this] ??= List.unmodifiable(
    SintaxisEnlaceInterno.destinos(contenido),
  );

  Set<String> get idsAdjuntos => _adjuntos[this] ??= Set.unmodifiable(
    RegExp(r'adjunto:([a-f0-9]{64})(?![a-f0-9])')
        .allMatches(contenido)
        .map((coincidencia) => coincidencia[1]!),
  );

  /// Los títulos que parten la nota en secciones, con dónde empieza cada uno.
  List<({String text, int level, int offset})> get encabezados =>
      _encabezados[this] ??= List.unmodifiable(
        FormatosMarkdown.encabezados(contenido),
      );

  /// Texto llano para la lista: sin marcas y con el nombre de cada adjunto en
  /// lugar de su identificador.
  String get extracto => _extractos[this] ??= contenido
      .replaceAllMapped(
        RegExp(r'!?\[((?:\\.|[^\]\\])*)\]\(adjunto:[a-f0-9]{64}(?:#\w+)?\)'),
        (enlace) => enlace[1]!,
      )
      .replaceAll(ColorResaltado.enMarca, '')
      .replaceAll(
        RegExp(
          r'</?u>|==|^ {0,3}>[ \t]*\[!.+?\][-+]?',
          multiLine: true,
          caseSensitive: false,
        ),
        '',
      )
      .replaceAll(RegExp(r'[#*_>`\[\]]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static final _quizaCasilla = RegExp(r'\[[ xX]\]');

  /// Cuántas casillas `- [ ]` tiene y cuántas están hechas.
  ({int hechas, int total}) get casillas => _casillas[this] ??= _contar();

  ({int hechas, int total}) _contar() {
    var hechas = 0, total = 0;
    // Casi ninguna nota lleva: así no se recorre línea a línea para saberlo.
    if (_quizaCasilla.hasMatch(contenido)) {
      for (final casilla in Casillas.escritas(contenido)) {
        total++;
        if (casilla.marcada) hechas++;
      }
    }
    return (hechas: hechas, total: total);
  }

  Nota copiar({
    String? titulo,
    String? contenido,
    String? carpeta,
    bool? favorita,
    bool? eliminada,
    String? espacio,
    bool? plantilla,
    DateTime? modificadaEl,
  }) => Nota(
    id: id,
    titulo: titulo ?? this.titulo,
    contenido: contenido ?? this.contenido,
    creadaEl: creadaEl,
    modificadaEl: modificadaEl ?? this.modificadaEl,
    carpeta: carpeta ?? this.carpeta,
    favorita: favorita ?? this.favorita,
    eliminada: eliminada ?? this.eliminada,
    espacio: espacio ?? this.espacio,
    plantilla: plantilla ?? this.plantilla,
  );

  Map<String, Object?> aJson({bool incluirContenido = true}) => {
    'id': id,
    'title': titulo,
    if (incluirContenido) 'content': contenido,
    'folder': carpeta,
    'createdAt': creadaEl.toIso8601String(),
    'updatedAt': modificadaEl.toIso8601String(),
    'isFavorite': favorita,
    'isDeleted': eliminada,
    // Se omite en el principal: no altera la huella de las notas existentes.
    if (espacio.isNotEmpty) 'space': espacio,
    if (plantilla) 'isTemplate': true,
  };

  factory Nota.desdeJson(Map<String, dynamic> json) {
    final id = json['id'] as String;
    if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id)) {
      throw const FormatException('Identificador de nota no válido.');
    }
    return Nota(
      id: id,
      titulo: json['title'] as String,
      contenido: json['content'] as String? ?? '',
      carpeta: json['folder'] as String? ?? '',
      creadaEl: DateTime.parse(json['createdAt'] as String),
      modificadaEl: DateTime.parse(json['updatedAt'] as String),
      favorita: json['isFavorite'] as bool? ?? false,
      eliminada: json['isDeleted'] as bool? ?? false,
      espacio: json['space'] as String? ?? '',
      plantilla: json['isTemplate'] as bool? ?? false,
    );
  }
}

/// Sustituye el código por espacios y conserva posiciones para navegar por el índice.
String _sinCodigo(String value) {
  String blank(Match match) => match[0]!.replaceAll(RegExp(r'[^\n]'), ' ');
  return value
      .replaceAllMapped(
        RegExp(
          r'^ {0,3}(`{3,}|~{3,})[^\n]*\n[\s\S]*?^ {0,3}\1[^\n]*(?:\n|$)',
          multiLine: true,
        ),
        blank,
      )
      // El código en línea puede seguir en la línea siguiente, pero no pasa
      // de un párrafo a otro ni se lleva un título, una lista o una cita.
      .replaceAllMapped(
        RegExp(
          r'(`+)(?:[^`\n]|\n(?![ \t]*(?:\n|$|#{1,6} |>|[-+*] |\d+[.)] )))*?\1',
        ),
        blank,
      );
}

/// Las etiquetas de una nota, `#nombre` o `#grupo/nombre`.
abstract final class EtiquetasNota {
  static final _valida = RegExp(r'^[\p{L}\p{N}_/-]+$', unicode: true);

  static bool esValida(String etiqueta) =>
      _valida.hasMatch(etiqueta) &&
      !etiqueta.startsWith('/') &&
      !etiqueta.endsWith('/') &&
      !etiqueta.contains('//');

  /// Si [etiqueta] es [grupo] o está dentro: `obra/planos` lo está en `obra`.
  static bool contiene(String grupo, String etiqueta) =>
      etiqueta == grupo || etiqueta.startsWith('$grupo/');

  /// Cómo queda [etiqueta] al llamar [nueva] a [vieja], también si está
  /// dentro de ella.
  static String mover(String etiqueta, String vieja, String nueva) =>
      contiene(vieja, etiqueta)
      ? '$nueva${etiqueta.substring(vieja.length)}'
      : etiqueta;

  /// [contenido] con la etiqueta [vieja], y las que tenga dentro, con el
  /// nombre [nueva]. Lo que está escrito como código no cambia.
  static String renombrar(String contenido, String vieja, String nueva) {
    final buscable = _sinCodigo(contenido);
    var resultado = contenido;
    final halladas = RegExp(
      '(?<=^|\\s)#(${RegExp.escape(vieja)})(?=/|(?![\\p{L}\\p{N}_-]))',
      unicode: true,
    ).allMatches(buscable).toList();
    for (final etiqueta in halladas.reversed) {
      resultado = resultado.replaceRange(
        etiqueta.start + 1,
        etiqueta.end,
        nueva,
      );
    }
    return resultado;
  }
}

class SintaxisEnlaceInterno extends md.InlineSyntax {
  SintaxisEnlaceInterno() : super(r'\[\[([^\]\n]+)\]\]');

  static String renombrarDestino(
    String fuente,
    String oldTitle,
    String newTitle, {
    bool Function(String titulo)? existe,
  }) => renombrarDestinos(fuente, {oldTitle: newTitle}, existe: existe);

  /// Cambia a la vez varios destinos: uno a uno, un título nuevo podría
  /// coincidir con uno antiguo y volver a cambiar. [cambios] va del título
  /// anterior al nuevo.
  ///
  /// Cada enlace es de la nota que dice [DestinoEnlace.lectura]: con las notas
  /// «Plan» y «Plan#Hoy», `[[Plan#Hoy]]` lleva a la segunda y no cambia al
  /// renombrar «Plan». [existe] dice si un título es de alguna nota del
  /// espacio; da igual preguntarlo antes o después del cambio, porque los
  /// títulos de [cambios] se cuentan aparte. Sin [existe] solo se conocen
  /// esos.
  ///
  /// Un enlace solo cambia si después lleva a la misma nota y a la misma
  /// sección: si otro título se quedaría con él, se deja como está.
  static String renombrarDestinos(
    String fuente,
    Map<String, String> cambios, {
    bool Function(String titulo)? existe,
  }) {
    if (cambios.isEmpty) return fuente;
    final nuevos = {
      for (final MapEntry(:key, :value) in cambios.entries)
        key.trim().toLowerCase(): value,
    };
    final ocupados = {
      for (final nuevo in nuevos.values) nuevo.trim().toLowerCase(),
    };
    bool otra(String titulo) => existe?.call(titulo) ?? false;
    bool antes(String titulo) {
      final clave = titulo.toLowerCase();
      return nuevos.containsKey(clave) ||
          !ocupados.contains(clave) && otra(titulo);
    }

    bool despues(String titulo) {
      final clave = titulo.toLowerCase();
      return ocupados.contains(clave) ||
          !nuevos.containsKey(clave) && otra(titulo);
    }

    final searchable = _sinCodigo(fuente);
    return fuente.replaceAllMapped(RegExp(r'\[\[([^\]\n]+)\]\]'), (match) {
      if (searchable.substring(match.start, match.end).trim().isEmpty) {
        return match[0]!;
      }
      final parts = match[1]!.split('|');
      final alias = parts.length > 1 ? '|${parts.sublist(1).join('|')}' : '';
      final lectura = DestinoEnlace.lectura(parts.first, antes);
      final nuevo = nuevos[lectura?.nota.toLowerCase()];
      if (lectura == null || nuevo == null) return match[0]!;
      // `[[Título#Sección]]`: cambia el título y conserva la sección.
      final seccion = lectura.seccion;
      final destino = seccion == null ? nuevo : '$nuevo#$seccion';
      final queda = DestinoEnlace.lectura(destino, despues);
      if (queda == null ||
          queda.nota.toLowerCase() != nuevo.trim().toLowerCase() ||
          queda.seccion != seccion) {
        return match[0]!;
      }
      return '[[$destino$alias]]';
    });
  }

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final parts = match[1]!.split('|');
    final destino = parts.first.trim();
    final label = parts.length > 1
        ? parts.sublist(1).join('|').trim()
        : destino;
    final element = md.Element.text('a', label);
    element.attributes['href'] = 'notekat:${Uri.encodeComponent(destino)}';
    parser.addNode(element);
    return true;
  }

  /// Dónde empieza cada enlace de [fuente] a [destino], también a una de sus
  /// secciones, sin contar los que están dentro de código.
  static List<int> menciones(String fuente, String destino) {
    final buscado = destino.trim().toLowerCase();
    return [
      for (final match in RegExp(
        r'\[\[([^\]\n]+)\]\]',
      ).allMatches(_sinCodigo(fuente)))
        if (DestinoEnlace.lecturas(match[1]!.split('|').first)
            .any((lectura) => lectura.nota.toLowerCase() == buscado))
          match.start,
    ];
  }

  static List<String> destinos(String fuente) =>
      RegExp(r'\[\[([^\]\n]+)\]\]')
          .allMatches(_sinCodigo(fuente))
          .map((match) => match[1]!.split('|').first.trim())
          .where((destino) => destino.isNotEmpty)
          .toSet()
          .toList();

  static final _solaEnSuLinea = RegExp(r'^ {0,3}!$');

  /// Cada enlace de [fuente] tal como está escrito y con el sitio que ocupa,
  /// sin contar los que están dentro de código.
  static List<EnlaceEscrito> escritos(String fuente) {
    final buscable = _sinCodigo(fuente);
    return [
      for (final match in RegExp(r'\[\[([^\]\n]+)\]\]').allMatches(buscable))
        // Con código entre los corchetes, lo escrito no es lo que se busca.
        if (fuente.startsWith(match[0]!, match.start))
          EnlaceEscrito(
            match.start,
            match[0]!,
            incrustada: _incrustada(fuente, match.start, match.end),
          ),
    ];
  }

  /// Si lo que va de [inicio] a [fin] es una nota incrustada: `![[Nota]]` en
  /// una línea propia.
  static bool _incrustada(String fuente, int inicio, int fin) {
    final linea = inicio == 0 ? 0 : fuente.lastIndexOf('\n', inicio - 1) + 1;
    final salto = fuente.indexOf('\n', fin);
    return _solaEnSuLinea.hasMatch(fuente.substring(linea, inicio)) &&
        fuente.substring(fin, salto < 0 ? fuente.length : salto).trim().isEmpty;
  }
}

/// Un enlace interno tal como está escrito en una nota, con el sitio que
/// ocupa: lo que hace falta para cambiar ese y no otro igual.
class EnlaceEscrito {
  const EnlaceEscrito(this.inicio, this.texto, {this.incrustada = false});

  /// Dónde empiezan sus corchetes.
  final int inicio;

  /// Entero, con sus corchetes: `[[Destino|texto]]`.
  final String texto;

  /// Va tras un `!` en una línea propia: muestra la nota en vez de enlazarla.
  final bool incrustada;

  int get fin => inicio + texto.length;

  String get _interior => texto.substring(2, texto.length - 2);

  /// Dónde empieza, en lo de dentro, el texto que se lee en lugar del
  /// destino: en la barra o, dentro de una tabla, en la contrabarra que la
  /// protege (`[[Nota\|texto]]`). Sin él, al final.
  int get _corte {
    final interior = _interior;
    final barra = interior.indexOf('|');
    if (barra < 0) return interior.length;
    return barra > 0 && interior[barra - 1] == r'\' ? barra - 1 : barra;
  }

  /// A dónde lleva: lo de antes de la barra.
  String get destino => _interior.substring(0, _corte).trim();

  /// La barra y el texto que se lee en lugar del destino, tal cual; vacío si
  /// no lleva.
  String get alias => _interior.substring(_corte);

  /// El mismo enlace llevando a [destino]: conserva lo que se lee.
  String hacia(String destino) => '[[$destino$alias]]';
}
