// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../../plugins/plugin_exportacion.dart';
import '../../plugins/plugin_sincronizacion.dart';
import '../tema_aplicacion.dart';

/// Sección de Opciones que activa las capacidades añadidas por los plugins.
class PanelPlugins extends StatelessWidget {
  const PanelPlugins({
    super.key,
    required this.controlador,
    required this.alConfigurarSincronizacion,
    required this.alConfigurarExportacion,
  });
  final ControladorBoveda controlador;
  final VoidCallback alConfigurarSincronizacion;
  final VoidCallback alConfigurarExportacion;

  @override
  Widget build(BuildContext context) {
    final plugin = PluginExportacion();
    final sincronizacion = PluginSincronizacion();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t('Plugins'),
          style: TemaAplicacion.tituloPagina.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 12, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  key: const Key('activar-plugin-sincronizacion'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(t(sincronizacion.nombre)),
                  subtitle: Text(t(sincronizacion.descripcion)),
                  value: controlador.sincronizacionHabilitada,
                  onChanged: (valor) =>
                      controlador.configurar('plugin_sincronizacion', valor),
                ),
                const SizedBox(height: 8),
                Text(
                  t(
                    'Al activarla aparece en el menú de Opciones y al pie de la lista de notas. Al desactivarla no se borra ninguna copia.',
                  ),
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.6,
                    color: TemaAplicacion.tenue(context),
                  ),
                ),
                if (controlador.sincronizacionHabilitada) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const Key('configurar-sincronizacion'),
                    onPressed: alConfigurarSincronizacion,
                    icon: const Icon(Icons.tune, size: 18),
                    label: Text(t('Configurar')),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 12, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  key: const Key('activar-plugin-exportacion'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(t(plugin.nombre)),
                  subtitle: Text(t(plugin.descripcion)),
                  value: controlador.exportacionHabilitada,
                  onChanged: (valor) =>
                      controlador.configurar('plugin_exportacion', valor),
                ),
                const SizedBox(height: 8),
                Text(
                  t(
                    'Haz clic derecho sobre una nota y elige «Exportar a…». En móvil, mantén pulsada la nota o usa su botón de opciones.',
                  ),
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.6,
                    color: TemaAplicacion.tenue(context),
                  ),
                ),
                if (controlador.exportacionHabilitada) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const Key('configurar-exportacion'),
                    onPressed: alConfigurarExportacion,
                    icon: const Icon(Icons.tune, size: 18),
                    label: Text(t('Configurar')),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          t(
            'Los plugins de esta versión están integrados en la aplicación. No se ejecuta código descargado de terceros.',
          ),
          style: TextStyle(
            fontSize: 13,
            height: 1.6,
            color: TemaAplicacion.tenue(context),
          ),
        ),
      ],
    );
  }
}
