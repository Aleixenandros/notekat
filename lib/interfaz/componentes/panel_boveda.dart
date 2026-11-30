import '../../idiomas/gestor_idiomas.dart';
// Compatibilidad con el renderizador Markdown hasta su migración a material_ui.
// ignore_for_file: deprecated_member_use

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'menu_contextual.dart';
import 'cabecera_boveda.dart';
import 'elementos_comunes.dart';
import 'pie_sincronizacion.dart';
import 'selector_espacio.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/nota.dart';
import '../../sincronizacion/gestor_sincronizacion.dart';
import '../tema_aplicacion.dart';

class PanelBoveda extends StatefulWidget {
  const PanelBoveda({
    super.key,
    this.mostrarCabecera = true,
    required this.controller,
    required this.alCrear,
    required this.alCrearCarpeta,
    required this.alImportar,
    required this.alSeleccionar,
    required this.accionesNotas,
    required this.accionesCarpeta,
    required this.accionesColumna,
    required this.alVaciarPapelera,
    required this.sincronizacion,
    required this.alAbrirOpciones,
  });
  final bool mostrarCabecera;
  final ControladorBoveda controller;
  final VoidCallback alCrear;
  final VoidCallback alCrearCarpeta;
  final VoidCallback alImportar;
  final ValueChanged<Nota> alSeleccionar;
  final List<Widget> Function(List<Nota>) accionesNotas;
  final List<Widget> Function(String) accionesCarpeta;

  /// Acciones del botón derecho fuera de las filas.
  final List<Widget> accionesColumna;
  final VoidCallback alVaciarPapelera;
  final GestorSincronizacion sincronizacion;
  final ValueChanged<String> alAbrirOpciones;

  @override
  State<PanelBoveda> createState() => _EstadoPanelBoveda();
}

class _EstadoPanelBoveda extends State<PanelBoveda> {
  final _buscador = TextEditingController();
  bool _modoSeleccion = false;
  bool _carpetasAbiertas = true;
  bool _etiquetasAbiertas = false;

