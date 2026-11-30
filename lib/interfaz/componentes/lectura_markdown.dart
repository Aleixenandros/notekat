// Compatibilidad con el renderizador Markdown hasta su migración a material_ui.
// ignore_for_file: deprecated_member_use

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;

/// Bloques de código que pasan a la línea siguiente en lugar de recortarse.
class CodigoAjustado extends MarkdownElementBuilder {
  CodigoAjustado(this.estilo);
  final TextStyle estilo;

  @override
  Widget visitText(md.Text text, TextStyle? preferredStyle) => Padding(
    padding: const EdgeInsets.all(16),
    child: SizedBox(
      width: double.infinity,
      child: SelectableText(
        text.text.endsWith('\n')
            ? text.text.substring(0, text.text.length - 1)
            : text.text,
        style: estilo,
      ),
    ),
  );
}

/// Reparte el ancho como una tabla HTML: según el contenido de cada columna y
/// sin partir palabras. Si ni así cabe, la tabla se desplaza en horizontal.
class AnchoColumna extends IntrinsicColumnWidth {
  const AnchoColumna(this.disponible);
  final double disponible;

  /// Una palabra más larga que esto sí se parte.
  static const _palabraMaxima = 220.0;

  /// El texto seleccionable reserva sitio para el cursor al componer líneas.
  static const _cursor = 4.0;

  double _ancho(Iterable<RenderBox> celdas) {
    final tabla = celdas.firstOrNull?.parent;
    if (tabla is! RenderTable || !disponible.isFinite) {
      return super.maxIntrinsicWidth(celdas, double.infinity);
    }
    // Dentro de citas y listas el espacio es menor que el de la nota.
    var espacio = disponible;
    for (RenderObject? r = tabla.parent; r != null; r = r.parent) {
      if (r is RenderBox && r.constraints.hasBoundedWidth) {
        espacio = math.min(espacio, r.constraints.maxWidth - 1);
        break;
      }
    }
    (double, double) medir(Iterable<RenderBox> columna) {
      var minimo = 0.0, maximo = 0.0;
      for (final celda in columna) {
        minimo = math.max(minimo, celda.getMinIntrinsicWidth(double.infinity));
        maximo = math.max(maximo, celda.getMaxIntrinsicWidth(double.infinity));
      }
      minimo = math.min(minimo + _cursor, _palabraMaxima);
      return (minimo, math.max(minimo, maximo + _cursor));
    }

    var minimos = 0.0, maximos = 0.0;
    for (var i = 0; i < tabla.columns; i++) {
      final (minimo, maximo) = medir(tabla.column(i));
      minimos += minimo;
      maximos += maximo;
    }
    final (minimo, maximo) = medir(celdas);
    if (maximos <= 0) return 0;
    if (maximos <= espacio) return maximo * espacio / maximos;
    if (minimos >= espacio) return minimo;
    return minimo +
        (maximo - minimo) * (espacio - minimos) / (maximos - minimos);
  }

  @override
  double minIntrinsicWidth(Iterable<RenderBox> cells, double containerWidth) =>
      _ancho(cells);

  @override
  double maxIntrinsicWidth(Iterable<RenderBox> cells, double containerWidth) =>
      _ancho(cells);

  @override
  bool operator ==(Object other) =>
      other is AnchoColumna && other.disponible == disponible;

  @override
  int get hashCode => disponible.hashCode;
}
