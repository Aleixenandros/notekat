/// Texto para comparar sin mayúsculas ni tildes: «guia» encuentra «Guía». La
/// eñe y la cedilla se conservan, porque son otras letras. Cada carácter da
/// uno, así que las posiciones sirven en el texto original.
String claveBusqueda(String texto) {
  final minusculas = texto.toLowerCase();
  // Pocas letras cambian de longitud al pasar a minúsculas («İ»): entonces
  // se compara sin ellas, para no descolocar las posiciones.
  final base = minusculas.length == texto.length ? minusculas : texto;
  return base.replaceAllMapped(_acentos, (letra) => _sinAcento[letra[0]]!);
}

const _sinAcento = {
  'á': 'a',
  'à': 'a',
  'â': 'a',
  'ä': 'a',
  'ã': 'a',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'í': 'i',
  'ì': 'i',
  'î': 'i',
  'ï': 'i',
  'ó': 'o',
  'ò': 'o',
  'ô': 'o',
  'ö': 'o',
  'õ': 'o',
  'ú': 'u',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
};

final _acentos = RegExp('[${_sinAcento.keys.join()}]');
