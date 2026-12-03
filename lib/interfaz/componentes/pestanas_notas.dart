// ignore_for_file: deprecated_member_use
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../dominio/nota.dart';
import '../../idiomas/gestor_idiomas.dart';
import 'controles_ventana.dart';

class PestanasNotas extends StatefulWidget {
  const PestanasNotas({
    super.key,
    required this.notas,
    required this.seleccionada,
    required this.alSeleccionar,
    required this.alCerrar,
    this.alMover,
    this.alCerrarOtras,
    this.alCerrarDerecha,
  });
  final List<Nota> notas;
  final String? seleccionada;
  final ValueChanged<String> alSeleccionar;
  final ValueChanged<String> alCerrar;

  /// Posición de la pestaña arrastrada y la que pasa a ocupar. Sin él, las
  /// pestañas no se pueden reordenar.
  final void Function(int desde, int hasta)? alMover;

  /// Cerrar todas menos una, o las que quedan a su derecha. Sin ellos, el
  /// botón derecho no ofrece esas acciones.
  final ValueChanged<String>? alCerrarOtras;
  final ValueChanged<String>? alCerrarDerecha;

  @override
  State<PestanasNotas> createState() => _EstadoPestanasNotas();
}

class _EstadoPestanasNotas extends State<PestanasNotas> {
  final _scroll = ScrollController();
  double _anchoPestana = 208;
  double? _anchoDisponible;

  /// Hay una pestaña en el aire. Al cambiar [_generacion] la lista se rehace
  /// y la pestaña vuelve a su sitio.
  bool _arrastrando = false;
  int _generacion = 0;

  @override
  void initState() {
    super.initState();
    _mostrarSeleccionada();
  }

