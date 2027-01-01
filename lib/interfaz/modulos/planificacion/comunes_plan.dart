// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../aplicacion/controlador_boveda.dart';
import '../../../dominio/proyecto.dart';
import '../../../dominio/tarea.dart';
import '../../../idiomas/gestor_idiomas.dart';
import '../../../plugins/ajustes_planificacion.dart';
import '../../../plugins/planificacion/exportacion_plan.dart';
import '../../../plugins/planificacion/fechas_plan.dart';
import '../../../plugins/planificacion/plan.dart';
import '../../componentes/recordatorios.dart';
import '../../tema_aplicacion.dart';

/// Lo que necesita cada vista para pintarse y actuar.
class DatosPlan {
  const DatosPlan({
    required this.controlador,
    required this.plan,
    required this.filtro,
    required this.visibles,
    required this.hoy,
    required this.ajustes,
    required this.acciones,
  });
  final ControladorBoveda controlador;
  final Plan plan;
  final FiltroPlan filtro;
  final Set<String> visibles;
  final DateTime hoy;
  final AjustesPlanificacion ajustes;
  final AccionesPlan acciones;

  Proyecto? proyecto(String id) =>
      plan.proyectos.where((p) => p.id == id).firstOrNull;
  Hito? hito(String id) => plan.hitos.where((h) => h.id == id).firstOrNull;

  Iterable<NodoPlan> get nodos =>
      plan.nodos.where((n) => visibles.contains(n.id));

  /// Las tareas sin subtareas visibles según el filtro.
  List<NodoPlan> get hojas => [
    for (final nodo in nodos)
      if (nodo.hoja && filtro.admite(nodo, hoy)) nodo,
  ];

  List<Proyecto> get proyectosVisibles => [
    for (final p in plan.proyectos)
      if (filtro.proyecto == null ? !p.archivado : filtro.proyecto == p.id) p,
  ];

  List<Hito> get hitosVisibles {
    final archivados = {
      for (final p in plan.proyectos)
        if (p.archivado) p.id,
    };
    return [
      for (final h in plan.hitos)
        if (filtro.proyecto == null
            ? !archivados.contains(h.proyecto)
            : filtro.proyecto == h.proyecto)
          h,
    ]..sort((a, b) => a.fecha.compareTo(b.fecha));
  }
}

abstract interface class AccionesPlan {
  Future<void> editarTarea(NodoPlan nodo);
  Future<void> nuevaTarea({
    String? padre,
    String? proyecto,
    String? hito,
    EstadoTarea? estado,
  });
  Future<void> editarHito(Hito hito);
  Future<void> nuevoHito();
  Future<void> nuevoProyecto();
  Future<void> editarProyecto(Proyecto proyecto);
  Future<void> eliminarHito(Hito hito);
  void abrirProyecto(String id, VistaPlan vista);
  void filtrar(FiltroPlan filtro, {VistaPlan? vista});
  void cambiarEstado(NodoPlan nodo, EstadoTarea estado);

  /// Cambia las fechas y ofrece deshacerlo.
  void reprogramar(NodoPlan nodo, Periodo periodo, {bool mover = false});
  List<Widget> menuTarea(NodoPlan nodo);
}

abstract final class EstiloPlan {
  static const _claros = [
    Color(0xFF2F6FC4),
    Color(0xFF2E8B57),
    Color(0xFFB45F06),
    Color(0xFF8456C8),
    Color(0xFFC2405F),
    Color(0xFF1A8296),
    Color(0xFF8A7412),
    Color(0xFF64707F),
  ];
  static const _oscuros = [
    Color(0xFF82B4F5),
    Color(0xFF74C99A),
    Color(0xFFEBA85F),
    Color(0xFFBBA0F2),
    Color(0xFFF08FA6),
    Color(0xFF6CC7D8),
    Color(0xFFD8C35C),
    Color(0xFFA6B1BF),
  ];
  static int get colores => _claros.length;

