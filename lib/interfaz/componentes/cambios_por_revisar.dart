// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/cambios_por_revisar.dart';
import '../../aplicacion/controlador_boveda.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../tema_aplicacion.dart';
import 'resolver_conflictos.dart';

/// Acceso de la cabecera a lo que espera revisión. Los avisos que salen al
/// ocurrir cada cosa duran unos segundos y se tapan unos a otros; este se
/// queda mientras quede algo, con cuántas cosas son. Sin nada, no ocupa.
class AccesoCambiosPorRevisar extends StatelessWidget {
  const AccesoCambiosPorRevisar({
    super.key,
    required this.controlador,
    required this.alVerPapelera,
    this.conTexto = true,
  });

  final ControladorBoveda controlador;
  final VoidCallback alVerPapelera;

  /// En una cabecera estrecha se queda en el icono y el número; el nombre
  /// entero sigue en la ayuda emergente y para el lector de pantalla.
  final bool conTexto;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controlador.avisosEstructura,
    builder: (context, _) {
      final cantidad = CambiosPorRevisar.de(controlador).total;
      if (cantidad == 0) return const SizedBox.shrink();
      final nombre = t('Cambios por revisar: {cantidad}', {
        'cantidad': cantidad,
      });
      final color = Theme.of(context).colorScheme;
      return Tooltip(
        message: nombre,
        excludeFromSemantics: true,
        child: TextButton(
          key: const Key('cambios-por-revisar'),
          onPressed: () => mostrarCambiosPorRevisar(
            context,
            controlador,
            alVerPapelera: alVerPapelera,
          ),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            minimumSize: const Size(48, 40),
          ),
          child: Semantics(
            label: nombre,
            excludeSemantics: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.rule, size: 16),
                if (conTexto) ...[
                  const SizedBox(width: 6),
                  Text(
                    t('Cambios por revisar'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(width: 6),
                Container(
                  constraints: const BoxConstraints(minWidth: 18),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: color.primary,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    '$cantidad',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: color.onPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Abre la lista de lo que espera revisión, con qué hacer en cada caso.
Future<void> mostrarCambiosPorRevisar(
  BuildContext context,
  ControladorBoveda controlador, {
  required VoidCallback alVerPapelera,
}) => showDialog<void>(
  context: context,
  builder: (_) => DialogoCambiosPorRevisar(
    controlador: controlador,
    alVerPapelera: alVerPapelera,
  ),
);

/// Cada motivo pendiente con su acción. Se actualiza solo: al resolver uno
/// desaparece de la lista, y lo que llegue mientras está abierto aparece.
class DialogoCambiosPorRevisar extends StatefulWidget {
  const DialogoCambiosPorRevisar({
    super.key,
    required this.controlador,
    required this.alVerPapelera,
  });

  final ControladorBoveda controlador;
  final VoidCallback alVerPapelera;

  @override
  State<DialogoCambiosPorRevisar> createState() =>
      _EstadoDialogoCambiosPorRevisar();
}

class _EstadoDialogoCambiosPorRevisar extends State<DialogoCambiosPorRevisar> {
  bool _leyendo = false;

  ControladorBoveda get _c => widget.controlador;

  /// Vuelve a leer la bóveda: lo que ya se pueda leer deja de estar pendiente.
  Future<void> _reintentar() async {
    setState(() => _leyendo = true);
    try {
      await _c.recargar();
    } finally {
      if (mounted) setState(() => _leyendo = false);
    }
  }

  void _verPapelera() {
    Navigator.pop(context);
    widget.alVerPapelera();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _c.avisosEstructura,
    builder: (context, _) {
      final cambios = CambiosPorRevisar.de(_c);
      return AlertDialog(
        key: const Key('dialogo-cambios-por-revisar'),
        scrollable: true,
        title: Text(t('Cambios por revisar')),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (cambios.total == 0) Text(t('No queda nada por revisar.')),
              if (cambios.locales > 0) ...[
                _Apartado(t('En este dispositivo')),
                ..._locales(cambios),
              ],
              if (cambios.remotos > 0) ...[
                _Apartado(t('Copia remota')),
                _Motivo(
                  key: const Key('revisar-conflictos'),
                  icono: Icons.cloud_sync_outlined,
                  texto: t('Conflictos por revisar: {cantidad}', {
                    'cantidad': cambios.conflictos.length,
                  }),
                  detalle: [
                    for (final pareja in cambios.conflictos)
                      pareja.original.titulo,
                  ],
                  acciones: [
                    FilledButton.tonal(
                      key: const Key('revisar-conflictos-comparar'),
                      onPressed: () => revisarConflictos(context, _c),
                      child: Text(t('Comparar')),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t('Cerrar')),
          ),
        ],
      );
    },
  );

  List<Widget> _locales(CambiosPorRevisar cambios) {
    final copias = cambios.copiasExternas;
    final borradas = cambios.borradasFuera;
    final ausentes = cambios.adjuntosAusentes;
    final sinLeer = cambios.archivosSinLeer;
    final reintentar = FilledButton.tonal(
      onPressed: _leyendo ? null : _reintentar,
      child: Text(t('Reintentar')),
    );
    return [
      if (copias.isNotEmpty)
        _Motivo(
          key: const Key('revisar-copias'),
          icono: Icons.call_split,
          texto: copias.length == 1
              ? t(
                  '«{titulo}» ha cambiado aquí y en otra aplicación a la vez: tienes las dos versiones.',
                  {'titulo': copias.single.original.titulo},
                )
              : t(
                  '{cantidad} notas han cambiado aquí y en otra aplicación a la vez: tienes las dos versiones de cada una.',
                  {'cantidad': copias.length},
                ),
          detalle: copias.length == 1
              ? const []
              : [for (final pareja in copias) pareja.original.titulo],
          acciones: [
            FilledButton.tonal(
              key: const Key('revisar-copias-comparar'),
              onPressed: () => revisarConflictos(context, _c, externas: true),
              child: Text(t('Comparar')),
            ),
          ],
        ),
      if (borradas.isNotEmpty)
        _Motivo(
          key: const Key('revisar-borradas'),
          icono: Icons.delete_outline,
          texto: borradas.length == 1
              ? t(
                  'El archivo de «{titulo}» se ha borrado fuera de Notekat: la nota está en la papelera.',
                  {'titulo': borradas.single.titulo},
                )
              : t(
                  'Los archivos de {cantidad} notas se han borrado fuera de Notekat: están en la papelera.',
                  {'cantidad': borradas.length},
                ),
          detalle: borradas.length == 1
              ? const []
              : [for (final nota in borradas) nota.titulo],
          acciones: [
            TextButton(
              key: const Key('revisar-borradas-entendido'),
              onPressed: _c.darPorVistasBorradasFuera,
              child: Text(t('Entendido')),
            ),
            FilledButton.tonal(
              key: const Key('revisar-borradas-papelera'),
              onPressed: _verPapelera,
              child: Text(t('Ver papelera')),
            ),
          ],
        ),
      if (ausentes.isNotEmpty)
        _Motivo(
          key: const Key('revisar-adjuntos'),
          icono: Icons.attach_file,
          texto: ausentes.length == 1
              ? t('Falta el archivo del adjunto «{nombre}».', {
                  'nombre': ausentes.single.nombre,
                })
              : t('Faltan los archivos de {cantidad} adjuntos.', {
                  'cantidad': ausentes.length,
                }),
          nota: t(
            'Notekat guarda sus fichas: vuelven a verse en las notas cuando los archivos estén otra vez en la bóveda.',
          ),
          detalle: ausentes.length == 1
              ? const []
              : [for (final adjunto in ausentes) adjunto.nombre],
          acciones: [
            KeyedSubtree(
              key: const Key('revisar-adjuntos-reintentar'),
              child: reintentar,
            ),
          ],
        ),
      if (sinLeer.isNotEmpty)
        _Motivo(
          key: const Key('revisar-sin-leer'),
          icono: Icons.description_outlined,
          texto: t('No se han podido leer {cantidad} archivos de la bóveda.', {
            'cantidad': sinLeer.length,
          }),
          nota: t(
            'Notekat no los ha cambiado ni borrado. El resto de la bóveda se ha abierto con normalidad.',
          ),
          detalle: sinLeer,
          acciones: [
            KeyedSubtree(
              key: const Key('revisar-sin-leer-reintentar'),
              child: reintentar,
            ),
          ],
        ),
    ];
  }
}

/// Rótulo que separa lo de este dispositivo de lo de la copia remota.
class _Apartado extends StatelessWidget {
  const _Apartado(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 6),
    child: Semantics(
      header: true,
      child: Text(
        texto,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: TemaAplicacion.tenue(context),
        ),
      ),
    ),
  );
}

/// Una cosa pendiente: qué ha pasado, a qué afecta y qué se puede hacer.
class _Motivo extends StatelessWidget {
  const _Motivo({
    super.key,
    required this.icono,
    required this.texto,
    required this.acciones,
    this.nota,
    this.detalle = const [],
  });

  final IconData icono;
  final String texto;
  final String? nota;
  final List<String> detalle;
  final List<Widget> acciones;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    final tenue = TextStyle(fontSize: 12, color: TemaAplicacion.tenue(context));
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 8),
      decoration: BoxDecoration(
        border: Border.all(color: color.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(icono, size: 18, color: color.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(texto, style: const TextStyle(fontSize: 13)),
                    if (nota != null) ...[
                      const SizedBox(height: 4),
                      Text(nota!, style: tenue),
                    ],
                    if (detalle.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      SelectableText(detalle.join('\n'), style: tenue),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 4,
            children: acciones,
          ),
        ],
      ),
    );
  }
}
