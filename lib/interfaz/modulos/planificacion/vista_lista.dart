// ignore_for_file: deprecated_member_use
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mergeSort;
import 'package:flutter/material.dart';

import '../../../dominio/plazo_tarea.dart';
import '../../../dominio/tarea.dart';
import '../../../idiomas/gestor_idiomas.dart';
import '../../../plugins/planificacion/fechas_plan.dart';
import '../../../plugins/planificacion/plan.dart';
import '../../componentes/elementos_comunes.dart';
import '../../componentes/menu_contextual.dart';
import '../../tema_aplicacion.dart';
import 'comunes_plan.dart';

enum AgrupacionLista {
  ninguna,
  fecha,
  proyecto,
  estado,
  prioridad,
  hito,
  responsable,
}

class VistaLista extends StatefulWidget {
  const VistaLista({super.key, required this.datos, required this.alAnadir});
  final DatosPlan datos;
  final ValueChanged<String> alAnadir;

  @override
  State<VistaLista> createState() => _EstadoVistaLista();
}

class _EstadoVistaLista extends State<VistaLista> {
  final _nueva = TextEditingController();
  final _foco = FocusNode();
  final _plegadas = <String>{};
  AgrupacionLista _agrupacion = AgrupacionLista.ninguna;
  DatosPlan get d => widget.datos;

  @override
  void dispose() {
    _nueva.dispose();
    _foco.dispose();
    super.dispose();
  }

  void _anadir() {
    final titulo = _nueva.text.trim();
    if (titulo.isEmpty) return;
    widget.alAnadir(titulo);
    _nueva.clear();
    _foco.requestFocus();
  }

  static const _nombres = {
    AgrupacionLista.ninguna: 'Sin agrupar',
    AgrupacionLista.fecha: 'Fecha',
    AgrupacionLista.proyecto: 'Proyecto',
    AgrupacionLista.estado: 'Estado',
    AgrupacionLista.prioridad: 'Prioridad',
    AgrupacionLista.hito: 'Hito',
    AgrupacionLista.responsable: 'Responsable',
  };

  /// Sin fechas, cuenta el día en que avisa. Una subtarea que no tiene nada
  /// de eso sigue a la tarea que la contiene.
  Periodo? _periodo(NodoPlan nodo) {
    for (final n in [nodo, ...nodo.ascendientes]) {
      final avisa = n.tarea.recordatorio;
      final periodo =
          n.periodoPropio ??
          (avisa == null ? null : Periodo(Dias.solo(avisa), Dias.solo(avisa)));
      if (periodo != null) return periodo;
    }
    return null;
  }

  PlazoTarea _plazo(NodoPlan nodo) {
    final periodo = _periodo(nodo);
    return PlazoTarea.de(
      hoy: d.hoy,
      inicio: periodo?.inicio,
      fin: periodo?.fin,
      completada: nodo.tarea.completada,
    );
  }

