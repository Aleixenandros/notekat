import 'dart:math' as math;

/// El color de cada parte de un diagrama; quien lo pinta decide cuál es.
enum TonoDibujo {
  fondo,
  nodo,
  borde,
  texto,
  linea,
  grupo,
  bordeGrupo,
  nota,
  bordeNota,
}

/// Un punto de una figura.
typedef Punto = ({double x, double y});

/// Un paso de un trazado: `M` y `L` llevan un punto, `C` lleva tres y `Z`,
/// que lo cierra, ninguno.
typedef Paso = ({String orden, List<Punto> puntos});

sealed class ElementoDibujo {
  const ElementoDibujo();
}

class FiguraDibujo extends ElementoDibujo {
  const FiguraDibujo(
    this.pasos, {
    this.relleno,
    this.trazo,
    this.grosor = 1.3,
    this.discontinua = false,
    this.sector,
  });
  final List<Paso> pasos;
  final TonoDibujo? relleno;
  final TonoDibujo? trazo;
  final double grosor;
  final bool discontinua;

  /// El número de sector de una tarta: su relleno sale de otra paleta.
  final int? sector;
}

/// Una línea de texto. [x] es su centro o, con [alInicio], donde empieza;
/// [y] es siempre el centro.
class TextoDibujo extends ElementoDibujo {
  const TextoDibujo(
    this.texto,
    this.x,
    this.y, {
    this.tamano = Medidas.letra,
    this.negrita = false,
    this.alInicio = false,
    this.tono = TonoDibujo.texto,
  });
  final String texto;
  final double x;
  final double y;
  final double tamano;
  final bool negrita;
  final bool alInicio;
  final TonoDibujo tono;
}

/// Un diagrama ya colocado, listo para pintar en cualquier formato.
class DibujoDiagrama {
  const DibujoDiagrama({
    required this.ancho,
    required this.alto,
    required this.elementos,
    required this.descripcion,
  });
  final double ancho;
  final double alto;
  final List<ElementoDibujo> elementos;

  /// Sus textos en orden, para quien no lo ve.
  final String descripcion;
}

/// Lo que ocupa una línea de texto de ancho.
typedef MedirTexto = double Function(
  String texto, {
  double tamano,
  bool negrita,
});

/// El diagrama pide algo que Notekat no dibuja. Nunca llega a la interfaz:
/// en su lugar se enseña el código.
class DiagramaNoAdmitido implements Exception {
  const DiagramaNoAdmitido(this.motivo);
  final String motivo;

  @override
  String toString() => 'DiagramaNoAdmitido: $motivo';
}

/// Texto partido en líneas, con su medida.
class BloqueTexto {
  BloqueTexto(this.lineas, this.ancho, this.tamano, {this.negrita = false});
  final List<String> lineas;
  final double ancho;
  final double tamano;
  final bool negrita;

  double get alto => lineas.length * tamano * Medidas.interlineado;

  Iterable<TextoDibujo> centrado(
    double x,
    double y, {
    TonoDibujo tono = TonoDibujo.texto,
  }) sync* {
    final paso = tamano * Medidas.interlineado;
    for (final (i, linea) in lineas.indexed) {
      yield TextoDibujo(
        linea,
        x,
        y - alto / 2 + paso * (i + .5),
        tamano: tamano,
        negrita: negrita,
        tono: tono,
      );
    }
  }
}

class Medidas {
  const Medidas(this.medir);
  final MedirTexto medir;

  static const letra = 13.0;
  static const letraMenor = 12.0;
  static const interlineado = 1.35;

  /// Parte [texto] por sus saltos y por las palabras que no caben.
  BloqueTexto bloque(
    String texto, {
    double maximo = 200,
    double tamano = letra,
    bool negrita = false,
  }) {
    double mide(String s) => medir(s, tamano: tamano, negrita: negrita);
    final lineas = <String>[];
    for (final parrafo in texto.split('\n')) {
      var linea = '';
      for (final palabra in parrafo.trim().split(RegExp(r'\s+'))) {
        final junta = linea.isEmpty ? palabra : '$linea $palabra';
        if (linea.isEmpty || mide(junta) <= maximo) {
          linea = junta;
        } else {
          lineas.add(linea);
          linea = palabra;
        }
      }
      lineas.add(linea);
    }
    return BloqueTexto(
      lineas,
      lineas.map(mide).fold(0, math.max),
      tamano,
      negrita: negrita,
    );
  }
}

/// Trazados de uso común.
abstract final class Trazo {
  static Paso m(double x, double y) => (orden: 'M', puntos: [(x: x, y: y)]);
  static Paso l(double x, double y) => (orden: 'L', puntos: [(x: x, y: y)]);
  static Paso c(double a, double b, double c, double d, double x, double y) =>
      (orden: 'C', puntos: [(x: a, y: b), (x: c, y: d), (x: x, y: y)]);
  static const Paso z = (orden: 'Z', puntos: []);

