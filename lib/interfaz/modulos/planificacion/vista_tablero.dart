// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../dominio/tarea.dart';
import '../../../idiomas/gestor_idiomas.dart';
import '../../../plugins/planificacion/plan.dart';
import '../../componentes/elementos_comunes.dart';
import '../../componentes/menu_contextual.dart';
import '../../tema_aplicacion.dart';
import 'comunes_plan.dart';

/// Una columna por estado. Muestra las tareas sin subtareas: el estado de las
/// demás depende de las que contienen.
class VistaTablero extends StatefulWidget {
  const VistaTablero({super.key, required this.datos});
  final DatosPlan datos;

  @override
  State<VistaTablero> createState() => _EstadoVistaTablero();
}

class _EstadoVistaTablero extends State<VistaTablero> {
  final _desplazamiento = ScrollController();
  DatosPlan get d => widget.datos;

  @override
  void dispose() {
    _desplazamiento.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limites) {
      const separacion = 12.0;
      final columnas = EstadoTarea.values.length;
      final ancho =
          ((limites.maxWidth - 32 - separacion * (columnas - 1)) / columnas)
              .clamp(232.0, 340.0);
      final hojas = d.hojas;
      return Scrollbar(
        controller: _desplazamiento,
        child: SingleChildScrollView(
          controller: _desplazamiento,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final estado in EstadoTarea.values) ...[
                if (estado.index > 0) const SizedBox(width: separacion),
                SizedBox(
                  width: ancho,
                  child: _columna(
                    context,
                    estado,
                    _ordenadas(
                      hojas.where((n) => n.tarea.estadoActual == estado),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );

  /// Lo más urgente arriba; entre iguales, lo que antes termina.
  List<NodoPlan> _ordenadas(Iterable<NodoPlan> nodos) =>
      [...nodos]..sort((a, b) {
        final p = b.tarea.prioridad.index.compareTo(a.tarea.prioridad.index);
        if (p != 0) return p;
        final fa = a.periodo?.fin, fb = b.periodo?.fin;
        if (fa == null || fb == null) {
          return fa == fb ? 0 : (fa == null ? 1 : -1);
        }
        return fa.compareTo(fb);
      });

  Widget _columna(
    BuildContext context,
    EstadoTarea estado,
    List<NodoPlan> nodos,
  ) => DragTarget<NodoPlan>(
    onWillAcceptWithDetails: (detalles) =>
        detalles.data.tarea.estadoActual != estado,
    onAcceptWithDetails: (detalles) =>
        d.acciones.cambiarEstado(detalles.data, estado),
    builder: (context, candidatos, _) => Container(
      key: ValueKey('columna-${estado.name}'),
      decoration: BoxDecoration(
        color: TemaAplicacion.sidebar(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          width: candidatos.isEmpty ? 1 : 2,
          color: candidatos.isEmpty
              ? Theme.of(context).dividerColor
              : Theme.of(context).colorScheme.primary,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 4, 4),
            child: Row(
              children: [
                Icon(
                  EstiloPlan.iconoEstado(estado),
                  size: 16,
                  color: EstiloPlan.colorEstado(context, estado),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${EstiloPlan.nombreEstado(estado)} · ${nodos.length}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: t('Nueva tarea'),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.add, size: 18),
                  onPressed: () => d.acciones.nuevaTarea(estado: estado),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
              itemCount: nodos.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) => _arrastrable(context, nodos[i]),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _arrastrable(BuildContext context, NodoPlan nodo) {
    final tarjeta = _tarjeta(context, nodo);
    final previa = Material(
      elevation: 6,
      color: TemaAplicacion.elevada(context),
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 220),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            nodo.tarea.titulo,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
    final tactil = switch (Theme.of(context).platform) {
      TargetPlatform.android || TargetPlatform.iOS => true,
      _ => false,
    };
    // Sin mantener pulsado, en una pantalla táctil no se podría desplazar.
    return tactil
        ? LongPressDraggable<NodoPlan>(
            data: nodo,
            // Antes de que el menú de la tarjeta se quede con el gesto.
            delay: const Duration(milliseconds: 300),
            dragAnchorStrategy: pointerDragAnchorStrategy,
            feedback: previa,
            childWhenDragging: Opacity(opacity: .4, child: tarjeta),
            child: tarjeta,
          )
        : Draggable<NodoPlan>(
            data: nodo,
            dragAnchorStrategy: pointerDragAnchorStrategy,
            feedback: previa,
            childWhenDragging: Opacity(opacity: .4, child: tarjeta),
            child: tarjeta,
          );
  }

  Widget _tarjeta(BuildContext context, NodoPlan nodo) {
    final detalles = detallesTarea(
      context,
      d,
      nodo,
      estado: false,
      proyecto: d.filtro.proyecto == null,
    );
    return MenuContextual(
      key: ValueKey('tarjeta-${nodo.id}'),
      compacto: true,
      descripcion: t('Acciones de {titulo}', {'titulo': nodo.tarea.titulo}),
      acciones: d.acciones.menuTarea(nodo),
      construir: (boton) => RevelarAlPasar(
        construir: (context, visible) => Material(
          color: TemaAplicacion.elevada(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(color: Theme.of(context).dividerColor),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => d.acciones.editarTarea(nodo),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 2, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Text(
                            nodo.tarea.titulo,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: nodo.tarea.completada
                                  ? TemaAplicacion.tenue(context)
                                  : Theme.of(context).colorScheme.onSurface,
                              decoration: nodo.tarea.completada
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                        ),
                      ),
                      Opacity(opacity: visible ? 1 : 0, child: boton),
                    ],
                  ),
                  if (nodo.padre case final padre?)
                    Text(
                      padre.tarea.titulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: TemaAplicacion.tenue(context),
                      ),
                    ),
                  if (detalles.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8, right: 10),
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 5,
                        children: detalles,
                      ),
                    ),
                  if (!nodo.tarea.completada && nodo.avance > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8, right: 10),
                      child: BarraAvance(nodo.avance),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
