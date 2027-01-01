import '../../idiomas/gestor_idiomas.dart';
// Compatibilidad con el renderizador Markdown hasta su migración a material_ui.
// ignore_for_file: deprecated_member_use

import 'dart:math' as math;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'menu_contextual.dart';
import 'menu_color.dart';
import 'cabecera_boveda.dart';
import 'elementos_comunes.dart';
import 'pie_sincronizacion.dart';
import 'selector_espacio.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/nota.dart';
import '../../dominio/ruta_carpeta.dart';
import '../../sincronizacion/gestor_sincronizacion.dart';
import '../edicion/adjuntos_entrantes.dart';
import '../tema_aplicacion.dart';

/// [carpeta] es su sitio dentro de la carpeta soltada; vacía si va suelto.
typedef ArchivoSoltado = ({
  String nombre,
  String carpeta,
  Future<Uint8List> Function() leer,
});

/// Pide a la lista de notas que lleve el foco a la nota abierta: así se
/// vuelve de una nota a su sitio entre los resultados de una búsqueda.
class VueltaALista extends ChangeNotifier {
  void pedir() => notifyListeners();
}

class PanelBoveda extends StatefulWidget {
  const PanelBoveda({
    super.key,
    this.mostrarCabecera = true,
    required this.controller,
    required this.alCrear,
    this.alAbrirDiaria,
    required this.alCrearCarpeta,
    required this.alImportar,
    required this.alSoltar,
    required this.alSeleccionar,
    required this.accionesNotas,
    required this.accionesCarpeta,
    required this.accionesColumna,
    required this.accionesBusqueda,
    required this.accionesEtiqueta,
    required this.alGuardarBusqueda,
    this.vueltaALista,
    required this.alMoverCarpeta,
    required this.alVaciarPapelera,
    required this.sincronizacion,
    required this.alAbrirOpciones,
  });
  final bool mostrarCabecera;
  final ControladorBoveda controller;
  final VoidCallback alCrear;
  final VoidCallback? alAbrirDiaria;
  final VoidCallback alCrearCarpeta;
  final VoidCallback alImportar;

  /// [archivos] son las notas que se importan; [adjuntos], los demás
  /// archivos sueltos, que se adjuntan en una nota nueva.
  final Future<void> Function(
    List<ArchivoSoltado> archivos, {
    required List<ArchivoSoltado> adjuntos,
    required int descartados,
  })
  alSoltar;
  final ValueChanged<Nota> alSeleccionar;
  final List<Widget> Function(List<Nota>) accionesNotas;
  final List<Widget> Function(String) accionesCarpeta;

  /// Acciones del botón derecho fuera de las filas.
  final List<Widget> accionesColumna;

  /// Acciones de una búsqueda guardada.
  final List<Widget> Function(BusquedaGuardada) accionesBusqueda;

  /// Acciones de una etiqueta, con el botón derecho o al mantenerla pulsada.
  final List<Widget> Function(String) accionesEtiqueta;

  /// Pide un nombre para guardar lo que la columna tiene puesto.
  final VoidCallback alGuardarBusqueda;

  /// Cuando lo pide, la fila de la nota abierta recibe el foco.
  final VueltaALista? vueltaALista;
  final void Function(String carpeta, String destino) alMoverCarpeta;
  final VoidCallback alVaciarPapelera;
  final GestorSincronizacion sincronizacion;
  final ValueChanged<String> alAbrirOpciones;

  @override
  State<PanelBoveda> createState() => _EstadoPanelBoveda();
}

class _EstadoPanelBoveda extends State<PanelBoveda> {
  final _buscador = TextEditingController();
  final _focoBuscador = FocusNode();
  bool _buscando = false;
  bool _soltando = false;
  bool _modoSeleccion = false;
  bool _carpetasAbiertas = true;
  bool _etiquetasAbiertas = false;
  bool _busquedasAbiertas = true;

  /// Alto de la fila de una búsqueda guardada, y cuántas se ven sin
  /// desplazar: la siguiente asoma para que se sepa que hay más.
  static const _altoBusqueda = 42.0;
  static const _busquedasVistas = 3.5;

