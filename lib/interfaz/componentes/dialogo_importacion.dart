// Compatibilidad con Material hasta su migración a material_ui.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/importacion.dart';
import '../../dominio/ruta_carpeta.dart';
import '../../idiomas/gestor_idiomas.dart';

String textoMotivo(MotivoOmision motivo) => switch (motivo) {
  MotivoOmision.formato => t('Formato no admitido'),
  MotivoOmision.noEsTexto => t('No es texto'),
  MotivoOmision.demasiadoGrande => t('Demasiado grande'),
  MotivoOmision.imagenSinUso => t('Ninguna nota la usa'),
  MotivoOmision.ilegible => t('No se ha podido leer'),
};

/// Muestra qué se va a importar y pide confirmación. Con [informe], es el
/// resumen de lo ya importado y solo se puede cerrar.
Future<bool?> mostrarVistaPreviaImportacion(
  BuildContext context,
  PlanImportacion plan, {
  bool informe = false,
}) => showDialog<bool>(
  context: context,
  builder: (_) => DialogoImportacion(plan: plan, informe: informe),
);

class DialogoImportacion extends StatelessWidget {
  const DialogoImportacion({
    super.key,
    required this.plan,
    this.informe = false,
  });

  final PlanImportacion plan;
  final bool informe;

  /// Las listas largas se cortan: lo importante es el recuento.
  static const _maximoFilas = 50;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final nuevas = plan.nuevas;
    final repetidas = plan.repetidas;
    final carpetas = plan.carpetas;
    Widget dato(IconData icono, String texto, {Key? key}) => Padding(
      key: key,
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(icono, size: 18, color: tema.colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(texto)),
        ],
      ),
    );
    Widget seccion(String titulo, List<String> filas, {String? nota}) =>
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: tema.textTheme.titleSmall),
              if (nota != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    nota,
                    style: tema.textTheme.bodySmall?.copyWith(
                      color: tema.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              SelectableText(
                [
                  ...filas.take(_maximoFilas),
                  if (filas.length > _maximoFilas)
                    t('y {cantidad} más', {
                      'cantidad': filas.length - _maximoFilas,
                    }),
                ].join('\n'),
                style: tema.textTheme.bodySmall,
              ),
            ],
          ),
        );

    return AlertDialog(
      key: const Key('dialogo-importacion'),
      scrollable: true,
      title: Text(t(informe ? 'Importación' : 'Importar carpeta')),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            dato(
              Icons.folder_open_outlined,
              t('Destino: {carpeta}', {
                'carpeta': plan.destino.isEmpty
                    ? t('Raíz')
                    : RutaCarpeta.legible(plan.destino),
              }),
            ),
            dato(
              Icons.note_add_outlined,
              t('{cantidad} notas nuevas', {'cantidad': nuevas.length}),
              key: const Key('importacion-nuevas'),
            ),
            dato(
              Icons.image_outlined,
              t('{cantidad} imágenes como adjuntos', {
                'cantidad': plan.adjuntos.length,
              }),
            ),
            dato(
              Icons.account_tree_outlined,
              t('{cantidad} carpetas', {'cantidad': carpetas.length}),
            ),
            if (repetidas.isNotEmpty)
              dato(
                Icons.content_copy_outlined,
                t('{cantidad} ya estaban importadas: no se repetirán.', {
                  'cantidad': repetidas.length,
                }),
                key: const Key('importacion-repetidas'),
              ),
            if (carpetas.isNotEmpty)
              seccion(
                t('Carpetas'),
                carpetas.map(RutaCarpeta.legible).toList(),
              ),
            if (plan.renombradas.isNotEmpty)
              seccion(
                t('Títulos repetidos o no válidos'),
                [
                  for (final nota in plan.renombradas)
                    '${nota.origen} → ${nota.titulo}',
                ],
                nota: t(
                  'Ya había una nota con ese título o llevaba corchetes o |, que rompen los enlaces.',
                ),
              ),
            if (plan.convertidos.isNotEmpty)
              seccion(t('Convertidos a UTF-8'), [
                for (final texto in plan.convertidos)
                  '${texto.ruta} (${texto.codificacion})',
              ]),
            if (plan.omitidos.isNotEmpty)
              seccion(t('Archivos omitidos'), [
                for (final omitido in plan.omitidos)
                  '${omitido.ruta} — ${textoMotivo(omitido.motivo)}',
              ]),
            if (!informe)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(
                  t('Los archivos originales no se modifican.'),
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: tema.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: informe
          ? [
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: Text(t('Cerrar')),
              ),
            ]
          : [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(t('Cancelar')),
              ),
              FilledButton(
                key: const Key('confirmar-importacion'),
                onPressed: nuevas.isEmpty
                    ? null
                    : () => Navigator.pop(context, true),
                child: Text(t('Importar')),
              ),
            ],
    );
  }
}
