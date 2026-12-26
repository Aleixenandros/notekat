import 'package:markdown/markdown.dart' as md;

import '../dominio/coloreado_codigo.dart';
import '../dominio/diagramas/diagrama.dart';
import '../interfaz/componentes/pintor_diagrama.dart';

export '../dominio/diagramas/diagrama.dart';
export '../interfaz/componentes/pintor_diagrama.dart';

/// Si [nodo] es un bloque de código escrito en Mermaid.
bool esDiagrama(md.Node nodo) =>
    nodo is md.Element &&
    nodo.tag == 'pre' &&
    ColoreadoCodigo.lenguaje(
          (nodo.children ?? const <md.Node>[])
              .whereType<md.Element>()
              .firstOrNull
              ?.attributes['class'],
        ) ==
        Diagrama.lenguaje;

/// El dibujo de un bloque `mermaid`. Nulo si [nodo] es otra cosa o si pide
/// algo que Notekat no dibuja: entonces se exporta su código.
DibujoDiagrama? diagramaDe(md.Node nodo) =>
    esDiagrama(nodo) ? PinturaDiagrama.leer(nodo.textContent) : null;
