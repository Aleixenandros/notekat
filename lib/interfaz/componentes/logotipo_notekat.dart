// Compatibilidad con Material hasta la migración de la aplicación a material_ui.
// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

/// Conserva los colores del diseño original y elige la variante del tema.
class LogotipoNotekat extends StatelessWidget {
  const LogotipoNotekat({super.key, this.tamano = 80});

  final double tamano;

  @override
  Widget build(BuildContext context) => Image.asset(
    Theme.of(context).brightness == Brightness.dark
        ? 'recursos/iconos/notekat_oscuro.png'
        : 'recursos/iconos/notekat_claro.png',
    width: tamano,
    height: tamano,
    fit: BoxFit.contain,
    excludeFromSemantics: true,
  );
}