  static bool _oscuro(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color colorProyecto(BuildContext context, int indice) {
    final paleta = _oscuro(context) ? _oscuros : _claros;
    return paleta[indice.abs() % paleta.length];
  }

  static Color aviso(BuildContext context) =>
      _oscuro(context) ? const Color(0xFFE9B35C) : const Color(0xFF9A5B00);

  static Color colorDe(BuildContext context, DatosPlan datos, NodoPlan nodo) {
    final proyecto = datos.proyecto(nodo.proyecto);
    return proyecto == null
        ? Theme.of(context).colorScheme.primary
        : colorProyecto(context, proyecto.color);
  }

  static Color colorEstado(BuildContext context, EstadoTarea estado) =>
      switch (estado) {
        EstadoTarea.pendiente => TemaAplicacion.tenue(context),
        EstadoTarea.enCurso => Theme.of(context).colorScheme.primary,
        EstadoTarea.enRevision => aviso(context),
        EstadoTarea.bloqueada => Theme.of(context).colorScheme.error,
        EstadoTarea.completada => TemaAplicacion.exito(context),
      };

  static IconData iconoEstado(EstadoTarea estado) => switch (estado) {
    EstadoTarea.pendiente => Icons.radio_button_unchecked,
    EstadoTarea.enCurso => Icons.timelapse_rounded,
    EstadoTarea.enRevision => Icons.rate_review_outlined,
    EstadoTarea.bloqueada => Icons.block_rounded,
    EstadoTarea.completada => Icons.check_circle_outline_rounded,
  };

  static String nombreEstado(EstadoTarea estado) =>
      t(ExportacionPlan.nombresEstado[estado.name]!);

  static String nombrePrioridad(PrioridadTarea prioridad) =>
      t(ExportacionPlan.nombresPrioridad[prioridad.name]!);

  static Color colorPrioridad(BuildContext context, PrioridadTarea p) =>
      switch (p) {
        PrioridadTarea.urgente => Theme.of(context).colorScheme.error,
        PrioridadTarea.alta => aviso(context),
        PrioridadTarea.media => Theme.of(context).colorScheme.primary,
        _ => TemaAplicacion.tenue(context),
      };

  static const nombresRepeticion = {
    RepeticionTarea.ninguna: 'No se repite',
    RepeticionTarea.diaria: 'Cada día',
    RepeticionTarea.semanal: 'Cada semana',
    RepeticionTarea.mensual: 'Cada mes',
    RepeticionTarea.anual: 'Cada año',
  };

  static const nombresVista = {
    VistaPlan.resumen: ('Resumen', Icons.dashboard_outlined),
    VistaPlan.lista: ('Lista', Icons.format_list_bulleted_rounded),
    VistaPlan.tablero: ('Tablero', Icons.view_kanban_outlined),
    VistaPlan.gantt: ('Gantt', Icons.view_timeline_outlined),
    VistaPlan.hojaRuta: ('Hoja de ruta', Icons.route_outlined),
    VistaPlan.hitos: ('Hitos', Icons.flag_outlined),
  };

  static const nombresEscala = {
    EscalaPlan.dia: 'Días',
    EscalaPlan.semana: 'Semanas',
    EscalaPlan.mes: 'Meses',
    EscalaPlan.trimestre: 'Trimestres',
  };

  static const nombresSituacion = {
    SituacionHito.alcanzado: 'Alcanzado',
    SituacionHito.enPlazo: 'En plazo',
    SituacionHito.enRiesgo: 'En riesgo',
    SituacionHito.atrasado: 'Atrasado',
  };

  static Color colorSituacion(BuildContext context, SituacionHito s) =>
      switch (s) {
        SituacionHito.alcanzado => TemaAplicacion.exito(context),
        SituacionHito.enPlazo => Theme.of(context).colorScheme.primary,
        SituacionHito.enRiesgo => aviso(context),
        SituacionHito.atrasado => Theme.of(context).colorScheme.error,
      };

  /// El año solo se indica si no es el actual.
  static String fecha(BuildContext context, DateTime dia) {
    final local = MaterialLocalizations.of(context);
    return dia.year == DateTime.now().year
        ? local.formatShortMonthDay(dia)
        : local.formatShortDate(dia);
  }

  static String periodo(BuildContext context, Periodo p) => p.dias == 1
      ? fecha(context, p.inicio)
      : '${fecha(context, p.inicio)} – ${fecha(context, p.fin)}';
}

/// Avance con su cifra al lado.
class BarraAvance extends StatelessWidget {
  const BarraAvance(this.valor, {super.key, this.color, this.ancho});
  final int valor;
  final Color? color;
  final double? ancho;

