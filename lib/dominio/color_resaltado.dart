/// Los colores del texto resaltado. Se escriben como en otros programas de
/// Markdown, con un círculo tras los signos: `==🔴texto==`. Sin círculo es el
/// amarillo de siempre.
enum ColorResaltado {
  rojo('🔴', 'Rojo', 'FFC9C9'),
  naranja('🟠', 'Naranja', 'FFD9B0'),
  amarillo('🟡', 'Amarillo', 'FFE89A'),
  verde('🟢', 'Verde', 'C4EBC0'),
  azul('🔵', 'Azul', 'C2DFFF'),
  morado('🟣', 'Morado', 'E3CFFF');

  const ColorResaltado(this.signo, this.nombre, this.claro);

  final String signo;

  /// En castellano: la interfaz lo traduce.
  final String nombre;

  /// RRGGBB sobre fondo blanco, para la lectura con tema claro y el papel.
  final String claro;

  /// El color con el que empieza [texto] a partir de [desde], o nulo.
  static ColorResaltado? en(String texto, [int desde = 0]) {
    for (final color in values) {
      if (texto.startsWith(color.signo, desde)) return color;
    }
    return null;
  }

  /// El que lleva escrito una etiqueta `mark`, o nulo si es el de siempre.
  static ColorResaltado? deClase(String? clase) => values.asNameMap()[clase];

  /// Un círculo de color pegado a los signos que abren un resaltado.
  static final enMarca = RegExp(
    '==(?:${values.map((color) => color.signo).join('|')})',
  );
}
