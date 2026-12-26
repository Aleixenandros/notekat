// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../dominio/color_resaltado.dart';
import '../../dominio/nota.dart';
import '../../idiomas/gestor_idiomas.dart';

/// Las pestañas abiertas como tarjetas, con el principio de cada nota. Se
/// ordenan manteniendo una pulsada y llevándola sobre otra.
class TarjetasPestanas extends StatefulWidget {
  const TarjetasPestanas({
    super.key,
    required this.notas,
    required this.seleccionada,
    required this.alSeleccionar,
    required this.alCerrar,
    required this.alColocar,
  });

  final List<Nota> notas;
  final String? seleccionada;
  final ValueChanged<String> alSeleccionar;
  final ValueChanged<String> alCerrar;
  final void Function(String nota, String? detrasDe) alColocar;

  @override
  State<TarjetasPestanas> createState() => _EstadoTarjetasPestanas();
}

class _EstadoTarjetasPestanas extends State<TarjetasPestanas> {
  final _desplazamiento = ScrollController();
  static const _alto = 196.0;
  static const _separacion = 12.0;

  @override
  void initState() {
    super.initState();
    // La abierta, a la vista desde el principio.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_desplazamiento.hasClients) return;
      final indice = widget.notas.indexWhere(
        (nota) => nota.id == widget.seleccionada,
      );
      if (indice < 0) return;
      final posicion = _desplazamiento.position;
      final columnas = _columnas(context.size?.width ?? 0);
      final fila = indice ~/ columnas * (_alto + _separacion);
      final centrada = fila - (posicion.viewportDimension - _alto) / 2;
      _desplazamiento.jumpTo(centrada.clamp(0, posicion.maxScrollExtent));
    });
  }

  @override
  void dispose() {
    _desplazamiento.dispose();
    super.dispose();
  }

  int _columnas(double ancho) => (ancho / 190).floor().clamp(1, 4);

  /// Al soltar sobre otra, ocupa su sitio y esa se aparta.
  void _soltar(String movida, String sobre) {
    final ids = [for (final nota in widget.notas) nota.id];
    final desde = ids.indexOf(movida);
    final hasta = ids.indexOf(sobre);
    if (desde < 0 || hasta < 0 || desde == hasta) return;
    if (hasta > desde) {
      widget.alColocar(movida, sobre);
    } else {
      widget.alColocar(movida, hasta == 0 ? null : ids[hasta - 1]);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limites) {
      final columnas = _columnas(limites.maxWidth);
      final ancho =
          (limites.maxWidth - 32 - _separacion * (columnas - 1)) / columnas;
      return GridView.builder(
        controller: _desplazamiento,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columnas,
          mainAxisExtent: _alto,
          mainAxisSpacing: _separacion,
          crossAxisSpacing: _separacion,
        ),
        itemCount: widget.notas.length,
        itemBuilder: (context, indice) {
          final nota = widget.notas[indice];
          final tarjeta = _Tarjeta(
            nota: nota,
            seleccionada: nota.id == widget.seleccionada,
            alSeleccionar: () => widget.alSeleccionar(nota.id),
            alCerrar: () => widget.alCerrar(nota.id),
          );
          return DragTarget<String>(
            key: ValueKey('orden-${nota.id}'),
            onWillAcceptWithDetails: (detalle) => detalle.data != nota.id,
            onAcceptWithDetails: (detalle) => _soltar(detalle.data, nota.id),
            builder: (context, encima, _) => LongPressDraggable<String>(
              data: nota.id,
              feedback: Opacity(
                opacity: .92,
                child: SizedBox(width: ancho, height: _alto, child: tarjeta),
              ),
              childWhenDragging: Opacity(opacity: .35, child: tarjeta),
              child: AnimatedScale(
                scale: encima.isEmpty ? 1 : .95,
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 120),
                child: tarjeta,
              ),
            ),
          );
        },
      );
    },
  );
}

class _Tarjeta extends StatelessWidget {
  const _Tarjeta({
    required this.nota,
    required this.seleccionada,
    required this.alSeleccionar,
    required this.alCerrar,
  });

  final Nota nota;
  final bool seleccionada;
  final VoidCallback alSeleccionar;
  final VoidCallback alCerrar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Semantics(
      selected: seleccionada,
      child: Material(
        key: ValueKey('pestana-${nota.id}'),
        color: tema.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: seleccionada ? tema.colorScheme.primary : tema.dividerColor,
            width: seleccionada ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alSeleccionar,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      nota.titulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: tema.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: t('Cerrar {titulo}', {'titulo': nota.titulo}),
                    constraints: const BoxConstraints.tightFor(
                      width: 44,
                      height: 44,
                    ),
                    icon: const Icon(Icons.close, size: 17),
                    onPressed: alCerrar,
                  ),
                ],
              ),
              Expanded(
                child: ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 0),
                    // El principio de la nota, desvanecido al final.
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (rect) => const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white,
                          Colors.white,
                          Colors.transparent,
                        ],
                        stops: [0, .6, 1],
                      ).createShader(rect),
                      child: SizedBox.expand(
                        child: Text.rich(
                          TextSpan(children: _principio(context)),
                          textScaler: TextScaler.noScaling,
                          overflow: TextOverflow.clip,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Las primeras líneas, sin marcas y con lo justo para reconocerlas de un
  /// vistazo: títulos en negrita, viñetas y casillas.
  List<InlineSpan> _principio(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    final normal = TextStyle(
      fontSize: 10.5,
      height: 1.5,
      color: color.onSurfaceVariant,
    );
    final titulo = normal.copyWith(
      fontSize: 11.5,
      fontWeight: FontWeight.w700,
      color: color.onSurface,
    );
    // Una nota larga no se recorre entera para enseñar nueve líneas.
    final cabeza = nota.contenido.length > 1600
        ? nota.contenido.substring(0, 1600)
        : nota.contenido;
    final lineas = cabeza
        .split('\n')
        .where((linea) => linea.trim().isNotEmpty)
        .take(9);
    String limpia(String linea) => linea
        .replaceAllMapped(
          RegExp(r'!?\[([^\]]*)\]\([^)]*\)'),
          (enlace) => enlace[1]!,
        )
        .replaceAll(ColorResaltado.enMarca, '')
        .replaceAll(RegExp(r'\*\*|~~|==|`|\[\[|\]\]|</?u>'), '')
        .trim();
    return [
      for (final linea in lineas)
        if (RegExp(r'^\s*#{1,6}\s+(.*)').firstMatch(linea) case final m?)
          TextSpan(text: '${limpia(m[1]!)}\n', style: titulo)
        else if (RegExp(r'^\s*[-*+]\s+\[([ xX])\]\s+(.*)').firstMatch(linea)
            case final m?)
          TextSpan(
            style: normal,
            children: [
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Icon(
                    m[1] == ' '
                        ? Icons.check_box_outline_blank
                        : Icons.check_box,
                    size: 11,
                    color: normal.color,
                  ),
                ),
              ),
              TextSpan(text: '${limpia(m[2]!)}\n'),
            ],
          )
        else if (RegExp(r'^\s*[-*+]\s+(.*)').firstMatch(linea) case final m?)
          TextSpan(text: '• ${limpia(m[1]!)}\n', style: normal)
        else if (RegExp(r'^[\s|:-]+$').hasMatch(linea))
          const TextSpan()
        else
          TextSpan(
            text:
                '${limpia(linea.replaceAll('|', ' ').replaceFirst(RegExp(r'^\s*>\s?'), ''))}\n',
            style: normal,
          ),
    ];
  }
}
