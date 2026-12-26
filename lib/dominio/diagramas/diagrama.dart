import 'diagrama_estados.dart';
import 'diagrama_flujo.dart';
import 'diagrama_secuencia.dart';
import 'diagrama_tarta.dart';
import 'dibujo.dart';

export 'dibujo.dart';

/// Los diagramas escritos en Mermaid que Notekat dibuja: flujo, secuencia,
/// estados y tarta. Lo hace la propia aplicación, sin navegador ni servicios.
abstract final class Diagrama {
  static const lenguaje = 'mermaid';

  /// Con textos enormes se prefiere enseñar el código.
  static const maximoTexto = 20000;

  /// El dibujo de [codigo], o nulo si no se entiende entero. Nunca se dibuja
  /// a medias: un diagrama al que le falta algo engaña más que su código.
  static DibujoDiagrama? leer(String codigo, MedirTexto medir) {
    if (codigo.length > maximoTexto) return null;
    final lineas = _lineas(codigo);
    if (lineas.isEmpty) return null;
    final medidas = Medidas(medir);
    final cabecera = lineas.first;
    final resto = lineas.sublist(1);
    try {
      final tipo = RegExp(r'^[A-Za-z][\w-]*').firstMatch(cabecera)?[0] ?? '';
      final detras = cabecera.substring(tipo.length).trim();
      return switch (tipo) {
        'graph' || 'flowchart' => DiagramaFlujo.leer(detras, resto, medidas),
        'stateDiagram' ||
        'stateDiagram-v2' => leerEstados(detras, resto, medidas),
        'sequenceDiagram' => DiagramaSecuencia.leer(detras, resto, medidas),
        'pie' => leerTarta(detras, resto, medidas),
        _ => null,
      };
    } on DiagramaNoAdmitido {
      return null;
    }
  }

  /// Las líneas con contenido, sin comentarios ni cabecera de ajustes.
  static List<String> _lineas(String codigo) {
    var lineas = codigo.split(RegExp(r'\r\n?|\n'));
    final primera = lineas.indexWhere((l) => l.trim().isNotEmpty);
    if (primera < 0) return const [];
    if (lineas[primera].trim() == '---') {
      final cierre = lineas.indexWhere((l) => l.trim() == '---', primera + 1);
      if (cierre < 0) return const [];
      lineas = lineas.sublist(cierre + 1);
    }
    return [
      for (final linea in lineas)
        if (linea.trim() case final limpia
            when limpia.isNotEmpty && !limpia.startsWith('%%'))
          limpia,
    ];
  }
}

final _salto = RegExp(r'<br\s*/?>|\\n', caseSensitive: false);
final _etiqueta = RegExp(r'</?[A-Za-z][^<>]*>');
final _entidad = RegExp(r'[#&](\w+);');

/// Los iconos de Font Awesome, que no se dibujan: `fa:fa-car`.
final _icono = RegExp(r'\bfa[bklrs]?:fa-[\w-]+\s*');

/// Un texto de Mermaid tal como se lee: sin comillas, etiquetas ni entidades.
String textoMermaid(String texto) {
  var limpio = texto.trim();
  if (limpio.length >= 2 && limpio.startsWith('"') && limpio.endsWith('"')) {
    limpio = limpio.substring(1, limpio.length - 1).trim();
  }
  if (limpio.length >= 2 && limpio.startsWith('`') && limpio.endsWith('`')) {
    limpio = limpio
        .substring(1, limpio.length - 1)
        .replaceAllMapped(RegExp(r'(\*\*|\*|_)(?=\S)(.+?)\1'), (m) => m[2]!);
  }
  return limpio
      .replaceAll(_salto, '\n')
      .replaceAll(_etiqueta, '')
      .replaceAll(_icono, '')
      .replaceAllMapped(_entidad, (m) {
        final nombre = m[1]!;
        final numero = int.tryParse(nombre);
        if (numero != null && numero >= 32 && numero <= 0x10FFFF) {
          return String.fromCharCode(numero);
        }
        return switch (nombre) {
          'quot' => '"',
          'amp' => '&',
          'lt' => '<',
          'gt' => '>',
          'nbsp' => ' ',
          _ => m[0]!,
        };
      })
      .trim();
}
