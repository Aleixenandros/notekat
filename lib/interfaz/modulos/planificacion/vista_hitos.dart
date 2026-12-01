// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../dominio/proyecto.dart';
import '../../../idiomas/gestor_idiomas.dart';
import '../../../plugins/ajustes_planificacion.dart';
import '../../../plugins/planificacion/fechas_plan.dart';
import '../../componentes/elementos_comunes.dart';
import '../../componentes/menu_contextual.dart';
import '../../tema_aplicacion.dart';
import 'comunes_plan.dart';

class VistaHitos extends StatelessWidget {
  const VistaHitos({super.key, required this.datos});
  final DatosPlan datos;

  @override
  Widget build(BuildContext context) {
    final hitos = datos.hitosVisibles;
    if (hitos.isEmpty) {
      return EstadoVacio(
        icono: Icons.flag_outlined,
        mensaje: t('Un hito marca una fecha clave: una entrega, una revisión…'),
        accion: FilledButton.icon(
          onPressed: datos.acciones.nuevoHito,
          icon: const Icon(Icons.add, size: 18),
          label: Text(t('Nuevo hito')),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, limites) {
        final margen = ((limites.maxWidth - 860) / 2).clamp(
          16.0,
          double.infinity,
        );
        return ListView.separated(
          padding: EdgeInsets.fromLTRB(margen, 0, margen, 40),
          itemCount: hitos.length,
          separatorBuilder: (_, _) => const Divider(),
          itemBuilder: (context, i) => FilaHito(datos: datos, hito: hitos[i]),
        );
      },
    );
  }
}

class FilaHito extends StatelessWidget {
  const FilaHito({super.key, required this.datos, required this.hito});
  final DatosPlan datos;
  final Hito hito;

  @override
  Widget build(BuildContext context) {
    final tareas = datos.plan.tareasDeHito(hito.id);
    final situacion = datos.plan.situacion(hito, datos.hoy);
    final color = EstiloPlan.colorSituacion(context, situacion);
    final proyecto = datos.proyecto(hito.proyecto);
    final dia = Dias.solo(hito.fecha);
    final faltan = Dias.entre(datos.hoy, dia);
    return MenuContextual(
      key: ValueKey('hito-${hito.id}'),
      descripcion: t('Acciones de {titulo}', {'titulo': hito.titulo}),
      acciones: [
        MenuItemButton(
          leadingIcon: const Icon(Icons.edit_outlined, size: 18),
          onPressed: () => datos.acciones.editarHito(hito),
          child: Text(t('Editar hito')),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.add_task, size: 18),
          onPressed: () =>
              datos.acciones.nuevaTarea(hito: hito.id, proyecto: hito.proyecto),
          child: Text(t('Nueva tarea')),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.filter_list, size: 18),
          onPressed: () => datos.acciones.filtrar(
            datos.filtro.con(hito: () => hito.id),
            vista: VistaPlan.lista,
          ),
          child: Text(t('Ver sus tareas')),
        ),
        const Divider(),
        MenuItemButton(
          leadingIcon: const Icon(Icons.delete_outline, size: 18),
          onPressed: () => datos.acciones.eliminarHito(hito),
          child: Text(t('Eliminar hito')),
        ),
      ],
      construir: (boton) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => datos.acciones.editarHito(hito),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 0, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconButton(
                key: ValueKey('alcanzar-${hito.id}'),
                tooltip: t(
                  hito.alcanzado ? 'Marcar como pendiente' : 'Marcar alcanzado',
                ),
                onPressed: () => datos.controlador.guardarHito(
                  hito.copiar(alcanzado: !hito.alcanzado),
                ),
                icon: hito.alcanzado
                    ? Icon(Icons.check_circle, size: 20, color: color)
                    : RomboHito(color: color),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hito.titulo,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: hito.alcanzado
                            ? TemaAplicacion.tenue(context)
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 14,
                      runSpacing: 4,
                      children: [
                        DatoPlan(
                          Icons.event_outlined,
                          hito.alcanzado
                              ? EstiloPlan.fecha(context, dia)
                              : '${EstiloPlan.fecha(context, dia)} · ${_plazo(faltan)}',
                        ),
                        DatoPlan(
                          Icons.circle,
                          t(EstiloPlan.nombresSituacion[situacion]!),
                          color: color,
                        ),
                        if (proyecto != null)
                          DatoPlan(
                            Icons.folder_special_outlined,
                            proyecto.nombre,
                            color: EstiloPlan.colorProyecto(
                              context,
                              proyecto.color,
                            ),
                          ),
                        if (tareas.isNotEmpty)
                          DatoPlan(
                            Icons.checklist_rounded,
                            t('{hechas} de {total} tareas', {
                              'hechas': tareas
                                  .where((n) => n.tarea.completada)
                                  .length,
                              'total': tareas.length,
                            }),
                          ),
                      ],
                    ),
                    if (hito.descripcion.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        hito.descripcion,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: TemaAplicacion.tenue(context),
                        ),
                      ),
                    ],
                    if (tareas.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      BarraAvance(datos.plan.avanceDe(tareas), color: color),
                    ],
                  ],
                ),
              ),
              boton,
            ],
          ),
        ),
      ),
    );
  }

  static String _plazo(int dias) => switch (dias) {
    0 => t('hoy'),
    1 => t('mañana'),
    -1 => t('ayer'),
    > 0 => t('faltan {cantidad} días', {'cantidad': dias}),
    _ => t('hace {cantidad} días', {'cantidad': -dias}),
  };
}
