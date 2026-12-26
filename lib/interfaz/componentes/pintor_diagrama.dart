// ignore_for_file: deprecated_member_use
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../dominio/diagramas/diagrama.dart';

/// Los colores de un diagrama.
class ColoresDiagrama {
  const ColoresDiagrama(this.tonos, this.sectores);
  final Map<TonoDibujo, Color> tonos;
  final List<Color> sectores;

  /// Los del tema de la aplicación, sobre el fondo de un bloque de código.
  factory ColoresDiagrama.de(BuildContext context, Color fondo) {
    final tema = Theme.of(context);
    final c = tema.colorScheme;
    final oscuro = tema.brightness == Brightness.dark;
    Color sobre(Color color, double cuanto) =>
        Color.alphaBlend(color.withValues(alpha: cuanto), fondo);
    return ColoresDiagrama({
      TonoDibujo.fondo: fondo,
      TonoDibujo.nodo: sobre(c.primary, oscuro ? .2 : .12),
      TonoDibujo.borde: c.primary,
      TonoDibujo.texto: c.onSurface,
      TonoDibujo.linea: c.onSurfaceVariant,
      TonoDibujo.grupo: sobre(c.onSurface, .05),
      TonoDibujo.bordeGrupo: c.outline,
      TonoDibujo.nota: oscuro
          ? const Color(0xFF4A4020)
          : const Color(0xFFFFF4C2),
      TonoDibujo.bordeNota: oscuro
          ? const Color(0xFF9C8638)
          : const Color(0xFFC9A93B),
    }, oscuro ? _sectoresOscuros : _sectoresClaros);
  }

  /// Los de los documentos exportados, siempre sobre blanco.
  static const documento = ColoresDiagrama({
    TonoDibujo.fondo: Color(0xFFFFFFFF),
    TonoDibujo.nodo: Color(0xFFEFEAF9),
    TonoDibujo.borde: Color(0xFF7051B8),
    TonoDibujo.texto: Color(0xFF1F1B24),
    TonoDibujo.linea: Color(0xFF5B5563),
    TonoDibujo.grupo: Color(0xFFF7F6F9),
    TonoDibujo.bordeGrupo: Color(0xFFA9A4B0),
    TonoDibujo.nota: Color(0xFFFFF4C2),
    TonoDibujo.bordeNota: Color(0xFFC9A93B),
  }, _sectoresClaros);

  static const _sectoresClaros = [
    Color(0xFF3B6FD4),
    Color(0xFFE08A2B),
    Color(0xFF2F9E7B),
    Color(0xFFC94F6D),
    Color(0xFF8A63D2),
    Color(0xFFB59A1E),
    Color(0xFF2B9DB8),
    Color(0xFF8C6A56),
  ];
  static const _sectoresOscuros = [
    Color(0xFF7DA6F5),
    Color(0xFFF2AE66),
    Color(0xFF69CFAC),
    Color(0xFFEE8CA3),
    Color(0xFFB79AF0),
    Color(0xFFDCC45A),
    Color(0xFF6CCBE0),
    Color(0xFFBF9E8B),
  ];

  Color? relleno(FiguraDibujo figura) => figura.sector != null
      ? sectores[figura.sector! % sectores.length]
      : tonos[figura.relleno];

  @override
  bool operator ==(Object other) =>
      other is ColoresDiagrama &&
      identical(other.sectores, sectores) &&
      tonos.entries.every((e) => other.tonos[e.key] == e.value);

  @override
  int get hashCode => Object.hashAll(tonos.values);
}

abstract final class PinturaDiagrama {
  static TextStyle _estilo(double tamano, bool negrita, [Color? color]) =>
      TextStyle(
        fontFamily: 'Inter',
        fontSize: tamano,
        fontWeight: negrita ? FontWeight.w600 : FontWeight.w400,
        height: 1.2,
        letterSpacing: 0,
        color: color,
      );

