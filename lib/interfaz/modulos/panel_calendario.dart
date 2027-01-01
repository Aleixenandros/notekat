// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/evento_calendario.dart';
import '../../dominio/proyecto.dart';
import '../../dominio/tarea.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../../sincronizacion/gestor_calendario.dart';
import '../componentes/dialogo_texto.dart';
import '../componentes/elementos_comunes.dart';
import '../componentes/pie_sincronizacion.dart';
import '../componentes/recordatorios.dart';
import '../componentes/selector_espacio.dart';
import '../tema_aplicacion.dart';

/// Vista mensual de eventos y tareas con fecha, sincronizable con Google Calendar.
class PanelCalendario extends StatefulWidget {
  const PanelCalendario({
    super.key,
    required this.controlador,
    required this.gestor,
    required this.alAbrirAjustes,
    this.ahora,
    this.dia,
  });

  final ControladorBoveda controlador;
  final GestorCalendario gestor;
  final VoidCallback alAbrirAjustes;
  final DateTime? ahora;

  /// El día con el que se abre; nulo para abrir en hoy.
  final DateTime? dia;

  @override
  State<PanelCalendario> createState() => _EstadoPanelCalendario();
}

class _EstadoPanelCalendario extends State<PanelCalendario> {
  late DateTime _hoy = _soloDia(widget.ahora ?? DateTime.now());
  late DateTime _seleccionado = _soloDia(widget.dia ?? _hoy);
  late DateTime _mes = DateTime(_seleccionado.year, _seleccionado.month);

  static DateTime _soloDia(DateTime fecha) =>
      DateTime(fecha.year, fecha.month, fecha.day);

