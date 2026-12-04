// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../idiomas/gestor_idiomas.dart';
import '../../plugins/ajustes_calendario.dart';
import '../../sincronizacion/almacen_secreto.dart';
import '../../sincronizacion/gestor_calendario.dart';
import '../componentes/pie_sincronizacion.dart';
import '../tema_aplicacion.dart';

/// Configuración de Google Calendar y visualización dentro de Opciones.
class PanelAjustesCalendario extends StatelessWidget {
  const PanelAjustesCalendario({super.key, required this.gestor});

  final GestorCalendario gestor;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([gestor, gestor.controlador]),
    builder: (context, _) {
      final c = gestor.controlador;
      final ajustes = gestor.ajustes;
      final explicacion = TextStyle(
        fontSize: 13,
        height: 1.6,
        color: TemaAplicacion.tenue(context),
      );
      final calendarios = gestor.calendarios;
      final existeElegido = calendarios.any(
        (cal) => cal.id == ajustes.calendarioGoogleId,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t('Calendario'),
            style: TemaAplicacion.tituloPagina.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            t(
              'Sincroniza los eventos de tu calendario con Google Calendar. Las tareas con fecha aparecen en la vista mensual.',
            ),
            style: explicacion,
          ),
          const SizedBox(height: 24),
          Text(
            'Google Calendar',
            style: TemaAplicacion.tituloApartado.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          if (!gestor.disponible)
            Text(
              t(
                'Esta compilación de Notekat no incluye credenciales de Google en esta plataforma.',
              ),
              style: explicacion.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            )
          else ...[
            Text(
              t(
                'Usa el alcance calendar.events de Google Calendar. Si dos dispositivos editan el mismo evento, se conservan ambas versiones.',
              ),
              style: explicacion,
            ),
            const SizedBox(height: 14),
            if (calendarios.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                key: ValueKey('cal-sel-${ajustes.calendarioGoogleId}'),
                initialValue: existeElegido
                    ? ajustes.calendarioGoogleId
                    : calendarios.first.id,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: t('Calendario de Google'),
                ),
                items: [
                  for (final cal in calendarios)
                    DropdownMenuItem(
                      value: cal.id,
                      child: Text(
                        [
                          cal.nombre,
                          if (cal.principal) ' (${t('Principal')})',
                          if (cal.soloLectura) ' (${t('Solo lectura')})',
                        ].join(),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: gestor.ocupado
                    ? null
                    : (valor) {
                        if (valor == null) return;
                        final elegido = calendarios.firstWhere(
                          (cal) => cal.id == valor,
                        );
                        c.configurarVarias({
                          'cal_google_id': elegido.id,
                          'cal_google_nombre': elegido.nombre,
                        });
                      },
              ),
              const SizedBox(height: 14),
            ] else
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(
                  t('Calendario activo: {nombre}', {
                    'nombre': ajustes.calendarioGoogleNombre.isEmpty
                        ? t('Principal')
                        : ajustes.calendarioGoogleNombre,
                  }),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  key: const Key('cal-sincronizar-ahora'),
                  onPressed: gestor.ocupado ? null : gestor.sincronizar,
                  icon: gestor.ocupado
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync_rounded, size: 18),
                  label: Text(
                    t(gestor.ocupado ? 'Sincronizando…' : 'Sincronizar ahora'),
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('cal-cargar-calendarios'),
                  onPressed: gestor.ocupado ? null : gestor.cargarCalendarios,
                  icon: const Icon(Icons.calendar_month_outlined, size: 18),
                  label: Text(t('Elegir calendario')),
                ),
                TextButton(
                  key: const Key('cal-desconectar'),
                  onPressed: gestor.ocupado ? null : gestor.desconectar,
                  child: Text(t('Desconectar')),
                ),
                ValueListenableBuilder(
                  valueListenable: gestor.esperandoPermiso,
                  builder: (context, esperando, _) => esperando
                      ? TextButton(
                          key: const Key('cal-cancelar-permiso'),
                          onPressed: gestor.cancelarPermiso,
                          child: Text(t('Cancelar')),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
            if (AlmacenSecretoSistema.disponible) ...[
              const SizedBox(height: 12),
              SwitchListTile(
                key: const ValueKey('cal_recordar'),
                contentPadding: EdgeInsets.zero,
                title: Text(t('Recordar el acceso en este dispositivo')),
                subtitle: Text(
                  t(
                    'Guarda la contraseña o el permiso en el almacén seguro del sistema. Al desactivarlo se borra.',
                  ),
                ),
                value: ajustes.recordarAcceso,
                onChanged: gestor.ocupado ? null : gestor.cambiarRecordar,
              ),
            ],
            if (gestor.mensaje != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: SelectableText(
                  gestor.mensaje!,
                  style: TextStyle(
                    fontSize: 13,
                    color: gestor.fallo
                        ? Theme.of(context).colorScheme.error
                        : null,
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Text(
              t('Última sincronización: {fecha}', {
                'fecha': gestor.ultima == null
                    ? t('Nunca')
                    : fechaSincronizacion(context, gestor.ultima!),
              }),
              style: explicacion,
            ),
          ],
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 20),
          SwitchListTile(
            key: const ValueKey('cal_mostrar_tareas'),
            contentPadding: EdgeInsets.zero,
            title: Text(t('Mostrar tareas con fecha')),
            subtitle: Text(
              t(
                'Incluye en cada día las tareas que tengan fecha de vencimiento.',
              ),
            ),
            value: ajustes.mostrarTareas,
            onChanged: (valor) => c.configurar('cal_mostrar_tareas', valor),
          ),
          SwitchListTile(
            key: const ValueKey('cal_lunes'),
            contentPadding: EdgeInsets.zero,
            title: Text(t('Empezar la semana en lunes')),
            value: ajustes.primerDiaLunes,
            onChanged: (valor) => c.configurar('cal_lunes', valor),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            key: const Key('restablecer-calendario'),
            onPressed: () =>
                c.configurarVarias(AjustesCalendario.predeterminados),
            icon: const Icon(Icons.restart_alt, size: 18),
            label: Text(t('Restablecer')),
          ),
        ],
      );
    },
  );
}