  @override
  Widget build(BuildContext context) {
    final barra = ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: LinearProgressIndicator(
        value: valor / 100,
        minHeight: 5,
        color: color,
      ),
    );
    return Semantics(
      label: t('Avance'),
      value: '$valor %',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: ancho == null ? MainAxisSize.max : MainAxisSize.min,
        children: [
          if (ancho == null)
            Expanded(child: barra)
          else
            SizedBox(width: ancho, child: barra),
          const SizedBox(width: 8),
          SizedBox(
            width: 36,
            child: Text(
              '$valor %',
              textAlign: TextAlign.end,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              style: TextStyle(
                fontSize: 11.5,
                fontFeatures: TemaAplicacion.cifrasTabulares,
                color: TemaAplicacion.tenue(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Rombo de los hitos.
class RomboHito extends StatelessWidget {
  const RomboHito({super.key, required this.color, this.lado = 11});
  final Color color;
  final double lado;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: lado * 1.5,
    child: Center(
      child: Transform.rotate(
        angle: .785398,
        child: Container(
          width: lado,
          height: lado,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    ),
  );
}

/// Dato breve con un icono.
class DatoPlan extends StatelessWidget {
  const DatoPlan(this.icono, this.texto, {super.key, this.color});
  final IconData icono;
  final String texto;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tono = color ?? TemaAplicacion.tenue(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icono, size: 13, color: tono),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            texto,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontFeatures: TemaAplicacion.cifrasTabulares,
              color: tono,
            ),
          ),
        ),
      ],
    );
  }
}

/// Los datos de una tarea que no caben en columnas.
List<Widget> detallesTarea(
  BuildContext context,
  DatosPlan datos,
  NodoPlan nodo, {
  bool estado = true,
  bool proyecto = true,
  bool hitoHeredado = true,
}) {
  final tarea = nodo.tarea;
  final suProyecto = datos.proyecto(nodo.proyecto);
  final hito = datos.hito(hitoHeredado ? nodo.hito : tarea.hito);
  final espera = tarea.completada
      ? const <NodoPlan>[]
      : datos.plan.esperaA(nodo);
  return [
    if (estado && nodo.estado != EstadoTarea.pendiente)
      DatoPlan(
        EstiloPlan.iconoEstado(nodo.estado),
        EstiloPlan.nombreEstado(nodo.estado),
        color: EstiloPlan.colorEstado(context, nodo.estado),
      ),
    if (tarea.prioridad != PrioridadTarea.ninguna)
      DatoPlan(
        Icons.flag_rounded,
        EstiloPlan.nombrePrioridad(tarea.prioridad),
        color: EstiloPlan.colorPrioridad(context, tarea.prioridad),
      ),
    if (nodo.periodo case final periodo?)
      DatoPlan(
        Icons.event_outlined,
        EstiloPlan.periodo(context, periodo),
        color: nodo.atrasada(datos.hoy)
            ? Theme.of(context).colorScheme.error
            : null,
      ),
    if (tarea.recordatorio case final recordatorio? when !tarea.completada)
      DatoPlan(
        iconoRecordatorio,
        textoRecordatorio(context, recordatorio, ahora: datos.hoy),
      ),
    if (tarea.responsable.isNotEmpty)
      DatoPlan(Icons.person_outline, tarea.responsable),
    if (proyecto && suProyecto != null)
      DatoPlan(
        Icons.folder_special_outlined,
        suProyecto.nombre,
        color: EstiloPlan.colorProyecto(context, suProyecto.color),
      ),
    if (hito != null) DatoPlan(Icons.outlined_flag, hito.titulo),
    if (espera.isNotEmpty)
      DatoPlan(
        Icons.hourglass_empty_rounded,
        t('Espera a {tareas}', {
          'tareas': espera.map((n) => n.tarea.titulo).join(', '),
        }),
        color: EstiloPlan.aviso(context),
      ),
    if (tarea.repeticion != RepeticionTarea.ninguna)
      DatoPlan(
        Icons.repeat_rounded,
        t(EstiloPlan.nombresRepeticion[tarea.repeticion]!),
      ),
    for (final etiqueta in tarea.etiquetas)
      DatoPlan(Icons.sell_outlined, etiqueta),
  ];
}
