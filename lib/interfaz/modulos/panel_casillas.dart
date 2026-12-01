// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/ruta_carpeta.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../../plugins/ajustes_casillas.dart';
import '../../plugins/plugin_casillas.dart';
import '../../plugins/registro_plugins.dart';
import '../componentes/elementos_comunes.dart';
import '../componentes/selector_espacio.dart';
import '../tema_aplicacion.dart';

/// Índice de casillas `- [ ]` extraídas de las notas activas del espacio.
class PanelCasillas extends StatefulWidget {
  const PanelCasillas({
    super.key,
    required this.controlador,
    required this.alAbrirNota,
  });

  final ControladorBoveda controlador;
  final void Function(String notaId, int offset) alAbrirNota;

  @override
  State<PanelCasillas> createState() => _EstadoPanelCasillas();
}

class _EstadoPanelCasillas extends State<PanelCasillas> {
  late String _filtro =
      AjustesCasillas.desde(widget.controlador.preferencias).mostrarCompletadas
      ? 'todas'
      : 'pendientes';

  void _alternar(CasillaNota casilla) {
    final nota = widget.controlador.notaPorId(casilla.notaId);
    if (nota == null || nota.eliminada) return;
    final actualizado = RegistroPlugins.casillas.alternar(
      nota.contenido,
      casilla,
    );
    if (actualizado != null) {
      widget.controlador.actualizarContenido(nota.id, actualizado);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ajustes = AjustesCasillas.desde(widget.controlador.preferencias);
    final notas = widget.controlador.notasActivas.toList()
      ..sort((a, b) => b.modificadaEl.compareTo(a.modificadaEl));
    final todas = RegistroPlugins.casillas.extraer(
      notas,
      incluirCompletadas: true,
    );
    final pendientes = todas.where((c) => !c.marcada).length;
    final completadas = todas.length - pendientes;
    final visibles = [
      for (final casilla in todas)
        if (_filtro == 'todas' ||
            (_filtro == 'pendientes' && !casilla.marcada) ||
            (_filtro == 'completadas' && casilla.marcada))
          casilla,
    ];
    return LayoutBuilder(
      builder: (context, limites) => _contenido(
        context,
        visibles,
        pendientes: pendientes,
        completadas: completadas,
        agrupar: ajustes.agruparPorNota,
        margen: ((limites.maxWidth - 760) / 2).clamp(24.0, double.infinity),
      ),
    );
  }

  Widget _contenido(
    BuildContext context,
    List<CasillaNota> casillas, {
    required int pendientes,
    required int completadas,
    required bool agrupar,
    required double margen,
  }) {
    final porNota = <String, List<CasillaNota>>{};
    if (agrupar) {
      for (final casilla in casillas) {
        (porNota[casilla.notaId] ??= []).add(casilla);
      }
    }
    return ListView(
      padding: EdgeInsets.fromLTRB(margen, 32, margen, 40),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 240),
            child: Transform.translate(
              offset: const Offset(-10, 0),
              child: SelectorEspacio(controlador: widget.controlador),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          t('Casillas Markdown'),
          style: TemaAplicacion.tituloPagina.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          t('{pendientes} pendientes · {completadas} completadas', {
            'pendientes': pendientes,
            'completadas': completadas,
          }),
          style: TextStyle(
            fontSize: 13,
            fontFeatures: TemaAplicacion.cifrasTabulares,
            color: TemaAplicacion.tenue(context),
          ),
        ),
        const SizedBox(height: 24),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: SegmentedButton<String>(
            key: const Key('filtro-casillas'),
            showSelectedIcon: false,
            segments: [
              for (final entrada in const {
                'pendientes': 'Pendientes',
                'todas': 'Todas',
                'completadas': 'Completadas',
              }.entries)
                ButtonSegment(
                  value: entrada.key,
                  label: Text(t(entrada.value)),
                ),
            ],
            selected: {_filtro},
            onSelectionChanged: (valor) =>
                setState(() => _filtro = valor.first),
          ),
        ),
        const SizedBox(height: 20),
        if (casillas.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 32),
            child: EstadoVacio(
              icono: Icons.fact_check_outlined,
              mensaje: t('No hay casillas en esta vista.'),
            ),
          )
        else if (agrupar)
          for (final grupo in porNota.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 8, 8, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 2, 6, 4),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: () => widget.alAbrirNota(
                            grupo.first.notaId,
                            grupo.first.offsetLinea,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 4,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.description_outlined,
                                  size: 16,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    grupo.first.tituloNota,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                    ),
                                  ),
                                ),
                                if (grupo.first.carpeta.isNotEmpty) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    RutaCarpeta.legible(grupo.first.carpeta),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: TemaAplicacion.tenue(context),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                      const Divider(height: 8),
                      for (final casilla in grupo)
                        _fila(context, casilla, mostrarNota: false),
                    ],
                  ),
                ),
              ),
            )
        else
          for (final casilla in casillas)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 4, 8, 4),
                  child: _fila(context, casilla, mostrarNota: true),
                ),
              ),
            ),
      ],
    );
  }

  Widget _fila(
    BuildContext context,
    CasillaNota casilla, {
    required bool mostrarNota,
  }) => Row(
    key: ValueKey('casilla-indice-${casilla.notaId}-${casilla.linea}'),
    children: [
      Checkbox(value: casilla.marcada, onChanged: (_) => _alternar(casilla)),
      Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: () => widget.alAbrirNota(casilla.notaId, casilla.offsetLinea),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  casilla.texto,
                  style: TextStyle(
                    fontSize: 14,
                    color: casilla.marcada
                        ? TemaAplicacion.tenue(context)
                        : null,
                    decoration: casilla.marcada
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  mostrarNota
                      ? '${casilla.tituloNota} · ${t('Línea {linea}', {'linea': casilla.linea})}'
                      : t('Línea {linea}', {'linea': casilla.linea}),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontFeatures: TemaAplicacion.cifrasTabulares,
                    color: TemaAplicacion.tenue(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      IconButton(
        tooltip: t('Ir a la línea'),
        icon: const Icon(Icons.open_in_new, size: 17),
        onPressed: () =>
            widget.alAbrirNota(casilla.notaId, casilla.offsetLinea),
      ),
    ],
  );
}