  /// El de su botón de guardar, para que se pueda pulsar entero con el dedo.
  static const _altoCabeceraBusquedas = 40.0;
  final _desplazamientoArbol = ScrollController();
  final _claveSeleccionada = GlobalKey(debugLabel: 'nota-seleccionada');

  /// Última nota que se ha llevado a la vista en el árbol.
  String? _revelada;

  /// El de la fila de la nota abierta, para devolverle el foco.
  final _focoAbierta = FocusNode(debugLabel: 'nota-abierta');

  /// Dentro de la lista de notas, para llegar a su desplazamiento.
  BuildContext? _contextoLista;

  @override
  void initState() {
    super.initState();
    widget.vueltaALista?.addListener(_enfocarAbierta);
  }

  @override
  void didUpdateWidget(covariant PanelBoveda anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.vueltaALista != widget.vueltaALista) {
      anterior.vueltaALista?.removeListener(_enfocarAbierta);
      widget.vueltaALista?.addListener(_enfocarAbierta);
    }
  }

  @override
  void dispose() {
    widget.vueltaALista?.removeListener(_enfocarAbierta);
    _buscador.dispose();
    _focoBuscador.dispose();
    _focoAbierta.dispose();
    _desplazamientoArbol.dispose();
    super.dispose();
  }

  /// Lleva el foco a la fila de la nota abierta, si está en la lista. Solo
  /// se desplaza si no se veía entera.
  void _enfocarAbierta({bool reintento = false}) {
    if (!mounted) return;
    // El foco recuerda la fila aunque ya no exista por haber quedado lejos.
    final contexto = _focoAbierta.context;
    if (contexto != null && contexto.mounted) {
      for (final politica in const [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        Scrollable.ensureVisible(contexto, alignmentPolicy: politica);
      }
      _focoAbierta.requestFocus();
      return;
    }
    // Lejos de lo que se ve su fila no existe: se acerca la lista, a ojo
    // por su lugar entre las demás, y se prueba otra vez.
    final lista = _contextoLista;
    if (reintento || lista == null || !lista.mounted) return;
    final c = widget.controller;
    final visibles = c.notasVisibles;
    final indice = visibles.indexWhere(
      (nota) => nota.id == c.notaSeleccionada?.id,
    );
    final posicion = Scrollable.maybeOf(lista)?.position;
    if (indice < 0 || posicion == null) return;
    final largo = posicion.maxScrollExtent + posicion.viewportDimension;
    posicion.jumpTo(
      (largo * indice / visibles.length - posicion.viewportDimension / 2).clamp(
        0,
        posicion.maxScrollExtent,
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _enfocarAbierta(reintento: true),
    );
  }

  /// Lleva la nota abierta a la vista del árbol, también si no estaba
  /// construida por quedar lejos.
  void _mostrarEnArbol(String id, {bool reintento = false}) {
    if (!mounted || !widget.controller.arbolVisible) return;
    final contexto = _claveSeleccionada.currentContext;
    if (contexto != null) {
      // Solo se desplaza lo justo; si ya se ve, nada.
      for (final politica in const [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        Scrollable.ensureVisible(contexto, alignmentPolicy: politica);
      }
      return;
    }
    if (reintento || !_desplazamientoArbol.hasClients) return;
    final indice = widget.controller.arbol.indexWhere((e) => e.nota?.id == id);
    if (indice < 0) return;
    // Aproximado: las filas del árbol miden unos 30 px.
    final posicion = _desplazamientoArbol.position;
    _desplazamientoArbol.jumpTo(
      (indice * 30.0 - posicion.viewportDimension / 2).clamp(
        0,
        posicion.maxScrollExtent,
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _mostrarEnArbol(id, reintento: true),
    );
  }

  bool get _buscadorVisible =>
      _buscando || widget.controller.busqueda.isNotEmpty;

  void _alternarBuscador() {
    if (_buscadorVisible) {
      setState(() => _buscando = false);
      if (widget.controller.busqueda.isNotEmpty) {
        widget.controller.cambiarBusqueda('');
      }
      return;
    }
    setState(() => _buscando = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focoBuscador.requestFocus();
    });
  }

  static const _importables = {'md', 'markdown', 'txt'};

  Future<void> _alSoltar(DropDoneDetails detalles) async {
    setState(() => _soltando = false);
    // Con un diálogo delante no se importa en lo que queda detrás.
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final archivos = <ArchivoSoltado>[];
    final adjuntos = <ArchivoSoltado>[];
    final marcadores = <Uint8List>[];
    var descartados = 0;
    void anadir(DropItem elemento, String carpeta) {
      if (elemento is DropItemDirectory) {
        // Las carpetas soltadas se conservan, salvo las ocultas.
        if (elemento.name.startsWith('.')) return;
        final ruta = RutaCarpeta.normalizar('$carpeta/${elemento.name}');
        for (final hijo in elemento.children) {
          anadir(hijo, ruta);
        }
        return;
      }
      final marcador = elemento.extraAppleBookmark;
      if (!_importables.contains(elemento.name.split('.').last.toLowerCase())) {
        // Dentro de una carpeta soltada no se adjunta: para eso está
        // «Importar carpeta», que adjunta lo que usan las notas.
        if (carpeta.isNotEmpty) {
          descartados++;
          return;
        }
        if (marcador != null && marcador.isNotEmpty) marcadores.add(marcador);
        adjuntos.add((
          nombre: elemento.name,
          carpeta: '',
          leer: () async {
            LoteAdjuntos.comprobarTamano(await elemento.length());
            return elemento.readAsBytes();
          },
        ));
        return;
      }
      if (marcador != null && marcador.isNotEmpty) marcadores.add(marcador);
      archivos.add((
        nombre: elemento.name,
        carpeta: carpeta,
        leer: elemento.readAsBytes,
      ));
    }

    for (final elemento in detalles.files) {
      anadir(elemento, '');
    }
    // En macOS, el acceso a lo soltado se abre y se cierra expresamente.
    for (final marcador in marcadores) {
      await DesktopDrop.instance.startAccessingSecurityScopedResource(
        bookmark: marcador,
      );
    }
    try {
      await widget.alSoltar(
        archivos,
        adjuntos: adjuntos,
        descartados: descartados,
      );
    } finally {
      for (final marcador in marcadores) {
        await DesktopDrop.instance.stopAccessingSecurityScopedResource(
          bookmark: marcador,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final theme = Theme.of(context);
    final visibles = c.notasVisibles;
    final marcadas = c.notasMarcadas;
    final eliminadas = c.notas.where((n) => n.eliminada).length;
    final seleccionando = _modoSeleccion || marcadas.isNotEmpty;
    final guardadas = c.busquedasGuardadas;
    final abierta = c.busquedaAbierta;
    final guardable = c.busquedaGuardable;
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
          if (widget.mostrarCabecera)
            CabeceraBoveda(
              alCrear: widget.alCrear,
              alAbrirDiaria: widget.alAbrirDiaria,
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: SelectorEspacio(controlador: c),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            child: Row(
              children: [
                _filtro(
                  Icons.search_rounded,
                  t(
                    _buscadorVisible
                        ? 'Cerrar búsqueda'
                        : 'Buscar en tus notas…',
                  ),
                  _buscadorVisible,
                  _alternarBuscador,
                  key: const Key('alternar-buscador'),
                ),
                const SizedBox(width: 4),
                _filtro(
                  Icons.notes_rounded,
                  t('Todas las notas'),
                  c.filtro == FiltroNotas.todas &&
                      c.carpeta == null &&
                      c.tag == null,
                  () => c.cambiarFiltro(FiltroNotas.todas),
                  key: const Key('filtro-todas'),
                  cantidad: c.notasActivas.length,
                ),
                const SizedBox(width: 4),
                _filtro(
                  Icons.star_outline_rounded,
                  t('Favoritas'),
                  c.filtro == FiltroNotas.favoritas,
                  () => c.cambiarFiltro(FiltroNotas.favoritas),
                  key: const Key('filtro-favoritas'),
                  cantidad: c.notasActivas.where((n) => n.favorita).length,
                ),
                const SizedBox(width: 4),
                _filtro(
                  Icons.delete_outline_rounded,
                  t('Papelera'),
                  c.filtro == FiltroNotas.papelera,
                  () => c.cambiarFiltro(FiltroNotas.papelera),
                  key: const Key('filtro-papelera'),
                  cantidad: eliminadas == 0 ? null : eliminadas,
                ),
              ],
            ),
          ),
          AnimatedSize(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 140),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: !_buscadorVisible
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: CallbackShortcuts(
                      bindings: {
                        const SingleActivator(LogicalKeyboardKey.escape):
                            _alternarBuscador,
                      },
                      child: TextField(
                        key: const Key('sidebar-search'),
                        controller: _buscador,
                        focusNode: _focoBuscador,
                        onChanged: c.cambiarBusqueda,
                        style: const TextStyle(fontSize: 13),
                        decoration: InputDecoration(
                          hintText: t('Buscar en tus notas…'),
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 10,
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 18,
                          ),
                          suffixIcon: c.busqueda.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: t('Limpiar búsqueda'),
                                  icon: const Icon(Icons.close, size: 16),
                                  onPressed: () {
                                    // Se queda abierto para buscar otra cosa.
                                    setState(() => _buscando = true);
                                    c.cambiarBusqueda('');
                                  },
                                ),
                        ),
                      ),
                    ),
                  ),
          ),
          if (guardadas.isNotEmpty || guardable) ...[
            _cabeceraSeccion(
              t('BÚSQUEDAS GUARDADAS'),
              _busquedasAbiertas,
              () => setState(() => _busquedasAbiertas = !_busquedasAbiertas),
              alto: _altoCabeceraBusquedas,
              accion: !guardable
                  ? null
                  : IconButton(
                      key: const Key('guardar-busqueda'),
                      tooltip: t('Guardar búsqueda'),
                      onPressed: widget.alGuardarBusqueda,
                      icon: const Icon(Icons.bookmark_add_outlined, size: 17),
                      visualDensity: VisualDensity.compact,
                    ),
            ),
            if (_busquedasAbiertas && guardadas.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(
                  maxHeight: _altoBusqueda * _busquedasVistas,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final guardada in guardadas)
                        _filaBusqueda(
                          context,
                          guardada,
                          abierta: guardada.id == abierta?.id,
                        ),
                    ],
                  ),
                ),
              ),
          ],
          if (!c.listadoEnArbol) ...[
            _destino(
              '',
              _cabeceraSeccion(
                t('CARPETAS'),
                _carpetasAbiertas,
                () => setState(() => _carpetasAbiertas = !_carpetasAbiertas),
                accion: _botonNuevaCarpeta(),
              ),
            ),
            if (_carpetasAbiertas)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final carpeta in c.carpetas)
                        MenuContextual(
                          key: ValueKey('carpeta-$carpeta'),
                          descripcion: t('Acciones de {titulo}', {
                            'titulo': RutaCarpeta.legible(carpeta),
                          }),
                          acciones: widget.accionesCarpeta(carpeta),
                          construir: (boton) => _destino(
                            carpeta,
                            _arrastrar(
                              carpeta,
                              RutaCarpeta.nombre(carpeta),
                              RevelarAlPasar(
                                construir: (context, visible) => _navegacion(
                                  context,
                                  Icons.folder_outlined,
                                  RutaCarpeta.nombre(carpeta),
                                  c.carpeta == carpeta,
                                  () => c.cambiarFiltro(
                                    FiltroNotas.todas,
                                    enCarpeta: carpeta,
                                  ),
                                  compacto: true,
                                  sangria: _sangria(RutaCarpeta.nivel(carpeta)),
                                  // Oculto a la vista, no al lector de
                                  // pantalla ni al teclado.
                                  adicional: Opacity(
                                    alwaysIncludeSemantics: true,
                                    opacity: visible || c.carpeta == carpeta
                                        ? 1
                                        : 0,
                                    child: boton,
                                  ),
                                ),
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
          _destino(
            '',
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
                        abierta != null
                            ? abierta.nombre
                            : c.busqueda.isNotEmpty
                            ? t('RESULTADOS')
                            : c.tag != null
                            ? '#${c.tag}'
                            : (c.carpeta == null
                                      ? null
                                      : RutaCarpeta.legible(c.carpeta!)) ??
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
                        icon: const Icon(
                          Icons.delete_forever_outlined,
                          size: 18,
                        ),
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
                        OrdenNotas.relevancia: 'Relevancia al buscar',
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
                      seleccionando
                          ? 'Cancelar selección'
                          : 'Seleccionar notas',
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
                          child: MenuContextual(
                            key: ValueKey('etiqueta-$tag'),
                            descripcion: t('Acciones de {titulo}', {
                              'titulo': '#$tag',
                            }),
                            acciones: widget.accionesEtiqueta(tag),
                            construir: (_) => ActionChip(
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
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
        ],
      ),
    );
    // La sincronización no se desplaza con el resto.
    final pie = ColoredBox(
      color: TemaAplicacion.sidebar(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(),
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
        (_buscadorVisible ? 350.0 : 302.0) +
        (widget.mostrarCabecera ? 48 : 0) +
        (c.etiquetas.isEmpty ? 0 : (_etiquetasAbiertas ? 76 : 38)) +
        (guardadas.isEmpty && !guardable
            ? 0
            : _altoCabeceraBusquedas +
                  (_busquedasAbiertas
                      ? _altoBusqueda *
                            math.min(guardadas.length, _busquedasVistas)
                      : 0)) +
        (c.listadoEnArbol ? 0 : (_carpetasAbiertas ? 200 : 40));
    final primario = theme.colorScheme.primary;
    return DropTarget(
      onDragEntered: (_) => setState(() => _soltando = true),
      onDragExited: (_) => setState(() => _soltando = false),
      onDragDone: _alSoltar,
      child: Stack(
        children: [
          Positioned.fill(child: _zona(panel, pie, minimo)),
          if (_soltando)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  key: const Key('zona-soltar'),
                  margin: const EdgeInsets.all(6),
                  padding: const EdgeInsets.all(16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: TemaAplicacion.sidebar(context)
                        .withValues(alpha: .94),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: primario, width: 2),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.note_add_outlined, color: primario),
                        const SizedBox(height: 10),
                        Text(
                          t(
                            'Suelta notas Markdown para importarlas u otros archivos para adjuntarlos',
                          ),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _zona(Widget panel, Widget pie, double minimo) => ZonaContextual(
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

  /// Filtro principal, reducido a su icono.
  Widget _filtro(
    IconData icono,
    String etiqueta,
    bool elegido,
    VoidCallback alPulsar, {
    Key? key,
    int? cantidad,
  }) {
    final primario = Theme.of(context).colorScheme.primary;
    return Expanded(
      child: Tooltip(
        message: etiqueta,
        child: Semantics(
          button: true,
          selected: elegido,
          child: Material(
            color: elegido
                ? primario.withValues(alpha: .12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            child: InkWell(
              key: key,
              borderRadius: BorderRadius.circular(7),
              onTap: alPulsar,
              child: SizedBox(
                height: 36,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icono, size: 18, color: elegido ? primario : null),
                    if (cantidad != null)
                      Flexible(
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(start: 6),
                          child: Text(
                            '$cantidad',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontFeatures: TemaAplicacion.cifrasTabulares,
                              color: elegido
                                  ? primario
                                  : TemaAplicacion.tenue(context),
                            ),
                          ),
                        ),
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
    final abierta = c.busquedaAbierta;
    final vacio = EstadoVacio(
      icono: c.busqueda.isEmpty
          ? Icons.description_outlined
          : Icons.search_off_rounded,
      mensaje: abierta != null && c.sinCarpeta(abierta)
          ? _avisoSinCarpeta(abierta)
          : t('No hay notas aquí.\nPrueba otra búsqueda o crea una nueva.'),
    );
    if (!c.arbolVisible) {
      if (visibles.isEmpty) return vacio;
      return ListView.builder(
        // Cada lista recuerda por dónde iba: al volver a unos resultados en
        // el móvil, donde el cajón se rehace, siguen en el mismo punto.
        key: PageStorageKey(
          'lista-${c.espacioActivo}-${c.filtro.name}-${c.carpeta}-${c.tag}-'
          '${c.busqueda}',
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        itemCount: visibles.length,
        itemBuilder: (context, indice) {
          _contextoLista = context;
          return fila(visibles[indice]);
        },
      );
    }
    final entradas = c.arbol;
    if (entradas.isEmpty) return vacio;
    final plegadas = c.carpetasPlegadas;
    final seleccionada = c.notaSeleccionada?.id;
    if (seleccionada != _revelada) {
      _revelada = seleccionada;
      if (seleccionada != null) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _mostrarEnArbol(seleccionada),
        );
      }
    }
    final guias = c.guiasArbol
        ? guiasArbol([for (final e in entradas) e.nivel])
        : null;
    final colores = c.coloresCarpetas;
    final tenue = TemaAplicacion.tenue(context).withValues(alpha: .35);
    Widget conGuias(int indice, Widget fila) {
      final (:carpeta, :nota, :nivel, cantidad: _) = entradas[indice];
      if (guias == null || nivel == 0) return fila;
      final ruta = nota?.carpeta ?? carpeta!;
      final partes = ruta.split(RutaCarpeta.separador);
      return CustomPaint(
        key: ValueKey('guias-${nota?.id ?? carpeta}'),
        foregroundPainter: _GuiasArbol(
          nivel: nivel,
          siguen: guias[indice],
          hasta: nota == null ? 20 : 39,
          colores: [
            for (var l = 0; l < nivel; l++)
              tintaColor(
                    context,
                    colores[partes.take(l + 1).join(RutaCarpeta.separador)] ??
                        '',
                  )?.withValues(alpha: .6) ??
                  tenue,
          ],
        ),
        child: fila,
      );
    }

    // El hueco libre de la lista es la raíz; una nota, la carpeta que la tiene.
    final lista = ListView.builder(
      key: const Key('arbol-notas'),
      controller: _desplazamientoArbol,
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 28),
      itemCount: entradas.length,
      itemBuilder: (context, indice) {
        final (:carpeta, :nota, :nivel, :cantidad) = entradas[indice];
        if (nota != null) {
          final contenido = _destino(
            nota.carpeta,
            conGuias(indice, fila(nota, arbol: true, sangria: _sangria(nivel))),
          );
          return nota.id == seleccionada
              ? KeyedSubtree(key: _claveSeleccionada, child: contenido)
              : contenido;
        }
        return conGuias(
          indice,
          _filaCarpeta(
            context,
            carpeta!,
            abierta: !plegadas.contains(carpeta),
            cantidad: cantidad,
            sangria: _sangria(nivel),
            color: tintaColor(context, colores[carpeta] ?? ''),
          ),
        );
      },
    );
    return _destino('', lista);
  }

  /// A partir de cierta profundidad el nombre no cabría en la columna.
  double _sangria(int nivel) => 16.0 * math.min(nivel, 6);

  /// Se arrastra con el ratón; en pantallas táctiles el gesto desplaza la
  /// lista, y para mover está el menú.
  bool get _arrastrable => switch (defaultTargetPlatform) {
    TargetPlatform.linux ||
    TargetPlatform.windows ||
    TargetPlatform.macOS => true,
    _ => false,
  };

  Widget _arrastrar(Object datos, String texto, Widget hijo) => !_arrastrable
      ? hijo
      : Draggable<Object>(
          data: datos,
          dragAnchorStrategy: pointerDragAnchorStrategy,
          feedback: Material(
            elevation: 3,
            borderRadius: BorderRadius.circular(7),
            color: Theme.of(context).colorScheme.surface,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Text(
                  texto,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
            ),
          ),
          child: hijo,
        );

  bool _movible(Object? datos, String carpeta) => switch (datos) {
    final List<Nota> notas => notas.any((n) => n.carpeta != carpeta),
    final String origen =>
      !RutaCarpeta.contiene(origen, carpeta) &&
          RutaCarpeta.padre(origen) != carpeta,
    _ => false,
  };

  /// Recibe notas o carpetas arrastradas; vacía es la raíz.
  Widget _destino(String carpeta, Widget hijo) => DragTarget<Object>(
    // Se acepta también lo que ya está aquí, aunque no cambie nada: si no, lo
    // recibiría la zona que contiene a esta.
    onWillAcceptWithDetails: (detalles) =>
        detalles.data is List<Nota> || detalles.data is String,
    onAcceptWithDetails: (detalles) {
      if (!_movible(detalles.data, carpeta)) return;
      switch (detalles.data) {
        case final List<Nota> notas:
          widget.controller.moverNotas(notas.map((n) => n.id), carpeta);
          if (carpeta.isNotEmpty) widget.controller.desplegarCarpeta(carpeta);
        case final String origen:
          widget.alMoverCarpeta(origen, carpeta);
      }
    },
    builder: (context, candidatos, _) => DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(7),
        border: !candidatos.any((datos) => _movible(datos, carpeta))
            ? null
            : Border.all(
                color: Theme.of(context).colorScheme.primary,
                width: 1.5,
              ),
      ),
      child: hijo,
    ),
  );

  Widget _filaCarpeta(
    BuildContext context,
    String carpeta, {
    required bool abierta,
    required int cantidad,
    required double sangria,
    Color? color,
  }) {
    final tema = Theme.of(context);
    return MenuContextual(
      key: ValueKey('carpeta-$carpeta'),
      compacto: true,
      descripcion: t('Acciones de {titulo}', {
        'titulo': RutaCarpeta.legible(carpeta),
      }),
      acciones: widget.accionesCarpeta(carpeta),
      construir: (boton) => _destino(
        carpeta,
        _arrastrar(
          carpeta,
          RutaCarpeta.nombre(carpeta),
          RevelarAlPasar(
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
                      padding: EdgeInsets.fromLTRB(6 + sangria, 2, 2, 2),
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
                            color: color,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              RutaCarpeta.nombre(carpeta),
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
                                  padding: const EdgeInsetsDirectional.only(
                                    end: 8,
                                  ),
                                  child: Text(
                                    '$cantidad',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontFeatures:
                                          TemaAplicacion.cifrasTabulares,
                                      color: TemaAplicacion.tenue(context),
                                    ),
                                  ),
                                ),
                              ),
                              Opacity(
                                alwaysIncludeSemantics: true,
                                opacity: visible ? 1 : 0,
                                child: boton,
                              ),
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
      construir: (boton) => _arrastrar(
        marcada ? marcadas : [nota],
        marcada && marcadas.length > 1
            ? t('{cantidad} notas seleccionadas', {'cantidad': marcadas.length})
            : nota.titulo,
        RevelarAlPasar(
          construir: (context, visible) => Padding(
            padding: EdgeInsets.only(bottom: arbol ? 1 : 2),
            child: Material(
              color: (selected || marcada)
                  ? tema.colorScheme.primary.withValues(alpha: .12)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(arbol ? 7 : 8),
              child: InkWell(
                focusNode: selected ? _focoAbierta : null,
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
                            nota.plantilla
                                ? iconoPlantilla
                                : Icons.description_outlined,
                            size: 16,
                            semanticLabel: nota.plantilla
                                ? t('Plantilla')
                                : null,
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
                                    [
                                      // Fuera del árbol, dónde está la nota.
                                      if (nota.carpeta.isNotEmpty &&
                                          c.carpeta != nota.carpeta)
                                        RutaCarpeta.legible(nota.carpeta),
                                      nota.extracto.isEmpty
                                          ? t('Una página en blanco')
                                          : nota.extracto,
                                    ].join(' · '),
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
                      // Las casillas de una plantilla no son cosas por hacer.
                      if (!nota.plantilla && nota.casillas.total > 0)
                        Padding(
                          padding: EdgeInsets.only(left: 6, top: arbol ? 0 : 2),
                          child: CuentaCasillas(nota.casillas),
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
                        alwaysIncludeSemantics: true,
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
      ),
    );
  }

  String _avisoSinCarpeta(BusquedaGuardada guardada) => t(
    'La carpeta «{carpeta}» ya no existe.',
    {'carpeta': RutaCarpeta.legible(guardada.carpeta)},
  );

  /// Una búsqueda guardada: se abre al pulsarla y avisa si le falta su
  /// carpeta.
  Widget _filaBusqueda(
    BuildContext context,
    BusquedaGuardada guardada, {
    required bool abierta,
  }) {
    final c = widget.controller;
    final aviso = c.sinCarpeta(guardada) ? _avisoSinCarpeta(guardada) : null;
    return MenuContextual(
      key: ValueKey('busqueda-${guardada.id}'),
      descripcion: t('Acciones de {titulo}', {'titulo': guardada.nombre}),
      acciones: widget.accionesBusqueda(guardada),
      construir: (boton) => RevelarAlPasar(
        construir: (context, visible) => Semantics(
          button: true,
          selected: abierta,
          child: _navegacion(
            context,
            abierta ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded,
            guardada.nombre,
            abierta,
            () => c.abrirBusquedaGuardada(guardada.id),
            compacto: true,
            adicional: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (aviso != null)
                  Tooltip(
                    message: aviso,
                    child: Icon(
                      Icons.warning_amber_rounded,
                      size: 16,
                      semanticLabel: aviso,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                // Oculto a la vista, no al lector de pantalla ni al teclado.
                Opacity(
                  alwaysIncludeSemantics: true,
                  opacity: visible || abierta ? 1 : 0,
                  child: boton,
                ),
              ],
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
    double alto = 34,
  }) => SizedBox(
    height: alto,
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
    bool compacto = false,
    double sangria = 0,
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
            padding: EdgeInsets.fromLTRB(
              10 + sangria,
              compacto ? 0 : 7,
              10,
              compacto ? 0 : 7,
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Para cada fila del árbol, qué columnas de guía siguen por debajo de ella:
/// la del nivel l sigue si, más abajo, hay otra entrada de nivel l + 1 antes
/// de salir de esa carpeta. Se calcula de abajo arriba en una sola pasada.
@visibleForTesting
List<List<bool>> guiasArbol(List<int> niveles) {
  final hay = <bool>[];
  final resultado = List<List<bool>>.filled(niveles.length, const []);
  for (var i = niveles.length - 1; i >= 0; i--) {
    final nivel = niveles[i];
    resultado[i] = [
      for (var l = 0; l < nivel; l++) l + 1 < hay.length && hay[l + 1],
    ];
    while (hay.length <= nivel) {
      hay.add(false);
    }
    hay[nivel] = true;
    for (var m = nivel + 1; m < hay.length; m++) {
      hay[m] = false;
    }
  }
  return resultado;
}

/// Guías del árbol en la sangría de una fila: una línea vertical por cada
/// carpeta abierta por encima y, en la de su carpeta, el codo hacia la fila.
class _GuiasArbol extends CustomPainter {
  _GuiasArbol({
    required this.nivel,
    required this.siguen,
    required this.hasta,
    required this.colores,
  });

  final int nivel;
  final List<bool> siguen;

  /// Dónde acaba el codo, contado desde la columna de la carpeta.
  final double hasta;
  final List<Color> colores;

  /// Igual que la sangría: a partir de cierta profundidad no cabe más.
  static const _maximo = 6;

  static double _columna(int l) => 14.0 + 16 * l;

  @override
  void paint(Canvas canvas, Size size) {
    final alto = size.height - 1;
    final centro = alto / 2;
    final pincel = Paint()
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    for (var l = 0; l < nivel && l < _maximo; l++) {
      pincel.color = colores[l];
      final x = _columna(l) + .5;
      final propia = l == nivel - 1;
      if (!propia) {
        if (siguen[l]) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), pincel);
        }
        continue;
      }
      if (siguen[l]) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), pincel);
        canvas.drawLine(
          Offset(x, centro),
          Offset(x + hasta - 14, centro),
          pincel,
        );
      } else {
        // Última de su carpeta: el codo se redondea.
        const radio = 4.0;
        canvas.drawPath(
          Path()
            ..moveTo(x, 0)
            ..lineTo(x, centro - radio)
            ..quadraticBezierTo(x, centro, x + radio, centro)
            ..lineTo(x + hasta - 14, centro),
          pincel,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_GuiasArbol anterior) =>
      anterior.nivel != nivel ||
      anterior.hasta != hasta ||
      !listEquals(anterior.siguen, siguen) ||
      !listEquals(anterior.colores, colores);
}
