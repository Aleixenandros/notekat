// Compatibilidad con Material hasta su migración a material_ui.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/adjunto.dart';
import '../../dominio/nota.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../../plugins/incrustaciones_exportacion.dart';
import '../../plugins/plugin_exportacion.dart';

/// Qué hacer con las notas incrustadas al exportar. Con `plan` nulo, lo de
/// siempre: cada una queda como un enlace.
typedef EleccionIncrustadas = ({PlanIncrustaciones? plan});

/// Si [notas] incrustan otras y [formato] puede llevarlas dentro, enseña qué
/// entraría en el archivo y pregunta. Nulo si se cancela: no se exporta. Sin
/// incrustadas, o en Markdown y ODS, no pregunta.
Future<EleccionIncrustadas?> elegirIncrustadas(
  BuildContext context,
  ControladorBoveda controlador,
  List<Nota> notas,
  FormatoExportacion formato,
) async {
  const comoSiempre = (plan: null);
  if (!PluginExportacion.incluyeContenido(formato) ||
      !PlanIncrustaciones.puedeHaber(notas)) {
    return comoSiempre;
  }
  final plan = PlanIncrustaciones.componer(
    notas,
    (titulo, espacio) => controlador.notaPorTitulo(titulo, espacio: espacio),
  );
  if (plan.incrustaciones.isEmpty) return comoSiempre;
  final incluir = await showDialog<bool>(
    context: context,
    builder: (_) => DialogoIncrustadas(
      plan: plan,
      formato: formato,
      adjuntos: controlador.adjuntos,
    ),
  );
  return incluir == null ? null : (plan: incluir ? plan : null);
}

/// Ofrece «Incluir contenido» al exportar notas que incrustan otras, con lo
/// que entraría en el archivo: qué notas, de cuáles solo una sección, qué
/// adjuntos arrastran y qué incrustaciones no se pueden incluir. La casilla
/// empieza sin marcar. Devuelve si se incluye, o nada si se cancela.
class DialogoIncrustadas extends StatefulWidget {
  const DialogoIncrustadas({
    super.key,
    required this.plan,
    required this.formato,
    this.adjuntos = const [],
  });

  final PlanIncrustaciones plan;
  final FormatoExportacion formato;

  /// Los de la bóveda, para nombrar los que arrastran las incrustadas.
  final List<Adjunto> adjuntos;

  @override
  State<DialogoIncrustadas> createState() => _EstadoDialogoIncrustadas();
}

class _EstadoDialogoIncrustadas extends State<DialogoIncrustadas> {
  /// Las listas largas se cortan: lo importante es el recuento.
  static const _maximoFilas = 50;

  var _incluir = false;

  String _aviso(Incrustacion incrustacion) {
    final motivo = incrustacion.estado == EstadoIncrustacion.retorno
        ? t('«{titulo}» ya está en el documento: queda un enlace de retorno.', {
            'titulo': incrustacion.titulo,
          })
        : incrustacion.aviso ?? '';
    final origen = t('En «{titulo}»', {'titulo': incrustacion.origen.titulo});
    return '$motivo — $origen';
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final plan = widget.plan;
    final tenue = tema.textTheme.bodySmall?.copyWith(
      color: tema.colorScheme.onSurfaceVariant,
    );
    final incluidas = plan.incluidas;
    final avisos = plan.avisos;
    final porId = {for (final adjunto in widget.adjuntos) adjunto.id: adjunto};
    final arrastrados = plan.adjuntosArrastrados;
    final nombres = [
      for (final id in arrastrados)
        if (porId[id] case final adjunto?) adjunto.nombre,
    ];
    const exportacion = PluginExportacion();
    final siempre = exportacion.etiquetaFormato(
      widget.formato,
      plan.notas,
      adjuntos: widget.adjuntos,
    );
    final conContenido = exportacion.etiquetaFormato(
      widget.formato,
      plan.notas,
      adjuntos: widget.adjuntos,
      incrustadas: plan,
    );

    Widget seccion(String titulo, List<String> filas, {String? nota}) =>
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(titulo, style: tema.textTheme.titleSmall),
              ),
              const SizedBox(height: 4),
              for (final fila in filas.take(_maximoFilas))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(fila),
                ),
              if (filas.length > _maximoFilas)
                Text(
                  t('y {cantidad} más', {
                    'cantidad': filas.length - _maximoFilas,
                  }),
                  style: tenue,
                ),
              if (nota != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(nota, style: tenue),
                ),
            ],
          ),
        );

    return AlertDialog(
      key: const Key('dialogo-incrustadas'),
      scrollable: true,
      title: Text(
        t('Exportar a {formato}', {
          'formato': PluginExportacion.nombreFormato(widget.formato),
        }),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t(
                'Lo que vas a exportar incrusta otras notas con ![[Nota]]. Sin marcar la casilla, cada una queda como un enlace.',
              ),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              key: const Key('incluir-contenido'),
              value: _incluir,
              // Sin nada que incluir, marcarla solo añadiría los avisos.
              onChanged: incluidas.isEmpty
                  ? null
                  : (valor) => setState(() => _incluir = valor ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: Text(t('Incluir contenido')),
              subtitle: Text(
                incluidas.isEmpty
                    ? t(
                        'No hay nada que incluir: estas incrustaciones quedan como enlaces.',
                      )
                    : t(
                        'Cada nota incrustada sale dentro del documento, en su recuadro.',
                      ),
              ),
            ),
            if (incluidas.isNotEmpty)
              seccion(t('Notas que se incluirían'), [
                for (final incrustacion in incluidas)
                  if (incrustacion.seccion case final seccion?)
                    t('{titulo}: solo la sección «{seccion}»', {
                      'titulo': incrustacion.tituloNota,
                      'seccion': seccion,
                    })
                  else
                    incrustacion.tituloNota,
              ]),
            if (arrastrados.isNotEmpty)
              seccion(
                t('Adjuntos que arrastran: {cantidad}', {
                  'cantidad': arrastrados.length,
                }),
                [
                  ...nombres,
                  if (nombres.length < arrastrados.length)
                    t('Faltan adjuntos de estas notas.'),
                ],
                nota: conContenido == siempre
                    ? null
                    : t(
                        'Con el contenido incluido, el archivo será {formato}.',
                        {'formato': conContenido},
                      ),
              ),
            if (avisos.isNotEmpty)
              seccion(t('Avisos'), avisos.map(_aviso).toList()),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('Cancelar')),
        ),
        FilledButton(
          key: const Key('exportar-incrustadas'),
          // Intro exporta como siempre, salvo que antes se marque la casilla.
          autofocus: true,
          onPressed: () => Navigator.pop(context, _incluir),
          child: Text(t('Exportar')),
        ),
      ],
    );
  }
}
