// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Numera las líneas del texto, no las visuales: una línea larga que ocupa
/// varios renglones lleva un solo número, junto al primero.
class NumerosLinea extends StatelessWidget {
  const NumerosLinea({
    super.key,
    required this.texto,
    required this.campo,
    required this.desplazamiento,
    required this.estilo,
    required this.color,
    required this.colorActual,
  });
  final TextEditingController texto;

  /// Clave que envuelve el campo de edición, de donde salen las posiciones.
  final GlobalKey campo;
  final ScrollController desplazamiento;
  final TextStyle estilo;
  final Color color;
  final Color colorActual;

  static const _margen = 18.0;

  static double ancho(BuildContext context, String texto, TextStyle estilo) {
    final cifras = '${'\n'.allMatches(texto).length + 1}'.length.clamp(2, 9);
    return MediaQuery.textScalerOf(context).scale(estilo.fontSize!) *
            .62 *
            cifras +
        _margen;
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: ancho(context, texto.text, estilo),
      child: Builder(
        builder: (context) => CustomPaint(
          size: Size.infinite,
          painter: _PintorNumeros(this, MediaQuery.textScalerOf(context), () {
            final caja = context.findRenderObject();
            return caja is RenderBox ? caja : null;
          }),
        ),
      ),
    ),
  );
}

class _PintorNumeros extends CustomPainter {
  _PintorNumeros(this.datos, this.escala, this.caja)
    : super(repaint: Listenable.merge([datos.texto, datos.desplazamiento]));
  final NumerosLinea datos;
  final TextScaler escala;
  final RenderBox? Function() caja;

  RenderEditable? get _editable {
    RenderEditable? encontrado;
    void visitar(RenderObject objeto) {
      if (encontrado != null) return;
      if (objeto is RenderEditable) {
        encontrado = objeto;
      } else {
        objeto.visitChildren(visitar);
      }
    }

    final raiz = datos.campo.currentContext?.findRenderObject();
    if (raiz != null) visitar(raiz);
    return encontrado;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final editable = _editable;
    final propia = caja();
    if (editable == null || propia == null || !editable.hasSize) return;
    final texto = datos.texto.text;
    // El campo se actualiza un fotograma después que su controlador.
    if (editable.plainText != texto) return;
    final origen = propia.globalToLocal(editable.localToGlobal(Offset.zero)).dy;
    final visible = canvas.getLocalClipBounds();
    final cursor = datos.texto.selection.extentOffset;
    for (final linea in lineasTexto(
      editable,
      desde: visible.top - origen,
      hasta: visible.bottom - origen,
    )) {
      final pintor = TextPainter(
        text: TextSpan(
          text: '${linea.numero}',
          style: datos.estilo.copyWith(
            color: cursor >= linea.inicio && cursor <= linea.fin
                ? datos.colorActual
                : datos.color,
          ),
        ),
        textDirection: TextDirection.ltr,
        textScaler: escala,
      )..layout();
      pintor.paint(
        canvas,
        Offset(
          size.width - NumerosLinea._margen - pintor.width,
          origen + linea.centro - pintor.height / 2,
        ),
      );
      pintor.dispose();
    }
  }

  @override
  bool shouldRepaint(_PintorNumeros anterior) => true;
}

typedef LineaTexto = ({int numero, int inicio, int fin, double centro});

/// Líneas cuyo primer renglón está entre [desde] y [hasta].
Iterable<LineaTexto> lineasTexto(
  RenderEditable editable, {
  required double desde,
  required double hasta,
}) sync* {
  final texto = editable.plainText;
  var inicio = 0;
  for (var numero = 1; ; numero++) {
    final salto = texto.indexOf('\n', inicio);
    final fin = salto < 0 ? texto.length : salto;
    final renglon = editable.getLocalRectForCaret(TextPosition(offset: inicio));
    if (renglon.top > hasta) return;
    if (renglon.bottom >= desde) {
      yield (
        numero: numero,
        inicio: inicio,
        fin: fin,
        centro: renglon.center.dy,
      );
    }
    if (salto < 0) return;
    inicio = salto + 1;
  }
}