  /// Nodos y rótulos en el orden en que se muestran.
  List<Object> get _filas {
    if (_agrupacion == AgrupacionLista.ninguna) {
      final filas = <Object>[];
      void visitar(NodoPlan nodo) {
        if (!d.visibles.contains(nodo.id)) return;
        filas.add(nodo);
        if (!_plegadas.contains(nodo.id)) nodo.hijos.forEach(visitar);
      }

      d.plan.raices.forEach(visitar);
      return filas;
    }
    final grupos = <String, List<NodoPlan>>{};
    void orden(Iterable<String> claves) {
      for (final clave in claves) {
        grupos[clave] = [];
      }
    }

    String clave(NodoPlan n) => switch (_agrupacion) {
      AgrupacionLista.fecha => t(_plazo(n).nombre),
      AgrupacionLista.proyecto => d.proyecto(n.proyecto)?.nombre ?? '',
      AgrupacionLista.estado => EstiloPlan.nombreEstado(n.tarea.estadoActual),
      AgrupacionLista.prioridad => EstiloPlan.nombrePrioridad(
        n.tarea.prioridad,
      ),
      AgrupacionLista.hito => d.hito(n.hito)?.titulo ?? '',
      _ => n.tarea.responsable,
    };
    switch (_agrupacion) {
      case AgrupacionLista.fecha:
        orden(PlazoTarea.values.map((p) => t(p.nombre)));
      case AgrupacionLista.estado:
        orden(EstadoTarea.values.map(EstiloPlan.nombreEstado));
      case AgrupacionLista.prioridad:
        orden(PrioridadTarea.values.reversed.map(EstiloPlan.nombrePrioridad));
      case AgrupacionLista.hito:
        orden(d.hitosVisibles.map((h) => h.titulo));
      case AgrupacionLista.proyecto:
        orden(d.proyectosVisibles.map((p) => p.nombre));
      default:
        orden(d.plan.responsables.toList()..sort());
    }
    for (final nodo in d.hojas) {
      (grupos[clave(nodo)] ??= []).add(nodo);
    }
    if (_agrupacion == AgrupacionLista.fecha) {
      for (final grupo in grupos.values) {
        // Lo que antes vence, arriba; el mismo día, lo más urgente.
        mergeSort(
          grupo,
          compare: (a, b) {
            final fa = _periodo(a)?.fin, fb = _periodo(b)?.fin;
            final dias = fa == null || fb == null ? 0 : fa.compareTo(fb);
            return dias != 0
                ? dias
                : b.tarea.prioridad.index.compareTo(a.tarea.prioridad.index);
          },
        );
      }
    }
    final vacio = switch (_agrupacion) {
      AgrupacionLista.proyecto => 'Sin proyecto',
      AgrupacionLista.hito => 'Sin hito',
      _ => 'Sin responsable',
    };
    return [
      for (final grupo in grupos.entries)
        if (grupo.value.isNotEmpty) ...[
          (grupo.key.isEmpty ? t(vacio) : grupo.key, grupo.value.length),
          ...grupo.value,
        ],
    ];
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limites) {
      final amplia = limites.maxWidth >= 860;
      final filas = _filas;
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('tarea-rapida'),
                    controller: _nueva,
                    focusNode: _foco,
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: t('Añadir una tarea y pulsar Intro'),
                      prefixIcon: const Icon(Icons.add, size: 18),
                    ),
                    onSubmitted: (_) => _anadir(),
                  ),
                ),
                const SizedBox(width: 10),
                PopupMenuButton<AgrupacionLista>(
                  key: const Key('agrupar-lista'),
                  tooltip: t('Agrupar'),
                  initialValue: _agrupacion,
                  onSelected: (valor) => setState(() => _agrupacion = valor),
                  itemBuilder: (_) => [
                    for (final entrada in _nombres.entries)
                      PopupMenuItem(
                        value: entrada.key,
                        child: Text(t(entrada.value)),
                      ),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      children: [
                        const Icon(Icons.segment_rounded, size: 18),
                        if (amplia) ...[
                          const SizedBox(width: 6),
                          Text(
                            t(_nombres[_agrupacion]!),
                            style: const TextStyle(fontSize: 13),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (amplia && filas.isNotEmpty) _cabecera(context),
          const Divider(),
          Expanded(
            child: filas.isEmpty
                ? EstadoVacio(
                    icono: Icons.checklist_rounded,
                    mensaje: t('No hay tareas en esta vista.'),
                  )
                : ListView.builder(
                    key: const Key('lista-plan'),
                    padding: const EdgeInsets.only(bottom: 40),
                    itemCount: filas.length,
                    itemBuilder: (context, i) => switch (filas[i]) {
                      final NodoPlan nodo => _fila(context, nodo, amplia),
                      final (String, int) grupo => Padding(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
                        child: Text(
                          '${grupo.$1} · ${grupo.$2}',
                          style: TemaAplicacion.tituloApartado.copyWith(
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                      _ => const SizedBox.shrink(),
                    },
                  ),
          ),
        ],
      );
    },
  );

  static const _anchos = (
    estado: 128.0,
    persona: 118.0,
    fecha: 178.0,
    avance: 130.0,
  );

  Widget _cabecera(BuildContext context) {
    final estilo = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w500,
      color: TemaAplicacion.tenue(context),
    );
    Widget celda(double ancho, String texto) => SizedBox(
      width: ancho,
      child: Text(t(texto), style: estilo, maxLines: 1),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(72, 0, 52, 6),
      child: Row(
        children: [
          Expanded(child: Text(t('Tarea'), style: estilo)),
          celda(_anchos.estado, 'Estado'),
          celda(_anchos.persona, 'Responsable'),
          celda(_anchos.fecha, 'Fechas'),
          celda(_anchos.avance, 'Avance'),
        ],
      ),
    );
  }

  Widget _fila(BuildContext context, NodoPlan nodo, bool amplia) {
    final tema = Theme.of(context);
    final tarea = nodo.tarea;
    final enArbol = _agrupacion == AgrupacionLista.ninguna;
    final detalles = amplia
        ? detallesTarea(
                context,
                d,
                nodo,
                estado: false,
                hitoHeredado: !enArbol,
                proyecto:
                    d.filtro.proyecto == null &&
                    nodo.padre == null &&
                    _agrupacion != AgrupacionLista.proyecto,
              )
              .where(
                // Fechas y responsable ya tienen columna.
                (w) =>
                    w is! DatoPlan ||
                    (w.icono != Icons.event_outlined &&
                        w.icono != Icons.person_outline),
              )
              .toList()
        : detallesTarea(
            context,
            d,
            nodo,
            hitoHeredado: !enArbol,
            proyecto: nodo.padre == null || !enArbol,
          );
    return MenuContextual(
      key: ValueKey('tarea-${nodo.id}'),
      descripcion: t('Acciones de {titulo}', {'titulo': tarea.titulo}),
      acciones: d.acciones.menuTarea(nodo),
      construir: (boton) => RevelarAlPasar(
        construir: (context, visible) => DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: tema.dividerColor.withValues(alpha: .6),
              ),
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () => d.acciones.editarTarea(nodo),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  8 + (enArbol ? 20.0 * math.min(nodo.nivel, 5) : 0),
                  4,
                  8,
                  4,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 24,
                      child: !enArbol || nodo.hoja
                          ? null
                          : IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(
                                width: 24,
                                height: 32,
                              ),
                              style: IconButton.styleFrom(
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              tooltip: t(
                                _plegadas.contains(nodo.id)
                                    ? 'Desplegar'
                                    : 'Plegar',
                              ),
                              icon: Icon(
                                _plegadas.contains(nodo.id)
                                    ? Icons.chevron_right
                                    : Icons.expand_more,
                                size: 18,
                              ),
                              onPressed: () => setState(() {
                                if (!_plegadas.remove(nodo.id)) {
                                  _plegadas.add(nodo.id);
                                }
                              }),
                            ),
                    ),
                    Checkbox(
                      value: tarea.completada,
                      onChanged: (valor) => d.acciones.cambiarEstado(
                        nodo,
                        valor ?? false
                            ? EstadoTarea.completada
                            : EstadoTarea.pendiente,
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 5,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tarea.titulo,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: nodo.hoja
                                    ? FontWeight.w400
                                    : FontWeight.w600,
                                color: tarea.completada
                                    ? TemaAplicacion.tenue(context)
                                    : tema.colorScheme.onSurface,
                                decoration: tarea.completada
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                            if (!enArbol && nodo.padre != null)
                              Text(
                                nodo.padre!.tarea.titulo,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: TemaAplicacion.tenue(context),
                                ),
                              ),
                            if (detalles.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Wrap(
                                  spacing: 12,
                                  runSpacing: 3,
                                  children: detalles,
                                ),
                              ),
                            if (!amplia && (!nodo.hoja || nodo.avance > 0))
                              Padding(
                                padding: const EdgeInsets.only(top: 5),
                                child: BarraAvance(nodo.avance),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (amplia) ...[
                      SizedBox(
                        width: _anchos.estado,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: SelectorEstado(datos: d, nodo: nodo),
                        ),
                      ),
                      SizedBox(
                        width: _anchos.persona,
                        child: Text(
                          tarea.responsable,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                      SizedBox(
                        width: _anchos.fecha,
                        child: nodo.periodo == null
                            ? null
                            : Text(
                                EstiloPlan.periodo(context, nodo.periodo!),
                                maxLines: 2,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontFeatures: TemaAplicacion.cifrasTabulares,
                                  color: nodo.atrasada(d.hoy)
                                      ? tema.colorScheme.error
                                      : TemaAplicacion.tenue(context),
                                ),
                              ),
                      ),
                      SizedBox(
                        width: _anchos.avance,
                        child: BarraAvance(nodo.avance, ancho: 74),
                      ),
                    ],
                    Opacity(opacity: visible ? 1 : 0, child: boton),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Estado de la tarea, que se cambia desde la propia fila.
class SelectorEstado extends StatelessWidget {
  const SelectorEstado({super.key, required this.datos, required this.nodo});
  final DatosPlan datos;
  final NodoPlan nodo;

  @override
  Widget build(BuildContext context) {
    final estado = nodo.estado;
    final color = EstiloPlan.colorEstado(context, estado);
    return PopupMenuButton<EstadoTarea>(
      key: ValueKey('estado-${nodo.id}'),
      tooltip: t('Cambiar estado'),
      initialValue: estado,
      onSelected: (valor) => datos.acciones.cambiarEstado(nodo, valor),
      itemBuilder: (context) => [
        for (final opcion in EstadoTarea.values)
          PopupMenuItem(
            value: opcion,
            child: Row(
              children: [
                Icon(
                  EstiloPlan.iconoEstado(opcion),
                  size: 17,
                  color: EstiloPlan.colorEstado(context, opcion),
                ),
                const SizedBox(width: 10),
                Text(EstiloPlan.nombreEstado(opcion)),
              ],
            ),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(EstiloPlan.iconoEstado(estado), size: 15, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                EstiloPlan.nombreEstado(estado),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
