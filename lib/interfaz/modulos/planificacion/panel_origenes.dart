// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../dominio/clave_busqueda.dart';
import '../../../dominio/tablero_remoto.dart';
import '../../../dominio/tarea.dart';
import '../../../idiomas/gestor_idiomas.dart';
import '../../../sincronizacion/gestor_origenes_tareas.dart';
import '../../componentes/elementos_comunes.dart';
import '../../componentes/menu_contextual.dart';
import '../../componentes/selector_espacio.dart';
import '../../tema_aplicacion.dart';
import 'comunes_plan.dart';
import 'dialogo_origen.dart';

/// Las tareas propias ([propias]) o el tablero de otro programa. La fila para
/// elegir solo aparece si el espacio abierto tiene algún origen de datos.
class PanelOrigenes extends StatefulWidget {
  const PanelOrigenes({super.key, required this.gestor, required this.propias});
  final GestorOrigenesTareas gestor;
  final Widget Function(VoidCallback alAnadirOrigen) propias;

  @override
  State<PanelOrigenes> createState() => _EstadoPanelOrigenes();
}

class _EstadoPanelOrigenes extends State<PanelOrigenes> {
  GestorOrigenesTareas get g => widget.gestor;

  @override
  void initState() {
    super.initState();
    // Al volver al módulo, el tablero que quedó abierto se pone al día.
    final abierto = g.abierto;
    if (abierto != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(g.actualizar(abierto.id));
      });
    }
  }

  Future<void> _anadir() async {
    final antes = g.origenes.map((o) => o.id).toSet();
    if (!await editarOrigenTareas(context, g) || !mounted) return;
    // Si se ha asociado a otro espacio, se verá al abrirlo.
    final nuevo = g.delEspacio.where((o) => !antes.contains(o.id)).firstOrNull;
    if (nuevo != null) await g.abrir(nuevo.id);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([g, g.controlador]),
    builder: (context, _) {
      final abierto = g.abierto;
      final origenes = g.delEspacio;
      if (origenes.isEmpty) return widget.propias(_anadir);
      final estrecho = MediaQuery.sizeOf(context).width < 700;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Con las tareas propias, el espacio ya está en su cabecera.
          if (abierto != null && estrecho)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: SelectorEspacio(controlador: g.controlador),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Row(
              children: [
                if (abierto != null && !estrecho) ...[
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: SelectorEspacio(controlador: g.controlador),
                  ),
                  const SizedBox(width: 8),
                ],
                ChoiceChip(
                  key: const Key('origen-propias'),
                  label: Text(t('Mis tareas')),
                  selected: abierto == null,
                  onSelected: (_) => g.abrir(null),
                ),
                for (final origen in origenes) ...[
                  const SizedBox(width: 8),
                  ChoiceChip(
                    key: ValueKey('ver-origen-${origen.id}'),
                    label: Text(origen.nombre),
                    selected: abierto?.id == origen.id,
                    onSelected: (_) => g.abrir(origen.id),
                  ),
                ],
                const SizedBox(width: 8),
                IconButton(
                  key: const Key('nuevo-origen'),
                  tooltip: t('Añadir origen de datos'),
                  onPressed: _anadir,
                  icon: const Icon(Icons.add, size: 18),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: abierto == null
                ? widget.propias(_anadir)
                : _TableroOrigen(
                    key: ValueKey('tablero-${abierto.id}'),
                    gestor: g,
                    origen: abierto,
                  ),
          ),
        ],
      );
    },
  );
}

class _TableroOrigen extends StatefulWidget {
  const _TableroOrigen({super.key, required this.gestor, required this.origen});
  final GestorOrigenesTareas gestor;
  final OrigenTareas origen;

  @override
  State<_TableroOrigen> createState() => _EstadoTableroOrigen();
}

class _EstadoTableroOrigen extends State<_TableroOrigen> {
  final _desplazamiento = ScrollController();
  final _busqueda = TextEditingController();
  String? _grupo;

