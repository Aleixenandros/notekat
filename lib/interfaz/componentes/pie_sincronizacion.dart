// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../idiomas/gestor_idiomas.dart';
import '../../sincronizacion/gestor_sincronizacion.dart';
import '../tema_aplicacion.dart';
import 'elementos_comunes.dart';

/// Fecha y hora cortas; hoy se dice, en vez de repetir la fecha.
String fechaSincronizacion(BuildContext context, DateTime fecha) {
  final formato = MaterialLocalizations.of(context);
  final local = fecha.toLocal();
  final hora = formato.formatTimeOfDay(
    TimeOfDay.fromDateTime(local),
    alwaysUse24HourFormat: true,
  );
  return DateUtils.isSameDay(local, DateTime.now())
      ? t('hoy, {hora}', {'hora': hora})
      : '${formato.formatShortDate(local)}, $hora';
}

/// Dónde se guardan las notas, cuándo se sincronizaron y cómo está la copia.
class PieSincronizacion extends StatelessWidget {
  const PieSincronizacion({
    super.key,
    required this.gestor,
    required this.alAbrir,
    required this.alImportar,
  });
  final GestorSincronizacion gestor;

  /// Abre la sección de Opciones que corresponde al estado.
  final ValueChanged<String> alAbrir;
  final VoidCallback alImportar;

  Future<void> _sincronizar(BuildContext context) async {
    if (!gestor.configurada || gestor.faltaContrasena) {
      alAbrir('sincronizacion');
      return;
    }
    await gestor.sincronizar();
    final mensaje = gestor.mensaje;
    if (mensaje != null && context.mounted) mostrarAviso(context, mensaje);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: gestor,
    builder: (context, _) {
      final color = Theme.of(context).colorScheme;
      final tenue = TemaAplicacion.tenue(context);
      final estado = gestor.estado;
      final activa = estado != EstadoSincronizacion.desactivada;
      final ultima = gestor.ultima;
      final fecha = ultima == null
          ? null
          : fechaSincronizacion(context, ultima);
      final (icono, tono, detalle) = switch (estado) {
        EstadoSincronizacion.desactivada => (
          Icons.devices_outlined,
          tenue,
          t('Sincronización desactivada'),
        ),
        EstadoSincronizacion.sinConfigurar => (
          Icons.cloud_off_outlined,
          tenue,
          t('Sin configurar'),
        ),
        EstadoSincronizacion.sincronizando => (
          Icons.cloud_sync_outlined,
          color.primary,
          t('Sincronizando…'),
        ),
        EstadoSincronizacion.error => (
          Icons.error_outline,
          color.error,
          t('Error al sincronizar'),
        ),
        EstadoSincronizacion.reconectar => (
          Icons.cloud_off_outlined,
          tenue,
          t('Vuelve a conectar'),
        ),
        EstadoSincronizacion.pendiente => (
          Icons.cloud_upload_outlined,
          tenue,
          fecha == null
              ? t('Sin sincronizar todavía')
              : t('Cambios pendientes · {fecha}', {'fecha': fecha}),
        ),
        EstadoSincronizacion.alDia => (
          Icons.cloud_done_outlined,
          TemaAplicacion.exito(context),
          t('Sincronizado · {fecha}', {'fecha': fecha!}),
        ),
      };
      final error = estado == EstadoSincronizacion.error;
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
        child: Row(
          children: [
            Expanded(
              child: Tooltip(
                message: error || estado == EstadoSincronizacion.reconectar
                    ? gestor.mensaje ?? detalle
                    : fecha == null
                    ? detalle
                    : t('Última sincronización: {fecha}', {'fecha': fecha}),
                child: InkWell(
                  key: const Key('pie-sincronizacion'),
                  borderRadius: BorderRadius.circular(7),
                  onTap: () => alAbrir(activa ? 'sincronizacion' : 'plugins'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        Icon(icono, size: 17, color: tono),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                activa
                                    ? gestor.nombreTipo
                                    : t('Solo en este dispositivo'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: color.onSurface,
                                ),
                              ),
                              Text(
                                detalle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontFeatures: TemaAplicacion.cifrasTabulares,
                                  color: error ? color.error : tenue,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (activa)
              IconButton(
                key: const Key('sincronizar-ahora'),
                tooltip: t('Sincronizar ahora'),
                visualDensity: VisualDensity.compact,
                onPressed: gestor.ocupado ? null : () => _sincronizar(context),
                icon: gestor.ocupado
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync, size: 18),
              ),
            IconButton(
              tooltip: t('Importar Markdown'),
              onPressed: alImportar,
              icon: const Icon(Icons.file_upload_outlined, size: 18),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      );
    },
  );
}
