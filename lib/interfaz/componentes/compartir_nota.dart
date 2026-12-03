// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../idiomas/gestor_idiomas.dart';

/// Una manera de sacar la nota de Notekat: su texto por la hoja de compartir,
/// un archivo, el portapapeles o el correo.
class FormaCompartir {
  const FormaCompartir(
    this.clave,
    this.icono,
    this.titulo,
    this.comando,
    this.accion,
  );

  final String clave;
  final IconData icono;

  /// Cómo se llama dentro del menú **Compartir**.
  final String titulo;

  /// Cómo se llama en la paleta, donde no hay un menú que dé el contexto.
  final String comando;
  final VoidCallback accion;

  Widget get entrada => MenuItemButton(
    key: Key('compartir-$clave'),
    leadingIcon: Icon(icono, size: 18),
    onPressed: accion,
    child: Text(titulo),
  );
}

/// Las formas de compartir como submenú de las acciones de una nota.
Widget menuCompartir(List<FormaCompartir> formas) => SubmenuButton(
  key: const Key('menu-compartir'),
  leadingIcon: const Icon(Icons.share_outlined, size: 18),
  menuChildren: [for (final forma in formas) forma.entrada],
  child: Text(t('Compartir')),
);

/// Botón de la cabecera de la nota. Con una sola forma la usa sin preguntar;
/// con varias, las ofrece en un menú.
class BotonCompartir extends StatefulWidget {
  const BotonCompartir({super.key, required this.formas});
  final List<FormaCompartir> formas;

  @override
  State<BotonCompartir> createState() => _EstadoBotonCompartir();
}

class _EstadoBotonCompartir extends State<BotonCompartir> {
  final _foco = FocusNode();

  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  /// Con el menú abierto la etiqueta flotante taparía su primera entrada.
  Widget _boton(VoidCallback alPulsar, {bool abierto = false}) =>
      TooltipVisibility(
        visible: !abierto,
        child: IconButton(
          tooltip: t('Compartir'),
          focusNode: _foco,
          icon: const Icon(Icons.share_outlined, size: 18),
          onPressed: alPulsar,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final formas = widget.formas;
    if (formas.length == 1) return _boton(formas.single.accion);
    return MenuAnchor(
      consumeOutsideTap: true,
      childFocusNode: _foco,
      useRootOverlay: true,
      menuChildren: [for (final forma in formas) forma.entrada],
      builder: (context, menu, _) => _boton(
        () => menu.isOpen ? menu.close() : menu.open(),
        abierto: menu.isOpen,
      ),
    );
  }
}