  GestorOrigenesTareas get g => widget.gestor;
  EstadoOrigen get e => g.estado(widget.origen.id);

  @override
  void dispose() {
    _desplazamiento.dispose();
    _busqueda.dispose();
    super.dispose();
  }

  Future<void> _mover(TareaRemota tarea, String columna) async {
    final error = await g.mover(widget.origen.id, tarea, columna);
    if (error != null && mounted) mostrarAviso(context, error);
  }

  void _escribirContrasena() =>
      editarOrigenTareas(context, g, origen: widget.origen);

  @override
  Widget build(BuildContext context) {
    final tablero = e.tablero;
    if (tablero == null) return _sinTablero(context);
    final grupos = tablero.grupos;
    // El grupo elegido puede haberse quedado sin tareas.
    final grupo = grupos.contains(_grupo) ? _grupo : null;
    final busqueda = claveBusqueda(_busqueda.text.trim());
    final visibles = [
      for (final tarea in tablero.tareas)
        if ((grupo == null || tarea.grupo == grupo) &&
            (busqueda.isEmpty ||
                claveBusqueda(
                  [
                    tarea.titulo,
                    tarea.descripcion,
                    tarea.responsable,
                    tarea.grupo,
                    ...tarea.etiquetas,
                  ].join(' '),
                ).contains(busqueda)))
          tarea,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 240,
                child: TextField(
                  key: const Key('buscar-origen'),
                  controller: _busqueda,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: t('Buscar tareas…'),
                    prefixIcon: const Icon(Icons.search, size: 18),
                  ),
                ),
              ),
              if (grupos.length > 1)
                SizedBox(
                  width: 240,
                  child: DropdownButtonFormField<String?>(
                    key: ValueKey('grupo-$grupo-${grupos.length}'),
                    initialValue: grupo,
                    isExpanded: true,
                    decoration: const InputDecoration(isDense: true),
                    items: [
                      DropdownMenuItem(child: Text(t('Todas las entidades'))),
                      for (final g in grupos)
                        DropdownMenuItem(
                          value: g,
                          child: Text(g, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (valor) => setState(() => _grupo = valor),
                  ),
                ),
              IconButton(
                key: const Key('actualizar-origen'),
                tooltip: t('Actualizar'),
                onPressed: e.cargando
                    ? null
                    : () => g.actualizar(widget.origen.id),
                icon: e.cargando
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 20),
              ),
              Text(
                [
                  tablero.nombre,
                  if (e.leidoEl case final leido?)
                    MaterialLocalizations.of(context)
                        .formatTimeOfDay(TimeOfDay.fromDateTime(leido)),
                  if (!tablero.editable) t('Solo lectura'),
                ].join(' · '),
                style: TextStyle(
                  fontSize: 12.5,
                  color: TemaAplicacion.tenue(context),
                ),
              ),
            ],
          ),
        ),
        // Lo que ya se había leído sigue a la vista aunque falle la conexión.
        if (e.error != null || e.faltaContrasena)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    e.error ?? t('Hace falta la contraseña de este origen.'),
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
                if (e.faltaContrasena)
                  TextButton(
                    onPressed: _escribirContrasena,
                    child: Text(t('Escribir contraseña')),
                  ),
              ],
            ),
          ),
        Expanded(child: _columnas(tablero, visibles)),
      ],
    );
  }

  Widget _sinTablero(BuildContext context) {
    if (e.faltaContrasena) {
      return EstadoVacio(
        icono: Icons.lock_outline_rounded,
        mensaje: e.error ?? t('Hace falta la contraseña de este origen.'),
        accion: FilledButton(
          key: const Key('escribir-contrasena'),
          onPressed: _escribirContrasena,
          child: Text(t('Escribir contraseña')),
        ),
      );
    }
    if (e.error case final error?) {
      return EstadoVacio(
        icono: Icons.cloud_off_outlined,
        mensaje: error,
        accion: OutlinedButton(
          onPressed: () => g.actualizar(widget.origen.id),
          child: Text(t('Reintentar')),
        ),
      );
    }
    return const Center(child: CircularProgressIndicator());
  }

  Widget _columnas(TableroRemoto tablero, List<TareaRemota> visibles) =>
      LayoutBuilder(
        builder: (context, limites) {
          const separacion = 12.0;
          final n = tablero.columnas.length;
          final ancho = ((limites.maxWidth - 32 - separacion * (n - 1)) / n)
              .clamp(232.0, 340.0);
          return Scrollbar(
            controller: _desplazamiento,
            child: SingleChildScrollView(
              controller: _desplazamiento,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, columna) in tablero.columnas.indexed) ...[
                    if (i > 0) const SizedBox(width: separacion),
                    SizedBox(
                      width: ancho,
                      child: _columna(tablero, columna, [
                        for (final t in visibles)
                          if (t.columna == columna.id) t,
                      ]),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      );

  Widget _columna(
    TableroRemoto tablero,
    ColumnaRemota columna,
    List<TareaRemota> tareas,
  ) => DragTarget<TareaRemota>(
    onWillAcceptWithDetails: (detalles) => detalles.data.columna != columna.id,
    onAcceptWithDetails: (detalles) => _mover(detalles.data, columna.id),
    builder: (context, candidatos, _) => Container(
      key: ValueKey('columna-remota-${columna.id}'),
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
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Row(
              children: [
                Icon(
                  EstiloPlan.iconoEstado(columna.estado),
                  size: 16,
                  color: EstiloPlan.colorEstado(context, columna.estado),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${columna.nombre} · ${tareas.length}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
              itemCount: tareas.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) => _tarjeta(tablero, tareas[i]),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _tarjeta(TableroRemoto tablero, TareaRemota tarea) {
    final moviendo = e.moviendo.contains(tarea.id);
    final tarjeta = Opacity(
      opacity: moviendo ? .6 : 1,
      child: _contenido(tablero, tarea),
    );
    if (!tablero.editable || moviendo) return tarjeta;
    final previa = Material(
      elevation: 6,
      color: TemaAplicacion.elevada(context),
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 220),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            tarea.titulo,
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
    final hueco = Opacity(opacity: .4, child: tarjeta);
    // Sin mantener pulsado, en una pantalla táctil no se podría desplazar.
    return switch (Theme.of(context).platform) {
      TargetPlatform.android ||
      TargetPlatform.iOS => LongPressDraggable<TareaRemota>(
        data: tarea,
        // Antes de que el menú de la tarjeta se quede con el gesto.
        delay: const Duration(milliseconds: 300),
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: previa,
        childWhenDragging: hueco,
        child: tarjeta,
      ),
      _ => Draggable<TareaRemota>(
        data: tarea,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: previa,
        childWhenDragging: hueco,
        child: tarjeta,
      ),
    };
  }

  Widget _contenido(TableroRemoto tablero, TareaRemota tarea) {
    final hechas = tarea.subtareas.where((s) => s.hecha).length;
    final detalles = _detalles(context, tablero, tarea);
    Widget cuerpo(Widget? boton, bool visible) => Material(
      color: TemaAplicacion.elevada(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _ver(tarea),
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
                        tarea.titulo,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                  if (boton != null)
                    Opacity(opacity: visible ? 1 : 0, child: boton)
                  else
                    const SizedBox(width: 10),
                ],
              ),
              if (detalles.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8, right: 10),
                  child: Wrap(spacing: 12, runSpacing: 5, children: detalles),
                ),
              if (tarea.subtareas.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8, right: 10),
                  child: BarraAvance(
                    (hechas / tarea.subtareas.length * 100).round(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    final clave = ValueKey('tarjeta-remota-${tarea.id}');
    if (!tablero.editable) {
      return KeyedSubtree(key: clave, child: cuerpo(null, false));
    }
    return MenuContextual(
      key: clave,
      compacto: true,
      descripcion: t('Acciones de {titulo}', {'titulo': tarea.titulo}),
      acciones: [
        for (final columna in tablero.columnas)
          if (columna.id != tarea.columna)
            MenuItemButton(
              leadingIcon: Icon(
                EstiloPlan.iconoEstado(columna.estado),
                size: 18,
              ),
              onPressed: () => _mover(tarea, columna.id),
              child: Text(t('Mover a {nombre}', {'nombre': columna.nombre})),
            ),
      ],
      construir: (boton) => RevelarAlPasar(
        construir: (context, visible) => cuerpo(boton, visible),
      ),
    );
  }

  List<Widget> _detalles(
    BuildContext context,
    TableroRemoto tablero,
    TareaRemota tarea,
  ) {
    final vence = tarea.vencimiento;
    final hecha = tablero.columnas.any(
      (c) => c.id == tarea.columna && c.estado == EstadoTarea.completada,
    );
    final hoy = DateUtils.dateOnly(DateTime.now());
    return [
      if (tarea.grupo.isNotEmpty && tarea.grupo != tablero.nombre)
        DatoPlan(Icons.apartment_rounded, tarea.grupo),
      if (tarea.prioridad != PrioridadTarea.ninguna)
        DatoPlan(
          Icons.flag_rounded,
          EstiloPlan.nombrePrioridad(tarea.prioridad),
          color: EstiloPlan.colorPrioridad(context, tarea.prioridad),
        ),
      if (vence != null)
        DatoPlan(
          Icons.event_outlined,
          EstiloPlan.fecha(context, vence),
          color: !hecha && vence.isBefore(hoy)
              ? Theme.of(context).colorScheme.error
              : null,
        ),
      if (tarea.responsable.isNotEmpty)
        DatoPlan(Icons.person_outline, tarea.responsable),
      for (final etiqueta in tarea.etiquetas)
        DatoPlan(Icons.sell_outlined, etiqueta),
    ];
  }

  /// La tarea entera, siempre con lo último que se sabe de ella.
  void _ver(TareaRemota pulsada) => showDialog<void>(
    context: context,
    builder: (contexto) => ListenableBuilder(
      listenable: g,
      builder: (contexto, _) {
        final tablero = e.tablero;
        final tarea =
            tablero?.tareas.where((t) => t.id == pulsada.id).firstOrNull ??
            pulsada;
        return AlertDialog(
          title: Text(tarea.titulo),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (tablero != null) ...[
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      key: ValueKey('estado-remoto-${tarea.columna}'),
                      initialValue:
                          tablero.columnas.any((c) => c.id == tarea.columna)
                          ? tarea.columna
                          : null,
                      decoration: InputDecoration(labelText: t('Estado')),
                      items: [
                        for (final c in tablero.columnas)
                          DropdownMenuItem(value: c.id, child: Text(c.nombre)),
                      ],
                      onChanged:
                          !tablero.editable || e.moviendo.contains(tarea.id)
                          ? null
                          : (valor) {
                              if (valor != null) _mover(tarea, valor);
                            },
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 14,
                      runSpacing: 6,
                      children: _detalles(contexto, tablero, tarea),
                    ),
                  ],
                  if (tarea.descripcion.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    SelectableText(
                      tarea.descripcion,
                      style: const TextStyle(fontSize: 14, height: 1.5),
                    ),
                  ],
                  if (tarea.subtareas.isNotEmpty) const SizedBox(height: 14),
                  for (final subtarea in tarea.subtareas)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            subtarea.hecha
                                ? Icons.check_circle_outline_rounded
                                : Icons.radio_button_unchecked,
                            size: 17,
                            color: subtarea.hecha
                                ? TemaAplicacion.exito(contexto)
                                : TemaAplicacion.tenue(contexto),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(subtarea.titulo)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(contexto),
              child: Text(t('Cerrar')),
            ),
          ],
        );
      },
    ),
  );
}
