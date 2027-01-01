// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';

import '../../avisos/canal_avisos.dart';
import '../../avisos/servicio_avisos.dart';
import '../../dominio/evento_calendario.dart';
import '../../dominio/tarea.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../tema_aplicacion.dart';
import 'elementos_comunes.dart';

const iconoRecordatorio = Icons.notifications_outlined;

/// «Hoy, 18:00», «Mañana, 9:00» o «3 ene, 9:00».
String textoRecordatorio(
  BuildContext context,
  DateTime cuando, {
  DateTime? ahora,
}) {
  final local = MaterialLocalizations.of(context);
  final hoy = ahora ?? DateTime.now();
  bool es(int dias) => DateUtils.isSameDay(
    cuando,
    DateTime(hoy.year, hoy.month, hoy.day + dias),
  );
  final dia = es(0)
      ? t('Hoy')
      : es(1)
      ? t('Mañana')
      : cuando.year == hoy.year
      ? local.formatShortMonthDay(cuando)
      : local.formatShortDate(cuando);
  return '$dia, ${textoHora(context, cuando)}';
}

String textoHora(BuildContext context, DateTime fecha) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(fecha),
      alwaysUse24HourFormat: true,
    );

/// Pregunta el día y la hora; nula si se cancela. Propone el día en que vence
/// la tarea y una hora que no haya pasado.
Future<DateTime?> elegirRecordatorio(
  BuildContext context, {
  DateTime? actual,
  DateTime? vencimiento,
}) async {
  final ahora = DateTime.now();
  final hoy = DateUtils.dateOnly(ahora);
  var inicial = actual ?? vencimiento?.toLocal() ?? ahora;
  if (inicial.isBefore(hoy)) inicial = ahora;
  final dia = await showDatePicker(
    context: context,
    initialDate: inicial,
    firstDate: hoy,
    lastDate: DateTime(2100),
    helpText: t('Recordatorio'),
  );
  if (dia == null || !context.mounted) return null;
  final enPunto = DateTime(ahora.year, ahora.month, ahora.day, ahora.hour + 1);
  final hora = await showTimePicker(
    context: context,
    initialTime: actual != null && actual.isAfter(ahora)
        ? TimeOfDay.fromDateTime(actual)
        : DateUtils.isSameDay(dia, enPunto)
        ? TimeOfDay.fromDateTime(enPunto)
        : const TimeOfDay(hour: 9, minute: 0),
    helpText: t('Hora del recordatorio'),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
      child: child!,
    ),
  );
  if (hora == null) return null;
  return DateTime(dia.year, dia.month, dia.day, hora.hour, hora.minute);
}

/// Campo de un formulario con el recordatorio de una tarea.
class CampoRecordatorio extends StatelessWidget {
  const CampoRecordatorio({
    super.key,
    required this.valor,
    required this.alCambiar,
    this.vencimiento,
  });

  final DateTime? valor;
  final ValueChanged<DateTime?> alCambiar;
  final DateTime? vencimiento;

  @override
  Widget build(BuildContext context) {
    final pasado = valor != null && !valor!.isAfter(DateTime.now());
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: () async {
        final elegido = await elegirRecordatorio(
          context,
          actual: valor,
          vencimiento: vencimiento,
        );
        if (elegido != null) alCambiar(elegido);
      },
      child: InputDecorator(
        isEmpty: valor == null,
        decoration: InputDecoration(
          labelText: t('Recordatorio'),
          helperText: pasado ? t('Esa hora ya ha pasado.') : limiteAvisos(),
          helperMaxLines: 3,
          suffixIcon: valor == null
              ? const Icon(iconoRecordatorio, size: 18)
              : IconButton(
                  tooltip: t('Quitar recordatorio'),
                  icon: const Icon(Icons.close, size: 16),
                  onPressed: () => alCambiar(null),
                ),
        ),
        child: Text(
          valor == null ? '' : textoRecordatorio(context, valor!),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13.5),
        ),
      ),
    );
  }
}

/// Lo que conviene saber donde el sistema no avisa por su cuenta.
String? limiteAvisos() => ServicioAvisos.actual?.canal.programa ?? true
    ? null
    : t('En este dispositivo avisa mientras Notekat está abierta.');

/// Cuántos minutos antes de un evento se puede avisar. [actual] está siempre:
/// puede venir de otra versión con otras opciones.
Map<int?, String> opcionesAvisoEvento({required bool todoElDia, int? actual}) =>
    {
      null: t('Sin recordatorio'),
      ?actual: t('{minutos} minutos antes', {'minutos': actual}),
      if (todoElDia) ...{
        EventoCalendario.avisoMismoDia: t('El mismo día a las 9:00'),
        EventoCalendario.avisoDiaAntes: t('El día antes a las 9:00'),
      } else ...{
        0: t('A la hora del evento'),
        for (final minutos in const [5, 10, 15, 30])
          minutos: t('{minutos} minutos antes', {'minutos': minutos}),
        60: t('1 hora antes'),
        24 * 60: t('1 día antes'),
      },
    };

