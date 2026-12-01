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

  static final _cercaCodigo = RegExp(r'^ {0,3}(`{3,}|~{3,})');
  static final _patronCasilla = RegExp(
    r'^(?:[ \t]|>)*(?:[-+*]|\d{1,9}[.)])[ \t]+\[([ xX])\][ \t]+(.*)$',
  );

  /// Extrae las casillas de las notas no eliminadas, respetando el orden recibido.
  List<CasillaNota> extraer(
    Iterable<Nota> notas, {
    bool incluirCompletadas = true,
  }) {
    final resultado = <CasillaNota>[];
    for (final nota in notas) {
      if (nota.eliminada) continue;
      final contenido = nota.contenido;
      var inicio = 0;
      var numeroLinea = 0;
      String? caracterCerca;
      var longitudCerca = 0;

      while (inicio <= contenido.length) {
        numeroLinea++;
        final salto = contenido.indexOf('\n', inicio);
        final fin = salto < 0 ? contenido.length : salto;
        final cruda = contenido.substring(inicio, fin);
        final linea = cruda.endsWith('\r')
            ? cruda.substring(0, cruda.length - 1)
            : cruda;

        final cerca = _cercaCodigo.firstMatch(linea);
        if (cerca != null) {
          final secuencia = cerca[1]!;
          final simbolo = secuencia[0];
          if (caracterCerca == null) {
            caracterCerca = simbolo;
            longitudCerca = secuencia.length;
          } else if (caracterCerca == simbolo &&
              secuencia.length >= longitudCerca &&
              linea.substring(cerca.end).trim().isEmpty) {
            caracterCerca = null;
            longitudCerca = 0;
          }
        } else if (caracterCerca == null) {
          final coincidencia = _patronCasilla.firstMatch(linea);
          if (coincidencia != null) {
            final marca = coincidencia[1]!;
            final marcada = marca == 'x' || marca == 'X';
            final texto = coincidencia[2]!.trim();
            if (texto.isNotEmpty && (incluirCompletadas || !marcada)) {
              final corchete = linea.indexOf('[$marca]');
              if (corchete >= 0) {
                resultado.add(
                  CasillaNota(
                    notaId: nota.id,
                    tituloNota: nota.titulo,
                    carpeta: nota.carpeta,
                    linea: numeroLinea,
                    offsetLinea: inicio,
                    offsetMarca: inicio + corchete + 1,
                    texto: texto,
                    marcada: marcada,
                  ),
                );
              }
            }
          }
        }

        if (salto < 0) break;
        inicio = salto + 1;
      }
    }
    return resultado;
  }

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
