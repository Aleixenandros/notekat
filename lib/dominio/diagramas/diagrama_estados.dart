import 'diagrama.dart';
import 'diagrama_flujo.dart';

final _paso = RegExp(
  r'^(\[\*\]|[\p{L}\p{N}_.-]+?)\s*-->\s*(\[\*\]|[\p{L}\p{N}_.-]+)(?:\s*:\s*(.*))?$',
  unicode: true,
);
final _descripcion = RegExp(r'^([\p{L}\p{N}_.-]+)\s*:\s*(.+)$', unicode: true);
final _alias = RegExp(
  r'^state\s+"([^"]*)"\s+as\s+([\p{L}\p{N}_.-]+)\s*(\{)?$',
  unicode: true,
);
final _estado = RegExp(
  r'^state\s+([\p{L}\p{N}_.-]+)\s*(?:(\{)|<<(\w+)>>)?$',
  unicode: true,
);
final _suelto = RegExp(r'^[\p{L}\p{N}_.-]+$', unicode: true);

/// `stateDiagram`: se coloca como un diagrama de flujo.
DibujoDiagrama leerEstados(String cabecera, List<String> lineas, Medidas m) {
  if (cabecera.isNotEmpty) throw DiagramaNoAdmitido(cabecera);
  final flujo = DiagramaFlujo('TB');

  // `[*]` es el principio o el final según el lado, y propio de cada estado
  // compuesto.
  String extremo(String id, {required bool origen}) {
    if (id != '[*]') return flujo.nodo(id, formaNueva: FormaNodo.redondeado).id;
    return flujo
        .nodo(
          '[*]${origen ? 'inicio' : 'fin'}${flujo.actual.id}',
          texto: '',
          forma: origen ? FormaNodo.inicio : FormaNodo.fin,
        )
        .id;
  }

  for (final linea in lineas) {
    if (linea == '}') {
      flujo.cerrarGrupo();
    } else if (linea.startsWith('direction ')) {
      flujo.actual.direccion = DiagramaFlujo.direccionDe(
        linea.substring('direction '.length),
      );
    } else if (linea.startsWith('classDef ') ||
        linea.startsWith('class ') ||
        linea == 'hide empty description') {
      continue;
    } else if (linea.startsWith('note ')) {
      throw DiagramaNoAdmitido(linea);
    } else if (_paso.firstMatch(linea) case final p?) {
      final de = extremo(p[1]!, origen: true);
      flujo.unir(
        de,
        extremo(p[2]!, origen: false),
        texto: textoMermaid(p[3] ?? ''),
      );
    } else if (_alias.firstMatch(linea) case final a?) {
      if (a[3] != null) {
        flujo.abrirGrupo(a[2]!, textoMermaid(a[1]!));
      } else {
        flujo.nodo(
          a[2]!,
          texto: textoMermaid(a[1]!),
          forma: FormaNodo.redondeado,
        );
      }
    } else if (_estado.firstMatch(linea) case final e?) {
      if (e[2] != null) {
        flujo.abrirGrupo(e[1]!, e[1]!);
        continue;
      }
      switch (e[3]) {
        case null:
          flujo.nodo(e[1]!, formaNueva: FormaNodo.redondeado);
        case 'choice':
          flujo.nodo(e[1]!, texto: '', forma: FormaNodo.eleccion);
        case 'fork' || 'join':
          flujo.nodo(e[1]!, texto: '', forma: FormaNodo.barra);
        default:
          throw DiagramaNoAdmitido(linea);
      }
    } else if (_descripcion.firstMatch(linea) case final d?) {
      flujo.nodo(
        d[1]!,
        texto: textoMermaid(d[2]!),
        forma: FormaNodo.redondeado,
      );
    } else if (_suelto.hasMatch(linea)) {
      flujo.nodo(linea, formaNueva: FormaNodo.redondeado);
    } else {
      throw DiagramaNoAdmitido(linea);
    }
  }
  return flujo.colocar(m);
}
