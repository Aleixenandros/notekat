// ignore_for_file: deprecated_member_use
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../idiomas/gestor_idiomas.dart';
import '../../../plugins/planificacion/fechas_plan.dart';
import '../../tema_aplicacion.dart';

/// Correspondencia entre días y píxeles.
class EscalaTiempo {
  const EscalaTiempo(this.desde, this.dias, this.pixeles);
  final DateTime desde;
  final int dias;
  final double pixeles;
  double get ancho => dias * pixeles;
  double x(DateTime dia) => Dias.entre(desde, dia) * pixeles;
  DateTime dia(double x) => Dias.sumar(desde, (x / pixeles).floor());
}

class FlechaTiempo {
  const FlechaTiempo({
    required this.desde,
    required this.fin,
    required this.hasta,
    required this.inicio,
    this.destacada = false,
    this.incumplida = false,
  });

  /// Filas de origen y destino, y los días que unen.
  final int desde;
  final DateTime fin;
  final int hasta;
  final DateTime inicio;
  final bool destacada;
  final bool incumplida;
}

/// Filas sobre un eje de días, con la columna de títulos y la cabecera fijas.
/// Solo se construyen las filas a la vista.
class LineaTiempo extends StatefulWidget {
  const LineaTiempo({
    super.key,
    required this.filas,
    required this.periodo,
    required this.pixelesDia,
    required this.hoy,
    required this.construirTitulo,
    required this.construirContenido,
    this.alto = 38,
    this.anchoTitulo = 280,
    this.flechas = const [],
    this.marcas = const [],
    this.sombrearFines = true,
  });

  final int filas;
  final Periodo? periodo;
  final double pixelesDia;
  final DateTime hoy;
  final Widget Function(BuildContext context, int fila) construirTitulo;
  final Widget Function(BuildContext context, int fila, EscalaTiempo escala)
  construirContenido;
  final double alto;
  final double anchoTitulo;
  final List<FlechaTiempo> flechas;
  final List<(DateTime, Color)> marcas;
  final bool sombrearFines;

  @override
  State<LineaTiempo> createState() => EstadoLineaTiempo();
}

class EstadoLineaTiempo extends State<LineaTiempo> {
  final _horizontal = ScrollController();
  final _titulos = ScrollController();
  final _contenido = ScrollController();
  bool _enlazando = false;
  late EscalaTiempo _escala;
  double _visible = 0;

  @override
  void initState() {
    super.initState();
    _titulos.addListener(() => _enlazar(_titulos, _contenido));
    _contenido.addListener(() => _enlazar(_contenido, _titulos));
    WidgetsBinding.instance.addPostFrameCallback((_) => _centrar(widget.hoy));
  }

  @override
  void dispose() {
    _horizontal.dispose();
    _titulos.dispose();
    _contenido.dispose();
    super.dispose();
  }

  void _enlazar(ScrollController origen, ScrollController destino) {
    if (_enlazando || !destino.hasClients || !origen.hasClients) return;
    _enlazando = true;
    destino.jumpTo(origen.offset.clamp(0.0, destino.position.maxScrollExtent));
    _enlazando = false;
  }

