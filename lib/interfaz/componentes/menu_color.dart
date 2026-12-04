// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../dominio/espacio.dart';
import '../../idiomas/gestor_idiomas.dart';
import 'grupos_pestanas.dart';

/// Tinta de un color guardado por su nombre; nula sin color o si no se
/// reconoce.
Color? tintaColor(BuildContext context, String nombre) {
  final color = ColorGrupo.porNombre(nombre);
  return color == null ? null : tintaGrupo(context, color);
}

/// Submenú para elegir el color de una carpeta o un espacio. [alElegir] recibe
/// el nombre del color, o vacío para quitarlo.
Widget menuColor(
  BuildContext context, {
  required String titulo,
  required String actual,
  required ValueChanged<String> alElegir,
}) {
  // Un color quitado o desconocido cuenta como ninguno.
  final elegido = ColorGrupo.porNombre(actual)?.name ?? '';
  return SubmenuButton(
    leadingIcon: Icon(
      Icons.palette_outlined,
      size: 18,
      color: tintaColor(context, elegido),
    ),
    menuChildren: [
      MenuItemButton(
        leadingIcon: Icon(
          elegido.isEmpty ? Icons.check : Icons.circle_outlined,
          size: 18,
        ),
        onPressed: elegido.isEmpty ? null : () => alElegir(''),
        child: Text(t('Sin color')),
      ),
      for (final color in ColorGrupo.values)
        MenuItemButton(
          key: ValueKey('color-${color.name}'),
          leadingIcon: Icon(
            color.name == elegido ? Icons.check_circle : Icons.circle,
            size: 18,
            color: tintaGrupo(context, color),
          ),
          onPressed: color.name == elegido ? null : () => alElegir(color.name),
          child: Text(t(color.etiqueta)),
        ),
    ],
    child: Text(t(titulo)),
  );
}
