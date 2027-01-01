import '../dominio/casillas.dart';
import '../dominio/nota.dart';
import 'ajustes_casillas.dart';
import 'plugin_notekat.dart';

/// Casilla `- [ ]` o `- [x]` localizada dentro de una nota Markdown.
class CasillaNota {
  const CasillaNota({
    required this.notaId,
    required this.tituloNota,
    required this.carpeta,
    required this.linea,
    required this.offsetLinea,
    required this.offsetMarca,
    required this.texto,
    required this.marcada,
  });

  final String notaId;
  final String tituloNota;
  final String carpeta;

  /// Número de línea en la nota (empieza en 1).
  final int linea;

  /// Desplazamiento en caracteres del inicio de la línea.
  final int offsetLinea;

  /// Desplazamiento del carácter `' '`, `'x'` o `'X'` dentro de `[ ]`.
  final int offsetMarca;

  final String texto;
  final bool marcada;
}

/// Escanea las casillas Markdown de las notas activas, omitiendo bloques de código.
class PluginCasillas extends PluginNotekat {
  const PluginCasillas();

  @override
  String get identificador => 'casillas';

  @override
  String get nombre => 'Casillas Markdown';

  @override
  String get descripcion =>
      'Reúne las casillas - [ ] de tus notas en un índice para marcarlas o ir a su línea.';

  @override
  String get ayudaActivacion =>
      'Al activarlo aparece en la barra lateral y en Opciones. Marca casillas o ábrelas directamente en su nota.';

  @override
  bool get tieneAjustes => true;

  @override
  Map<String, Object> get ajustesExportables => AjustesCasillas.predeterminados;

  @override
  String get tituloAjustes => 'Casillas';

  /// Extrae las casillas de las notas no eliminadas, respetando el orden
  /// recibido. Las de una plantilla no son cosas por hacer.
  List<CasillaNota> extraer(
    Iterable<Nota> notas, {
    bool incluirCompletadas = true,
  }) => [
    for (final nota in notas)
      if (!nota.eliminada && !nota.plantilla)
        for (final casilla in Casillas.escritas(nota.contenido))
          if (incluirCompletadas || !casilla.marcada)
            CasillaNota(
              notaId: nota.id,
              tituloNota: nota.titulo,
              carpeta: nota.carpeta,
              linea: casilla.linea,
              offsetLinea: casilla.offsetLinea,
              offsetMarca: casilla.offsetMarca,
              texto: casilla.texto,
              marcada: casilla.marcada,
            ),
  ];

  /// Alterna el estado de [casilla] en [contenido], o devuelve `null` si ya no coincide.
  String? alternar(String contenido, CasillaNota casilla) {
    final pos = casilla.offsetMarca;
    if (pos < 1 || pos + 1 >= contenido.length) return null;
    if (contenido[pos - 1] != '[' || contenido[pos + 1] != ']') return null;
    final actual = contenido[pos];
    if (actual != ' ' && actual != 'x' && actual != 'X') return null;
    return contenido.replaceRange(pos, pos + 1, actual == ' ' ? 'x' : ' ');
  }
}
