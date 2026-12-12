import '../../idiomas/gestor_idiomas.dart';
// Compatibilidad con el renderizador Markdown hasta su migración a material_ui.
// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/mencion_enlace.dart';
import '../../dominio/nota.dart';
import '../tema_aplicacion.dart';

class InspectorNota extends StatelessWidget {
  const InspectorNota({
    super.key,
    required this.controller,
    required this.nota,
    required this.alEncabezado,
    this.alOcultar,
    this.alMencion,
  });
  final VoidCallback? alOcultar;

  /// Abre la nota de origen en la mención pulsada. Sin él, se abre al
  /// principio.
  final void Function(String nota, int offset)? alMencion;
  final ControladorBoveda controller;
  final Nota nota;
  final ValueChanged<int> alEncabezado;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    final enlacesEntrantes = controller.enlacesEntrantes(nota);
    return ColoredBox(
      color: TemaAplicacion.sidebar(context),
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, 14, 20, 22),
        children: [
          Row(
            children: [
              Expanded(
                child: _encabezado(
                  context,
                  'EN ESTA NOTA',
                  Icons.subject_rounded,
                ),
              ),
              if (alOcultar != null)
                IconButton(
                  tooltip: t('Cerrar panel de detalles'),
                  onPressed: alOcultar,
                  icon: const Icon(Icons.close, size: 16),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          SizedBox(height: 10),
          if (nota.encabezados.isEmpty)
            _ayudaTexto(context, 'Los encabezados de tu nota aparecerán aquí.'),
          for (final encabezado in nota.encabezados)
            Padding(
              padding: EdgeInsets.only(left: (encabezado.level - 1) * 12.0),
              child: InkWell(
                onTap: nota.eliminada
                    ? null
                    : () => alEncabezado(encabezado.offset),
                borderRadius: BorderRadius.circular(4),
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                  child: Text(
                    encabezado.text,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      fontWeight: encabezado.level == 1
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: encabezado.level == 1
                          ? color.onSurface
                          : color.onSurfaceVariant,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          SizedBox(height: 22),
          Divider(),
          SizedBox(height: 22),
          _encabezado(context, 'ENLACES ENTRANTES', Icons.link_rounded),
          SizedBox(height: 14),
          if (enlacesEntrantes.isEmpty)
            _ayudaTexto(
              context,
              'Cuando otra nota enlace a esta, la encontrarás aquí.',
            ),
          for (final enlazada in enlacesEntrantes)
            Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: InkWell(
                onTap: () => controller.seleccionarNota(enlazada.id),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    border: Border.all(color: Theme.of(context).dividerColor),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.description_outlined,
                            size: 13,
                            color: color.primary,
                          ),
                          SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              enlazada.titulo,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: color.primary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                      for (final mencion in _menciones(enlazada))
                        _mencion(context, enlazada, mencion),
                    ],
                  ),
                ),
              ),
            ),
          SizedBox(height: 6),
          _MencionesSinEnlazar(
            controller: controller,
            nota: nota,
            encabezado: _encabezado(
              context,
              'MENCIONES SIN ENLAZAR',
              Icons.link_off_rounded,
            ),
            alMencion: alMencion,
            mencion: _mencion,
          ),
          SizedBox(height: 14),
          Divider(),
          SizedBox(height: 22),
          _encabezado(context, 'ETIQUETAS', Icons.tag_rounded),
          SizedBox(height: 14),
          if (nota.etiquetas.isEmpty)
            _ayudaTexto(context, 'Añade #etiquetas para organizar tus ideas.'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: nota.etiquetas
                .map(
                  (tag) => ActionChip(
                    onPressed: () => controller.cambiarFiltro(
                      FiltroNotas.todas,
                      conEtiqueta: tag,
                    ),
                    label: Text(
                      '#$tag',
                      style: TextStyle(fontSize: 11.5, color: color.primary),
                    ),
                    visualDensity: VisualDensity.compact,
                    side: BorderSide.none,
                    backgroundColor: color.primary.withValues(alpha: .09),
                  ),
                )
                .toList(),
          ),
          SizedBox(height: 32),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.lightbulb_outline_rounded,
                  size: 16,
                  color: color.primary,
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: _ayudaTexto(
                  context,
                  'Las ideas crecen cuando se conectan. Usa [[nombre de nota]] para crear un enlace.',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Hasta tres frases de [origen] que enlazan a esta nota.
  List<MencionEnlace> _menciones(Nota origen) => [
    for (final offset in SintaxisEnlaceInterno.menciones(
      origen.contenido,
      nota.titulo,
    ).take(3))
      MencionEnlace.extraer(origen.contenido, offset),
  ];

  Widget _mencion(
    BuildContext context,
    Nota origen,
    MencionEnlace mencion, {
    Widget? accion,
  }) {
    final tenue = TemaAplicacion.tenue(context);
    final estilo = TextStyle(fontSize: 11.5, height: 1.5, color: tenue);
    final extracto = Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Semantics(
        button: true,
        hint: t('Abrir {titulo} en esta mención', {'titulo': origen.titulo}),
        child: InkWell(
          onTap: alMencion == null
              ? () => controller.seleccionarNota(origen.id)
              : () => alMencion!(origen.id, mencion.offset),
          borderRadius: BorderRadius.circular(4),
          child: Text.rich(
            TextSpan(
              style: estilo,
              children: [
                TextSpan(text: mencion.texto.substring(0, mencion.inicio)),
                TextSpan(
                  text: mencion.texto.substring(mencion.inicio, mencion.fin),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                TextSpan(text: mencion.texto.substring(mencion.fin)),
              ],
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
    if (accion == null) return extracto;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        extracto,
        Align(alignment: AlignmentDirectional.centerEnd, child: accion),
      ],
    );
  }

  Widget _encabezado(BuildContext context, String title, IconData icon) => Row(
    children: [
      Icon(icon, size: 15, color: TemaAplicacion.tenue(context)),
      SizedBox(width: 8),
      Expanded(
        child: Text(t(title), style: TemaAplicacion.etiquetaSeccion(context)),
      ),
    ],
  );

  Widget _ayudaTexto(BuildContext context, String text) => Text(
    t(text),
    style: TextStyle(
      fontSize: 12,
      height: 1.6,
      color: TemaAplicacion.tenue(context),
    ),
  );
}

/// Las notas que nombran a esta sin enlazarla, con un botón para enlazar cada
/// mención. Empieza plegada: buscarlas recorre todas las notas del espacio.
class _MencionesSinEnlazar extends StatefulWidget {
  const _MencionesSinEnlazar({
    required this.controller,
    required this.nota,
    required this.encabezado,
    required this.mencion,
    this.alMencion,
  });
  final ControladorBoveda controller;
  final Nota nota;
  final Widget encabezado;
  final void Function(String nota, int offset)? alMencion;
  final Widget Function(
    BuildContext context,
    Nota origen,
    MencionEnlace mencion, {
    Widget? accion,
  })
  mencion;

  @override
  State<_MencionesSinEnlazar> createState() => _EstadoMencionesSinEnlazar();
}

class _EstadoMencionesSinEnlazar extends State<_MencionesSinEnlazar> {
  var _abierta = false;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    final encontradas = _abierta
        ? widget.controller.mencionesSinEnlazar(widget.nota)
        : const <({Nota nota, List<int> posiciones})>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: _abierta,
          child: InkWell(
            key: const Key('menciones-sin-enlazar'),
            onTap: () => setState(() => _abierta = !_abierta),
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(child: widget.encabezado),
                  Icon(
                    _abierta
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                    color: TemaAplicacion.tenue(context),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_abierta && encontradas.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: Text(
              t('Ninguna otra nota nombra a esta sin enlazarla.'),
              style: TextStyle(
                fontSize: 12,
                height: 1.6,
                color: TemaAplicacion.tenue(context),
              ),
            ),
          ),
        for (final (:nota, :posiciones) in encontradas)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
            decoration: BoxDecoration(
              color: color.surface,
              border: Border.all(color: Theme.of(context).dividerColor),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: () => widget.controller.seleccionarNota(nota.id),
                  borderRadius: BorderRadius.circular(4),
                  child: Text(
                    nota.titulo,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: color.primary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      height: 1.4,
                    ),
                  ),
                ),
                for (final offset in posiciones.take(3))
                  widget.mencion(
                    context,
                    nota,
                    MencionEnlace.extraer(
                      nota.contenido,
                      offset,
                      longitud: widget.nota.titulo.trim().length,
                    ),
                    accion: TextButton(
                      onPressed: () => _enlazar(nota, offset),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        textStyle: const TextStyle(fontSize: 12),
                      ),
                      child: Text(t('Enlazar')),
                    ),
                  ),
                if (posiciones.length > 3)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      t('Y {cantidad} más en esta nota.', {
                        'cantidad': posiciones.length - 3,
                      }),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: TemaAplicacion.tenue(context),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  void _enlazar(Nota origen, int offset) {
    final hecho = widget.controller.enlazarMencion(
      origen.id,
      offset,
      widget.nota,
    );
    if (!hecho) setState(() {});
  }
}
