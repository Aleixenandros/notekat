import 'package:markdown/markdown.dart' as md;

import 'destino_enlace.dart';

/// Lo que se deduce del contenido se calcula una vez por nota. Las notas no
/// cambian: al editarlas se sustituyen por otra, que empieza sin nada anotado.
final _palabras = Expando<int>();
final _etiquetas = Expando<List<String>>();
final _enlaces = Expando<List<String>>();
final _adjuntos = Expando<Set<String>>();
final _encabezados = Expando<List<({String text, int level, int offset})>>();
final _extractos = Expando<String>();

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

  List<({String text, int level, int offset})> get encabezados =>
      _encabezados[this] ??= List.unmodifiable(
        RegExp(r'^(#{1,6}) +(.+)$', multiLine: true)
            .allMatches(_sinCodigo(contenido))
            .map(
              (match) => (
                text: match[2]!.replaceFirst(RegExp(r' +#+\s*$'), ''),
                level: match[1]!.length,
                offset: match.start,
              ),
            ),
      );

  /// Texto llano para la lista: sin marcas y con el nombre de cada adjunto en
  /// lugar de su identificador.
  String get extracto => _extractos[this] ??= contenido
      .replaceAllMapped(
        RegExp(r'!?\[((?:\\.|[^\]\\])*)\]\(adjunto:[a-f0-9]{64}\)'),
        (enlace) => enlace[1]!,
      )
      .replaceAll(RegExp(r'</?u>|==', caseSensitive: false), '')
      .replaceAll(RegExp(r'[#*_>`\[\]]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  Nota copiar({
    String? titulo,
    String? contenido,
    String? carpeta,
    bool? favorita,
    bool? eliminada,
    String? espacio,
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

class SintaxisEnlaceInterno extends md.InlineSyntax {
  SintaxisEnlaceInterno() : super(r'\[\[([^\]\n]+)\]\]');

  static String renombrarDestino(
    String fuente,
    String oldTitle,
    String newTitle,
  ) => renombrarDestinos(fuente, {oldTitle: newTitle});

  /// Cambia a la vez varios destinos: uno a uno, un título nuevo podría
  /// coincidir con uno antiguo y volver a cambiar.
  static String renombrarDestinos(String fuente, Map<String, String> cambios) {
    if (cambios.isEmpty) return fuente;
    final nuevos = {
      for (final MapEntry(:key, :value) in cambios.entries)
        key.toLowerCase(): value,
    };
    final searchable = _sinCodigo(fuente);
    return fuente.replaceAllMapped(RegExp(r'\[\[([^\]\n]+)\]\]'), (match) {
      if (searchable.substring(match.start, match.end).trim().isEmpty) {
        return match[0]!;
      }
      final parts = match[1]!.split('|');
      final alias = parts.length > 1 ? '|${parts.sublist(1).join('|')}' : '';
      final destino = parts.first.trim();
      final nuevo = nuevos[destino.toLowerCase()];
      if (nuevo != null) return '[[$nuevo$alias]]';
      // `[[Título#Sección]]`: cambia el título y conserva la sección.
      for (final lectura in DestinoEnlace.lecturas(destino).skip(1)) {
        final cambiado = nuevos[lectura.nota.toLowerCase()];
        if (cambiado != null) {
          return '[[$cambiado#${lectura.seccion}$alias]]';
        }
      }
      return match[0]!;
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
}
