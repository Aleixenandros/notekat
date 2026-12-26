/// Texto para comparar sin mayúsculas ni tildes: «guia» encuentra «Guía» y
/// «lodz», «Łódź». La eñe y la cedilla se conservan, porque son otras letras.
/// Cada carácter da uno, así que las posiciones sirven en el texto original.
/// Las letras que valen por dos («ß», «æ», «œ») las resuelve [patronClave].
String claveBusqueda(String texto) {
  // La única mayúscula que cambia de longitud al pasar a minúscula: sin esto
  // descolocaría las posiciones.
  final minusculas = texto.replaceAll('İ', 'i').toLowerCase();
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
  'å': 'a',
  'ā': 'a',
  'ă': 'a',
  'ą': 'a',
  'ć': 'c',
  'č': 'c',
  'ċ': 'c',
  'ĉ': 'c',
  'đ': 'd',
  'ď': 'd',
  'ð': 'd',
  'ē': 'e',
  'ĕ': 'e',
  'ė': 'e',
  'ę': 'e',
  'ě': 'e',
  'ğ': 'g',
  'ĝ': 'g',
  'ġ': 'g',
  'ģ': 'g',
  'ĥ': 'h',
  'ħ': 'h',
  'ĩ': 'i',
  'ī': 'i',
  'ĭ': 'i',
  'į': 'i',
  'ı': 'i',
  'ĵ': 'j',
  'ķ': 'k',
  'ł': 'l',
  'ľ': 'l',
  'ļ': 'l',
  'ĺ': 'l',
  'ń': 'n',
  'ň': 'n',
  'ņ': 'n',
  'ø': 'o',
  'ō': 'o',
  'ŏ': 'o',
  'ő': 'o',
  'ř': 'r',
  'ŕ': 'r',
  'ŗ': 'r',
  'ś': 's',
  'š': 's',
  'ş': 's',
  'ș': 's',
  'ŝ': 's',
  'ť': 't',
  'ţ': 't',
  'ț': 't',
  'ŧ': 't',
  'ũ': 'u',
  'ū': 'u',
  'ŭ': 'u',
  'ů': 'u',
  'ű': 'u',
  'ų': 'u',
  'ŵ': 'w',
  'ý': 'y',
  'ÿ': 'y',
  'ŷ': 'y',
  'ź': 'z',
  'ž': 'z',
  'ż': 'z',
};

final _acentos = RegExp('[${_sinAcento.keys.join()}]');

/// Lo que hay que buscar en una [claveBusqueda] para hallar [clave], que
/// también lo es: «strasse» encuentra «Straße» y al revés. Casi siempre es
/// la propia cadena, que se busca más deprisa que una expresión regular.
Pattern patronClave(String clave) => !_dobles.hasMatch(clave)
    ? clave
    : RegExp(
        clave.splitMapJoin(
          _dobles,
          onMatch: (letras) => switch (letras[0]!) {
            'ß' || 'ss' => '(?:ß|ss)',
            'æ' || 'ae' => '(?:æ|ae)',
            _ => '(?:œ|oe)',
          },
          onNonMatch: RegExp.escape,
        ),
      );

final _dobles = RegExp('ß|ss|æ|ae|œ|oe');
