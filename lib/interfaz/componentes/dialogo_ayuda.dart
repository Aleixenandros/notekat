// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../idiomas/gestor_idiomas.dart';
import '../tema_aplicacion.dart';
import 'elementos_comunes.dart';

/// Presenta la ayuda del catálogo como una referencia de atajos: cada línea
/// «combinación: acción» es una fila; las que acaban en dos puntos, un título.
class DialogoAyuda extends StatelessWidget {
  const DialogoAyuda({super.key});

  // El francés separa los dos puntos con un espacio.
  static final _atajo = RegExp(r'^(.{1,40}?)\s?: (.+)$');

  /// Una combinación es una sola palabra (Escape, F3) o usa «+» o «/».
  static bool _esCombinacion(String texto) =>
      !texto.contains(' ') || texto.contains(' + ') || texto.contains(' / ');

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final bloques = <Widget>[];
    var separar = false;
    for (final linea in t('ayuda_contenido').split('\n').map((l) => l.trim())) {
      if (linea.isEmpty) {
        separar = bloques.isNotEmpty;
        continue;
      }
      final coincidencia = _atajo.firstMatch(linea);
      final Widget bloque;
      if (linea.endsWith(':')) {
        bloque = Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 4),
          child: Text(
            linea.substring(0, linea.length - 1).trimRight(),
            style: TemaAplicacion.tituloApartado.copyWith(
              color: tema.colorScheme.onSurface,
            ),
          ),
        );
      } else if (coincidencia != null && _esCombinacion(coincidencia[1]!)) {
        final accion = coincidencia[2]!;
        bloque = Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 176),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: 1,
                  child: Tecla(coincidencia[1]!),
                ),
              ),
              Text(
                '${accion[0].toUpperCase()}${accion.substring(1)}',
                style: const TextStyle(fontSize: 13, height: 1.5),
              ),
            ],
          ),
        );
      } else {
        bloque = Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Text(
            linea,
            style: TextStyle(
              fontSize: 13,
              height: 1.6,
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
        );
      }
      if (separar) bloques.add(const SizedBox(height: 14));
      separar = false;
      bloques.add(bloque);
    }
    return AlertDialog(
      title: Text(t('Un poco de ayuda')),
      contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: bloques,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('Entendido')),
        ),
      ],
    );
  }
}
