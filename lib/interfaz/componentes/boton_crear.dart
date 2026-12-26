// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

/// Botón redondo para crear, siempre a mano del pulgar. Un toque despliega lo
/// que se puede crear; mantenerlo pulsado va directo a lo más habitual.
class BotonCrear extends StatefulWidget {
  const BotonCrear({
    super.key,
    required this.descripcion,
    required this.acciones,
    required this.alMantener,
  });

  static const tamano = 56.0;

  final String descripcion;

  /// De arriba abajo: la última queda junto al botón.
  final List<Widget> acciones;
  final VoidCallback alMantener;

  @override
  State<BotonCrear> createState() => _EstadoBotonCrear();
}

class _EstadoBotonCrear extends State<BotonCrear> {
  static const _anchoMenu = 208.0;
  final _foco = FocusNode(debugLabel: 'crear');

  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    return MenuButtonTheme(
      // Con el dedo, cada entrada necesita más alto que en los demás menús.
      data: MenuButtonThemeData(
        style: (MenuButtonTheme.of(context).style ?? const ButtonStyle())
            .copyWith(
              minimumSize: const WidgetStatePropertyAll(Size(_anchoMenu, 48)),
            ),
      ),
      child: MenuAnchor(
        consumeOutsideTap: true,
        childFocusNode: _foco,
        useRootOverlay: true,
        // El menú acaba donde el botón, no en el borde de la pantalla.
        alignmentOffset: const Offset(BotonCrear.tamano - _anchoMenu, 8),
        menuChildren: widget.acciones,
        builder: (context, menu, _) => Tooltip(
          message: widget.descripcion,
          // La pulsación larga es del botón, no de su etiqueta.
          triggerMode: TooltipTriggerMode.manual,
          excludeFromSemantics: true,
          child: MergeSemantics(
            child: Semantics(
              button: true,
              label: widget.descripcion,
              expanded: menu.isOpen,
              child: Material(
                color: color.primary,
                elevation: 4,
                shadowColor: Colors.black.withValues(alpha: .5),
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  focusNode: _foco,
                  focusColor: color.onPrimary.withValues(alpha: .28),
                  onTap: () => menu.isOpen ? menu.close() : menu.open(),
                  onLongPress: () {
                    menu.close();
                    widget.alMantener();
                  },
                  child: SizedBox.square(
                    dimension: BotonCrear.tamano,
                    // Abierto, la cruz se vuelve un aspa: otro toque lo cierra.
                    child: AnimatedRotation(
                      turns: menu.isOpen ? .125 : 0,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 160),
                      curve: Curves.easeOutCubic,
                      child: Icon(Icons.add, size: 26, color: color.onPrimary),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
