// ignore_for_file: deprecated_member_use
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../dominio/proyecto.dart';
import '../../../idiomas/gestor_idiomas.dart';
import '../../../plugins/ajustes_planificacion.dart';
import '../../../plugins/planificacion/fechas_plan.dart';
import '../../../plugins/planificacion/plan.dart';
import '../../componentes/elementos_comunes.dart';
import '../../tema_aplicacion.dart';
import 'comunes_plan.dart';
import 'linea_tiempo.dart';
import 'vista_gantt.dart';

typedef _Carril = ({Proyecto? proyecto, NodoPlan? fase, List<Hito>? hitos});

/// Proyectos, fases e hitos a vista de pájaro. Una fase es una tarea de primer
/// nivel que contiene otras.
class VistaHojaRuta extends StatefulWidget {
  const VistaHojaRuta({super.key, required this.datos});
  final DatosPlan datos;

  @override
  State<VistaHojaRuta> createState() => _EstadoVistaHojaRuta();
}

class _EstadoVistaHojaRuta extends State<VistaHojaRuta> {
  final _linea = GlobalKey<EstadoLineaTiempo>();
  DatosPlan get d => widget.datos;

  @override
  Widget build(BuildContext context) {
    final carriles = <_Carril>[];
    Periodo? total;
    for (final proyecto in d.proyectosVisibles) {
      final periodo = d.plan.periodoDe(proyecto);
      if (periodo != null) total = total?.unir(periodo) ?? periodo;
      carriles.add((proyecto: proyecto, fase: null, hitos: null));
      final hitos = d.hitosVisibles
          .where((h) => h.proyecto == proyecto.id)
          .toList();
      if (hitos.isNotEmpty) {
        carriles.add((proyecto: null, fase: null, hitos: hitos));
      }
      for (final fase in d.plan.raicesDe(proyecto.id)) {
        if (!fase.hoja &&
            fase.periodo != null &&
            d.visibles.contains(fase.id)) {
          carriles.add((proyecto: null, fase: fase, hitos: null));
        }
      }
    }
    if (carriles.isEmpty) {
      return EstadoVacio(
        icono: Icons.route_outlined,
        mensaje: t(
          'La hoja de ruta reúne los proyectos con sus fases e hitos.',
        ),
        accion: FilledButton.icon(
          onPressed: d.acciones.nuevoProyecto,
          icon: const Icon(Icons.add, size: 18),
          label: Text(t('Nuevo proyecto')),
        ),
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: SelectorEscala(
            datos: d,
            alIrAHoy: () => _linea.currentState?.irAHoy(),
          ),
        ),
        const Divider(),
        Expanded(
          child: LineaTiempo(
            key: _linea,
            filas: carriles.length,
            periodo: total,
            pixelesDia: d.ajustes.escala.pixelesDia,
            hoy: d.hoy,
            alto: 42,
            sombrearFines: false,
            construirTitulo: (context, i) => _titulo(context, carriles[i]),
            construirContenido: (context, i, escala) =>
                _contenido(context, carriles[i], escala),
          ),
        ),
      ],
    );
  }

  Widget _titulo(BuildContext context, _Carril carril) {
    final tema = Theme.of(context);
    final proyecto = carril.proyecto;
    final texto = proyecto != null
        ? proyecto.nombre
        : carril.fase?.tarea.titulo ?? t('Hitos');
    return InkWell(
      onTap: proyecto != null
          ? () => d.acciones.abrirProyecto(proyecto.id, VistaPlan.gantt)
          : carril.fase != null
          ? () => d.acciones.editarTarea(carril.fase!)
          : null,
      child: Padding(
        padding: EdgeInsets.fromLTRB(proyecto == null ? 28 : 12, 0, 8, 0),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            texto,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: proyecto != null
                ? TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: EstiloPlan.colorProyecto(context, proyecto.color),
                  )
                : TextStyle(
                    fontSize: 12.5,
                    color: carril.fase == null
                        ? TemaAplicacion.tenue(context)
                        : tema.colorScheme.onSurface,
                  ),
          ),
        ),
      ),
    );
  }

  Widget _contenido(BuildContext context, _Carril carril, EscalaTiempo escala) {
    if (carril.hitos case final hitos?) return _hitos(context, hitos, escala);
    final proyecto = carril.proyecto;
    final fase = carril.fase;
    final periodo = proyecto != null
        ? d.plan.periodoDe(proyecto)
        : fase!.periodo;
    if (periodo == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: EdgeInsets.only(left: escala.x(d.hoy) + 12),
          child: Text(
            t('Sin fechas'),
            style: TextStyle(
              fontSize: 12,
              color: TemaAplicacion.tenue(context),
            ),
          ),
        ),
      );
    }
    final color = proyecto != null
        ? EstiloPlan.colorProyecto(context, proyecto.color)
        : EstiloPlan.colorDe(context, d, fase!);
    final avance = proyecto != null
        ? d.plan.avanceDe(d.plan.raicesDe(proyecto.id))
        : fase!.avance;
    final ancho = math.max(8.0, periodo.dias * escala.pixeles);
    final nombre = proyecto?.nombre ?? fase!.tarea.titulo;
    return Stack(
      children: [
        Positioned(
          left: escala.x(periodo.inicio),
          width: ancho,
          top: proyecto != null ? 9 : 13,
          height: proyecto != null ? 24 : 16,
          child: Tooltip(
            message:
                '$nombre\n${EstiloPlan.periodo(context, periodo)} · $avance %',
            child: Material(
              color: color.withValues(alpha: proyecto != null ? .22 : .16),
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(5),
                side: BorderSide(color: color.withValues(alpha: .55)),
              ),
              child: InkWell(
                onTap: proyecto != null
                    ? () =>
                          d.acciones.abrirProyecto(proyecto.id, VistaPlan.gantt)
                    : () => d.acciones.editarTarea(fase!),
                child: Stack(
                  children: [
                    FractionallySizedBox(
                      widthFactor: avance / 100,
                      heightFactor: 1,
                      child: ColoredBox(color: color.withValues(alpha: .34)),
                    ),
                    if (ancho > 60)
                      Positioned.fill(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '$avance %',
                              maxLines: 1,
                              softWrap: false,
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.2,
                                fontWeight: FontWeight.w600,
                                fontFeatures: TemaAplicacion.cifrasTabulares,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _hitos(BuildContext context, List<Hito> hitos, EscalaTiempo escala) {
    double centro(Hito hito) =>
        escala.x(Dias.solo(hito.fecha)) + escala.pixeles / 2;
    return Stack(
      children: [
        for (final (i, hito) in hitos.indexed) ...[
          if (i + 1 == hitos.length || centro(hitos[i + 1]) - centro(hito) > 60)
            Positioned(
              left: centro(hito) + 14,
              top: 0,
              bottom: 0,
              width: i + 1 == hitos.length
                  ? math.max(0, math.min(180, escala.ancho - centro(hito) - 16))
                  : math.min(180, centro(hitos[i + 1]) - centro(hito) - 30),
              child: IgnorePointer(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    hito.titulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: centro(hito) - 12,
            top: 9,
            child: Tooltip(
              message:
                  '${hito.titulo}\n${EstiloPlan.fecha(context, Dias.solo(hito.fecha))}',
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => d.acciones.editarHito(hito),
                child: SizedBox.square(
                  dimension: 24,
                  child: RomboHito(
                    lado: 13,
                    color: EstiloPlan.colorSituacion(
                      context,
                      d.plan.situacion(hito, d.hoy),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