  @override
  void dispose() {
    _buscador.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final theme = Theme.of(context);
    final visibles = c.notasVisibles;
    final marcadas = c.notasMarcadas;
    final seleccionando = _modoSeleccion || marcadas.isNotEmpty;
    if (_buscador.text != c.busqueda) {
      _buscador.value = TextEditingValue(
        text: c.busqueda,
        selection: TextSelection.collapsed(offset: c.busqueda.length),
      );
    }
    final panel = ColoredBox(
      color: TemaAplicacion.sidebar(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.mostrarCabecera) CabeceraBoveda(alCrear: widget.alCrear),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: SelectorEspacio(controlador: c),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(12, 6, 12, 8),
            child: TextField(
              key: Key('sidebar-search'),
              controller: _buscador,
              onChanged: c.cambiarBusqueda,
              style: TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: t('Buscar en tus notas…'),
                contentPadding: EdgeInsets.symmetric(vertical: 10),
                prefixIcon: Icon(Icons.search_rounded, size: 18),
                suffixIcon: c.busqueda.isEmpty
                    ? null
                    : IconButton(
                        tooltip: t('Limpiar búsqueda'),
                        icon: Icon(Icons.close, size: 16),
                        onPressed: () => c.cambiarBusqueda(''),
                      ),
              ),
            ),
          ),
          _navegacion(
            context,
            Icons.notes_rounded,
            t('Todas las notas'),
            c.filtro == FiltroNotas.todas && c.carpeta == null && c.tag == null,
            () => c.cambiarFiltro(FiltroNotas.todas),
            count: c.notasActivas.length,
          ),
          _navegacion(
            context,
            Icons.star_outline_rounded,
            t('Favoritas'),
            c.filtro == FiltroNotas.favoritas,
            () => c.cambiarFiltro(FiltroNotas.favoritas),
            count: c.notasActivas.where((n) => n.favorita).length,
          ),
          if (!c.listadoEnArbol) ...[
            _cabeceraSeccion(
              t('CARPETAS'),
              _carpetasAbiertas,
              () => setState(() => _carpetasAbiertas = !_carpetasAbiertas),
              accion: _botonNuevaCarpeta(),
            ),
            if (_carpetasAbiertas)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 120),
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final carpeta in c.carpetas)
                        MenuContextual(
                          key: ValueKey('carpeta-$carpeta'),
                          descripcion: t('Acciones de {titulo}', {
                            'titulo': carpeta,
                          }),
                          acciones: widget.accionesCarpeta(carpeta),
                          construir: (boton) => RevelarAlPasar(
                            construir: (context, visible) => _navegacion(
                              context,
                              Icons.folder_outlined,
                              carpeta,
                              c.carpeta == carpeta,
                              () => c.cambiarFiltro(
                                FiltroNotas.todas,
                                enCarpeta: carpeta,
                              ),
                              compacto: true,
                              adicional: Opacity(
                                opacity: visible || c.carpeta == carpeta
                                    ? 1
                                    : 0,
                                child: boton,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
          Divider(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                if (seleccionando) ...[
                  IconButton(
                    tooltip: t('Seleccionar todas'),
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.select_all, size: 18),
                    onPressed: c.marcarTodasVisibles,
                  ),
                  Expanded(
                    child: Text(
                      t('{cantidad} seleccionadas', {
                        'cantidad': marcadas.length,
                      }),
                      style: const TextStyle(
                        fontSize: 12,
                        fontFeatures: TemaAplicacion.cifrasTabulares,
                      ),
                    ),
                  ),
                  if (marcadas.isNotEmpty)
                    MenuContextual(
                      descripcion: t('Acciones de la selección'),
                      acciones: widget.accionesNotas(marcadas),
                    ),
                ] else ...[
                  Expanded(
                    child: Text(
                      c.busqueda.isNotEmpty
                          ? t('RESULTADOS')
                          : c.tag != null
                          ? '#${c.tag}'
                          : c.carpeta ??
                                t(
                                  c.filtro == FiltroNotas.papelera
                                      ? 'PAPELERA'
                                      : 'NOTAS',
                                ),
                      overflow: TextOverflow.ellipsis,
                      style: TemaAplicacion.etiquetaSeccion(context),
                    ),
                  ),
                  Text(
                    '${visibles.length}',
                    style: TextStyle(
                      fontSize: 11,
                      fontFeatures: TemaAplicacion.cifrasTabulares,
                      color: TemaAplicacion.tenue(context),
                    ),
                  ),
                  const SizedBox(width: 4),
                  // En el árbol, las carpetas se crean junto a sus notas.
                  if (c.filtro == FiltroNotas.papelera)
                    IconButton(
                      tooltip: t('Vaciar papelera'),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.delete_forever_outlined, size: 18),
                      onPressed: visibles.isEmpty
                          ? null
                          : widget.alVaciarPapelera,
                    )
                  else if (c.listadoEnArbol)
                    _botonNuevaCarpeta(),
                ],
                PopupMenuButton<OrdenNotas>(
                  tooltip: t('Ordenar notas'),
                  icon: const Icon(Icons.sort, size: 18),
                  initialValue: c.ordenNotas,
                  onSelected: c.cambiarOrdenNotas,
                  itemBuilder: (_) => [
                    for (final entrada in {
                      OrdenNotas.modificadas: 'Última modificación',
                      OrdenNotas.creadas: 'Creación más reciente',
                      OrdenNotas.tituloAscendente: 'Título: A–Z',
                      OrdenNotas.tituloDescendente: 'Título: Z–A',
                    }.entries)
                      CheckedPopupMenuItem(
                        value: entrada.key,
                        checked: c.ordenNotas == entrada.key,
                        child: Text(t(entrada.value)),
                      ),
                  ],
                ),
                IconButton(
                  tooltip: t(
                    seleccionando ? 'Cancelar selección' : 'Seleccionar notas',
                  ),
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    seleccionando ? Icons.close : Icons.checklist,
                    size: 18,
                  ),
                  onPressed: () {
                    setState(() => _modoSeleccion = !seleccionando);
                    if (seleccionando) c.limpiarSeleccion();
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.keyA, control: true):
                    c.marcarTodasVisibles,
                const SingleActivator(LogicalKeyboardKey.keyA, meta: true):
                    c.marcarTodasVisibles,
                const SingleActivator(LogicalKeyboardKey.escape): () {
                  setState(() => _modoSeleccion = false);
                  c.limpiarSeleccion();
                },
              },
              child: _listado(context, visibles, marcadas, seleccionando),
            ),
          ),
          if (c.etiquetas.isNotEmpty)
            _cabeceraSeccion(
              c.tag == null ? t('ETIQUETAS') : '#${c.tag}',
              _etiquetasAbiertas,
              () => setState(() => _etiquetasAbiertas = !_etiquetasAbiertas),
              accion: c.tag == null
                  ? null
                  : IconButton(
                      tooltip: t('Quitar filtro'),
                      onPressed: () => c.cambiarFiltro(FiltroNotas.todas),
                      icon: const Icon(Icons.close, size: 16),
                      visualDensity: VisualDensity.compact,
                    ),
            ),
          if (c.etiquetas.isNotEmpty && _etiquetasAbiertas)
            Padding(
              padding: EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: SizedBox(
                height: 29,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: c.etiquetas
                      .map(
                        (tag) => Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: ActionChip(
                            label: Text(
                              '#$tag',
                              style: TextStyle(fontSize: 11.5),
                            ),
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            side: BorderSide.none,
                            backgroundColor: theme.colorScheme.primary
                                .withValues(alpha: c.tag == tag ? .22 : .07),
                            onPressed: () => c.cambiarFiltro(
                              FiltroNotas.todas,
                              conEtiqueta: tag,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
        ],
      ),
    );
    // La papelera y la sincronización no se desplazan con el resto.
    final pie = ColoredBox(
      color: TemaAplicacion.sidebar(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _navegacion(
            context,
            Icons.delete_outline_rounded,
            t('Papelera'),
            c.filtro == FiltroNotas.papelera,
            () => c.cambiarFiltro(FiltroNotas.papelera),
            count: c.notas.where((n) => n.eliminada).length,
          ),
          Divider(),
          PieSincronizacion(
            gestor: widget.sincronizacion,
            alAbrir: widget.alAbrirOpciones,
            alImportar: widget.alImportar,
          ),
        ],
      ),
    );
    // Con poca altura se desplaza todo lo demás, sin recortar la lista.
    final minimo =
        350.0 +
        (widget.mostrarCabecera ? 48 : 0) +
        (c.etiquetas.isEmpty ? 0 : (_etiquetasAbiertas ? 76 : 38)) +
        (c.listadoEnArbol ? 0 : (_carpetasAbiertas ? 160 : 40));
    return ZonaContextual(
      acciones: widget.accionesColumna,
      child: LayoutBuilder(
        builder: (context, limites) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, libre) => SingleChildScrollView(
                  child: SizedBox(
                    height: math.max(minimo, libre.maxHeight),
                    child: panel,
                  ),
                ),
              ),
            ),
            // El teclado del móvil apenas deja sitio para buscar.
            if (limites.maxHeight >= 320) pie,
          ],
        ),
      ),
    );
  }

  Widget _botonNuevaCarpeta() => IconButton(
    tooltip: t('Nueva carpeta'),
    onPressed: widget.alCrearCarpeta,
    icon: const Icon(Icons.create_new_folder_outlined, size: 17),
    visualDensity: VisualDensity.compact,
  );

  /// Árbol de carpetas con sus notas, o lista plana cuando hay un filtro.
  Widget _listado(
    BuildContext context,
    List<Nota> visibles,
    List<Nota> marcadas,
    bool seleccionando,
  ) {
    final c = widget.controller;
    final idsMarcadas = marcadas.map((nota) => nota.id).toSet();
    Widget fila(Nota nota, {bool arbol = false, double sangria = 0}) =>
        _filaNota(
          context,
          nota,
          marcadas: marcadas,
          marcada: idsMarcadas.contains(nota.id),
          seleccionando: seleccionando,
          arbol: arbol,
          sangria: sangria,
        );
    final vacio = EstadoVacio(
      icono: c.busqueda.isEmpty
          ? Icons.description_outlined
          : Icons.search_off_rounded,
      mensaje: t('No hay notas aquí.\nPrueba otra búsqueda o crea una nueva.'),
    );
    if (!c.arbolVisible) {
      if (visibles.isEmpty) return vacio;
      return ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        itemCount: visibles.length,
        itemBuilder: (context, indice) => fila(visibles[indice]),
      );
    }
    final carpetas = c.carpetas;
    if (visibles.isEmpty && carpetas.isEmpty) return vacio;
    final plegadas = c.carpetasPlegadas;
    final porCarpeta = <String, List<Nota>>{};
    for (final nota in visibles) {
      (porCarpeta[nota.carpeta] ??= []).add(nota);
    }
    // Cada entrada es una carpeta o una nota con su sangría.
    final entradas = <(String?, Nota?)>[
      for (final carpeta in carpetas) ...[
        (carpeta, null),
        if (!plegadas.contains(carpeta))
          for (final nota in porCarpeta[carpeta] ?? const <Nota>[])
            (carpeta, nota),
      ],
      for (final nota in porCarpeta[''] ?? const <Nota>[]) (null, nota),
    ];
    return ListView.builder(
      key: const Key('arbol-notas'),
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      itemCount: entradas.length,
      itemBuilder: (context, indice) {
        final (carpeta, nota) = entradas[indice];
        if (nota != null) {
          return fila(nota, arbol: true, sangria: carpeta == null ? 0 : 20);
        }
        return _filaCarpeta(
          context,
          carpeta!,
          abierta: !plegadas.contains(carpeta),
          cantidad: porCarpeta[carpeta]?.length ?? 0,
        );
      },
    );
  }

  Widget _filaCarpeta(
    BuildContext context,
    String carpeta, {
    required bool abierta,
    required int cantidad,
  }) {
    final tema = Theme.of(context);
    return MenuContextual(
      key: ValueKey('carpeta-$carpeta'),
      compacto: true,
      descripcion: t('Acciones de {titulo}', {'titulo': carpeta}),
      acciones: widget.accionesCarpeta(carpeta),
      construir: (boton) => RevelarAlPasar(
        construir: (context, visible) => Padding(
          padding: const EdgeInsets.only(bottom: 1),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            child: InkWell(
              borderRadius: BorderRadius.circular(7),
              onTap: () => widget.controller.alternarCarpeta(carpeta),
              child: Semantics(
                expanded: abierta,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 2, 2, 2),
                  child: Row(
                    children: [
                      Icon(
                        abierta ? Icons.expand_more : Icons.chevron_right,
                        size: 16,
                        color: TemaAplicacion.tenue(context),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        abierta
                            ? Icons.folder_open_outlined
                            : Icons.folder_outlined,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          carpeta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: tema.colorScheme.onSurface,
                          ),
                        ),
                      ),
                      // El recuento cede su sitio a las acciones de la fila.
                      Stack(
                        alignment: AlignmentDirectional.centerEnd,
                        children: [
                          Opacity(
                            opacity: visible ? 0 : 1,
                            child: Padding(
                              padding: const EdgeInsetsDirectional.only(end: 8),
                              child: Text(
                                '$cantidad',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontFeatures: TemaAplicacion.cifrasTabulares,
                                  color: TemaAplicacion.tenue(context),
                                ),
                              ),
                            ),
                          ),
                          Opacity(opacity: visible ? 1 : 0, child: boton),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// En el árbol la nota ocupa una línea; en las listas muestra su extracto.
  Widget _filaNota(
    BuildContext context,
    Nota nota, {
    required List<Nota> marcadas,
    required bool marcada,
    required bool seleccionando,
    bool arbol = false,
    double sangria = 0,
  }) {
    final c = widget.controller;
    final tema = Theme.of(context);
    final selected = c.notaSeleccionada?.id == nota.id && !c.mapaVisible;
    final titulo = Text(
      nota.titulo,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 13,
        fontWeight: selected
            ? FontWeight.w600
            : arbol
            ? FontWeight.w400
            : FontWeight.w500,
        color: selected ? tema.colorScheme.primary : tema.colorScheme.onSurface,
      ),
    );
    return MenuContextual(
      key: ValueKey('nota-${nota.id}'),
      compacto: arbol,
      descripcion: t('Acciones de {titulo}', {'titulo': nota.titulo}),
      acciones: widget.accionesNotas(marcada ? marcadas : [nota]),
      construir: (boton) => RevelarAlPasar(
        construir: (context, visible) => Padding(
          padding: EdgeInsets.only(bottom: arbol ? 1 : 2),
          child: Material(
            color: (selected || marcada)
                ? tema.colorScheme.primary.withValues(alpha: .12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(arbol ? 7 : 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(arbol ? 7 : 8),
              onTap: () {
                final teclado = HardwareKeyboard.instance;
                if (_modoSeleccion ||
                    teclado.isControlPressed ||
                    teclado.isMetaPressed ||
                    teclado.isShiftPressed) {
                  c.marcarNota(
                    nota.id,
                    rango: teclado.isShiftPressed,
                    acumular:
                        !teclado.isShiftPressed ||
                        teclado.isControlPressed ||
                        teclado.isMetaPressed,
                  );
                } else {
                  c.limpiarSeleccion();
                  widget.alSeleccionar(nota);
                }
              },
              child: Padding(
                padding: arbol
                    ? EdgeInsets.fromLTRB(26 + sangria, 2, 2, 2)
                    : const EdgeInsets.fromLTRB(10, 7, 4, 7),
                child: Row(
                  crossAxisAlignment: arbol
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.start,
                  children: [
                    if (seleccionando)
                      SizedBox(
                        width: 28,
                        height: 28,
                        child: Checkbox(
                          value: marcada,
                          semanticLabel: t('Seleccionar {titulo}', {
                            'titulo': nota.titulo,
                          }),
                          onChanged: (_) => c.marcarNota(nota.id),
                        ),
                      )
                    else
                      Padding(
                        padding: EdgeInsets.only(top: arbol ? 0 : 2),
                        child: Icon(
                          Icons.description_outlined,
                          size: 16,
                          color: selected ? tema.colorScheme.primary : null,
                        ),
                      ),
                    SizedBox(width: arbol ? 8 : 10),
                    Expanded(
                      child: arbol
                          ? titulo
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                titulo,
                                const SizedBox(height: 2),
                                Text(
                                  nota.extracto.isEmpty
                                      ? t('Una página en blanco')
                                      : nota.extracto,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: TemaAplicacion.tenue(context),
                                  ),
                                ),
                              ],
                            ),
                    ),
                    if (nota.favorita)
                      Padding(
                        padding: EdgeInsets.only(left: 6, top: arbol ? 0 : 3),
                        child: Icon(
                          Icons.star_rounded,
                          size: 13,
                          color: tema.colorScheme.primary,
                        ),
                      ),
                    Opacity(
                      opacity: visible || selected || marcada ? 1 : 0,
                      child: boton,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cabeceraSeccion(
    String titulo,
    bool abierta,
    VoidCallback alternar, {
    Widget? accion,
  }) => SizedBox(
    height: 34,
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            expanded: abierta,
            child: TextButton.icon(
              onPressed: alternar,
              style: TextButton.styleFrom(
                alignment: Alignment.centerLeft,
                foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              icon: Icon(
                abierta ? Icons.expand_more : Icons.chevron_right,
                size: 16,
              ),
              label: Text(
                titulo,
                overflow: TextOverflow.ellipsis,
                style: TemaAplicacion.etiquetaSeccion(context),
              ),
            ),
          ),
        ),
        ?accion,
      ],
    ),
  );

  Widget _navegacion(
    BuildContext context,
    IconData icon,
    String label,
    bool selected,
    VoidCallback onTap, {
    int? count,
    bool compacto = false,
    Widget? adicional,
  }) {
    final primary = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 1),
      child: Material(
        color: selected ? primary.withValues(alpha: .12) : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(7),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 10,
              vertical: compacto ? 0 : 7,
            ),
            child: Row(
              children: [
                Icon(icon, size: 17, color: selected ? primary : null),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected ? primary : null,
                    ),
                  ),
                ),
                ?adicional,
                if (count != null)
                  Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 11,
                      fontFeatures: TemaAplicacion.cifrasTabulares,
                      color: selected ? primary : TemaAplicacion.tenue(context),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
