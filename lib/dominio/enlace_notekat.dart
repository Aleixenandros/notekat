/// Qué pide un enlace `notekat://` abierto desde otro programa.
enum PeticionEnlace { nueva, hoy, nota, tarea, evento }

/// Un enlace propio, para llamar a Notekat desde otros programas:
///
/// - `notekat://nueva?titulo=…&texto=…`
/// - `notekat://hoy?texto=…`
/// - `notekat://nota?titulo=…` o `notekat://nota?id=…`
/// - `notekat://tarea?id=…`
/// - `notekat://evento?id=…`
///
/// Cualquier página puede ofrecer uno: aquí solo se lee lo que pide. Lo que
/// trae texto lo confirma antes la persona, y ninguno cambia ni borra nada.
class EnlaceNotekat {
  const EnlaceNotekat(
    this.peticion, {
    this.titulo = '',
    this.texto = '',
    this.id = '',
  });

  final PeticionEnlace peticion;
  final String titulo;
  final String texto;

  /// Identificador de la nota, la tarea o el evento.
  final String id;

  static const esquema = 'notekat';
  static const maximoTexto = 100000;
  static const _maximoTitulo = 200;

  static bool esEnlace(String enlace) =>
      enlace.toLowerCase().startsWith('$esquema:');

  /// Nulo si no es un enlace de Notekat o pide algo que no existe.
  static EnlaceNotekat? leer(String enlace) {
    if (!esEnlace(enlace)) return null;
    final Uri uri;
    final Map<String, String> datos;
    try {
      uri = Uri.parse(enlace);
      datos = uri.queryParameters;
    } on FormatException {
      return null;
    } on ArgumentError {
      // Porcentajes que no forman un texto UTF-8.
      return null;
    }
    // `notekat:hoy` y `notekat://hoy/` piden lo mismo.
    final nombre = uri.host.isNotEmpty
        ? uri.host
        : uri.pathSegments.firstOrNull ?? '';
    final peticion = switch (nombre.toLowerCase()) {
      'nueva' => PeticionEnlace.nueva,
      'hoy' => PeticionEnlace.hoy,
      'nota' => PeticionEnlace.nota,
      'tarea' => PeticionEnlace.tarea,
      'evento' => PeticionEnlace.evento,
      _ => null,
    };
    if (peticion == null) return null;
    return EnlaceNotekat(
      peticion,
      titulo: _recortar(
        (datos['titulo'] ?? '').replaceAll(RegExp(r'\s+'), ' ').trim(),
        _maximoTitulo,
      ),
      texto: _recortar(
        (datos['texto'] ?? '').replaceAll(RegExp(r'\r\n?'), '\n').trim(),
        maximoTexto,
      ),
      id: _recortar((datos['id'] ?? '').trim(), _maximoTitulo),
    );
  }

  static String _recortar(String texto, int maximo) {
    if (texto.length <= maximo) return texto;
    // Sin partir un par de sustitución por la mitad.
    final corte = texto.codeUnitAt(maximo - 1) & 0xFC00 == 0xD800
        ? maximo - 1
        : maximo;
    return texto.substring(0, corte);
  }
}
