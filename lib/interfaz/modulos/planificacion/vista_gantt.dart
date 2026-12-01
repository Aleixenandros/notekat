// ignore_for_file: deprecated_member_use
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../dominio/proyecto.dart';
import '../../../idiomas/gestor_idiomas.dart';
import '../../../plugins/ajustes_planificacion.dart';
import '../../../plugins/planificacion/fechas_plan.dart';
import '../../../plugins/planificacion/plan.dart';
import '../../componentes/elementos_comunes.dart';
import '../../componentes/menu_contextual.dart';
import '../../tema_aplicacion.dart';
import 'comunes_plan.dart';
import 'linea_tiempo.dart';

typedef _Fila = ({Proyecto? proyecto, NodoPlan? nodo, Hito? hito});

class VistaGantt extends StatefulWidget {
  const VistaGantt({super.key, required this.datos});
  final DatosPlan datos;

  @override
  State<VistaGantt> createState() => _EstadoVistaGantt();
}

class _EstadoVistaGantt extends State<VistaGantt> {
  final _linea = GlobalKey<EstadoLineaTiempo>();
  final _plegadas = <String>{};
  DatosPlan get d => widget.datos;

  List<_Fila> get _filas {
    final filas = <_Fila>[];
    void tarea(NodoPlan nodo) {
      if (!d.visibles.contains(nodo.id)) return;
      filas.add((proyecto: null, nodo: nodo, hito: null));
      if (_plegadas.contains(nodo.id)) return;
      nodo.hijos.forEach(tarea);
    }

    void grupo(Proyecto? proyecto) {
      final id = proyecto?.id ?? '';
      final raices = d.plan
          .raicesDe(id)
          .where((n) => d.visibles.contains(n.id))
          .toList();
      final hitos = d.hitosVisibles.where((h) => h.proyecto == id).toList();
      if (raices.isEmpty && hitos.isEmpty) return;
      if (proyecto != null && d.filtro.proyecto == null) {
        filas.add((proyecto: proyecto, nodo: null, hito: null));
        if (_plegadas.contains(proyecto.id)) return;
      }
      for (final hito in hitos) {
        filas.add((proyecto: null, nodo: null, hito: hito));
      }
      raices.forEach(tarea);
    }

    d.proyectosVisibles.forEach(grupo);
    if (d.filtro.proyecto == null || d.filtro.proyecto == '') grupo(null);
    return filas;
  }

  void _alternar(String id) => setState(() {
    if (!_plegadas.remove(id)) _plegadas.add(id);
  });

  @override
  Widget build(BuildContext context) {
    final filas = _filas;
    if (filas.isEmpty) {
      return EstadoVacio(
        icono: Icons.view_timeline_outlined,
        mensaje: t('Añade tareas con fechas para verlas en el tiempo.'),
      );
    }
    Periodo? periodo;
    final lugar = <String, int>{};
    for (final (i, fila) in filas.indexed) {
      final suyo = fila.nodo != null
          ? fila.nodo!.periodo
          : fila.hito != null
          ? Periodo(Dias.solo(fila.hito!.fecha), Dias.solo(fila.hito!.fecha))
          : d.plan.periodoDe(fila.proyecto!);
      if (suyo != null) periodo = periodo?.unir(suyo) ?? suyo;
      if (fila.nodo case final nodo?) lugar[nodo.id] = i;
    }
    final critica = d.ajustes.rutaCritica ? d.plan.criticas : const <String>{};
    final flechas = [
      for (final (i, fila) in filas.indexed)
        if (fila.nodo case final nodo? when nodo.periodo != null)
          for (final previa in d.plan.predecesoras(nodo))
            if (lugar[previa.id] case final origen? when previa.periodo != null)
              FlechaTiempo(
                desde: origen,
                fin: previa.periodo!.fin,
                hasta: i,
                inicio: nodo.periodo!.inicio,
                destacada:
                    critica.contains(nodo.id) && critica.contains(previa.id),
                incumplida:
                    !nodo.tarea.completada &&
                    !nodo.periodo!.inicio.isAfter(previa.periodo!.fin),
              ),
    ];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: SelectorEscala(
            datos: d,
            alIrAHoy: () => _linea.currentState?.irAHoy(),
            leyenda: [
              if (critica.isNotEmpty)
                _leyenda(
                  context,
                  Theme.of(context).colorScheme.error,
                  'Ruta crítica',
                ),
              if (d.ajustes.lineaBase &&
                  filas.any((f) => f.nodo?.tarea.finBase != null))
                _leyenda(
                  context,
                  TemaAplicacion.tenue(context),
                  'Línea base',
                  fino: true,
                ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: LineaTiempo(
            key: _linea,
            filas: filas.length,
            periodo: periodo,
            pixelesDia: d.ajustes.escala.pixelesDia,
            hoy: d.hoy,
            flechas: flechas,
            sombrearFines: d.ajustes.finesDeSemana,
            marcas: [
              for (final hito in d.hitosVisibles)
                (
                  Dias.solo(hito.fecha),
                  EstiloPlan.colorSituacion(
                    context,
                    d.plan.situacion(hito, d.hoy),
                  ),
                ),
            ],
            construirTitulo: (context, i) => _titulo(context, filas[i]),
            construirContenido: (context, i, escala) =>
                _contenido(context, filas[i], escala, critica),
          ),
        ),
      ],
    );
  }