  @override
  void didUpdateWidget(LineaTiempo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_horizontal.hasClients) return;
    // Al acercar, alejar o ampliar el plazo se sigue viendo la misma época.
    final dias = (_horizontal.offset + _visible / 2) / _escala.pixeles;
    final centro = Dias.sumar(_escala.desde, dias.floor());
    final previo = _escala.desde;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (oldWidget.pixelesDia != widget.pixelesDia ||
          previo != _escala.desde) {
        _centrar(centro);
      }
    });
  }

  void irAHoy() => _centrar(widget.hoy, animar: true);

  void _centrar(DateTime dia, {bool animar = false}) {
    if (!mounted || !_horizontal.hasClients) return;
    final destino = (_escala.x(dia) - _visible / 2).clamp(
      0.0,
      _horizontal.position.maxScrollExtent,
    );
    if (animar && !MediaQuery.disableAnimationsOf(context)) {
      _horizontal.animateTo(
        destino,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    } else {
      _horizontal.jumpTo(destino);
    }
  }

  EscalaTiempo _calcular(double ancho) {
    final hoy = Periodo(widget.hoy, widget.hoy);
    final total = widget.periodo?.unir(hoy) ?? hoy;
    final px = widget.pixelesDia;
    final margen = math.max(14, (180 / px).ceil());
    var desde = Dias.sumar(total.inicio, -margen);
    // Una fecha disparatada no debe crear un eje imposible de pintar.
    final limite = Dias.sumar(widget.hoy, -366 * 30);
    if (desde.isBefore(limite)) desde = limite;
    final dias = math
        .max(Dias.entre(desde, total.fin) + margen, (ancho / px).ceil())
        .clamp(1, 366 * 60);
    return EscalaTiempo(desde, dias, px);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    const altoCabecera = 46.0;
    return LayoutBuilder(
      builder: (context, limites) {
        final anchoTitulo = math.min(
          widget.anchoTitulo,
          limites.maxWidth * .46,
        );
        _visible = limites.maxWidth - anchoTitulo - 1;
        _escala = _calcular(_visible);
        final eje = Listenable.merge([_horizontal, _contenido]);
        final local = MaterialLocalizations.of(context);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: anchoTitulo,
              child: Column(
                children: [
                  Container(
                    height: altoCabecera,
                    color: TemaAplicacion.sidebar(context),
                  ),
                  const Divider(),
                  Expanded(
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context)
                          .copyWith(scrollbars: false),
                      child: ListView.builder(
                        controller: _titulos,
                        padding: const EdgeInsets.only(bottom: 24),
                        itemExtent: widget.alto,
                        itemCount: widget.filas,
                        itemBuilder: widget.construirTitulo,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: Scrollbar(
                controller: _horizontal,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  key: const Key('eje-tiempo'),
                  controller: _horizontal,
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: _escala.ancho,
                    child: Column(
                      children: [
                        SizedBox(
                          height: altoCabecera,
                          width: _escala.ancho,
                          child: ExcludeSemantics(
                            child: CustomPaint(
                              painter: _PintorCabecera(
                                escala: _escala,
                                desplazamiento: _horizontal,
                                visible: _visible,
                                mes: local.formatMonthYear,
                                fondo: TemaAplicacion.sidebar(context),
                                linea: tema.dividerColor,
                                texto: tema.colorScheme.onSurface,
                                tenue: TemaAplicacion.tenue(context),
                                hoy: widget.hoy,
                                acento: tema.colorScheme.primary,
                                sobreAcento: tema.colorScheme.onPrimary,
                                escalaTexto: MediaQuery.textScalerOf(context),
                              ),
                            ),
                          ),
                        ),
                        const Divider(),
                        Expanded(
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: CustomPaint(
                                  painter: _PintorFondo(
                                    escala: _escala,
                                    repintar: eje,
                                    horizontal: _horizontal,
                                    vertical: _contenido,
                                    visible: _visible,
                                    alto: widget.alto,
                                    linea: tema.dividerColor,
                                    fin: tema.colorScheme.onSurface.withValues(
                                      alpha: .035,
                                    ),
                                    hoy: widget.hoy,
                                    acento: tema.colorScheme.primary,
                                    error: tema.colorScheme.error,
                                    tenue: TemaAplicacion.tenue(context),
                                    flechas: widget.flechas,
                                    marcas: widget.marcas,
                                    sombrear: widget.sombrearFines,
                                  ),
                                ),
                              ),
                              ScrollConfiguration(
                                behavior: ScrollConfiguration.of(context)
                                    .copyWith(scrollbars: false),
                                child: ListView.builder(
                                  controller: _contenido,
                                  padding: const EdgeInsets.only(bottom: 24),
                                  itemExtent: widget.alto,
                                  itemCount: widget.filas,
                                  itemBuilder: (context, i) => widget
                                      .construirContenido(context, i, _escala),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Primeros días de los periodos que se rotulan en cada escala.
Iterable<DateTime> _periodos(EscalaTiempo escala, DateTime desde) sync* {
  final px = escala.pixeles;
  var dia = px >= 20
      ? desde
      : px >= 9
      ? Dias.sumar(desde, -(desde.weekday - 1))
      : px >= 4
      ? DateTime(desde.year, desde.month)
      : DateTime(desde.year, ((desde.month - 1) ~/ 3) * 3 + 1);
  while (true) {
    yield dia;
    dia = px >= 20
        ? Dias.sumar(dia, 1)
        : px >= 9
        ? Dias.sumar(dia, 7)
        : px >= 4
        ? DateTime(dia.year, dia.month + 1)
        : DateTime(dia.year, dia.month + 3);
  }
}

class _PintorCabecera extends CustomPainter {
  _PintorCabecera({
    required this.escala,
    required this.desplazamiento,
    required this.visible,
    required this.mes,
    required this.fondo,
    required this.linea,
    required this.texto,
    required this.tenue,
    required this.hoy,
    required this.acento,
    required this.sobreAcento,
    required this.escalaTexto,
  }) : super(repaint: desplazamiento);

  final EscalaTiempo escala;
  final ScrollController desplazamiento;
  final double visible;
  final String Function(DateTime) mes;
  final Color fondo, linea, texto, tenue, acento, sobreAcento;
  final DateTime hoy;
  final TextScaler escalaTexto;

  TextPainter _rotulo(String valor, Color color, {bool fuerte = false}) =>
      TextPainter(
        text: TextSpan(
          text: valor,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 11,
            fontWeight: fuerte ? FontWeight.w600 : FontWeight.w400,
            fontFeatures: TemaAplicacion.cifrasTabulares,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
        // La cabecera tiene un alto fijo.
        textScaler: escalaTexto.clamp(maxScaleFactor: 1.3),
      )..layout();

  @override
  void paint(Canvas lienzo, Size tamano) {
    final izquierda = desplazamiento.hasClients ? desplazamiento.offset : 0.0;
    final derecha = izquierda + visible;
    lienzo.clipRect(Rect.fromLTRB(izquierda, 0, derecha, tamano.height));
    lienzo.drawRect(Offset.zero & tamano, Paint()..color = fondo);
    final trazo = Paint()..color = linea;
    final primero = escala.dia(izquierda);
    final porMeses = escala.pixeles >= 9;
    var dia = porMeses
        ? DateTime(primero.year, primero.month)
        : DateTime(primero.year);
    while (escala.x(dia) < derecha) {
      final siguiente = porMeses
          ? DateTime(dia.year, dia.month + 1)
          : DateTime(dia.year + 1);
      final a = escala.x(dia), b = escala.x(siguiente);
      lienzo.drawLine(Offset(a, 0), Offset(a, 22), trazo);
      final rotulo = _rotulo(
        porMeses ? mes(dia) : '${dia.year}',
        texto,
        fuerte: true,
      );
      // El mes en curso se lee aunque haya empezado fuera de la vista.
      final x = math.max(a, izquierda) + 8;
      if (x + rotulo.width < b) rotulo.paint(lienzo, Offset(x, 4));
      dia = siguiente;
    }
    lienzo.drawLine(Offset(izquierda, 22), Offset(derecha, 22), trazo);
    for (final periodo in _periodos(escala, primero)) {
      final a = escala.x(periodo);
      if (a >= derecha) break;
      final esHoy = escala.pixeles >= 20 && periodo == hoy;
      final rotulo = _rotulo(
        escala.pixeles >= 9
            ? '${periodo.day}'
            : escala.pixeles >= 4
            ? mes(periodo).split(' ').first
            : t('T{numero}', {'numero': (periodo.month - 1) ~/ 3 + 1}),
        esHoy ? sobreAcento : tenue,
        fuerte: esHoy,
      );
      if (escala.pixeles >= 20) {
        final centro = Offset(a + escala.pixeles / 2, 34);
        if (esHoy) lienzo.drawCircle(centro, 10.5, Paint()..color = acento);
        rotulo.paint(
          lienzo,
          centro - Offset(rotulo.width / 2, rotulo.height / 2),
        );
      } else {
        lienzo.drawLine(Offset(a, 22), Offset(a, tamano.height), trazo);
        rotulo.paint(lienzo, Offset(a + 6, 34 - rotulo.height / 2));
      }
    }
  }

  @override
  bool shouldRepaint(_PintorCabecera anterior) => true;
}

class _PintorFondo extends CustomPainter {
  _PintorFondo({
    required this.escala,
    required Listenable repintar,
    required this.horizontal,
    required this.vertical,
    required this.visible,
    required this.alto,
    required this.linea,
    required this.fin,
    required this.hoy,
    required this.acento,
    required this.error,
    required this.tenue,
    required this.flechas,
    required this.marcas,
    required this.sombrear,
  }) : super(repaint: repintar);

  final EscalaTiempo escala;
  final ScrollController horizontal, vertical;
  final double visible, alto;
  final Color linea, fin, acento, error, tenue;
  final DateTime hoy;
  final List<FlechaTiempo> flechas;
  final List<(DateTime, Color)> marcas;
  final bool sombrear;

  @override
  void paint(Canvas lienzo, Size tamano) {
    final izquierda = horizontal.hasClients ? horizontal.offset : 0.0;
    final derecha = izquierda + visible;
    final arriba = vertical.hasClients ? vertical.offset : 0.0;
    lienzo.clipRect(Rect.fromLTRB(izquierda, 0, derecha, tamano.height));
    final primero = escala.dia(izquierda);
    final trazo = Paint()..color = linea.withValues(alpha: .7);
    if (sombrear && escala.pixeles >= 9) {
      final relleno = Paint()..color = fin;
      for (var d = primero; escala.x(d) < derecha; d = Dias.sumar(d, 1)) {
        if (!Dias.finDeSemana(d)) continue;
        lienzo.drawRect(
          Rect.fromLTWH(escala.x(d), 0, escala.pixeles, tamano.height),
          relleno,
        );
      }
    }
    for (final periodo in _periodos(escala, primero)) {
      final x = escala.x(periodo);
      if (x >= derecha) break;
      lienzo.drawLine(Offset(x, 0), Offset(x, tamano.height), trazo);
    }
    for (var y = alto - arriba % alto; y < tamano.height; y += alto) {
      lienzo.drawLine(Offset(izquierda, y), Offset(derecha, y), trazo);
    }
    for (final (dia, color) in marcas) {
      final x = escala.x(dia) + escala.pixeles / 2;
      if (x < izquierda || x > derecha) continue;
      final pincel = Paint()
        ..color = color.withValues(alpha: .6)
        ..strokeWidth = 1;
      for (var y = 0.0; y < tamano.height; y += 7) {
        lienzo.drawLine(Offset(x, y), Offset(x, y + 3), pincel);
      }
    }
    final ahora = escala.x(hoy) + escala.pixeles / 2;
    lienzo.drawLine(
      Offset(ahora, 0),
      Offset(ahora, tamano.height),
      Paint()
        ..color = acento
        ..strokeWidth = 1.5,
    );
    for (final flecha in flechas) {
      _flecha(lienzo, tamano, flecha, arriba);
    }
  }

  void _flecha(Canvas lienzo, Size tamano, FlechaTiempo f, double arriba) {
    final y0 = f.desde * alto + alto / 2 - arriba;
    final y1 = f.hasta * alto + alto / 2 - arriba;
    if (math.max(y0, y1) < -alto || math.min(y0, y1) > tamano.height + alto) {
      return;
    }
    final x0 = escala.x(Dias.sumar(f.fin, 1));
    final x1 = escala.x(f.inicio);
    final color = f.incumplida || f.destacada ? error : tenue;
    final pincel = Paint()
      ..color = color.withValues(alpha: f.incumplida || f.destacada ? .9 : .65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = f.destacada ? 1.6 : 1.2;
    final camino = Path()..moveTo(x0, y0);
    if (x1 >= x0 + 14) {
      camino
        ..lineTo(x0 + 7, y0)
        ..lineTo(x0 + 7, y1);
    } else {
      // No hay sitio entre ambas: se rodea por el hueco entre las filas.
      final medio = y1 > y0 ? y1 - alto / 2 : y1 + alto / 2;
      camino
        ..lineTo(x0 + 7, y0)
        ..lineTo(x0 + 7, medio)
        ..lineTo(x1 - 10, medio)
        ..lineTo(x1 - 10, y1);
    }
    camino.lineTo(x1 - 1, y1);
    lienzo
      ..drawPath(camino, pincel)
      ..drawPath(
        Path()
          ..moveTo(x1, y1)
          ..lineTo(x1 - 6, y1 - 3.5)
          ..lineTo(x1 - 6, y1 + 3.5)
          ..close(),
        Paint()..color = pincel.color,
      );
  }

  @override
  bool shouldRepaint(_PintorFondo anterior) => true;
}