  static bool _mismoDia(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  void initState() {
    super.initState();
    widget.gestor.prepararCuenta();
  }

  List<Tarea> _tareasConFecha(List<Tarea> raiz) {
    final resultado = <Tarea>[];
    void visitar(Tarea tarea) {
      if (tarea.vencimiento != null) resultado.add(tarea);
      for (final hija in tarea.subtareas) {
        visitar(hija);
      }
    }

    raiz.forEach(visitar);
    return resultado;
  }

  Future<void> _editarEvento({EventoCalendario? existente}) async {
    final resultado = await showDialog<_DatosEvento>(
      context: context,
      builder: (_) =>
          _DialogoEvento(diaInicial: _seleccionado, existente: existente),
    );
    if (resultado == null || !mounted) return;
    if (existente == null) {
      widget.controlador.crearEvento(
        titulo: resultado.titulo,
        descripcion: resultado.descripcion,
        inicio: resultado.inicio,
        fin: resultado.fin,
        todoElDia: resultado.todoElDia,
        aviso: resultado.aviso,
      );
    } else {
      widget.controlador.actualizarEvento(
        existente.id,
        titulo: resultado.titulo,
        descripcion: resultado.descripcion,
        inicio: resultado.inicio,
        fin: resultado.fin,
        todoElDia: resultado.todoElDia,
        aviso: resultado.aviso,
      );
    }
    if (resultado.aviso != null && resultado.aviso != existente?.aviso) {
      await comprobarAvisos(context);
    }
  }

  Future<void> _crearTareaDia() async {
    final titulo = await showDialog<String>(
      context: context,
      builder: (_) => DialogoTexto(titulo: t('Nueva tarea')),
    );
    if (titulo == null || !mounted) return;
    widget.controlador.anadirTarea(titulo, vencimiento: _seleccionado);
  }

  Future<void> _eliminarEvento(EventoCalendario evento) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: Text(t('Eliminar evento')),
        content: Text(t('Se eliminará «{titulo}».', {'titulo': evento.titulo})),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(contexto, false),
            child: Text(t('Cancelar')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(contexto).colorScheme.error,
              foregroundColor: Theme.of(contexto).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(contexto, true),
            child: Text(t('Eliminar')),
          ),
        ],
      ),
    );
    if (confirmar == true) widget.controlador.eliminarEvento(evento.id);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.controlador, widget.gestor]),
    builder: (context, _) {
      final ajustes = widget.gestor.ajustes;
      final eventos = widget.controlador.eventos;
      final tareas = ajustes.mostrarTareas
          ? _tareasConFecha(widget.controlador.tareas)
          : const <Tarea>[];
      final hitos =
          ajustes.mostrarTareas && widget.controlador.planificacionHabilitada
          ? widget.controlador.hitos
          : const <Hito>[];
      final eventosDia =
          eventos.where((e) => e.ocupaDia(_seleccionado)).toList()
            ..sort((a, b) {
              if (a.todoElDia != b.todoElDia) return a.todoElDia ? -1 : 1;
              return a.inicio.compareTo(b.inicio);
            });
      final tareasDia = tareas
          .where((t) => _mismoDia(t.vencimiento!.toLocal(), _seleccionado))
          .toList();

      return LayoutBuilder(
        builder: (context, limites) {
          final amplio = limites.maxWidth >= 820;
          final margen = ((limites.maxWidth - 960) / 2).clamp(
            20.0,
            double.infinity,
          );
          final rejilla = _tarjetaMes(
            context,
            eventos: eventos,
            tareas: tareas,
            hitos: hitos,
            lunesPrimero: ajustes.primerDiaLunes,
          );
          final agenda = _agendaDia(
            context,
            eventosDia: eventosDia,
            tareasDia: tareasDia,
            hitosDia: hitos
                .where((h) => _mismoDia(h.fecha.toLocal(), _seleccionado))
                .toList(),
            mostrarTareas: ajustes.mostrarTareas,
          );
          return ListView(
            padding: EdgeInsets.fromLTRB(margen, 28, margen, 40),
            children: [
              _cabecera(context),
              const SizedBox(height: 20),
              if (amplio)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: rejilla),
                    const SizedBox(width: 20),
                    Expanded(flex: 5, child: agenda),
                  ],
                )
              else ...[
                rejilla,
                const SizedBox(height: 20),
                agenda,
              ],
            ],
          );
        },
      );
    },
  );

  Widget _cabecera(BuildContext context) {
    final g = widget.gestor;
    final ultima = g.ultima;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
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
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 12,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t('Calendario'),
                  style: TemaAplicacion.tituloPagina.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  ultima == null
                      ? t('Google Calendar · Sin sincronizar')
                      : t('Última sincronización: {fecha}', {
                          'fecha': fechaSincronizacion(context, ultima),
                        }),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: TemaAplicacion.tenue(context),
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('sincronizar-calendario'),
                  onPressed: g.ocupado || !g.disponible ? null : g.sincronizar,
                  icon: g.ocupado
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync_rounded, size: 18),
                  label: Text(
                    t(
                      g.ocupado
                          ? 'Sincronizando…'
                          : 'Sincronizar Google Calendar',
                    ),
                  ),
                ),
                IconButton(
                  tooltip: t('Configurar'),
                  onPressed: widget.alAbrirAjustes,
                  icon: const Icon(Icons.tune, size: 19),
                ),
                FilledButton.icon(
                  key: const Key('nuevo-evento'),
                  onPressed: () => _editarEvento(),
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(t('Nuevo evento')),
                ),
              ],
            ),
          ],
        ),
        if (g.mensaje != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: SelectableText(
              g.mensaje!,
              style: TextStyle(
                fontSize: 12.5,
                color: g.fallo
                    ? Theme.of(context).colorScheme.error
                    : TemaAplicacion.tenue(context),
              ),
            ),
          ),
      ],
    );
  }

  Widget _tarjetaMes(
    BuildContext context, {
    required List<EventoCalendario> eventos,
    required List<Tarea> tareas,
    required List<Hito> hitos,
    required bool lunesPrimero,
  }) {
    final tema = Theme.of(context);
    final local = MaterialLocalizations.of(context);
    final primero = DateTime(_mes.year, _mes.month, 1);
    final diasMes = DateUtils.getDaysInMonth(_mes.year, _mes.month);
    final desplazamiento = lunesPrimero
        ? (primero.weekday - DateTime.monday) % 7
        : primero.weekday % 7;
    final celdas = ((desplazamiento + diasMes + 6) ~/ 7) * 7;
    final etiquetasDias = [
      for (var i = 0; i < 7; i++)
        local.narrowWeekdays[lunesPrimero ? (i + 1) % 7 : i],
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  key: const Key('mes-anterior'),
                  tooltip: t('Mes anterior'),
                  onPressed: () => setState(
                    () => _mes = DateTime(_mes.year, _mes.month - 1),
                  ),
                  icon: const Icon(Icons.chevron_left, size: 20),
                ),
                Expanded(
                  child: Text(
                    local.formatMonthYear(_mes),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: tema.colorScheme.onSurface,
                    ),
                  ),
                ),
                TextButton(
                  key: const Key('calendario-hoy'),
                  onPressed: () {
                    _hoy = _soloDia(widget.ahora ?? DateTime.now());
                    setState(() {
                      _mes = DateTime(_hoy.year, _hoy.month);
                      _seleccionado = _hoy;
                    });
                  },
                  child: Text(t('Hoy')),
                ),
                IconButton(
                  key: const Key('mes-siguiente'),
                  tooltip: t('Mes siguiente'),
                  onPressed: () => setState(
                    () => _mes = DateTime(_mes.year, _mes.month + 1),
                  ),
                  icon: const Icon(Icons.chevron_right, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final letra in etiquetasDias)
                  Expanded(
                    child: Center(
                      child: Text(
                        letra,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: TemaAplicacion.tenue(context),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: celdas,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
                childAspectRatio: 1.05,
              ),
              itemBuilder: (context, indice) {
                final numero = indice - desplazamiento + 1;
                if (numero < 1 || numero > diasMes) {
                  return const SizedBox.shrink();
                }
                final dia = DateTime(_mes.year, _mes.month, numero);
                final esHoy = _mismoDia(dia, _hoy);
                final elegido = _mismoDia(dia, _seleccionado);
                final hayEventos = eventos.any((e) => e.ocupaDia(dia));
                final hayTareas =
                    tareas.any(
                      (t) => _mismoDia(t.vencimiento!.toLocal(), dia),
                    ) ||
                    hitos.any((h) => _mismoDia(h.fecha.toLocal(), dia));
                return Material(
                  color: elegido
                      ? tema.colorScheme.primary.withValues(alpha: .16)
                      : Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: esHoy
                        ? BorderSide(color: tema.colorScheme.primary)
                        : BorderSide.none,
                  ),
                  child: InkWell(
                    key: ValueKey('dia-${dia.year}-${dia.month}-${dia.day}'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(() => _seleccionado = dia),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '$numero',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: elegido || esHoy
                                ? FontWeight.w600
                                : FontWeight.w400,
                            fontFeatures: TemaAplicacion.cifrasTabulares,
                            color: elegido || esHoy
                                ? tema.colorScheme.primary
                                : tema.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 3),
                        SizedBox(
                          height: 6,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (hayEventos)
                                Container(
                                  width: 5,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: tema.colorScheme.primary,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              if (hayEventos && hayTareas)
                                const SizedBox(width: 3),
                              if (hayTareas)
                                Container(
                                  width: 5,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: TemaAplicacion.exito(context),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _agendaDia(
    BuildContext context, {
    required List<EventoCalendario> eventosDia,
    required List<Tarea> tareasDia,
    required List<Hito> hitosDia,
    required bool mostrarTareas,
  }) {
    final local = MaterialLocalizations.of(context);
    final tema = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    local.formatFullDate(_seleccionado),
                    style: TemaAplicacion.tituloApartado.copyWith(
                      color: tema.colorScheme.onSurface,
                    ),
                  ),
                ),
                if (mostrarTareas)
                  IconButton(
                    key: const Key('nueva-tarea-dia'),
                    tooltip: t('Nueva tarea'),
                    onPressed: _crearTareaDia,
                    icon: const Icon(Icons.add_task, size: 19),
                  ),
              ],
            ),
            const Divider(height: 20),
            if (eventosDia.isEmpty && tareasDia.isEmpty && hitosDia.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: EstadoVacio(
                  icono: Icons.event_available_outlined,
                  mensaje: t('No hay eventos ni tareas para este día.'),
                ),
              )
            else ...[
              for (final hito in hitosDia)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Icon(
                        hito.alcanzado ? Icons.flag : Icons.outlined_flag,
                        size: 17,
                        color: tema.colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${t('Hito')} · ${hito.titulo}',
                          style: const TextStyle(fontSize: 13.5),
                        ),
                      ),
                    ],
                  ),
                ),
              if (eventosDia.isNotEmpty) ...[
                Text(
                  t('EVENTOS'),
                  style: TemaAplicacion.etiquetaSeccion(context),
                ),
                const SizedBox(height: 8),
                for (final evento in eventosDia) _filaEvento(context, evento),
              ],
              if (eventosDia.isNotEmpty && tareasDia.isNotEmpty)
                const Divider(height: 24),
              if (tareasDia.isNotEmpty) ...[
                Text(
                  t('TAREAS CON FECHA'),
                  style: TemaAplicacion.etiquetaSeccion(context),
                ),
                const SizedBox(height: 8),
                for (final tarea in tareasDia) _filaTarea(context, tarea),
              ],
            ],
          ],
        ),
      ),
    );
  }

  String _horario(BuildContext context, EventoCalendario evento) {
    if (evento.todoElDia) return t('Todo el día');
    final local = MaterialLocalizations.of(context);
    final inicio = local.formatTimeOfDay(
      TimeOfDay.fromDateTime(evento.inicio.toLocal()),
      alwaysUse24HourFormat: true,
    );
    final fin = local.formatTimeOfDay(
      TimeOfDay.fromDateTime(evento.fin.toLocal()),
      alwaysUse24HourFormat: true,
    );
    return '$inicio – $fin';
  }

  Widget _filaEvento(BuildContext context, EventoCalendario evento) => Padding(
    key: ValueKey('evento-${evento.id}'),
    padding: const EdgeInsets.only(bottom: 8),
    child: Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        evento.titulo,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (evento.aviso != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Tooltip(
                          message: textoRecordatorio(context, evento.avisoEl!),
                          child: Icon(
                            iconoRecordatorio,
                            size: 14,
                            color: TemaAplicacion.tenue(context),
                          ),
                        ),
                      ),
                    if (evento.googleId != null)
                      Tooltip(
                        message: 'Google Calendar',
                        child: Icon(
                          Icons.cloud_done_outlined,
                          size: 14,
                          color: TemaAplicacion.tenue(context),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  _horario(context, evento),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontFeatures: TemaAplicacion.cifrasTabulares,
                    color: TemaAplicacion.tenue(context),
                  ),
                ),
                if (evento.descripcion.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    evento.descripcion,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, height: 1.4),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: t('Editar evento'),
            icon: const Icon(Icons.edit_outlined, size: 17),
            onPressed: () => _editarEvento(existente: evento),
          ),
          IconButton(
            tooltip: t('Eliminar evento'),
            icon: const Icon(Icons.delete_outline, size: 17),
            onPressed: () => _eliminarEvento(evento),
          ),
        ],
      ),
    ),
  );

  Widget _filaTarea(BuildContext context, Tarea tarea) => Row(
    key: ValueKey('calendario-tarea-${tarea.id}'),
    children: [
      Checkbox(
        value: tarea.completada,
        onChanged: (valor) =>
            widget.controlador.completarTarea(tarea.id, valor ?? false),
      ),
      Expanded(
        child: Text(
          tarea.titulo,
          style: TextStyle(
            fontSize: 13.5,
            color: tarea.completada ? TemaAplicacion.tenue(context) : null,
            decoration: tarea.completada ? TextDecoration.lineThrough : null,
          ),
        ),
      ),
      IconButton(
        tooltip: t('Quitar fecha'),
        icon: const Icon(Icons.event_busy_outlined, size: 17),
        onPressed: () => widget.controlador.programarTarea(tarea.id, null),
      ),
    ],
  );
}

