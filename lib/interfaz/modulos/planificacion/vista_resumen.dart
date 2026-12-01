// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../dominio/tarea.dart';
import '../../../idiomas/gestor_idiomas.dart';
import '../../../plugins/ajustes_planificacion.dart';
import '../../../plugins/planificacion/exportacion_plan.dart';
import '../../../plugins/planificacion/fechas_plan.dart';
import '../../../plugins/planificacion/plan.dart';
import '../../componentes/elementos_comunes.dart';
import '../../tema_aplicacion.dart';
import 'comunes_plan.dart';
import 'vista_hitos.dart';

class VistaResumen extends StatelessWidget {
  const VistaResumen({super.key, required this.datos});
  final DatosPlan datos;

  @override
  Widget build(BuildContext context) {
    final d = datos;
    final hojas = d.hojas;
    final abiertas = hojas.where((n) => !n.tarea.completada).toList();
    final atrasadas = abiertas.where((n) => n.atrasada(d.hoy)).toList();
    final semana = Dias.sumar(d.hoy, 7);
    final proximas = abiertas.where((n) {
      final fin = n.periodo?.fin;
      return fin != null && !fin.isBefore(d.hoy) && fin.isBefore(semana);
    }).toList();
    final hace = Dias.sumar(d.hoy, -6);
    final recientes = hojas.where((n) {
      final fecha = n.tarea.completadaEl;
      return fecha != null && !Dias.solo(fecha).isBefore(hace);
    }).length;
    final atencion = {
      ...atrasadas,
      ...abiertas.where(
        (n) =>
            d.plan.incumpleDependencias(n) ||
            n.tarea.estadoActual == EstadoTarea.bloqueada,
      ),
    }.toList();
    final hitos = d.hitosVisibles.where((h) => !h.alcanzado).take(5).toList();
    if (hojas.isEmpty && d.plan.proyectos.isEmpty && d.plan.hitos.isEmpty) {
      return EstadoVacio(
        icono: Icons.dashboard_outlined,
        mensaje: t(
          'Crea un proyecto y añade tareas para ver aquí cómo avanza.',
        ),
        accion: FilledButton.icon(
          onPressed: d.acciones.nuevoProyecto,
          icon: const Icon(Icons.add, size: 18),
          label: Text(t('Nuevo proyecto')),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, limites) {
        final margen = ((limites.maxWidth - 1100) / 2).clamp(
          16.0,
          double.infinity,
        );
        final dos = limites.maxWidth >= 860;
        final izquierda = [
          if (d.proyectosVisibles.isNotEmpty)
            _seccion(context, 'Proyectos', _proyectos(context)),
          _seccion(
            context,
            'Necesitan atención',
            atencion.isEmpty
                ? [_nada(context, 'Nada atrasado ni bloqueado.')]
                : [
                    for (final nodo in atencion.take(8)) _tarea(context, nodo),
                    if (atencion.length > 8)
                      _nada(context, 'y {cantidad} más', {
                        'cantidad': atencion.length - 8,
                      }),
                  ],
          ),
        ];
        final derecha = [
          _seccion(
            context,
            'Próximos hitos',
            hitos.isEmpty
                ? [_nada(context, 'No hay hitos pendientes.')]
                : [for (final hito in hitos) FilaHito(datos: d, hito: hito)],
          ),
          _seccion(
            context,
            'Vencen en siete días',
            proximas.isEmpty
                ? [_nada(context, 'Nada vence esta semana.')]
                : [for (final nodo in proximas.take(8)) _tarea(context, nodo)],
          ),
          if (abiertas.any((n) => n.tarea.responsable.isNotEmpty))
            _seccion(
              context,
              'Carga por responsable',
              _carga(context, abiertas),
            ),
        ];
        return ListView(
          padding: EdgeInsets.fromLTRB(margen, 0, margen, 40),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _cifra(context, abiertas.length, 'Abiertas', () {
                  d.acciones.filtrar(
                    d.filtro.con(ocultarCompletadas: true),
                    vista: VistaPlan.lista,
                  );
                }),
                _cifra(
                  context,
                  abiertas
                      .where((n) => n.tarea.estadoActual == EstadoTarea.enCurso)
                      .length,
                  'En curso',
                  () => d.acciones.filtrar(
                    d.filtro.con(estados: {EstadoTarea.enCurso}),
                    vista: VistaPlan.lista,
                  ),
                ),
                _cifra(
                  context,
                  atrasadas.length,
                  'Atrasadas',
                  () => d.acciones.filtrar(
                    d.filtro.con(soloAtrasadas: true),
                    vista: VistaPlan.lista,
                  ),
                  color: atrasadas.isEmpty
                      ? null
                      : Theme.of(context).colorScheme.error,
                ),
                _cifra(
                  context,
                  recientes,
                  'Completadas en siete días',
                  () => d.acciones.filtrar(
                    d.filtro.con(
                      ocultarCompletadas: false,
                      estados: {EstadoTarea.completada},
                    ),
                    vista: VistaPlan.lista,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (dos)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: Column(children: izquierda)),
                  const SizedBox(width: 40),
                  Expanded(child: Column(children: derecha)),
                ],
              )
            else ...[
              ...izquierda,
              ...derecha,
            ],
          ],
        );
      },
    );
  }

  Widget _cifra(
    BuildContext context,
    int valor,
    String texto,
    VoidCallback alPulsar, {
    Color? color,
  }) => OutlinedButton(
    onPressed: alPulsar,
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$valor ',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              fontFeatures: TemaAplicacion.cifrasTabulares,
              color: color ?? Theme.of(context).colorScheme.onSurface,
            ),
          ),
          TextSpan(
            text: t(texto),
            style: TextStyle(
              fontWeight: FontWeight.w400,
              color: TemaAplicacion.tenue(context),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _seccion(BuildContext context, String titulo, List<Widget> hijos) =>
      Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t(titulo),
              style: TemaAplicacion.tituloApartado.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            const Divider(),
            ...hijos,
          ],
        ),
      );

  Widget _nada(
    BuildContext context,
    String texto, [
    Map<String, Object> valores = const {},
  ]) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Text(
      t(texto, valores),
      style: TextStyle(fontSize: 13, color: TemaAplicacion.tenue(context)),
    ),
  );

  List<Widget> _proyectos(BuildContext context) => [
    for (final proyecto in datos.proyectosVisibles)
      InkWell(
        onTap: () => datos.acciones.abrirProyecto(proyecto.id, VistaPlan.lista),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      proyecto.nombre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (_fueraDePlazo(proyecto.id))
                    DatoPlan(
                      Icons.warning_amber_rounded,
                      t('Fuera de plazo'),
                      color: EstiloPlan.aviso(context),
                    )
                  else if (datos.plan.periodoDe(proyecto) case final periodo?)
                    DatoPlan(
                      Icons.event_outlined,
                      EstiloPlan.periodo(context, periodo),
                    ),
                ],
              ),
              const SizedBox(height: 7),
              BarraAvance(
                datos.plan.avanceDe(datos.plan.raicesDe(proyecto.id)),
                color: EstiloPlan.colorProyecto(context, proyecto.color),
              ),
            ],
          ),
        ),
      ),
  ];

  /// Alguna tarea abierta termina después del fin previsto.
  bool _fueraDePlazo(String id) {
    final fin = datos.proyecto(id)?.fin;
    if (fin == null) return false;
    return datos.plan
        .raicesDe(id)
        .expand((n) => n.hojas)
        .any(
          (n) =>
              !n.tarea.completada &&
              (n.periodo?.fin.isAfter(Dias.solo(fin)) ?? false),
        );
  }

  Widget _tarea(BuildContext context, NodoPlan nodo) => InkWell(
    onTap: () => datos.acciones.editarTarea(nodo),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(nodo.tarea.titulo, style: const TextStyle(fontSize: 13.5)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: detallesTarea(context, datos, nodo),
          ),
        ],
      ),
    ),
  );

  List<Widget> _carga(BuildContext context, List<NodoPlan> abiertas) {
    final carga = <String, (int, double)>{};
    for (final nodo in abiertas) {
      final quien = nodo.tarea.responsable;
      if (quien.isEmpty) continue;
      final (tareas, horas) = carga[quien] ?? (0, 0.0);
      carga[quien] = (tareas + 1, horas + nodo.tarea.estimacion);
    }
    final filas = carga.entries.toList()
      ..sort((a, b) => b.value.$1.compareTo(a.value.$1));
    final maximo = filas.first.value.$1;
    return [
      for (final fila in filas)
        InkWell(
          onTap: () => datos.acciones.filtrar(
            datos.filtro.con(
              responsable: () => fila.key,
              ocultarCompletadas: true,
            ),
            vista: VistaPlan.lista,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    fila.key,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                Expanded(
                  flex: 4,
                  child: ExcludeSemantics(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: fila.value.$1 / maximo,
                        minHeight: 6,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: Text(
                    fila.value.$2 > 0
                        ? t('{tareas} tareas · {horas} h', {
                            'tareas': fila.value.$1,
                            'horas': ExportacionPlan.horas(fila.value.$2),
                          })
                        : t('{tareas} tareas', {'tareas': fila.value.$1}),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontSize: 12,
                      fontFeatures: TemaAplicacion.cifrasTabulares,
                      color: TemaAplicacion.tenue(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
    ];
  }
}