  Widget _leyenda(
    BuildContext context,
    Color color,
    String texto, {
    bool fino = false,
  }) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 16, height: fino ? 3 : 8, color: color),
      const SizedBox(width: 6),
      Text(
        t(texto),
        style: TextStyle(fontSize: 11.5, color: TemaAplicacion.tenue(context)),
      ),
    ],
  );

  Widget _titulo(BuildContext context, _Fila fila) {
    final tema = Theme.of(context);
    if (fila.proyecto case final proyecto?) {
      return InkWell(
        onTap: () => _alternar(proyecto.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              Icon(
                _plegadas.contains(proyecto.id)
                    ? Icons.chevron_right
                    : Icons.expand_more,
                size: 16,
                color: TemaAplicacion.tenue(context),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  proyecto.nombre,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: EstiloPlan.colorProyecto(context, proyecto.color),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (fila.hito case final hito?) {
      return InkWell(
        onTap: () => d.acciones.editarHito(hito),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 0, 8, 0),
          child: Row(
            children: [
              RomboHito(
                lado: 8,
                color: EstiloPlan.colorSituacion(
                  context,
                  d.plan.situacion(hito, d.hoy),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hito.titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontStyle: FontStyle.italic,
                    color: tema.colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final nodo = fila.nodo!;
    return MenuContextual(
      key: ValueKey('gantt-titulo-${nodo.id}'),
      compacto: true,
      descripcion: t('Acciones de {titulo}', {'titulo': nodo.tarea.titulo}),
      acciones: d.acciones.menuTarea(nodo),
      construir: (boton) => RevelarAlPasar(
        construir: (context, visible) => InkWell(
          onTap: () => d.acciones.editarTarea(nodo),
          child: Padding(
            padding: EdgeInsets.only(left: 6.0 + 14 * math.min(nodo.nivel, 4)),
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  child: nodo.hoja
                      ? null
                      : IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: 24,
                            height: 28,
                          ),
                          style: IconButton.styleFrom(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          tooltip: t(
                            _plegadas.contains(nodo.id)
                                ? 'Desplegar'
                                : 'Plegar',
                          ),
                          onPressed: () => _alternar(nodo.id),
                          icon: Icon(
                            _plegadas.contains(nodo.id)
                                ? Icons.chevron_right
                                : Icons.expand_more,
                            size: 16,
                          ),
                        ),
                ),
                Expanded(
                  child: Text(
                    nodo.tarea.titulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: nodo.hoja ? FontWeight.w400 : FontWeight.w600,
                      color: nodo.tarea.completada
                          ? TemaAplicacion.tenue(context)
                          : tema.colorScheme.onSurface,
                      decoration: nodo.tarea.completada
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                ),
                Opacity(opacity: visible ? 1 : 0, child: boton),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _contenido(
    BuildContext context,
    _Fila fila,
    EscalaTiempo escala,
    Set<String> critica,
  ) {
    if (fila.proyecto case final proyecto?) {
      final periodo = d.plan.periodoDe(proyecto);
      if (periodo == null) return const SizedBox.shrink();
      final color = EstiloPlan.colorProyecto(context, proyecto.color);
      return Stack(
        children: [
          Positioned(
            left: escala.x(periodo.inicio),
            width: periodo.dias * escala.pixeles,
            top: 14,
            height: 9,
            child: Tooltip(
              message:
                  '${proyecto.nombre}\n${EstiloPlan.periodo(context, periodo)}',
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .45),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
        ],
      );
    }
    if (fila.hito case final hito?) {
      final dia = Dias.solo(hito.fecha);
      return Stack(
        children: [
          Positioned(
            left: escala.x(dia) + escala.pixeles / 2 - 12,
            top: 7,
            child: _Rombo(datos: d, hito: hito),
          ),
        ],
      );
    }
    final nodo = fila.nodo!;
    if (nodo.periodo == null) {
      return Tooltip(
        message: t('Pulsa en un día para programarla'),
        waitDuration: const Duration(milliseconds: 600),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (detalles) {
            final dia = escala.dia(detalles.localPosition.dx);
            // Ocho horas previstas equivalen a un día.
            final dias = math.max(1, (nodo.estimacion / 8).ceil());
            d.acciones.reprogramar(
              nodo,
              Periodo(dia, Dias.sumar(dia, dias - 1)),
            );
          },
        ),
      );
    }
    return BarraGantt(
      key: ValueKey('barra-${nodo.id}'),
      datos: d,
      nodo: nodo,
      escala: escala,
      critica: critica.contains(nodo.id),
    );
  }
}

class _Rombo extends StatelessWidget {
  const _Rombo({required this.datos, required this.hito});
  final DatosPlan datos;
  final Hito hito;

  @override
  Widget build(BuildContext context) {
    final situacion = datos.plan.situacion(hito, datos.hoy);
    final color = EstiloPlan.colorSituacion(context, situacion);
    return Tooltip(
      message:
          '${hito.titulo}\n${EstiloPlan.fecha(context, Dias.solo(hito.fecha))} · '
          '${t(EstiloPlan.nombresSituacion[situacion]!)}',
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => datos.acciones.editarHito(hito),
        child: SizedBox.square(
          dimension: 24,
          child: RomboHito(color: color, lado: 13),
        ),
      ),
    );
  }
}

/// Zoom, vuelta a hoy y leyenda, comunes al Gantt y a la hoja de ruta.
class SelectorEscala extends StatelessWidget {
  const SelectorEscala({
    super.key,
    required this.datos,
    required this.alIrAHoy,
    this.leyenda = const [],
  });
  final DatosPlan datos;
  final VoidCallback alIrAHoy;
  final List<Widget> leyenda;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: Wrap(
      spacing: 14,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: BotonesEscala(datos: datos),
        ),
        OutlinedButton(
          key: const Key('plan-hoy'),
          onPressed: alIrAHoy,
          child: Text(t('Hoy')),
        ),
        ...leyenda,
      ],
    ),
  );
}

class BotonesEscala extends StatelessWidget {
  const BotonesEscala({super.key, required this.datos});
  final DatosPlan datos;

  @override
  Widget build(BuildContext context) => SegmentedButton<EscalaPlan>(
    key: const Key('plan-escala'),
    showSelectedIcon: false,
    style: const ButtonStyle(visualDensity: VisualDensity.compact),
    segments: [
      for (final escala in EscalaPlan.values)
        ButtonSegment(
          value: escala,
          label: Text(
            t(EstiloPlan.nombresEscala[escala]!),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ],
    selected: {datos.ajustes.escala},
    onSelectionChanged: (valor) =>
        datos.controlador.configurar('plan_escala', valor.first.name),
  );
}

enum _Gesto { mover, inicio, fin }

/// Barra de una tarea. Se arrastra con el ratón, o en pantallas táctiles tras
/// mantenerla pulsada; con el teclado, flechas y Mayús + flechas.
class BarraGantt extends StatefulWidget {
  const BarraGantt({
    super.key,
    required this.datos,
    required this.nodo,
    required this.escala,
    required this.critica,
  });
  final DatosPlan datos;
  final NodoPlan nodo;
  final EscalaTiempo escala;
  final bool critica;

  @override
  State<BarraGantt> createState() => _EstadoBarraGantt();
}

class _EstadoBarraGantt extends State<BarraGantt> {
  _Gesto? _gesto;
  double _recorrido = 0;
  bool _enfocada = false;
  NodoPlan get nodo => widget.nodo;

  int get _dias => (_recorrido / widget.escala.pixeles).round();

  Periodo get _previsto => _cambiado(_gesto, _dias);

  Periodo _cambiado(_Gesto? gesto, int dias) {
    final p = nodo.periodo!;
    return switch (gesto) {
      null => p,
      _Gesto.mover => Periodo(
        Dias.sumar(p.inicio, dias),
        Dias.sumar(p.fin, dias),
      ),
      _Gesto.inicio => Periodo(
        Dias.menor(Dias.sumar(p.inicio, dias), p.fin),
        p.fin,
      ),
      _Gesto.fin => Periodo(
        p.inicio,
        Dias.mayor(Dias.sumar(p.fin, dias), p.inicio),
      ),
    };
  }

  void _empezar(_Gesto gesto) => setState(() {
    _gesto = gesto;
    _recorrido = 0;
  });

  void _cancelar() => setState(() {
    _gesto = null;
    _recorrido = 0;
  });

  void _terminar() {
    final gesto = _gesto;
    final previsto = _previsto;
    _cancelar();
    if (gesto == null || previsto == nodo.periodo) return;
    widget.datos.acciones.reprogramar(
      nodo,
      previsto,
      mover: gesto == _Gesto.mover,
    );
  }

  void _teclado(_Gesto gesto, int dias) {
    if (gesto != _Gesto.mover && !nodo.hoja) return;
    final nuevo = _cambiado(gesto, dias);
    if (nuevo == nodo.periodo) return;
    widget.datos.acciones.reprogramar(
      nodo,
      nuevo,
      mover: gesto == _Gesto.mover,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final escala = widget.escala;
    final periodo = _previsto;
    final tarea = nodo.tarea;
    final base = widget.critica && !tarea.completada
        ? tema.colorScheme.error
        : EstiloPlan.colorDe(context, widget.datos, nodo);
    final x = escala.x(periodo.inicio);
    final ancho = math.max(6.0, periodo.dias * escala.pixeles);
    final etiqueta = _gesto == null
        ? tarea.titulo
        : EstiloPlan.periodo(context, periodo);
    final dentro = ancho > 90;
    final holgura = widget.datos.plan.holguras[nodo.id];
    final descripcion = [
      tarea.titulo,
      '${EstiloPlan.periodo(context, nodo.periodo!)} · '
          '${nodo.periodo!.dias == 1 ? t('un día') : t('{cantidad} días', {'cantidad': nodo.periodo!.dias})} · ${nodo.avance} %',
      if (tarea.responsable.isNotEmpty) tarea.responsable,
      if (widget.datos.plan.incumpleDependencias(nodo))
        t('Empieza antes de que terminen las tareas de las que depende.')
      else if (widget.critica)
        t('En la ruta crítica')
      else if (holgura != null && holgura > 0 && !tarea.completada)
        t('Holgura: {cantidad} días', {'cantidad': holgura}),
    ].join('\n');
    final texto = Text(
      etiqueta,
      maxLines: 1,
      softWrap: false,
      overflow: dentro ? TextOverflow.ellipsis : TextOverflow.visible,
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: _gesto == null ? FontWeight.w500 : FontWeight.w600,
        color: tema.colorScheme.onSurface,
      ),
    );
    final barra = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          base.withValues(alpha: tarea.completada ? .16 : .24),
          tema.colorScheme.surface,
        ),
        borderRadius: BorderRadius.circular(nodo.hoja ? 5 : 3),
        border: Border.all(
          color: _enfocada || _gesto != null
              ? base
              : base.withValues(alpha: .6),
          width: _enfocada || _gesto != null ? 2 : 1,
        ),
      ),
      child: Stack(
        children: [
          FractionallySizedBox(
            widthFactor: nodo.avance / 100,
            heightFactor: 1,
            child: ColoredBox(color: base.withValues(alpha: .34)),
          ),
          if (dentro)
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: texto,
                ),
              ),
            ),
        ],
      ),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _teclado(_Gesto.mover, -1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _teclado(_Gesto.mover, 1),
        const SingleActivator(LogicalKeyboardKey.arrowLeft, shift: true): () =>
            _teclado(_Gesto.fin, -1),
        const SingleActivator(LogicalKeyboardKey.arrowRight, shift: true): () =>
            _teclado(_Gesto.fin, 1),
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (widget.datos.ajustes.lineaBase &&
              tarea.inicioBase != null &&
              tarea.finBase != null)
            Positioned(
              left: escala.x(Dias.solo(tarea.inicioBase!)),
              width: math.max(
                4,
                Periodo(
                      Dias.solo(tarea.inicioBase!),
                      Dias.solo(tarea.finBase!),
                    ).dias *
                    escala.pixeles,
              ),
              bottom: 2,
              height: 3,
              child: ColoredBox(
                color: TemaAplicacion.tenue(context).withValues(alpha: .7),
              ),
            ),
          Positioned(
            left: x,
            width: ancho,
            top: 6,
            height: 25,
            child: Tooltip(
              // Siempre el mismo: sin texto desaparecería del árbol y con él
              // el gesto en curso.
              message: descripcion,
              waitDuration: const Duration(milliseconds: 400),
              child: Semantics(
                button: true,
                label: descripcion,
                excludeSemantics: true,
                child: InkWell(
                  mouseCursor: SystemMouseCursors.grab,
                  onFocusChange: (valor) => setState(() => _enfocada = valor),
                  onTap: () => widget.datos.acciones.editarTarea(nodo),
                  child: _arrastre(_Gesto.mover, barra, tactil: true),
                ),
              ),
            ),
          ),
          if (nodo.hoja && ancho >= 24)
            for (final gesto in [_Gesto.inicio, _Gesto.fin])
              Positioned(
                left: gesto == _Gesto.inicio ? x : x + ancho - 7,
                width: 7,
                top: 6,
                height: 25,
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeLeftRight,
                  child: _arrastre(
                    gesto,
                    const ColoredBox(color: Colors.transparent),
                  ),
                ),
              ),
          if (!dentro)
            Positioned(
              // Más allá del codo de las flechas que salen de la barra.
              left: x + ancho + 13,
              top: 0,
              bottom: 0,
              child: IgnorePointer(child: Center(child: texto)),
            ),
        ],
      ),
    );
  }

  Widget _arrastre(_Gesto gesto, Widget hijo, {bool tactil = false}) {
    final raton = GestureDetector(
      key: ValueKey('arrastre-${gesto.name}-${nodo.id}'),
      behavior: HitTestBehavior.opaque,
      supportedDevices: const {
        PointerDeviceKind.mouse,
        PointerDeviceKind.stylus,
      },
      onHorizontalDragStart: (_) => _empezar(gesto),
      onHorizontalDragUpdate: (detalles) =>
          setState(() => _recorrido += detalles.delta.dx),
      onHorizontalDragEnd: (_) => _terminar(),
      onHorizontalDragCancel: _cancelar,
      child: hijo,
    );
    if (!tactil) return raton;
    return GestureDetector(
      supportedDevices: const {PointerDeviceKind.touch},
      onLongPressStart: (_) {
        HapticFeedback.selectionClick();
        _empezar(gesto);
      },
      onLongPressMoveUpdate: (detalles) =>
          setState(() => _recorrido = detalles.offsetFromOrigin.dx),
      onLongPressEnd: (_) => _terminar(),
      onLongPressCancel: _cancelar,
      child: raton,
    );
  }
}
