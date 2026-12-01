// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../../plugins/plugin_notekat.dart';
import '../../plugins/registro_plugins.dart';
import '../tema_aplicacion.dart';

/// Sección de Opciones que activa las capacidades añadidas por los plugins.
class PanelPlugins extends StatelessWidget {
  const PanelPlugins({
    super.key,
    required this.controlador,
    required this.alConfigurar,
  });
  final ControladorBoveda controlador;
  final ValueChanged<String> alConfigurar;

  @override
  Widget build(BuildContext context) {
    final explicacion = TextStyle(
      fontSize: 13,
      height: 1.6,
      color: TemaAplicacion.tenue(context),
    );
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
        for (final plugin in RegistroPlugins.integrados) ...[
          _tarjeta(context, plugin, explicacion),
          const SizedBox(height: 14),
        ],
        Text(
          t(
            'Los plugins de esta versión están integrados en la aplicación. No se ejecuta código descargado de terceros.',
          ),
          style: explicacion,
        ),
      ],
    );
  }

  Widget _tarjeta(
    BuildContext context,
    PluginNotekat plugin,
    TextStyle explicacion,
  ) {
    final activo = controlador.pluginHabilitado(plugin.identificador);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 12, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              key: Key('activar-plugin-${plugin.identificador}'),
              contentPadding: EdgeInsets.zero,
              title: Text(t(plugin.nombre)),
              subtitle: Text(t(plugin.descripcion)),
              value: activo,
              onChanged: (valor) =>
                  controlador.configurar(plugin.clavePreferencia, valor),
            ),
            if (plugin.ayudaActivacion.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(t(plugin.ayudaActivacion), style: explicacion),
            ],
            if (activo && plugin.tieneAjustes) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: Key('configurar-${plugin.identificador}'),
                onPressed: () => alConfigurar(plugin.identificador),
                icon: const Icon(Icons.tune, size: 18),
                label: Text(t('Configurar')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