class _DatosEvento {
  const _DatosEvento({
    required this.titulo,
    required this.descripcion,
    required this.inicio,
    required this.fin,
    required this.todoElDia,
    required this.aviso,
  });

  final String titulo;
  final String descripcion;
  final DateTime inicio;
  final DateTime fin;
  final bool todoElDia;
  final int? aviso;
}

class _DialogoEvento extends StatefulWidget {
  const _DialogoEvento({required this.diaInicial, this.existente});
  final DateTime diaInicial;
  final EventoCalendario? existente;

  @override
  State<_DialogoEvento> createState() => _EstadoDialogoEvento();
}

class _EstadoDialogoEvento extends State<_DialogoEvento> {
  late final _titulo = TextEditingController(
    text: widget.existente?.titulo ?? '',
  );
  late final _descripcion = TextEditingController(
    text: widget.existente?.descripcion ?? '',
  );
  late DateTime _fecha = DateTime(
    (widget.existente?.inicio.toLocal() ?? widget.diaInicial).year,
    (widget.existente?.inicio.toLocal() ?? widget.diaInicial).month,
    (widget.existente?.inicio.toLocal() ?? widget.diaInicial).day,
  );
  late bool _todoElDia = widget.existente?.todoElDia ?? false;
  late TimeOfDay _horaInicio = widget.existente != null
      ? TimeOfDay.fromDateTime(widget.existente!.inicio.toLocal())
      : const TimeOfDay(hour: 9, minute: 0);
  late TimeOfDay _horaFin = widget.existente != null
      ? TimeOfDay.fromDateTime(widget.existente!.fin.toLocal())
      : const TimeOfDay(hour: 10, minute: 0);
  late int? _aviso = widget.existente?.aviso;
  String? _error;