  static List<Paso> poligono(List<Punto> puntos) => [
    m(puntos.first.x, puntos.first.y),
    for (final p in puntos.skip(1)) l(p.x, p.y),
    z,
  ];

  static List<Paso> linea(double x1, double y1, double x2, double y2) => [
    m(x1, y1),
    l(x2, y2),
  ];

  /// Lo que se aparta el control de una curva para parecer un cuarto de
  /// circunferencia.
  static const _k = .5522847498;

  static List<Paso> rectangulo(
    double x,
    double y,
    double ancho,
    double alto, [
    double radio = 0,
  ]) {
    final r = math.min(radio, math.min(ancho, alto) / 2);
    final (dx, dy) = (x + ancho, y + alto);
    if (r <= 0) {
      return poligono([
        (x: x, y: y),
        (x: dx, y: y),
        (x: dx, y: dy),
        (x: x, y: dy),
      ]);
    }
    final s = r * (1 - _k);
    return [
      m(x + r, y),
      l(dx - r, y),
      c(dx - s, y, dx, y + s, dx, y + r),
      l(dx, dy - r),
      c(dx, dy - s, dx - s, dy, dx - r, dy),
      l(x + r, dy),
      c(x + s, dy, x, dy - s, x, dy - r),
      l(x, y + r),
      c(x, y + s, x + s, y, x + r, y),
      z,
    ];
  }

  static List<Paso> elipse(double cx, double cy, double rx, double ry) => [
    m(cx, cy - ry),
    c(cx + rx * _k, cy - ry, cx + rx, cy - ry * _k, cx + rx, cy),
    c(cx + rx, cy + ry * _k, cx + rx * _k, cy + ry, cx, cy + ry),
    c(cx - rx * _k, cy + ry, cx - rx, cy + ry * _k, cx - rx, cy),
    c(cx - rx, cy - ry * _k, cx - rx * _k, cy - ry, cx, cy - ry),
    z,
  ];

  /// Un sector de circunferencia, con los ángulos en radianes desde arriba.
  static List<Paso> sector(
    double cx,
    double cy,
    double radio,
    double desde,
    double hasta,
  ) {
    Punto en(double angulo) =>
        (x: cx + radio * math.sin(angulo), y: cy - radio * math.cos(angulo));
    final trozos = math.max(1, ((hasta - desde) / (math.pi / 2)).ceil());
    final paso = (hasta - desde) / trozos;
    final k = 4 / 3 * math.tan(paso / 4) * radio;
    final inicio = en(desde);
    return [
      m(cx, cy),
      l(inicio.x, inicio.y),
      for (var i = 0; i < trozos; i++)
        () {
          final (a, b) = (desde + paso * i, desde + paso * (i + 1));
          final (p, q) = (en(a), en(b));
          return c(
            p.x + k * math.cos(a),
            p.y + k * math.sin(a),
            q.x - k * math.cos(b),
            q.y - k * math.sin(b),
            q.x,
            q.y,
          );
        }(),
      z,
    ];
  }
}

/// Cómo acaba una línea.
enum PuntaLinea { ninguna, flecha, abierta, circulo, cruz }

/// La punta de una línea que llega a ([x], [y]) con el sentido de
/// ([dx], [dy]).
List<FiguraDibujo> dibujarPunta(
  PuntaLinea punta,
  double x,
  double y,
  double dx,
  double dy,
) {
  final largo = math.sqrt(dx * dx + dy * dy);
  if (punta == PuntaLinea.ninguna || largo == 0) return const [];
  final (ux, uy) = (dx / largo, dy / largo);
  // El punto que queda [atras] de la punta y a un [lado] de la línea.
  Punto en(double atras, double lado) =>
      (x: x - ux * atras - uy * lado, y: y - uy * atras + ux * lado);
  switch (punta) {
    case PuntaLinea.ninguna:
      return const [];
    case PuntaLinea.flecha:
      return [
        FiguraDibujo(
          Trazo.poligono([(x: x, y: y), en(9, 4.2), en(9, -4.2)]),
          relleno: TonoDibujo.linea,
        ),
      ];
    case PuntaLinea.abierta:
      final (a, b) = (en(8, 4.5), en(8, -4.5));
      return [
        FiguraDibujo([
          Trazo.m(a.x, a.y),
          Trazo.l(x, y),
          Trazo.l(b.x, b.y),
        ], trazo: TonoDibujo.linea),
      ];
    case PuntaLinea.circulo:
      final c = en(4.5, 0);
      return [
        FiguraDibujo(
          Trazo.elipse(c.x, c.y, 4, 4),
          relleno: TonoDibujo.fondo,
          trazo: TonoDibujo.linea,
        ),
      ];
    case PuntaLinea.cruz:
      final (a, b, c, d) = (en(1, 4), en(9, -4), en(1, -4), en(9, 4));
      return [
        FiguraDibujo([
          Trazo.m(a.x, a.y),
          Trazo.l(b.x, b.y),
          Trazo.m(c.x, c.y),
          Trazo.l(d.x, d.y),
        ], trazo: TonoDibujo.linea),
      ];
  }
}
