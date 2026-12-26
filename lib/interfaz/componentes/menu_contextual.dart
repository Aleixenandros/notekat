// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Abre las acciones con botón derecho, pulsación larga o un botón accesible.
class MenuContextual extends StatefulWidget {
  const MenuContextual({
    super.key,
    required this.acciones,
    required this.descripcion,
    this.construir,
    this.compacto = false,
  });

  /// Botón reducido para las filas de una sola línea.
  final bool compacto;

  final List<Widget> acciones;
  final String descripcion;
  final Widget Function(Widget boton)? construir;

  @override
  State<MenuContextual> createState() => _EstadoMenuContextual();
}

class _EstadoMenuContextual extends State<MenuContextual> {
  final _foco = FocusNode();

  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MenuAnchor(
    consumeOutsideTap: true,
    childFocusNode: _foco,
    useRootOverlay: true,
    menuChildren: widget.acciones,
    builder: (context, controlador, _) {
      // Con el menú abierto la etiqueta flotante taparía su primera entrada.
      final boton = TooltipVisibility(
        visible: !controlador.isOpen,
        child: IconButton(
          tooltip: widget.descripcion,
          focusNode: _foco,
          // Donde los botones son para el dedo, este también.
          visualDensity:
              IconButtonTheme.of(context).style?.visualDensity ??
              VisualDensity.compact,
          padding: widget.compacto ? EdgeInsets.zero : null,
          constraints: widget.compacto
              ? const BoxConstraints.tightFor(width: 28, height: 28)
              : null,
          icon: const Icon(Icons.more_horiz, size: 18),
          onPressed: () =>
              controlador.isOpen ? controlador.close() : controlador.open(),
        ),
      );
      return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.contextMenu): () =>
              controlador.open(),
          const SingleActivator(LogicalKeyboardKey.f10, shift: true): () =>
              controlador.open(),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onSecondaryTapDown: (detalles) =>
              controlador.open(position: detalles.localPosition),
          onLongPressStart: (detalles) =>
              controlador.open(position: detalles.localPosition),
          child: widget.construir?.call(boton) ?? boton,
        ),
      );
    },
  );
}

/// Menú del botón derecho para una zona que contiene otros menús. No los
/// envuelve, porque Flutter los trataría como submenús, y se abre al soltar:
/// entonces el gesto ya es del elemento interior si lo había.
class ZonaContextual extends StatefulWidget {
  const ZonaContextual({
    super.key,
    required this.acciones,
    required this.child,
  });
  final List<Widget> acciones;
  final Widget child;

  @override
  State<ZonaContextual> createState() => _EstadoZonaContextual();
}

class _EstadoZonaContextual extends State<ZonaContextual> {
  final _menu = MenuController();

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: MenuAnchor(
          controller: _menu,
          consumeOutsideTap: true,
          useRootOverlay: true,
          menuChildren: widget.acciones,
          child: const SizedBox.expand(),
        ),
      ),
      Positioned.fill(
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.contextMenu): _menu.open,
            const SingleActivator(LogicalKeyboardKey.f10, shift: true):
                _menu.open,
          },
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onSecondaryTapUp: (detalles) =>
                _menu.open(position: detalles.localPosition),
            onLongPressStart: (detalles) =>
                _menu.open(position: detalles.localPosition),
            child: widget.child,
          ),
        ),
      ),
    ],
  );
}
