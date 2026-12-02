import 'package:flutter/widgets.dart';

enum TipoSugerencia { nota, etiqueta }

/// Lo que se está escribiendo y admite sugerencias: el título tras `[[` o la
/// etiqueta tras `#`. [inicio] es donde empieza ese texto.
typedef DisparoSugerencia = ({
  TipoSugerencia tipo,
  int inicio,
  String consulta,
});

/// Sugerencias al escribir un enlace a otra nota o una etiqueta. Solo decide
/// qué ofrecer y cómo queda el texto; la lista la pinta el editor.
abstract final class Autocompletado {
  static const maximo = 6;
  static const _largoMaximo = 80;

  static final _etiqueta = RegExp(
    r'(?:^|\s)#([\p{L}\p{N}_/-]+)$',
    unicode: true,
  );
  static final _valla = RegExp(r'^ {0,3}(`{3,}|~{3,})', multiLine: true);

  /// Nulo si el cursor no está tras `[[` o `#`, o si está dentro de código.
  static DisparoSugerencia? disparo(TextEditingValue valor) {
    final seleccion = valor.selection;
    if (!seleccion.isValid || !seleccion.isCollapsed) return null;
    final cursor = seleccion.extentOffset;
    final texto = valor.text;
    if (cursor > texto.length) return null;
    final principio = cursor == 0 ? 0 : texto.lastIndexOf('\n', cursor - 1) + 1;
    final linea = texto.substring(principio, cursor);

    DisparoSugerencia? hallado;
    final corchetes = linea.lastIndexOf('[[');
    if (corchetes >= 0) {
      final consulta = linea.substring(corchetes + 2);
      // Tras la barra se escribe el alias, que es texto libre.
      if (!consulta.contains(RegExp(r'[\[\]|]')) &&
          consulta.length <= _largoMaximo) {
        hallado = (
          tipo: TipoSugerencia.nota,
          inicio: principio + corchetes + 2,
          consulta: consulta,
        );
      }
    }
    if (hallado == null) {
      final etiqueta = _etiqueta.firstMatch(linea)?[1];
      if (etiqueta != null && etiqueta.length <= _largoMaximo) {
        hallado = (
          tipo: TipoSugerencia.etiqueta,
          inicio: cursor - etiqueta.length,
          consulta: etiqueta,
        );
      }
    }
    if (hallado == null) return null;
    // Dentro del código, `[[` y `#` no son enlaces ni etiquetas.
    final antes = linea.substring(0, hallado.inicio - principio);
    if ('`'.allMatches(antes).length.isOdd) return null;
    if (_valla.allMatches(texto.substring(0, principio)).length.isOdd) {
      return null;
    }
    return hallado;
  }

  static const _sinAcento = {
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
  static final _acentos = RegExp('[${_sinAcento.keys.join()}]');

  /// Sin mayúsculas ni acentos: «cafe» encuentra «Café».
  static String clave(String texto) => texto.toLowerCase().replaceAllMapped(
    _acentos,
    (letra) => _sinAcento[letra[0]]!,
  );

  /// Las que empiezan por la consulta preceden a las que solo la contienen;
  /// dentro de cada grupo se conserva el orden recibido.
  static List<String> filtrar(Iterable<String> candidatas, String consulta) {
    final buscada = clave(consulta.trim());
    if (buscada.isEmpty) return candidatas.take(maximo).toList();
    final palabras = buscada.split(RegExp(r'\s+'));
    final alPrincipio = <String>[];
    final dentro = <String>[];
    for (final candidata in candidatas) {
      final propia = clave(candidata);
      if (propia.startsWith(buscada)) {
        alPrincipio.add(candidata);
      } else if (palabras.every(propia.contains)) {
        dentro.add(candidata);
      }
    }
    return [...alPrincipio, ...dentro].take(maximo).toList();
  }

  /// Sustituye lo escrito por [elegida] y deja el cursor detrás. Un enlace se
  /// cierra con `]]`, salvo que ya lo esté.
  static TextEditingValue aceptar(
    TextEditingValue valor,
    DisparoSugerencia disparo,
    String elegida,
  ) {
    final cursor = valor.selection.extentOffset;
    final texto = valor.text;
    var insertado = elegida;
    var salto = 0;
    if (disparo.tipo == TipoSugerencia.nota) {
      if (texto.startsWith(']]', cursor)) {
        salto = 2;
      } else {
        insertado = '$elegida]]';
      }
    }
    return TextEditingValue(
      text: texto.replaceRange(disparo.inicio, cursor, insertado),
      selection: TextSelection.collapsed(
        offset: disparo.inicio + insertado.length + salto,
      ),
    );
  }
}