  /// Lo que ocupa un texto con la letra de la aplicación.
  static double medir(
    String texto, {
    double tamano = Medidas.letra,
    bool negrita = false,
  }) {
    final pintor = TextPainter(
      text: TextSpan(text: texto, style: _estilo(tamano, negrita)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final ancho = pintor.width;
    pintor.dispose();
    return ancho;
  }

  static DibujoDiagrama? leer(String codigo) => Diagrama.leer(codigo, medir);

  static void pintar(
    Canvas canvas,
    DibujoDiagrama dibujo,
    ColoresDiagrama colores,
  ) {
    for (final elemento in dibujo.elementos) {
      switch (elemento) {
        case FiguraDibujo():
          final trazado = _trazado(elemento.pasos);
          if (colores.relleno(elemento) case final color?) {
            canvas.drawPath(trazado, Paint()..color = color);
          }
          if (colores.tonos[elemento.trazo] case final color?) {
            canvas.drawPath(
              elemento.discontinua ? _discontinuo(trazado) : trazado,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = elemento.grosor
                ..strokeJoin = StrokeJoin.round
                ..color = color,
            );
          }
        case TextoDibujo():
          final pintor = TextPainter(
            text: TextSpan(
              text: elemento.texto,
              style: _estilo(
                elemento.tamano,
                elemento.negrita,
                colores.tonos[elemento.tono],
              ),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 1,
          )..layout();
          pintor.paint(
            canvas,
            Offset(
              elemento.alInicio ? elemento.x : elemento.x - pintor.width / 2,
              elemento.y - pintor.height / 2,
            ),
          );
          pintor.dispose();
      }
    }
  }

  static Path _trazado(List<Paso> pasos) {
    final trazado = Path();
    for (final (:orden, :puntos) in pasos) {
      switch (orden) {
        case 'M':
          trazado.moveTo(puntos[0].x, puntos[0].y);
        case 'L':
          trazado.lineTo(puntos[0].x, puntos[0].y);
        case 'C':
          trazado.cubicTo(
            puntos[0].x,
            puntos[0].y,
            puntos[1].x,
            puntos[1].y,
            puntos[2].x,
            puntos[2].y,
          );
        case 'Z':
          trazado.close();
      }
    }
    return trazado;
  }

  static Path _discontinuo(Path entero) {
    final trozos = Path();
    for (final tramo in entero.computeMetrics()) {
      for (var d = 0.0; d < tramo.length; d += 8) {
        trozos.addPath(tramo.extractPath(d, d + 4.5), Offset.zero);
      }
    }
    return trozos;
  }

  /// El dibujo como PNG, a [escala] puntos por unidad, sobre blanco.
  static Future<Uint8List> png(
    DibujoDiagrama dibujo, {
    double escala = 3,
  }) async {
    // Los móviles no crean imágenes de más de unos miles de puntos de lado.
    final mayor = dibujo.ancho > dibujo.alto ? dibujo.ancho : dibujo.alto;
    final e = mayor * escala > 6000 ? 6000 / mayor : escala;
    final grabador = ui.PictureRecorder();
    final canvas = Canvas(grabador)
      ..scale(e)
      ..drawRect(
        Rect.fromLTWH(0, 0, dibujo.ancho, dibujo.alto),
        Paint()..color = const Color(0xFFFFFFFF),
      );
    pintar(canvas, dibujo, ColoresDiagrama.documento);
    final imagen = await grabador.endRecording().toImage(
      (dibujo.ancho * e).ceil(),
      (dibujo.alto * e).ceil(),
    );
    try {
      final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
      return datos!.buffer.asUint8List();
    } finally {
      imagen.dispose();
    }
  }

  /// El dibujo como SVG, para los documentos.
  static String svg(DibujoDiagrama dibujo) {
    const colores = ColoresDiagrama.documento;
    String n(double v) {
      final corto = v.toStringAsFixed(2);
      return corto.contains('.')
          ? corto.replaceFirst(RegExp(r'\.?0+$'), '')
          : corto;
    }

    String color(Color? c) => c == null
        ? 'none'
        : '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
    String escapar(String s) => s
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;');
    final (w, h) = (n(dibujo.ancho), n(dibujo.alto));
    final salida = StringBuffer(
      '<svg xmlns="http://www.w3.org/2000/svg" width="$w" height="$h" '
      'viewBox="0 0 $w $h" role="img" '
      'aria-label="${escapar(dibujo.descripcion)}">',
    );
    for (final elemento in dibujo.elementos) {
      switch (elemento) {
        case FiguraDibujo():
          final d = [
            for (final (:orden, :puntos) in elemento.pasos)
              '$orden${puntos.map((p) => '${n(p.x)} ${n(p.y)}').join(' ')}',
          ].join();
          final trazo = colores.tonos[elemento.trazo];
          salida.write(
            '<path d="$d" fill="${color(colores.relleno(elemento))}"'
            '${trazo == null ? '' : ' stroke="${color(trazo)}" stroke-width="${n(elemento.grosor)}"'}'
            '${elemento.discontinua ? ' stroke-dasharray="4.5 3.5"' : ''}/>',
          );
        case TextoDibujo():
          // La línea base, a un tercio de la letra bajo el centro.
          salida.write(
            '<text x="${n(elemento.x)}" '
            'y="${n(elemento.y + elemento.tamano * .35)}" '
            'font-family="Inter, system-ui, sans-serif" '
            'font-size="${n(elemento.tamano)}"'
            '${elemento.negrita ? ' font-weight="600"' : ''}'
            '${elemento.alInicio ? '' : ' text-anchor="middle"'} '
            'fill="${color(colores.tonos[elemento.tono])}">'
            '${escapar(elemento.texto)}</text>',
          );
      }
    }
    return (salida..write('</svg>')).toString();
  }
}

class PintorDiagrama extends CustomPainter {
  const PintorDiagrama(this.dibujo, this.colores);
  final DibujoDiagrama dibujo;
  final ColoresDiagrama colores;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / dibujo.ancho, size.height / dibujo.alto);
    PinturaDiagrama.pintar(canvas, dibujo, colores);
  }

  @override
  bool shouldRepaint(PintorDiagrama anterior) =>
      anterior.dibujo != dibujo || anterior.colores != colores;
}
