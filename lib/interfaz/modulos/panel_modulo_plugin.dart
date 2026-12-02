// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/nota.dart';
import '../../dominio/ruta_carpeta.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../../plugins/paquetes/manifiesto_plugin.dart';
import '../../plugins/paquetes/paquete_plugin.dart';
import '../componentes/elementos_comunes.dart';
import '../componentes/icono_espacio.dart';
import '../componentes/menu_contextual.dart';
import '../componentes/selector_espacio.dart';
import '../tema_aplicacion.dart';

/// Un icono que esta versión no conoce se ve como el de los plugins.
IconData iconoModulo(ModuloPlugin modulo) =>
    iconosEspacio[modulo.icono] ?? Icons.extension_outlined;

/// Qué notas reúne el módulo, dicho con palabras.
String alcanceModulo(ModuloPlugin modulo) {
  final carpeta = RutaCarpeta.legible(modulo.carpeta);
  if (modulo.etiqueta.isEmpty) {
    return t('Reúne las notas de la carpeta «{carpeta}».', {
      'carpeta': carpeta,
    });
  }
  if (modulo.carpeta.isEmpty) {
    return t('Reúne las notas con la etiqueta #{etiqueta}.', {
      'etiqueta': modulo.etiqueta,
    });
  }
  return t(
    'Reúne las notas con la etiqueta #{etiqueta} y las de la carpeta «{carpeta}».',
    {'etiqueta': modulo.etiqueta, 'carpeta': carpeta},
  );
}

/// Módulo de un plugin importado: las notas de una etiqueta o de una carpeta
/// del espacio activo, y un botón para crear otra con su plantilla.
class PanelModuloPlugin extends StatefulWidget {
  const PanelModuloPlugin({
    super.key,
    required this.controlador,
    required this.instalado,
    required this.alAbrirNota,
    required this.alCrear,
    required this.accionesNota,
  });

  final ControladorBoveda controlador;
  final ModuloInstalado instalado;
  final ValueChanged<String> alAbrirNota;
  final VoidCallback alCrear;
  final List<Widget> Function(Nota nota) accionesNota;

  @override
  State<PanelModuloPlugin> createState() => _EstadoPanelModuloPlugin();
}

class _EstadoPanelModuloPlugin extends State<PanelModuloPlugin> {
  final _busqueda = TextEditingController();

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final modulo = widget.instalado.modulo;
    final idioma = GestorIdiomas.instancia.actual;
    final descripcion = modulo.descripcionEn(idioma);
    final todas = widget.controlador.notasDeModulo(modulo);
    final buscado = _busqueda.text.trim().toLowerCase();
    final notas = [
      for (final nota in todas)
        if (buscado.isEmpty ||
            nota.titulo.toLowerCase().contains(buscado) ||
            nota.contenido.toLowerCase().contains(buscado))
          nota,
    ];
    final tenue = TemaAplicacion.tenue(context);
    return LayoutBuilder(
      builder: (context, limites) {
        final margen = ((limites.maxWidth - 760) / 2).clamp(
          24.0,
          double.infinity,
        );
        return ListView(
          padding: EdgeInsets.fromLTRB(margen, 32, margen, 40),
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 240),
                child: Transform.translate(
                  offset: const Offset(-10, 0),
                  child: SelectorEspacio(controlador: widget.controlador),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    modulo.tituloEn(idioma),
                    style: TemaAplicacion.tituloPagina.copyWith(
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  key: const Key('modulo-nueva-nota'),
                  onPressed: widget.alCrear,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(t('Nueva nota')),
                ),
              ],
            ),
            if (descripcion.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(descripcion, style: const TextStyle(fontSize: 14)),
            ],
            const SizedBox(height: 6),
            Text(
              alcanceModulo(modulo),
              style: TextStyle(fontSize: 13, color: tenue),
            ),
            const SizedBox(height: 20),
            // Con pocas notas se ven todas: buscar solo estorbaría.
            if (todas.length > 5) ...[
              TextField(
                key: const Key('modulo-buscar'),
                controller: _busqueda,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: t('Buscar en este módulo'),
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  suffixIcon: buscado.isEmpty
                      ? null
                      : IconButton(
                          tooltip: t('Limpiar búsqueda'),
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: () => setState(_busqueda.clear),
                        ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (notas.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 32),
                child: EstadoVacio(
                  icono: iconoModulo(modulo),
                  mensaje: t(
                    todas.isEmpty
                        ? 'Todavía no hay notas en este módulo.'
                        : 'Ninguna nota coincide con la búsqueda.',
                  ),
                ),
              )
            else
              for (final nota in notas) _tarjeta(context, nota),
          ],
        );
      },
    );
  }

  /// Las plantillas suelen empezar por el título: repetirlo debajo no dice
  /// nada.
  String _extracto(Nota nota) {
    final texto = nota.extracto;
    if (texto.isEmpty) return t('Una página en blanco');
    return texto.startsWith(nota.titulo)
        ? texto.substring(nota.titulo.length).trimLeft()
        : texto;
  }

  Widget _tarjeta(BuildContext context, Nota nota) {
    final tenue = TemaAplicacion.tenue(context);
    final extracto = _extracto(nota);
    final datos = [
      MaterialLocalizations.of(context)
          .formatMediumDate(nota.modificadaEl.toLocal()),
      if (nota.carpeta.isNotEmpty) RutaCarpeta.legible(nota.carpeta),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: MenuContextual(
          key: ValueKey('modulo-nota-${nota.id}'),
          descripcion: t('Acciones de {titulo}', {'titulo': nota.titulo}),
          acciones: widget.accionesNota(nota),
          construir: (boton) => InkWell(
            onTap: () => widget.alAbrirNota(nota.id),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                nota.titulo,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                ),
                              ),
                            ),
                            if (nota.favorita) ...[
                              const SizedBox(width: 6),
                              Icon(
                                Icons.star_rounded,
                                size: 14,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ],
                          ],
                        ),
                        if (extracto.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            extracto,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.45,
                              color: tenue,
                            ),
                          ),
                        ],
                        const SizedBox(height: 6),
                        Text(
                          datos.join('  ·  '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontFeatures: TemaAplicacion.cifrasTabulares,
                            color: tenue,
                          ),
                        ),
                      ],
                    ),
                  ),
                  boton,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
