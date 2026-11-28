// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/diferencias.dart';
import '../../dominio/nota.dart';
import '../../dominio/version_nota.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../tema_aplicacion.dart';
import 'elementos_comunes.dart';

/// Versiones anteriores de una nota, comparadas con su contenido actual.
/// Devuelve `true` si se ha restaurado alguna.
class DialogoHistorial extends StatefulWidget {
  const DialogoHistorial({
    super.key,
    required this.controlador,
    required this.nota,
  });
  final ControladorBoveda controlador;
  final Nota nota;

  @override
  State<DialogoHistorial> createState() => _EstadoDialogoHistorial();
}

class _EstadoDialogoHistorial extends State<DialogoHistorial> {
  late final List<VersionNota> _versiones = widget.controlador.versionesDe(
    widget.nota.id,
  );
  late final List<List<LineaDiferencia>> _diferencias = [
    for (final version in _versiones)
      compararLineas(version.contenido, widget.nota.contenido),
  ];
  int _elegida = 0;
  bool _completa = false;

  String _fecha(BuildContext context, DateTime fecha) {
    final formato = MaterialLocalizations.of(context);
    final local = fecha.toLocal();
    return '${formato.formatMediumDate(local)} · '
        '${formato.formatTimeOfDay(TimeOfDay.fromDateTime(local), alwaysUse24HourFormat: true)}';
  }

  int _contar(int indice, TipoLinea tipo) =>
      _diferencias[indice].where((linea) => linea.tipo == tipo).length;

  String _resumen(int indice) =>
      '+${_contar(indice, TipoLinea.anadida)} '
      '−${_contar(indice, TipoLinea.eliminada)}';

  void _restaurar() {
    widget.controlador.restaurarVersion(widget.nota.id, _versiones[_elegida]);
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final tamano = MediaQuery.sizeOf(context);
    final estrecho = tamano.width < 700;
    return AlertDialog(
      insetPadding: EdgeInsets.all(estrecho ? 12 : 40),
      title: Text(t('Historial de la nota')),
      content: SizedBox(
        width: 860,
        height: tamano.height * .65,
        child: _versiones.isEmpty
            ? EstadoVacio(
                icono: Icons.history,
                mensaje: t(
                  'Cuando modifiques esta nota, aquí aparecerán sus versiones anteriores.',
                ),
              )
            : estrecho
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<int>(
                    key: const Key('versiones-nota'),
                    initialValue: _elegida,
                    isExpanded: true,
                    items: [
                      for (var i = 0; i < _versiones.length; i++)
                        DropdownMenuItem(
                          value: i,
                          child: Text(
                            '${_fecha(context, _versiones[i].fecha)}  ${_resumen(i)}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (i) => setState(() => _elegida = i!),
                  ),
                  const SizedBox(height: 12),
                  Expanded(child: _detalle(context)),
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 220,
                    child: Material(
                      type: MaterialType.transparency,
                      child: ListView.builder(
                        itemCount: _versiones.length,
                        itemBuilder: (context, i) => ListTile(
                          key: ValueKey('version-$i'),
                          dense: true,
                          selected: i == _elegida,
                          title: Text(_fecha(context, _versiones[i].fecha)),
                          subtitle: Text(_resumen(i)),
                          onTap: () => setState(() => _elegida = i),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(child: _detalle(context)),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('Cerrar')),
        ),
        if (_versiones.isNotEmpty && !widget.nota.eliminada)
          FilledButton(
            onPressed: _versiones[_elegida].contenido == widget.nota.contenido
                ? null
                : _restaurar,
            child: Text(t('Restaurar esta versión')),
          ),
      ],
    );
  }

  Widget _detalle(BuildContext context) {
    final version = _versiones[_elegida];
    final color = Theme.of(context).colorScheme;
    final filas = _completa
        ? [
            for (final linea in version.contenido.split('\n'))
              LineaDiferencia(TipoLinea.igual, linea),
          ]
        : _resumir(_diferencias[_elegida]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            ChoiceChip(
              label: Text(t('Cambios')),
              selected: !_completa,
              onSelected: (_) => setState(() => _completa = false),
            ),
            ChoiceChip(
              label: Text(t('Texto completo')),
              selected: _completa,
              onSelected: (_) => setState(() => _completa = true),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          t(
            _completa ? 'Así estaba la nota en esa fecha.' : 'Cambios desde esa versión hasta la actual: − quitado, + añadido.',
          ),
          style: TextStyle(fontSize: 12, color: TemaAplicacion.tenue(context)),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              border: Border.all(color: Theme.of(context).dividerColor),
              borderRadius: BorderRadius.circular(8),
            ),
            clipBehavior: Clip.antiAlias,
            child: SelectionArea(
              child: ListView.builder(
                key: ValueKey((_elegida, _completa)),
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 2,
                    ),
                    child: Text(
                      fila == null
                          ? '⋯'
                          : _completa
                          ? fila.texto
                          : '$signo ${fila.texto}',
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
          ),
        ),
      ],
    );
  }

  /// Deja tres líneas de contexto; `null` marca un tramo sin cambios omitido.
  List<LineaDiferencia?> _resumir(List<LineaDiferencia> lineas) {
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
}
