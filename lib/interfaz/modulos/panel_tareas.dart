// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/tarea.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../componentes/dialogo_texto.dart';
import '../componentes/elementos_comunes.dart';
import '../componentes/selector_espacio.dart';
import '../tema_aplicacion.dart';

class PanelTareas extends StatefulWidget {
  const PanelTareas({super.key, required this.controlador});
  final ControladorBoveda controlador;
  @override
  State<PanelTareas> createState() => _EstadoPanelTareas();
}

class _EstadoPanelTareas extends State<PanelTareas> {
  String _filtro = 'todas';
  Future<void> _anadir({String? padre}) async {
    final titulo = await showDialog<String>(
      context: context,
      builder: (_) => DialogoTexto(
        titulo: t(padre == null ? 'Nueva tarea' : 'Nueva subtarea'),
      ),
    );
    if (titulo != null) widget.controlador.anadirTarea(titulo, padre: padre);
  }

  @override
  Widget build(BuildContext context) {
    final tareas = widget.controlador.tareas
        .where(
          (tarea) =>
              _filtro == 'todas' ||
              tarea.completada == (_filtro == 'completadas'),
        )
        .toList();
    final completadas = widget.controlador.tareas
        .where((tarea) => tarea.completada)
        .length;
    // La lista conserva una medida cómoda y la barra de desplazamiento
    // permanece en el borde de la ventana.
    return LayoutBuilder(
      builder: (context, limites) => _contenido(
        context,
        tareas,
        completadas,
        ((limites.maxWidth - 760) / 2).clamp(24.0, double.infinity),
      ),
    );
  }

  Widget _contenido(
    BuildContext context,
    List<Tarea> tareas,
    int completadas,
    double margen,
  ) {
    return ListView(
      padding: EdgeInsets.fromLTRB(margen, 32, margen, 40),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 240),
            child: Transform.translate(
              // El nombre se alinea con el título pese a su relleno.
              offset: const Offset(-10, 0),
              child: SelectorEspacio(controlador: widget.controlador),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 20,
          runSpacing: 16,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t('De la idea a la acción.'),
                  style: TemaAplicacion.tituloPagina.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  t('{cantidad} tareas completadas', {'cantidad': completadas}),
                  style: TextStyle(
                    fontSize: 13,
                    color: TemaAplicacion.tenue(context),
                  ),
                ),
              ],
            ),
            FilledButton.icon(
              onPressed: () => _anadir(),
              icon: const Icon(Icons.add, size: 18),
              label: Text(t('Nueva tarea')),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [
              for (final entrada in {
                'todas': 'Todas',
                'pendientes': 'Pendientes',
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
        if (tareas.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 32),
            child: EstadoVacio(
              icono: Icons.checklist_rounded,
              mensaje: t('No hay tareas en esta vista.'),
            ),
          ),
        for (final tarea in tareas)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 4, 4),
                child: _fila(tarea, 0),
              ),
            ),
          ),
      ],
    );
  }

  Widget _fila(Tarea tarea, int nivel) => Column(
    children: [
      Row(
        children: [
          Checkbox(
            value: tarea.completada,
            onChanged: (valor) =>
                widget.controlador.completarTarea(tarea.id, valor ?? false),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tarea.titulo,
                  style: TextStyle(
                    fontSize: 14,
                    color: tarea.completada
                        ? TemaAplicacion.tenue(context)
                        : null,
                    decoration: tarea.completada
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
                if (tarea.vencimiento != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      MaterialLocalizations.of(context)
                          .formatMediumDate(tarea.vencimiento!.toLocal()),
                      style: TextStyle(
                        fontSize: 11.5,
                        color:
                            !tarea.completada &&
                                tarea.vencimiento!.toLocal().isBefore(
                                  DateTime(
                                    DateTime.now().year,
                                    DateTime.now().month,
                                    DateTime.now().day,
                                  ),
                                )
                            ? Theme.of(context).colorScheme.error
                            : TemaAplicacion.tenue(context),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: t('Opciones de tarea'),
            icon: const Icon(Icons.more_horiz, size: 18),
            onSelected: (accion) async {
              if (accion == 'anadir') {
                await _anadir(padre: tarea.id);
                return;
              }
              if (accion == 'fecha') {
                final elegida = await showDatePicker(
                  context: context,
                  initialDate: tarea.vencimiento?.toLocal() ?? DateTime.now(),
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (elegida != null && mounted) {
                  widget.controlador.programarTarea(tarea.id, elegida);
                }
                return;
              }
              if (accion == 'quitar_fecha') {
                widget.controlador.programarTarea(tarea.id, null);
                return;
              }
              if (accion == 'editar') {
                final titulo = await showDialog<String>(
                  context: context,
                  builder: (_) => DialogoTexto(
                    titulo: t('Editar tarea'),
                    inicial: tarea.titulo,
                  ),
                );
                if (titulo != null) {
                  widget.controlador.editarTarea(tarea.id, titulo);
                }
              }
              if (accion == 'eliminar' && mounted) {
                final confirmar = await showDialog<bool>(
                  context: context,
                  builder: (contexto) => AlertDialog(
                    title: Text(t('Eliminar tarea')),
                    content: Text(t('Se eliminarán la tarea y sus subtareas.')),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(contexto, false),
                        child: Text(t('Cancelar')),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(contexto, true),
                        child: Text(t('Eliminar')),
                      ),
                    ],
                  ),
                );
                if (confirmar == true) {
                  widget.controlador.eliminarTarea(tarea.id);
                }
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'anadir', child: Text(t('Nueva subtarea'))),
              PopupMenuItem(
                value: 'fecha',
                child: Text(t('Fecha de vencimiento')),
              ),
              if (tarea.vencimiento != null)
                PopupMenuItem(
                  value: 'quitar_fecha',
                  child: Text(t('Quitar fecha')),
                ),
              PopupMenuItem(value: 'editar', child: Text(t('Editar tarea'))),
              PopupMenuItem(
                value: 'eliminar',
                child: Text(t('Eliminar tarea')),
              ),
            ],
          ),
        ],
      ),
      for (final subtarea in tarea.subtareas)
        Padding(
          padding: EdgeInsets.only(left: nivel < 3 ? 28 : 0),
          child: _fila(subtarea, nivel + 1),
        ),
    ],
  );
}
