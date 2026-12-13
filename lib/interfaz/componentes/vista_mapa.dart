import '../../idiomas/gestor_idiomas.dart';
// Compatibilidad con el renderizador Markdown hasta su migración a material_ui.
// ignore_for_file: deprecated_member_use

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/nota.dart';
import '../tema_aplicacion.dart';
import 'elementos_comunes.dart';

class VistaMapa extends StatefulWidget {
  const VistaMapa({super.key, required this.controller});
  final ControladorBoveda controller;

  @override
  State<VistaMapa> createState() => _EstadoVistaMapa();
}

class _EstadoVistaMapa extends State<VistaMapa> {
  static const _escalaMinima = .25;
  final _vista = TransformationController();
  Size? _tamano;
  Rect? _contenido;

  /// Al mover o ampliar el mapa, redimensionar ya no lo vuelve a encuadrar.
  bool _movido = false;

  ControladorBoveda get controller => widget.controller;

  @override
  void dispose() {
    _vista.dispose();
    super.dispose();
  }

  /// Encuadra todas las notas. Si el usuario ha movido el mapa, conserva en el
  /// centro el punto que estaba mirando.
  void _ajustar(Size tamano, Rect contenido) {
    if (tamano.isEmpty || (tamano == _tamano && contenido == _contenido)) {
      return;
    }
    final anterior = _tamano;
    _tamano = tamano;
    _contenido = contenido;
    final double escala;
    final Offset centro;
    if (_movido && anterior != null) {
      escala = _vista.value.getMaxScaleOnAxis();
      centro = _vista.toScene(anterior.center(Offset.zero));
    } else {
      escala = math
          .min(tamano.width / contenido.width, tamano.height / contenido.height)
          .clamp(_escalaMinima, 1.0);
      centro = contenido.center;
    }
    final estrena = anterior == null;
    final origen = tamano.center(Offset.zero) - centro * escala;
    final encuadre = Matrix4.identity()
      ..translateByDouble(origen.dx, origen.dy, 0, 1)
      ..scaleByDouble(escala, escala, escala, 1);
    if (estrena) {
      _vista.value = encuadre;
    } else {
      // El visor ya está montado: no puede cambiar mientras se dibuja.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _vista.value = encuadre;
      });
    }
  }

  void _encuadrar() => setState(() {
    _movido = false;
    _contenido = null;
  });

  /// El centro que se estaba mirando: al cambiar, el mapa se vuelve a
  /// encuadrar.
  String? _centroAnterior;

  /// La nota en torno a la que se dibuja, si sigue disponible.
  Nota? get _centro {
    final nota = controller.notaPorId(controller.mapaAlrededor);
    return nota == null ||
            nota.eliminada ||
            nota.espacio != controller.espacioActivo
        ? null
        : nota;
  }

  /// La nota en el centro y, a su alrededor, las que enlaza y las que la
  /// enlazan. Con muchas, en dos coronas.
  ({
    List<Nota> notas,
    Map<String, Offset> posiciones,
    int entrantes,
    int salientes,
  })
  _alrededor(Nota centro, Offset medio) {
    final salientes = <Nota>[
      for (final titulo in centro.enlaces)
        if (controller.resolverEnlace(titulo, origen: centro)?.nota
            case final destino? when destino.id != centro.id)
          destino,
    ];
    final entrantes = controller.enlacesEntrantes(centro);
    final vecinas = {
      for (final nota in [...salientes, ...entrantes]) nota.id: nota,
    }.values.toList();
    final posiciones = {centro.id: medio};
    final primera = math.min(vecinas.length, 10);
    for (var i = 0; i < vecinas.length; i++) {
      final exterior = i >= primera;
      final cuantas = exterior ? vecinas.length - primera : primera;
      final lugar = exterior ? i - primera : i;
      final angulo = -math.pi / 2 + 2 * math.pi * lugar / cuantas;
      final radio = exterior ? 420.0 : 230.0;
      posiciones[vecinas[i].id] =
          medio + Offset(math.cos(angulo) * radio, math.sin(angulo) * radio);
    }
    return (
      notas: [centro, ...vecinas],
      posiciones: posiciones,
      entrantes: entrantes.length,
      salientes: {for (final nota in salientes) nota.id}.length,
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, hueco) => _mapa(context, hueco.maxHeight),
  );

  /// El mapa en un hueco de [alto] puntos.
  Widget _mapa(BuildContext context, double alto) {
    final centroNota = _centro;
    if (centroNota?.id != _centroAnterior) {
      _centroAnterior = centroNota?.id;
      _movido = false;
      _contenido = null;
    }
    final alrededor = centroNota == null
        ? null
        : _alrededor(centroNota, const Offset(600, 600));
    final notas = alrededor?.notas ?? controller.notasActivas;
    final color = Theme.of(context).colorScheme;
    final side = alrededor != null
        ? 1200.0
        : math.max(700.0, math.sqrt(notas.length) * 280 + 200);
    final center = Offset(side / 2, side / 2);
    // El nodo crece hacia abajo con la letra: con el texto del sistema
    // ampliado siguen cabiendo las dos líneas de su rótulo.
    final altoNodo = math.max(
      76.0,
      32 +
          (MediaQuery.textScalerOf(context).scale(12) * 1.4 * 2).ceilToDouble(),
    );
    final posiciones = <String, Offset>{...?alrededor?.posiciones};
    var contenido = Rect.fromCenter(center: center, width: 200, height: 140);
    for (var i = 0; i < notas.length; i++) {
      final angle = i * math.pi * (3 - math.sqrt(5));
      final radius = i == 0 ? 0.0 : 130.0 * math.sqrt(i);
      final posicion =
          posiciones[notas[i].id] ??
          center + Offset(math.cos(angle) * radius, math.sin(angle) * radius);
      posiciones[notas[i].id] = posicion;
      // Cada nodo ocupa 144 × 76, o más alto con la letra ampliada; se deja
      // un margen alrededor.
      contenido = contenido.expandToInclude(
        Rect.fromLTWH(posicion.dx - 88, posicion.dy - 52, 176, altoNodo + 40),
      );
    }
    final aristas = <(Offset, Offset)>[];
    // Las notas más conectadas se dibujan mayores.
    final conexiones = <String, int>{};
    for (final nota in notas) {
      for (final link in nota.enlaces) {
        final destino = controller.resolverEnlace(link, origen: nota)?.nota;
        if (destino == null || destino.id == nota.id) continue;
        // Alrededor de una nota solo se dibujan sus conexiones directas.
        if (alrededor != null &&
            nota.id != centroNota!.id &&
            destino.id != centroNota.id) {
          continue;
        }
        final desde = posiciones[nota.id];
        final hasta = posiciones[destino.id];
        if (desde == null || hasta == null) continue;
        aristas.add((desde, hasta));
        conexiones[nota.id] = (conexiones[nota.id] ?? 0) + 1;
        conexiones[destino.id] = (conexiones[destino.id] ?? 0) + 1;
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Con poco alto (el teclado en pantalla y la letra muy ampliada) la
        // cabecera se desplaza en lo suyo y deja sitio al mapa.
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: math.max(alto - 120, alto / 2),
          ),
          child: SingleChildScrollView(
            child: LayoutBuilder(
              builder: (context, cabecera) => Padding(
                padding: EdgeInsets.fromLTRB(28, 32, 28, 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            centroNota == null
                                ? t('Tus ideas, conectadas.')
                                : t('Alrededor de «{titulo}»', {
                                    'titulo': centroNota.titulo,
                                  }),
                            style: TemaAplicacion.tituloPagina.copyWith(
                              color: color.onSurface,
                            ),
                          ),
                          SizedBox(height: 6),
                          Text(
                            alrededor == null
                                ? t(
                                    '{notas} notas · {enlaces} enlaces. Toca una nota para abrirla.',
                                    {
                                      'notas': notas.length,
                                      'enlaces': aristas.length,
                                    },
                                  )
                                : t(
                                    '{entrantes} la enlazan · enlaza a {salientes}. Con el botón derecho o una pulsación larga, centra el mapa en otra nota.',
                                    {
                                      'entrantes': alrededor.entrantes,
                                      'salientes': alrededor.salientes,
                                    },
                                  ),
                            style: TextStyle(
                              fontSize: 13,
                              color: TemaAplicacion.tenue(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (centroNota != null)
                      _accion(
                        estrecho: cabecera.maxWidth < 640,
                        clave: const Key('mapa-completo'),
                        icono: Icons.hub_outlined,
                        texto: t('Ver el mapa completo'),
                        alPulsar: () => controller.mostrarMapa(true),
                      )
                    else if (controller.notaSeleccionada case final elegida?
                        when !elegida.eliminada)
                      _accion(
                        estrecho: cabecera.maxWidth < 640,
                        clave: const Key('mapa-alrededor-seleccionada'),
                        icono: Icons.filter_center_focus,
                        texto: t('Alrededor de «{titulo}»', {
                          'titulo': elegida.titulo,
                        }),
                        alPulsar: () =>
                            controller.mostrarMapaAlrededor(elegida.id),
                      ),
                    IconButton(
                      key: const Key('encuadrar-mapa'),
                      tooltip: t('Ver todo el mapa'),
                      onPressed: notas.isEmpty ? null : _encuadrar,
                      icon: const Icon(Icons.fit_screen_outlined, size: 20),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: notas.isEmpty
              ? EstadoVacio(
                  icono: Icons.hub_outlined,
                  mensaje: t('Crea una nota para empezar tu mapa.'),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    _ajustar(constraints.biggest, contenido);
                    return InteractiveViewer(
                      constrained: false,
                      minScale: _escalaMinima,
                      maxScale: 2.5,
                      // El encuadre puede dejar el mapa en cualquier lugar.
                      boundaryMargin: const EdgeInsets.all(double.infinity),
                      transformationController: _vista,
                      onInteractionUpdate: (_) => _movido = true,
                      child: SizedBox(
                        width: side,
                        height: side,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _PintorMapa(
                                  aristas,
                                  color.primary.withValues(alpha: .38),
                                ),
                              ),
                            ),
                            for (final nota in notas)
                              Positioned(
                                left: posiciones[nota.id]!.dx - 72,
                                top: posiciones[nota.id]!.dy - 32.5,
                                width: 144,
                                height: altoNodo,
                                child: InkWell(
                                  key: ValueKey('nodo-${nota.id}'),
                                  onTap: () =>
                                      controller.seleccionarNota(nota.id),
                                  onLongPress: () =>
                                      controller.mostrarMapaAlrededor(nota.id),
                                  onSecondaryTap: () =>
                                      controller.mostrarMapaAlrededor(nota.id),
                                  borderRadius: BorderRadius.circular(12),
                                  child: Column(
                                    children: [
                                      SizedBox(
                                        width: 28,
                                        height: 28,
                                        child: Center(
                                          child: Container(
                                            width: _diametro(
                                              conexiones[nota.id],
                                            ),
                                            height: _diametro(
                                              conexiones[nota.id],
                                            ),
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: nota.id == centroNota?.id
                                                  ? color.tertiary
                                                  : color.primary,
                                              // El borde separa el nodo de sus líneas.
                                              border: Border.all(
                                                color: color.surface,
                                                width: 2,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      SizedBox(height: 4),
                                      Text(
                                        nota.titulo,
                                        textAlign: TextAlign.center,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          height: 1.4,
                                          color: color.onSurface,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

/// Con sitio, botón con texto; en estrecho (según el ancho de la cabecera,
/// no el de la ventana), solo el icono con su etiqueta.
Widget _accion({
  required bool estrecho,
  required Key clave,
  required IconData icono,
  required String texto,
  required VoidCallback alPulsar,
}) => estrecho
    ? IconButton(
        key: clave,
        tooltip: texto,
        onPressed: alPulsar,
        icon: Icon(icono, size: 20),
      )
    : TextButton.icon(
        key: clave,
        onPressed: alPulsar,
        icon: Icon(icono, size: 18),
        label: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 180),
          child: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      );

/// De 14 px sin enlaces a 24 px con cinco o más.
double _diametro(int? conexiones) => 14 + 2.0 * (conexiones ?? 0).clamp(0, 5);

class _PintorMapa extends CustomPainter {
  _PintorMapa(this.aristas, this.color);
  final List<(Offset, Offset)> aristas;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.3;
    for (final (from, to) in aristas) {
      canvas.drawLine(from - Offset(0, 18.5), to - Offset(0, 18.5), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PintorMapa oldDelegate) =>
      oldDelegate.aristas != aristas || oldDelegate.color != color;
}
