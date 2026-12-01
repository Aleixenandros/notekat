// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../../plugins/ajustes_casillas.dart';
import '../tema_aplicacion.dart';

/// Opciones del plugin de casillas Markdown.
class PanelAjustesCasillas extends StatelessWidget {
  const PanelAjustesCasillas({super.key, required this.controlador});

  final ControladorBoveda controlador;

  @override
  Widget build(BuildContext context) {
    final ajustes = AjustesCasillas.desde(controlador.preferencias);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t('Casillas'),
          style: TemaAplicacion.tituloPagina.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 16),
        SwitchListTile(
          key: const ValueKey('cas_agrupar'),
          contentPadding: EdgeInsets.zero,
          title: Text(t('Agrupar por nota')),
          subtitle: Text(
            t('Muestra las casillas reunidas bajo el título de su nota.'),
          ),
          value: ajustes.agruparPorNota,
          onChanged: (valor) => controlador.configurar('cas_agrupar', valor),
        ),
        SwitchListTile(
          key: const ValueKey('cas_completadas'),
          contentPadding: EdgeInsets.zero,
          title: Text(t('Mostrar completadas al abrir')),
          subtitle: Text(
            t(
              'Empieza con todas las casillas visibles en lugar de solo las pendientes.',
            ),
          ),
          value: ajustes.mostrarCompletadas,
          onChanged: (valor) =>
              controlador.configurar('cas_completadas', valor),
        ),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          key: const Key('restablecer-casillas'),
          onPressed: () =>
              AjustesCasillas.predeterminados.forEach(controlador.configurar),
          icon: const Icon(Icons.restart_alt, size: 18),
          label: Text(t('Restablecer')),
        ),
      ],
    );
  }
}
