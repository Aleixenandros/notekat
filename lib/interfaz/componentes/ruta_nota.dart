// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/nota.dart';
import '../../dominio/ruta_carpeta.dart';
import '../tema_aplicacion.dart';
import 'selector_espacio.dart';

/// Dónde está la nota: su carpeta o, si va suelta, su espacio.
class RutaNota extends StatelessWidget {
  const RutaNota({super.key, required this.nota, required this.controlador});

  final Nota nota;
  final ControladorBoveda controlador;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(
        Icons.folder_open_outlined,
        size: 15,
        color: TemaAplicacion.tenue(context),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          nota.carpeta.isEmpty
              ? nombreEspacio(
                  controlador.espacios.firstWhere(
                    (e) => e.id == nota.espacio,
                    orElse: () => controlador.espacios.first,
                  ),
                )
              : RutaCarpeta.legible(nota.carpeta),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            color: TemaAplicacion.tenue(context),
          ),
        ),
      ),
    ],
  );
}
