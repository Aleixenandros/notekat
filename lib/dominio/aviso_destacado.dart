import 'package:markdown/markdown.dart' as md;

import '../idiomas/gestor_idiomas.dart';

/// Las clases de aviso, cada una con su nombre y con las palabras que la
/// piden, en castellano y como las escriben otros programas.
enum ClaseAviso {
  nota('Nota', 'note', ['nota', 'note', 'info', 'informacion', 'información']),
  resumen('Resumen', 'abstract', ['resumen', 'abstract', 'summary', 'tldr']),
  pendiente('Pendiente', 'todo', ['pendiente', 'tarea', 'todo']),
  consejo('Consejo', 'tip', ['consejo', 'tip', 'hint', 'truco']),
  importante('Importante', 'important', ['importante', 'important']),
  hecho('Hecho', 'success', [
    'hecho',
    'success',
    'check',
    'done',
    'exito',
    'éxito',
  ]),
  pregunta('Pregunta', 'question', [
    'pregunta',
    'question',
    'help',
    'faq',
    'duda',
  ]),
  atencion('Atención', 'warning', [
    'atencion',
    'atención',
    'aviso',
    'warning',
    'caution',
    'attention',
    'cuidado',
  ]),
  peligro('Peligro', 'danger', [
    'peligro',
    'danger',
    'error',
    'failure',
    'fail',
    'missing',
    'bug',
    'fallo',
  ]),
  ejemplo('Ejemplo', 'example', ['ejemplo', 'example']),
  cita('Cita', 'quote', ['cita', 'quote', 'cite']);

  const ClaseAviso(this.nombre, this.escrita, this.palabras);

  /// En castellano: quien lo muestra lo traduce.
  final String nombre;

  /// La que se escribe al insertarlo: la entienden también otros programas.
  final String escrita;
  final List<String> palabras;

  /// La que pide [palabra]. Una desconocida se ve como una nota.
  static ClaseAviso de(String palabra) {
    final buscada = palabra.trim().toLowerCase();
    return values.firstWhere(
      (clase) => clase.palabras.contains(buscada),
      orElse: () => nota,
    );
  }
}

/// Las citas, y las que empiezan por `[!tipo]`: un aviso destacado, con su
/// título en la misma línea y, si acaba en `-` o `+`, plegable.
///
/// El aviso sigue siendo una cita con el título en negrita, que es como sale
/// donde no se dibuja el recuadro: al exportar a PDF o a Word.
class CitaOAviso extends md.BlockquoteSyntax {
  const CitaOAviso();

  /// La clase del aviso, en los atributos de la cita.
  static const atributo = 'aviso';

  /// `-` si empieza plegado y `+` si se puede plegar.
  static const plegado = 'plegado';

  static final _primera = RegExp(
    r'^ {0,3}>[ \t]?[ \t]*\[!([\p{L}\p{N}_ -]+)\]([-+]?)(?:[ \t]+(.*?))?[ \t]*$',
    unicode: true,
  );

  @override
  md.Node parse(md.BlockParser parser) {
    final aviso = _primera.firstMatch(parser.current.content);
    if (aviso == null) return super.parse(parser);
    final hijos = md.BlockParser(
      parseChildLines(parser).sublist(1),
      parser.document,
    ).parseLines(parentSyntax: this);
    final clase = ClaseAviso.de(aviso[1]!);
    final titulo = aviso[3] ?? '';
    return md.Element('blockquote', [
        md.Element('p', [
          md.Element('strong', [
            // Sin analizar todavía: lo hace el documento, con los enlaces y
            // el formato que lleve.
            md.UnparsedContent(titulo.isEmpty ? t(clase.nombre) : titulo),
          ]),
        ]),
        ...hijos,
      ])
      ..attributes[atributo] = clase.name
      ..attributes.addAll({if (aviso[2]!.isNotEmpty) plegado: aviso[2]!});
  }
}