  @override
  void dispose() {
    _titulo.dispose();
    _descripcion.dispose();
    super.dispose();
  }

  void _guardar() {
    final titulo = _titulo.text.trim();
    if (titulo.isEmpty) {
      setState(() => _error = t('Escribe un título.'));
      return;
    }
    final DateTime inicio;
    final DateTime fin;
    if (_todoElDia) {
      inicio = DateTime(_fecha.year, _fecha.month, _fecha.day);
      fin = inicio;
    } else {
      inicio = DateTime(
        _fecha.year,
        _fecha.month,
        _fecha.day,
        _horaInicio.hour,
        _horaInicio.minute,
      );
      final candidatoFin = DateTime(
        _fecha.year,
        _fecha.month,
        _fecha.day,
        _horaFin.hour,
        _horaFin.minute,
      );
      fin = candidatoFin.isAfter(inicio)
          ? candidatoFin
          : inicio.add(const Duration(hours: 1));
    }
    Navigator.pop(
      context,
      _DatosEvento(
        titulo: titulo,
        descripcion: _descripcion.text.trim(),
        inicio: inicio,
        fin: fin,
        todoElDia: _todoElDia,
        aviso: _aviso,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final local = MaterialLocalizations.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(
        t(widget.existente == null ? 'Nuevo evento' : 'Editar evento'),
      ),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('evento-titulo'),
              controller: _titulo,
              autofocus: true,
              decoration: InputDecoration(
                labelText: t('Título'),
                errorText: _error,
              ),
              onSubmitted: (_) => _guardar(),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () async {
                final elegida = await showDatePicker(
                  context: context,
                  initialDate: _fecha,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (elegida != null) setState(() => _fecha = elegida);
              },
              icon: const Icon(Icons.calendar_today_outlined, size: 17),
              label: Text(local.formatMediumDate(_fecha)),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              key: const Key('evento-todo-el-dia'),
              contentPadding: EdgeInsets.zero,
              title: Text(t('Todo el día')),
              value: _todoElDia,
              onChanged: (valor) => setState(() {
                _todoElDia = valor;
                // «15 minutos antes» no dice nada de un día entero.
                if (_aviso != null) {
                  _aviso = valor ? EventoCalendario.avisoMismoDia : 0;
                }
              }),
            ),
            if (!_todoElDia)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final hora = await showTimePicker(
                          context: context,
                          initialTime: _horaInicio,
                        );
                        if (hora != null) setState(() => _horaInicio = hora);
                      },
                      child: Text(
                        local.formatTimeOfDay(
                          _horaInicio,
                          alwaysUse24HourFormat: true,
                        ),
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Text('–'),
                  ),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final hora = await showTimePicker(
                          context: context,
                          initialTime: _horaFin,
                        );
                        if (hora != null) setState(() => _horaFin = hora);
                      },
                      child: Text(
                        local.formatTimeOfDay(
                          _horaFin,
                          alwaysUse24HourFormat: true,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            // De una serie solo se ve la primera fecha: no se avisaría del resto.
            if (!(widget.existente?.recurrente ?? false)) ...[
              const SizedBox(height: 14),
              DropdownButtonFormField<int?>(
                key: ValueKey('evento-aviso-$_todoElDia'),
                initialValue: _aviso,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: t('Recordatorio'),
                  helperText: _aviso == null ? null : limiteAvisos(),
                  helperMaxLines: 3,
                ),
                items: [
                  for (final opcion in opcionesAvisoEvento(
                    todoElDia: _todoElDia,
                    actual: _aviso,
                  ).entries)
                    DropdownMenuItem(
                      value: opcion.key,
                      child: Text(
                        opcion.value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                ],
                onChanged: (valor) => setState(() => _aviso = valor),
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              key: const Key('evento-descripcion'),
              controller: _descripcion,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(labelText: t('Descripción')),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('Cancelar')),
        ),
        FilledButton(onPressed: _guardar, child: Text(t('Guardar'))),
      ],
    );
  }
}
