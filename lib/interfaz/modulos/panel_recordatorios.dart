// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../avisos/canal_avisos.dart';
import '../../avisos/servicio_avisos.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../componentes/recordatorios.dart';
import '../tema_aplicacion.dart';

/// Opciones de los recordatorios. Son de este dispositivo: cada uno puede
/// avisar o no.
class PanelRecordatorios extends StatelessWidget {
  const PanelRecordatorios({super.key, required this.controlador});

  final ControladorBoveda controlador;

  @override
  Widget build(BuildContext context) {
    final servicio = ServicioAvisos.actual;
    return ListenableBuilder(
      listenable: Listenable.merge([controlador, servicio]),
      builder: (context, _) => _contenido(context, servicio),
    );
  }

  Widget _contenido(BuildContext context, ServicioAvisos? servicio) {
    final activos =
        controlador.preferencias[ServicioAvisos.claveActivos] != false;
    final explicacion = TextStyle(
      fontSize: 13,
      height: 1.6,
      color: TemaAplicacion.tenue(context),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t('Recordatorios'),
          style: TemaAplicacion.tituloPagina.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          t(
            'Ponle un recordatorio a una tarea o a un evento y Notekat te avisa a esa hora. Desde el aviso puedes posponerlo o marcar la tarea como hecha.',
          ),
          style: explicacion,
        ),
        const SizedBox(height: 16),
        SwitchListTile(
          key: const Key('avisos-activos'),
          contentPadding: EdgeInsets.zero,
          title: Text(t('Avisar en este dispositivo')),
          subtitle: Text(
            t(
              'Si sincronizas la bóveda, las tareas avisan en todos los dispositivos que lo tengan encendido.',
            ),
          ),
          value: activos,
          onChanged: servicio == null
              ? null
              : (valor) {
                  servicio.cambiarActivos(valor);
                  if (valor) unawaited(comprobarAvisos(context));
                },
        ),
        if (activos && servicio != null) ..._permiso(context, servicio),
        const SizedBox(height: 16),
        SizedBox(
          width: 280,
          child: DropdownButtonFormField<int>(
            key: const Key('avisos-posponer'),
            initialValue: servicio?.minutos ?? ServicioAvisos.minutosDeFabrica,
            isExpanded: true,
            decoration: InputDecoration(labelText: t('Al posponer, esperar')),
            items: [
              for (final minutos in ServicioAvisos.minutosPosponer)
                DropdownMenuItem(
                  value: minutos,
                  child: Text(t('{minutos} minutos', {'minutos': minutos})),
                ),
            ],
            onChanged: servicio == null || !activos
                ? null
                : (valor) => controlador.configurar(
                    ServicioAvisos.clavePosponer,
                    valor,
                  ),
          ),
        ),
      ],
    );
  }

  List<Widget> _permiso(BuildContext context, ServicioAvisos servicio) {
    Widget estado(IconData icono, String texto, {Widget? boton}) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    icono,
                    size: 18,
                    color: TemaAplicacion.tenue(context),
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(texto, style: const TextStyle(fontSize: 13)),
                ),
              ],
            ),
          ),
          ?boton,
        ],
      ),
    );

    final limite = limiteAvisos();
    return [
      if (limite != null) estado(Icons.info_outline, limite),
      // Hasta que hay un recordatorio no se pregunta nada al sistema.
      if (servicio.disponible)
        switch (servicio.permiso) {
          PermisoAvisos.concedido when servicio.canal.programa => estado(
            Icons.check_circle_outline,
            t('Avisa a la hora exacta.'),
          ),
          PermisoAvisos.concedido => const SizedBox.shrink(),
          PermisoAvisos.aproximado => estado(
            Icons.schedule,
            t('Android puede retrasarlos para ahorrar batería.'),
            boton: OutlinedButton(
              key: const Key('avisos-hora-exacta'),
              onPressed: () => unawaited(servicio.pedirHoraExacta()),
              child: Text(t('Permitir la hora exacta')),
            ),
          ),
          PermisoAvisos.denegado => estado(
            Icons.notifications_off_outlined,
            t('El sistema no deja avisar a Notekat.'),
            boton: OutlinedButton(
              key: const Key('avisos-permitir'),
              onPressed: () => unawaited(comprobarAvisos(context)),
              child: Text(t('Permitir')),
            ),
          ),
        },
    ];
  }
}