  @override
  void didUpdateWidget(PestanasNotas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.seleccionada != widget.seleccionada ||
        oldWidget.notas.length != widget.notas.length) {
      _mostrarSeleccionada();
    }
  }

  void _mostrarSeleccionada() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final indice = widget.notas.indexWhere(
        (n) => n.id == widget.seleccionada,
      );
      if (indice < 0) return;
      final inicio = indice * _anchoPestana;
      final anchoVisible = _scroll.position.viewportDimension;
      final fin = inicio + _anchoPestana;
      final destino = inicio < _scroll.offset
          ? inicio
          : fin > _scroll.offset + anchoVisible
          ? fin - anchoVisible
          : _scroll.offset;
      _scroll.jumpTo(destino.clamp(0, _scroll.position.maxScrollExtent));
    });
  }

  void _alLevantar(int _) {
    if (_arrastrando) return;
    _arrastrando = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_vigilarArrastre);
  }

  void _alSoltar([int? _]) {
    if (!_arrastrando) return;
    _arrastrando = false;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_vigilarArrastre);
  }

  /// Con el botón pulsado solo llegan movimientos. Si el ratón vuelve a
  /// moverse suelto, el arrastre se quedó sin final (en la web ocurre cuando
  /// el navegador pierde el puntero) y la pestaña seguiría flotando sobre la
  /// ventana: se devuelve a su sitio.
  void _vigilarArrastre(PointerEvent evento) {
    if (evento is! PointerHoverEvent) return;
    _alSoltar();
    if (!mounted) return;
    setState(() => _generacion++);
    _mostrarSeleccionada();
  }

  @override
  void dispose() {
    _alSoltar();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limites) {
      if (_anchoDisponible != limites.maxWidth) {
        _anchoDisponible = limites.maxWidth;
        // En móvil, evitar que asome solo el cierre de la pestaña anterior.
        _anchoPestana = limites.maxWidth < 380
            ? limites.maxWidth.clamp(80.0, 380.0)
            : 208;
        _mostrarSeleccionada();
      }
      final tema = Theme.of(context);
      // Con el dedo, arrastrar desplaza la fila: la pestaña se levanta tras
      // una pulsación larga. Con el ratón, en cuanto se mueve.
      final tactil = const {
        TargetPlatform.android,
        TargetPlatform.iOS,
        TargetPlatform.fuchsia,
      }.contains(defaultTargetPlatform);
      final movibles = widget.alMover != null && widget.notas.length > 1;
      final lista = ReorderableListView.builder(
        key: ValueKey(_generacion),
        scrollController: _scroll,
        scrollDirection: Axis.horizontal,
        itemExtent: _anchoPestana,
        itemCount: widget.notas.length,
        buildDefaultDragHandles: false,
        onReorderItem: (desde, hasta) => widget.alMover?.call(desde, hasta),
        // Con el dedo no hay puntero suelto que vigilar.
        onReorderStart: tactil ? null : _alLevantar,
        onReorderEnd: tactil ? null : _alSoltar,
        // En el aire, la pestaña no enseña la etiqueta de su título: taparía
        // el sitio donde se va a soltar.
        proxyDecorator: (pestana, _, _) => TooltipVisibility(
          visible: false,
          child: Material(
            elevation: 3,
            color: tema.colorScheme.surface,
            child: pestana,
          ),
        ),
        itemBuilder: (context, indice) {
          final nota = widget.notas[indice];
          final seleccionada = widget.seleccionada == nota.id;
          final pestana = Semantics(
            selected: seleccionada,
            child: Container(
              key: ValueKey('pestana-${nota.id}'),
              decoration: BoxDecoration(
                color: seleccionada
                    ? tema.colorScheme.primary.withValues(alpha: .08)
                    : null,
                border: Border(
                  right: BorderSide(color: tema.dividerColor),
                  bottom: BorderSide(
                    color: seleccionada
                        ? tema.colorScheme.primary
                        : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
              child: InkWell(
                onTap: () => widget.alSeleccionar(nota.id),
                child: Padding(
                  padding: const EdgeInsets.only(left: 12, right: 4),
                  child: Row(
                    children: [
                      Icon(
                        Icons.description_outlined,
                        size: 14,
                        color: seleccionada ? tema.colorScheme.primary : null,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Tooltip(
                          message: nota.titulo,
                          // Con el dedo, la pulsación larga es para mover la
                          // pestaña: la etiqueta se la quitaría.
                          triggerMode: tactil && movibles
                              ? TooltipTriggerMode.manual
                              : null,
                          child: Text(
                            nota.titulo,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: seleccionada
                                  ? FontWeight.w500
                                  : FontWeight.w400,
                              color: seleccionada
                                  ? tema.colorScheme.onSurface
                                  : tema.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: t('Cerrar {titulo}', {'titulo': nota.titulo}),
                        onPressed: () => widget.alCerrar(nota.id),
                        icon: const Icon(Icons.close, size: 14),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 28,
                          height: 28,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          final clave = ValueKey('orden-${nota.id}');
          final conMenu = _MenuPestana(
            alCerrar: () => widget.alCerrar(nota.id),
            alCerrarOtras:
                widget.alCerrarOtras == null || widget.notas.length < 2
                ? null
                : () => widget.alCerrarOtras!(nota.id),
            alCerrarDerecha:
                widget.alCerrarDerecha == null ||
                    indice == widget.notas.length - 1
                ? null
                : () => widget.alCerrarDerecha!(nota.id),
            child: pestana,
          );
          if (!movibles) {
            return KeyedSubtree(key: clave, child: conMenu);
          }
          return tactil
              ? ReorderableDelayedDragStartListener(
                  key: clave,
                  index: indice,
                  child: conMenu,
                )
              : ReorderableDragStartListener(
                  key: clave,
                  index: indice,
                  child: conMenu,
                );
        },
      );
      final anchoLista = (widget.notas.length * _anchoPestana).clamp(
        0.0,
        limites.maxWidth,
      );
      return Row(
        children: [
          SizedBox(width: anchoLista, child: lista),
          if (anchoLista < limites.maxWidth)
            const Expanded(
              child: ZonaArrastreVentana(
                child: SizedBox.expand(key: Key('espacio-libre-pestanas')),
              ),
            ),
        ],
      );
    },
  );
}

/// Lo que se hace con una pestaña sin acertar en su aspa: el botón central la
/// cierra, como en un navegador, y el derecho abre el menú.
class _MenuPestana extends StatefulWidget {
  const _MenuPestana({
    required this.alCerrar,
    required this.alCerrarOtras,
    required this.alCerrarDerecha,
    required this.child,
  });
  final VoidCallback alCerrar;
  final VoidCallback? alCerrarOtras;
  final VoidCallback? alCerrarDerecha;
  final Widget child;

  @override
  State<_MenuPestana> createState() => _EstadoMenuPestana();
}

class _EstadoMenuPestana extends State<_MenuPestana> {
  final _menu = MenuController();

  @override
  Widget build(BuildContext context) => MenuAnchor(
    controller: _menu,
    consumeOutsideTap: true,
    useRootOverlay: true,
    menuChildren: [
      MenuItemButton(
        leadingIcon: const Icon(Icons.close, size: 18),
        onPressed: widget.alCerrar,
        child: Text(t('Cerrar')),
      ),
      MenuItemButton(
        leadingIcon: const Icon(Icons.tab_unselected_outlined, size: 18),
        onPressed: widget.alCerrarOtras,
        child: Text(t('Cerrar las demás')),
      ),
      MenuItemButton(
        leadingIcon: const Icon(Icons.keyboard_tab, size: 18),
        onPressed: widget.alCerrarDerecha,
        child: Text(t('Cerrar las de la derecha')),
      ),
    ],
    child: Listener(
      onPointerDown: (evento) {
        if (evento.kind == PointerDeviceKind.mouse &&
            evento.buttons == kMiddleMouseButton) {
          widget.alCerrar();
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onSecondaryTapUp: (detalles) =>
            _menu.open(position: detalles.localPosition),
        child: widget.child,
      ),
    ),
  );
}
