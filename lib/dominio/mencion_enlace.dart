import 'dart:math' as math;

/// La frase en la que una nota enlaza a otra, para enseñarla sin el
/// Markdown: los enlaces internos se leen por su texto y la mención queda
/// señalada entre [inicio] y [fin].
class MencionEnlace {
  const MencionEnlace(this.texto, this.inicio, this.fin, this.offset);

  final String texto;
  final int inicio;
  final int fin;

  /// Posición del enlace en la nota de origen.
  final int offset;

  static final _enlace = RegExp(r'\[\[([^\]\n]+)\]\]');
  static final _marcaLinea = RegExp(
    r'^\s*(#{1,6}\s+|>\s*|[-*+]\s+(\[[ xX]\]\s+)?|\d+[.)]\s+)*',
  );

  /// Fragmento de la línea de [fuente] que contiene el enlace de [offset],
  /// de unos [largo] caracteres como mucho. Con [longitud], la mención no es
  /// un enlace sino ese trozo de texto suelto.
  static MencionEnlace extraer(
    String fuente,
    int offset, {
    int largo = 160,
    int? longitud,
  }) {
    final desde = offset == 0 ? 0 : fuente.lastIndexOf('\n', offset - 1) + 1;
    final salto = fuente.indexOf('\n', offset);
    final linea = fuente.substring(desde, salto < 0 ? fuente.length : salto);
    // Se rehace la línea sin marcas, siguiendo dónde cae la mención.
    final texto = StringBuffer();
    var inicio = 0, fin = 0;
    var cursor = _marcaLinea.firstMatch(linea)?.end ?? 0;
    void escribir(int de, int hasta) {
      final global = desde + de;
      if (longitud != null && offset >= global && offset < desde + hasta) {
        inicio = texto.length + offset - global;
        fin = math.min(inicio + longitud, texto.length + hasta - de);
      }
      texto.write(linea.substring(de, hasta));
    }

    for (final enlace in _enlace.allMatches(linea, cursor)) {
      escribir(cursor, enlace.start);
      final partes = enlace[1]!.split('|');
      final visible =
          (partes.length > 1 ? partes.sublist(1).join('|') : partes.first)
              .trim();
      if (longitud == null && desde + enlace.start == offset) {
        inicio = texto.length;
        fin = inicio + visible.length;
      }
      texto.write(visible);
      cursor = enlace.end;
    }
    escribir(cursor, linea.length);
    final completo = texto.toString().trimRight();
    if (completo.length <= largo) {
      return MencionEnlace(completo, inicio, fin, offset);
    }
    // Una ventana alrededor de la mención, cortada por espacios.
    var izquierda = (inicio - (largo - (fin - inicio)) ~/ 2).clamp(
      0,
      completo.length - largo,
    );
    var derecha = izquierda + largo;
    if (izquierda > 0) {
      final espacio = completo.indexOf(' ', izquierda);
      if (espacio >= 0 && espacio < inicio) izquierda = espacio + 1;
    }
    if (derecha < completo.length) {
      final espacio = completo.lastIndexOf(' ', derecha);
      if (espacio > fin) derecha = espacio;
    }
    final antes = izquierda > 0 ? '…' : '';
    final despues = derecha < completo.length ? '…' : '';
    final corrimiento = antes.length - izquierda;
    return MencionEnlace(
      '$antes${completo.substring(izquierda, derecha)}$despues',
      inicio + corrimiento,
      fin + corrimiento,
      offset,
    );
  }
}
