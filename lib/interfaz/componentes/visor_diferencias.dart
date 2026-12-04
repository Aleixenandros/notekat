// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../dominio/diferencias.dart';
import '../tema_aplicacion.dart';

/// Fecha y hora de una versión: «4 dic 2026 · 18:30».
String fechaVersion(BuildContext context, DateTime fecha) {
  final formato = MaterialLocalizations.of(context);
  final local = fecha.toLocal();
  return '${formato.formatMediumDate(local)} · '
      '${formato.formatTimeOfDay(TimeOfDay.fromDateTime(local), alwaysUse24HourFormat: true)}';
}

/// Deja tres líneas de contexto; `null` marca un tramo sin cambios omitido.
List<LineaDiferencia?> resumirDiferencias(List<LineaDiferencia> lineas) {
  final visibles = <int>{};
  for (var i = 0; i < lineas.length; i++) {
    if (lineas[i].tipo == TipoLinea.igual) continue;
    for (var j = i - 3; j <= i + 3; j++) {
      visibles.add(j);
    }
  }
  final resultado = <LineaDiferencia?>[];
  for (var i = 0; i < lineas.length; i++) {
    if (visibles.contains(i)) {
      resultado.add(lineas[i]);
    } else if (resultado.isEmpty || resultado.last != null) {
      resultado.add(null);
    }
  }
  return resultado;
}

/// Las filas de una comparación por líneas: en verde lo añadido, en rojo lo
/// quitado y `⋯` en los tramos sin cambios omitidos. Sin [conSignos] muestra
/// un texto completo, sin marcas.
class VisorDiferencias extends StatelessWidget {
  const VisorDiferencias({
    super.key,
    required this.filas,
    this.conSignos = true,
  });

  final List<LineaDiferencia?> filas;
  final bool conSignos;

  /// Un texto entero, sin comparar.
  VisorDiferencias.texto(String texto, {Key? key})
    : this(
        key: key,
        filas: [
          for (final linea in texto.split('\n'))
            LineaDiferencia(TipoLinea.igual, linea),
        ],
        conSignos: false,
      );

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: SelectionArea(
        child: ListView.builder(
          itemCount: filas.length,
          itemBuilder: (context, i) {
            final fila = filas[i];
            final (signo, tono) = switch (fila?.tipo) {
              TipoLinea.anadida => ('+', TemaAplicacion.exito(context)),
              TipoLinea.eliminada => ('−', color.error),
              _ => (' ', null),
            };
            return Container(
              color: tono?.withValues(alpha: .12),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              child: Text(
                fila == null
                    ? '⋯'
                    : conSignos
                    ? '$signo ${fila.texto}'
                    : fila.texto,
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 12,
                  height: 1.5,
                  color: fila == null
                      ? TemaAplicacion.tenue(context)
                      : color.onSurface,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