/// Tras poner un recordatorio: se pide permiso para avisar, que es cuando se
/// entiende para qué es, y se dice si no va a poder sonar.
Future<void> comprobarAvisos(BuildContext context) async {
  final servicio = ServicioAvisos.actual;
  if (servicio == null) return;
  if (!servicio.activos) {
    mostrarAviso(
      context,
      t('Los recordatorios están apagados en este dispositivo.'),
      accion: SnackBarAction(
        label: t('Encender'),
        onPressed: () => servicio.cambiarActivos(true),
      ),
    );
    return;
  }
  final permiso = await servicio.pedirPermiso();
  if (!context.mounted) return;
  switch (permiso) {
    case PermisoAvisos.concedido:
      return;
    case PermisoAvisos.denegado:
      mostrarAviso(
        context,
        servicio.disponible
            ? t(
                'El recordatorio no sonará: el sistema no deja avisar a Notekat.',
              )
            : t('El recordatorio no sonará: aquí no se pueden enseñar avisos.'),
        accion: servicio.disponible && servicio.canal.abreAjustes
            ? SnackBarAction(
                label: t('Ajustes'),
                onPressed: () => unawaited(servicio.canal.abrirAjustes()),
              )
            : null,
      );
    case PermisoAvisos.aproximado:
      if (servicio.exactaOfrecida) return;
      servicio.exactaOfrecida = true;
      final permitir = await showDialog<bool>(
        context: context,
        builder: (contexto) => AlertDialog(
          scrollable: true,
          title: Text(t('¿Avisar a la hora exacta?')),
          content: Text(
            t(
              'Para ahorrar batería, Android puede retrasar los recordatorios. Si quieres que suenen a su hora, permite a Notekat usar alarmas en los ajustes que se van a abrir.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(contexto, false),
              child: Text(t('Ahora no')),
            ),
            FilledButton(
              key: const Key('permitir-hora-exacta'),
              onPressed: () => Navigator.pop(contexto, true),
              child: Text(t('Permitir')),
            ),
          ],
        ),
      );
      if (permitir == true) await servicio.pedirHoraExacta();
  }
}

/// Lo que se hace con un recordatorio abierto desde el aviso o el widget.
enum AccionRecordatorio { hecha, posponer, ver }

/// El recordatorio que se ha pulsado, con lo mismo que ofrece el aviso: hay
/// sistemas que los enseñan sin botones.
class DialogoRecordatorio extends StatelessWidget {
  const DialogoRecordatorio({
    super.key,
    this.tarea,
    this.evento,
    required this.minutos,
    required this.sonado,
    this.pospuesto,
    this.conFicha = false,
  });

  final Tarea? tarea;
  final EventoCalendario? evento;
  final int minutos;

  /// Solo se pospone lo que ya ha sonado.
  final bool sonado;

  /// A qué hora volverá a sonar, si se ha pospuesto.
  final DateTime? pospuesto;

  /// Si hay una ficha completa que abrir.
  final bool conFicha;

  @override
  Widget build(BuildContext context) {
    final cuando = tarea?.recordatorio ?? evento?.avisoEl;
    final descripcion = tarea?.descripcion ?? evento?.descripcion ?? '';
    final estilo = TextStyle(
      fontSize: 13,
      color: TemaAplicacion.tenue(context),
    );
    void cerrar(AccionRecordatorio? accion) => Navigator.pop(context, accion);
    return AlertDialog(
      key: const Key('dialogo-recordatorio'),
      scrollable: true,
      title: Text(tarea?.titulo ?? evento?.titulo ?? ''),
      content: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 260, maxWidth: 400),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (cuando != null)
              Row(
                children: [
                  Icon(iconoRecordatorio, size: 16, color: estilo.color),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      textoRecordatorio(context, cuando),
                      style: estilo,
                    ),
                  ),
                ],
              ),
            if (pospuesto case final pospuesto?) ...[
              const SizedBox(height: 4),
              Text(
                t('Pospuesto hasta: {hora}', {
                  'hora': textoRecordatorio(context, pospuesto),
                }),
                style: estilo,
              ),
            ],
            if (tarea?.vencimiento case final vence?) ...[
              const SizedBox(height: 4),
              Text(
                t('Vence el {fecha}', {
                  'fecha': MaterialLocalizations.of(context)
                      .formatMediumDate(vence.toLocal()),
                }),
                style: estilo,
              ),
            ],
            if (evento case final evento?) ...[
              const SizedBox(height: 4),
              Text(
                evento.todoElDia
                    ? t('Evento de todo el día')
                    : t('Evento a las {hora}', {
                        'hora': textoHora(context, evento.inicio.toLocal()),
                      }),
                style: estilo,
              ),
            ],
            if (descripcion.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(descripcion, maxLines: 8, overflow: TextOverflow.ellipsis),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => cerrar(null), child: Text(t('Cerrar'))),
        if (conFicha)
          TextButton(
            key: const Key('recordatorio-ver'),
            onPressed: () => cerrar(AccionRecordatorio.ver),
            child: Text(t('Ver tarea')),
          ),
        if (sonado)
          TextButton(
            key: const Key('recordatorio-posponer'),
            onPressed: () => cerrar(AccionRecordatorio.posponer),
            child: Text(t('Posponer {minutos} min', {'minutos': minutos})),
          ),
        if (tarea != null && !tarea!.completada)
          FilledButton(
            key: const Key('recordatorio-hecha'),
            onPressed: () => cerrar(AccionRecordatorio.hecha),
            child: Text(t('Hecha')),
          ),
      ],
    );
  }
}
