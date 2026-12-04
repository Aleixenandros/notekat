// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/adjuntos_sin_uso.dart' show bytesAdjuntos;
import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/adjunto.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../componentes/elementos_comunes.dart';
import '../componentes/visor_adjunto.dart';
import '../tema_aplicacion.dart';

/// Espacio que ocupan los adjuntos y limpieza de los que nada usa, en
/// Opciones → Almacenamiento.
class AlmacenAdjuntos extends StatelessWidget {
  const AlmacenAdjuntos({super.key, required this.controlador});
  final ControladorBoveda controlador;

  Future<void> _liberar(BuildContext context, List<Adjunto> sinUso) async {
    final tamano = tamanoAdjunto(bytesAdjuntos(sinUso));
    final aceptar = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        scrollable: true,
        title: Text(t('Liberar adjuntos sin usar')),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t(
                  'Se eliminarán {cantidad} adjuntos ({tamano}) que no usa ninguna nota, ni de la papelera, ni ninguna versión de su historial.',
                  {'cantidad': sinUso.length, 'tamano': tamano},
                ),
              ),
              const SizedBox(height: 12),
              for (final adjunto in sinUso.take(8))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Icon(iconoAdjunto(adjunto), size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          adjunto.nombre,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(tamanoAdjunto(adjunto.bytes.length)),
                    ],
                  ),
                ),
              if (sinUso.length > 8)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    t('y {cantidad} más', {'cantidad': sinUso.length - 8}),
                  ),
                ),
              const SizedBox(height: 12),
              Text(
                t(
                  'Solo se borran de este dispositivo: la copia sincronizada los conserva y no se vuelven a descargar mientras ninguna nota los use.',
                ),
                style: TextStyle(
                  fontSize: 13,
                  color: TemaAplicacion.tenue(contexto),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(contexto, false),
            child: Text(t('Cancelar')),
          ),
          FilledButton(
            key: const Key('confirmar-liberar-adjuntos'),
            onPressed: () => Navigator.pop(contexto, true),
            child: Text(t('Liberar')),
          ),
        ],
      ),
    );
    if (aceptar != true || !context.mounted) return;
    // Lo que se ha usado mientras tanto se conserva.
    final antes = controlador.adjuntos;
    final liberados = controlador.liberarAdjuntos(sinUso.map((a) => a.id));
    final quedan = {for (final adjunto in controlador.adjuntos) adjunto.id};
    final recuperados = bytesAdjuntos(
      antes.where((adjunto) => !quedan.contains(adjunto.id)),
    );
    mostrarAviso(
      context,
      t('Se han liberado {cantidad} adjuntos ({tamano}).', {
        'cantidad': liberados,
        'tamano': tamanoAdjunto(recuperados),
      }),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controlador,
    builder: (context, _) {
      final explicacion = TextStyle(
        fontSize: 13,
        height: 1.6,
        color: TemaAplicacion.tenue(context),
      );
      final adjuntos = controlador.adjuntos;
      final sinUso = controlador.adjuntosSinUso;
      final recuperable = bytesAdjuntos(sinUso);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              t('Adjuntos'),
              style: TemaAplicacion.tituloApartado.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          Text(
            key: const Key('ocupacion-adjuntos'),
            t('{cantidad} adjuntos ocupan {tamano}.', {
              'cantidad': adjuntos.length,
              'tamano': tamanoAdjunto(bytesAdjuntos(adjuntos)),
            }),
          ),
          const SizedBox(height: 4),
          Text(
            t(
              'Cada archivo cuenta una sola vez aunque lo usen varias notas. Límite: 512 MB por bóveda.',
            ),
            style: explicacion,
          ),
          const SizedBox(height: 10),
          Text(
            key: const Key('recuperable-adjuntos'),
            controlador.hayEspaciosNoDisponibles
                ? t(
                    'Conecta la carpeta de todos los espacios para liberar adjuntos.',
                  )
                : sinUso.isEmpty
                ? t('Todos los adjuntos están en uso.')
                : t(
                    'Se pueden recuperar {tamano} de {cantidad} adjuntos sin usar.',
                    {
                      'cantidad': sinUso.length,
                      'tamano': tamanoAdjunto(recuperable),
                    },
                  ),
            style: explicacion,
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            icon: const Icon(Icons.cleaning_services_outlined, size: 18),
            label: Text(t('Liberar adjuntos sin usar')),
            onPressed: sinUso.isEmpty ? null : () => _liberar(context, sinUso),
          ),
        ],
      );
    },
  );
}
