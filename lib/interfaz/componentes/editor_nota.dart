import '../../idiomas/gestor_idiomas.dart';
// Compatibilidad con el renderizador Markdown hasta su migración a material_ui.
// ignore_for_file: deprecated_member_use

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../edicion/controlador_texto_nota.dart';
import '../edicion/operaciones_markdown.dart';
import '../edicion/historial_edicion.dart';
import '../edicion/resaltado_markdown.dart';

import 'package:url_launcher/url_launcher.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/casillas.dart';
import '../../dominio/nota.dart';
import 'lectura_markdown.dart';
import 'menu_contextual.dart';
import 'numeros_linea.dart';
import 'selector_emoticonos.dart';
import 'selector_espacio.dart';
import 'dialogo_adjuntos.dart';
import 'visor_adjunto.dart';
import 'elementos_comunes.dart';
import '../tema_aplicacion.dart';

class EditorNota extends StatefulWidget {
  const EditorNota({
    super.key,
    this.sinDistracciones = false,
    required this.nota,
    required this.controller,
    required this.alRenombrar,
    required this.acciones,
  });
  final bool sinDistracciones;
  final Nota nota;
  final ControladorBoveda controller;
  final VoidCallback alRenombrar;
  final List<Widget> acciones;

  @override
  State<EditorNota> createState() => EstadoEditorNota();
}

class EstadoEditorNota extends State<EditorNota> {
  late ControladorTextoNota _texto;
  late HistorialEdicion _historial;
  bool _restaurandoHistorial = false;
  final _campoEdicion = GlobalKey();
  final _campoTexto = GlobalKey();
  final _consulta = TextEditingController();
  final _reemplazo = TextEditingController();
  final _focoBusqueda = FocusNode();
  bool _buscarVisible = false;
  bool _mostrarReemplazo = false;
  bool _distinguirMayusculas = false;
  int _coincidencia = 0;
  late String _ultimoContenido;
  final _foco = FocusNode();
  final _desplazamientoEditor = ScrollController();

  @override
  void initState() {
    super.initState();
    _prepararTexto();
  }

  void _prepararTexto() {
    _ultimoContenido = widget.nota.contenido;
    _texto = ControladorTextoNota(text: _ultimoContenido);
    _texto.buscar(
      _buscarVisible ? _consulta.text : '',
      distinguirMayusculas: _distinguirMayusculas,
    );
    _texto.selection = const TextSelection.collapsed(offset: 0);
    _historial = HistorialEdicion(_texto.value);
    _texto.addListener(_alEditarTexto);
  }

  void _alEditarTexto() {
    if (!_restaurandoHistorial) _historial.registrar(_texto.value);
    if (_texto.text == _ultimoContenido) return;
    _ultimoContenido = _texto.text;
    if (!widget.nota.eliminada) {
      widget.controller.actualizarContenido(widget.nota.id, _texto.text);
    }
    if (_buscarVisible && mounted) setState(() => _coincidencia = 0);
  }

  @override
  void didUpdateWidget(covariant EditorNota oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.nota.id != widget.nota.id) {
      final anterior = _texto;
      final historialAnterior = _historial;
      anterior.removeListener(_alEditarTexto);
      _prepararTexto();
      _coincidencia = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        anterior.dispose();
        historialAnterior.dispose();
        if (mounted && _desplazamientoEditor.hasClients) {
          _desplazamientoEditor.jumpTo(0);
        }
      });
    } else if (_texto.text != widget.nota.contenido) {
      // Los cambios externos reinician la base del historial de esta nota.
      _historial.separarGrupo();
      _ultimoContenido = widget.nota.contenido;
      final offset = _texto.selection.baseOffset.clamp(
        0,
        _ultimoContenido.length,
      );
      _restaurandoHistorial = true;
      _texto.value = TextEditingValue(
        text: _ultimoContenido,
        selection: TextSelection.collapsed(offset: offset),
      );
      _restaurandoHistorial = false;
      final historialAnterior = _historial;
      _historial = HistorialEdicion(_texto.value);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => historialAnterior.dispose(),
      );
      _coincidencia = 0;
    }
  }

  @override
  void dispose() {
    _texto.removeListener(_alEditarTexto);
    _texto.dispose();
    _historial.dispose();
    _consulta.dispose();
    _reemplazo.dispose();
    _focoBusqueda.dispose();
    _foco.dispose();
    _desplazamientoEditor.dispose();
    super.dispose();
  }

  void enfocarContenido() {
    if (_buscarVisible) {
      _focoBusqueda.requestFocus();
    } else if (widget.controller.modoEditor != ModoEditor.leer &&
        !widget.nota.eliminada) {
      _foco.requestFocus();
    }
  }

  Future<void> abrirAdjuntos() async {
    final id = widget.nota.id;
    await showDialog<void>(
      context: context,
      builder: (_) => DialogoAdjuntos(
        controlador: widget.controller,
        notaId: id,
        alInsertar: (adjuntos) {
          if (!mounted || widget.nota.id != id || widget.nota.eliminada) return;
          widget.controller.registrarAdjuntos(adjuntos);
          final seleccion = _texto.selection;
          final inicio = seleccion.isValid
              ? seleccion.start
              : _texto.text.length;
          final fin = seleccion.isValid ? seleccion.end : inicio;
          final enlaces =
              '\n\n${adjuntos.map((a) => a.markdown).join('\n\n')}\n\n';
          _aplicar(
            TextEditingValue(
              text: _texto.text.replaceRange(inicio, fin, enlaces),
              selection: TextSelection.collapsed(
                offset: inicio + enlaces.length,
              ),
            ),
            enfocar: false,
          );
        },
        alQuitar: (adjunto) {
          if (!mounted || widget.nota.id != id || widget.nota.eliminada) return;
          final patron = RegExp(
            r'!?\[(?:\\.|[^\]\\])*\]\(' + RegExp.escape(adjunto.enlace) + r'\)',
          );
          final texto = _texto.text
              .replaceAll(patron, '')
              .replaceAll(adjunto.enlace, adjunto.nombre);
          _aplicar(
            TextEditingValue(
              text: texto,
              selection: TextSelection.collapsed(
                offset: _texto.selection.baseOffset.clamp(0, texto.length),
              ),
            ),
            enfocar: false,
          );
        },
      ),
    );
  }

  void format(String apertura, String cierre, String relleno) {
    _aplicar(
      OperacionesMarkdown.rodear(_texto.value, apertura, cierre, t(relleno)),
    );
  }

  void _formatearLineas(FormatoLinea formato, String relleno) {
    _aplicar(
      OperacionesMarkdown.formatearLineas(_texto.value, formato, t(relleno)),
    );
  }

  /// Formatos que ofrece el menú del texto, en dos grupos: los que rodean la
  /// selección y los que actúan sobre líneas enteras.
  List<List<(IconData, String, VoidCallback)>> get _formatos => [
    [
      (Icons.format_bold, 'Negrita', () => format('**', '**', 'texto')),
      (Icons.format_italic, 'Cursiva', () => format('*', '*', 'texto')),
      (Icons.strikethrough_s, 'Tachado', () => format('~~', '~~', 'texto')),
      (Icons.code, 'Código', () => format('`', '`', 'código')),
      (
        Icons.link,
        'Enlazar una nota',
        () => format('[[', ']]', 'Título de la nota'),
      ),
    ],
    [
      (
        Icons.title,
        'Encabezado',
        () => _formatearLineas(FormatoLinea.encabezado, 'Encabezado'),
      ),
      (
        Icons.format_list_bulleted,
        'Lista',
        () => _formatearLineas(FormatoLinea.lista, 'Elemento'),
      ),
      (
        Icons.format_list_numbered,
        'Lista numerada',
        () => _formatearLineas(FormatoLinea.listaNumerada, 'Elemento'),
      ),
      (
        Icons.check_box_outlined,
        'Tarea',
        () => _formatearLineas(FormatoLinea.tarea, 'Tarea'),
      ),
      (
        Icons.format_quote,
        'Cita',
        () => _formatearLineas(FormatoLinea.cita, 'Una idea para recordar'),
      ),
    ],
  ];

  Widget _menuTexto(BuildContext context, EditableTextState campo) {
    final basicas = campo.contextMenuButtonItems;
    if (widget.nota.eliminada) {
      return AdaptiveTextSelectionToolbar.buttonItems(
        anchors: campo.contextMenuAnchors,
        buttonItems: basicas,
      );
    }
    void elegir(VoidCallback accion) {
      campo.hideToolbar();
      accion();
    }

    // La misma plataforma con la que Flutter elige la barra.
    final plataforma = Theme.of(context).platform;
    if (plataforma == TargetPlatform.android ||
        plataforma == TargetPlatform.iOS) {
      // La barra táctil ya reparte en páginas lo que no cabe.
      return AdaptiveTextSelectionToolbar.buttonItems(
        anchors: campo.contextMenuAnchors,
        buttonItems: [
          ...basicas,
          for (final (_, etiqueta, accion) in _formatos.expand((g) => g))
            ContextMenuButtonItem(
              label: t(etiqueta),
              onPressed: () => elegir(accion),
            ),
        ],
      );
    }
    return AdaptiveTextSelectionToolbar(
      anchors: campo.contextMenuAnchors,
      children: [
        Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final grupo in _formatos)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final (icono, etiqueta, accion) in grupo)
                      IconButton(
                        key: ValueKey('menu-$etiqueta'),
                        tooltip: t(etiqueta),
                        icon: Icon(icono, size: 18),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 38,
                          height: 36,
                        ),
                        onPressed: () => elegir(accion),
                      ),
                  ],
                ),
              const Divider(height: 9),
            ],
          ),
        ),
        ...AdaptiveTextSelectionToolbar.getAdaptiveButtons(context, basicas),
      ],
    );
  }

  void _aplicar(TextEditingValue valor, {bool enfocar = true}) {
    if (widget.nota.eliminada) return;
    if (widget.controller.modoEditor == ModoEditor.leer) {
      widget.controller.cambiarModoEditor(ModoEditor.editar);
    }
    _historial.separarGrupo();
    _texto.value = valor;
    _historial.separarGrupo();
    if (enfocar) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _foco.requestFocus();
      });
    }
  }

  Future<void> _insertarEmoticono() async {
    final id = widget.nota.id;
    final emoticono = await elegirEmoticono(context);
    if (emoticono == null || !mounted || widget.nota.id != id) return;
    _aplicar(conEmoticono(_texto.value, emoticono));
  }

  void _restaurarEdicion({bool rehacer = false}) {
    if (widget.nota.eliminada) return;
    final valor = rehacer ? _historial.rehacer() : _historial.deshacer();
    if (valor == null) return;
    _restaurandoHistorial = true;
    _texto.value = valor;
    _restaurandoHistorial = false;
  }

  void abrirBusqueda({bool reemplazar = false}) {
    if (!_buscarVisible &&
        _texto.selection.isValid &&
        !_texto.selection.isCollapsed) {
      final seleccion = _texto.selection.textInside(_texto.text);
      if (!seleccion.contains('\n') && seleccion.length <= 200) {
        _consulta.text = seleccion;
      }
    }
    _texto.buscar(_consulta.text, distinguirMayusculas: _distinguirMayusculas);
    if (!widget.nota.eliminada) {
      widget.controller.cambiarModoEditor(ModoEditor.editar);
    }
    setState(() {
      _buscarVisible = true;
      _mostrarReemplazo =
          !widget.nota.eliminada && (reemplazar || _mostrarReemplazo);
      _coincidencia = 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focoBusqueda.requestFocus();
        _seleccionarCoincidencia(0);
      }
    });
  }

  void _cerrarBusqueda() {
    _texto.buscar('', distinguirMayusculas: _distinguirMayusculas);
    setState(() {
      _buscarVisible = false;
      _mostrarReemplazo = false;
    });
    _foco.requestFocus();
  }

  void _actualizarBusqueda() {
    _texto.buscar(_consulta.text, distinguirMayusculas: _distinguirMayusculas);
    setState(() => _coincidencia = 0);
    _seleccionarCoincidencia(0);
  }

  void siguienteCoincidencia({bool anterior = false}) {
    if (!_buscarVisible) {
      abrirBusqueda();
      return;
    }
    _seleccionarCoincidencia(_coincidencia + (anterior ? -1 : 1));
  }

  void _seleccionarCoincidencia(int indice) {
    final coincidencias = _texto.coincidencias;
    if (coincidencias.isEmpty) return;
    setState(() => _coincidencia = indice % coincidencias.length);
    final rango = coincidencias[_coincidencia];
    _texto.selection = TextSelection(
      baseOffset: rango.start,
      extentOffset: rango.end,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // EditableText expone el desplazamiento exacto al cursor, también con líneas largas.
      void visitar(Element elemento) {
        if (elemento is StatefulElement &&
            elemento.state is EditableTextState) {
          (elemento.state as EditableTextState).bringIntoView(
            TextPosition(offset: rango.start.clamp(0, _texto.text.length)),
          );
        } else {
          elemento.visitChildElements(visitar);
        }
      }

      _campoEdicion.currentContext?.visitChildElements(visitar);
    });
  }

  void _reemplazarCoincidencias({bool todas = false}) {
    if (widget.nota.eliminada || _texto.coincidencias.isEmpty) return;
    final coincidencias = _texto.coincidencias;
    final actual =
        coincidencias[_coincidencia.clamp(0, coincidencias.length - 1)];
    var contenido = _texto.text;
    if (todas) {
      // Recorrer desde el final conserva las posiciones y trata el reemplazo literalmente.
      for (final rango in coincidencias.reversed) {
        contenido = contenido.replaceRange(
          rango.start,
          rango.end,
          _reemplazo.text,
        );
      }
    } else {
      contenido = contenido.replaceRange(
        actual.start,
        actual.end,
        _reemplazo.text,
      );
    }
    final fin =
        (todas ? coincidencias.first.start : actual.start) +
        _reemplazo.text.length;
    _aplicar(
      TextEditingValue(
        text: contenido,
        selection: TextSelection.collapsed(offset: fin),
      ),
      enfocar: false,
    );
    final siguientes = _texto.coincidencias;
    final indice = siguientes.indexWhere((rango) => rango.start >= fin);
    _seleccionarCoincidencia(indice < 0 ? 0 : indice);
  }

  Widget _barraBusqueda() {
    final coincidencias = _texto.coincidencias;
    final hayCoincidencias = coincidencias.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('buscar-en-nota'),
                  controller: _consulta,
                  focusNode: _focoBusqueda,
                  decoration: InputDecoration(
                    hintText: t('Buscar en esta nota'),
                  ),
                  onChanged: (_) => _actualizarBusqueda(),
                  onSubmitted: (_) => siguienteCoincidencia(),
                ),
              ),
              IconButton(
                tooltip: t('Distinguir mayúsculas'),
                isSelected: _distinguirMayusculas,
                icon: const Icon(Icons.text_fields, size: 18),
                onPressed: () {
                  _distinguirMayusculas = !_distinguirMayusculas;
                  _actualizarBusqueda();
                },
              ),
              IconButton(
                tooltip: t('Cerrar búsqueda'),
                icon: const Icon(Icons.close, size: 18),
                onPressed: _cerrarBusqueda,
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  t('{actual} de {total}', {
                    'actual': hayCoincidencias
                        ? _coincidencia.clamp(0, coincidencias.length - 1) + 1
                        : 0,
                    'total': coincidencias.length,
                  }),
                  style: TextStyle(
                    fontSize: 12,
                    fontFeatures: TemaAplicacion.cifrasTabulares,
                    color: TemaAplicacion.tenue(context),
                  ),
                ),
              ),
              IconButton(
                tooltip: t('Coincidencia anterior'),
                icon: const Icon(Icons.keyboard_arrow_up),
                onPressed: hayCoincidencias
                    ? () => siguienteCoincidencia(anterior: true)
                    : null,
              ),
              IconButton(
                tooltip: t('Coincidencia siguiente'),
                icon: const Icon(Icons.keyboard_arrow_down),
                onPressed: hayCoincidencias ? siguienteCoincidencia : null,
              ),
              if (!widget.nota.eliminada)
                TextButton(
                  onPressed: () =>
                      setState(() => _mostrarReemplazo = !_mostrarReemplazo),
                  child: Text(t('Reemplazar')),
                ),
            ],
          ),
          if (_mostrarReemplazo && !widget.nota.eliminada)
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('reemplazar-en-nota'),
                    controller: _reemplazo,
                    decoration: InputDecoration(hintText: t('Reemplazar por')),
                    onSubmitted: (_) => _reemplazarCoincidencias(),
                  ),
                ),
                IconButton(
                  tooltip: t('Reemplazar coincidencia'),
                  icon: const Icon(Icons.find_replace, size: 18),
                  onPressed: hayCoincidencias ? _reemplazarCoincidencias : null,
                ),
                IconButton(
                  tooltip: t('Reemplazar todas'),
                  icon: const Icon(Icons.done_all, size: 18),
                  onPressed: hayCoincidencias
                      ? () => _reemplazarCoincidencias(todas: true)
                      : null,
                ),
              ],
            ),
        ],
      ),
    );
  }

  void irAEncabezado(int offset) {
    widget.controller.cambiarModoEditor(ModoEditor.editar);
    final posicion = offset.clamp(0, _texto.text.length);
    _texto.selection = TextSelection.collapsed(offset: posicion);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _foco.requestFocus();
      var desplazado = false;
      void visitar(Element elemento) {
        if (desplazado) return;
        if (elemento is StatefulElement &&
            elemento.state is EditableTextState) {
          (elemento.state as EditableTextState).bringIntoView(
            TextPosition(offset: posicion.clamp(0, _texto.text.length)),
          );
          desplazado = true;
        } else {
          elemento.visitChildElements(visitar);
        }
      }

      _campoEdicion.currentContext?.visitChildElements(visitar);
      if (!desplazado && _desplazamientoEditor.hasClients) {
        final fraction =
            posicion / (_texto.text.isEmpty ? 1 : _texto.text.length);
        _desplazamientoEditor.animateTo(
          _desplazamientoEditor.position.maxScrollExtent * fraction,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final nota = widget.nota;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: widget.sinDistracciones ? 860 : double.infinity,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compacto = constraints.maxWidth < 580;
            final mode = nota.eliminada
                ? (_buscarVisible ? ModoEditor.editar : ModoEditor.leer)
                : c.modoEditor == ModoEditor.dividir &&
                      (widget.sinDistracciones || constraints.maxWidth < 700)
                ? ModoEditor.editar
                : c.modoEditor;
            final contenido = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!widget.sinDistracciones)
                  Padding(
                    key: const Key('herramientas-nota'),
                    padding: EdgeInsets.symmetric(
                      horizontal: compacto ? 14 : 22,
                      vertical: 9,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Icon(
                                Icons.folder_open_outlined,
                                size: 15,
                                color: TemaAplicacion.tenue(context),
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  nota.carpeta.isEmpty
                                      ? nombreEspacio(
                                          c.espacios.firstWhere(
                                            (e) => e.id == nota.espacio,
                                            orElse: () => c.espacios.first,
                                          ),
                                        )
                                      : nota.carpeta,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: TemaAplicacion.tenue(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!nota.eliminada) ...[
                          _botonModo(
                            context,
                            Icons.edit_outlined,
                            'Editar',
                            ModoEditor.editar,
                            mode,
                            compacto,
                          ),
                          if (constraints.maxWidth >= 700)
                            _botonModo(
                              context,
                              Icons.vertical_split_outlined,
                              'Dividir',
                              ModoEditor.dividir,
                              mode,
                              compacto,
                            ),
                          _botonModo(
                            context,
                            Icons.chrome_reader_mode_outlined,
                            'Leer',
                            ModoEditor.leer,
                            mode,
                            compacto,
                          ),
                        ],
                        IconButton(
                          tooltip: t('Buscar en esta nota (Ctrl/Cmd+F)'),
                          icon: const Icon(Icons.search, size: 18),
                          onPressed: abrirBusqueda,
                        ),
                        IconButton(
                          tooltip: t('Adjuntos'),
                          onPressed: abrirAdjuntos,
                          icon: Badge(
                            isLabelVisible: nota.idsAdjuntos.isNotEmpty,
                            label: Text('${nota.idsAdjuntos.length}'),
                            child: const Icon(Icons.attach_file, size: 18),
                          ),
                        ),
                        SizedBox(width: 5),
                        MenuContextual(
                          descripcion: t('Opciones de la nota'),
                          acciones: widget.acciones,
                        ),
                      ],
                    ),
                  ),
                if (!widget.sinDistracciones) Divider(),
                if (nota.eliminada)
                  MaterialBanner(
                    content: Text(t('Esta nota está en la papelera.')),
                    actions: [
                      TextButton(
                        onPressed: () => c.restaurarNota(nota.id),
                        child: Text(t('Restaurar')),
                      ),
                    ],
                  ),
                if (_buscarVisible) _barraBusqueda(),
                if (!widget.sinDistracciones &&
                    mode != ModoEditor.leer &&
                    !nota.eliminada)
                  SizedBox(
                    height: 43,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.symmetric(horizontal: 18),
                      child: Row(
                        children: [
                          ValueListenableBuilder<UndoHistoryValue>(
                            valueListenable: _historial,
                            builder: (context, valor, _) => Row(
                              children: [
                                IconButton(
                                  tooltip: t('Deshacer'),
                                  icon: const Icon(Icons.undo, size: 18),
                                  onPressed: valor.canUndo
                                      ? _restaurarEdicion
                                      : null,
                                ),
                                IconButton(
                                  tooltip: t('Rehacer'),
                                  icon: const Icon(Icons.redo, size: 18),
                                  onPressed: valor.canRedo
                                      ? () => _restaurarEdicion(rehacer: true)
                                      : null,
                                ),
                              ],
                            ),
                          ),
                          _botonFormato(
                            Icons.format_bold,
                            'Negrita (Ctrl/Cmd+B)',
                            '**',
                            '**',
                            'texto',
                          ),
                          _botonFormato(
                            Icons.format_italic,
                            'Cursiva (Ctrl/Cmd+I)',
                            '*',
                            '*',
                            'texto',
                          ),
                          _botonFormato(
                            Icons.strikethrough_s,
                            'Tachado',
                            '~~',
                            '~~',
                            'texto',
                          ),
                          _botonLineas(
                            Icons.title,
                            'Encabezado',
                            FormatoLinea.encabezado,
                            'Encabezado',
                          ),
                          SizedBox(
                            height: 18,
                            child: VerticalDivider(width: 20),
                          ),
                          _botonLineas(
                            Icons.format_list_bulleted,
                            'Lista',
                            FormatoLinea.lista,
                            'Elemento',
                          ),
                          _botonLineas(
                            Icons.format_list_numbered,
                            'Lista numerada',
                            FormatoLinea.listaNumerada,
                            'Elemento',
                          ),
                          _botonLineas(
                            Icons.check_box_outlined,
                            'Tarea',
                            FormatoLinea.tarea,
                            'Tarea',
                          ),
                          _botonLineas(
                            Icons.format_quote,
                            'Cita',
                            FormatoLinea.cita,
                            'Una idea para recordar',
                          ),
                          _botonFormato(
                            Icons.code,
                            'Código',
                            '`',
                            '`',
                            'código',
                          ),
                          _botonFormato(
                            Icons.link,
                            'Enlazar una nota',
                            '[[',
                            ']]',
                            'Título de la nota',
                          ),
                          IconButton(
                            tooltip: t('Insertar emoticono'),
                            icon: const Icon(
                              Icons.emoji_emotions_outlined,
                              size: 18,
                            ),
                            onPressed: _insertarEmoticono,
                            visualDensity: VisualDensity.compact,
                          ),
                          IconButton(
                            key: const Key('alternar-numeros'),
                            tooltip: t('Números de línea'),
                            isSelected: c.numerosLinea,
                            icon: Icon(
                              Icons.tag,
                              size: 18,
                              color: c.numerosLinea
                                  ? Theme.of(context).colorScheme.primary
                                  : null,
                            ),
                            onPressed: () =>
                                c.configurar('numeros_linea', !c.numerosLinea),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: mode == ModoEditor.dividir
                      ? Row(
                          // Las dos mitades empiezan a la misma altura.
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: _panelEdicion(context, true)),
                            VerticalDivider(width: 1),
                            Expanded(
                              child: _vistaPrevia(
                                context,
                                true,
                                dividida: true,
                              ),
                            ),
                          ],
                        )
                      : mode == ModoEditor.leer
                      ? _vistaPrevia(context, compacto)
                      : _panelEdicion(context, compacto),
                ),
                if (!widget.sinDistracciones) Divider(),
                if (!widget.sinDistracciones)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 22, vertical: 8),
                    child: Row(
                      children: [
                        Text(t('Markdown'), style: _estiloPie(context)),
                        Spacer(),
                        Text(
                          t('{cantidad} palabras', {
                            'cantidad': nota.numeroPalabras,
                          }),
                          style: _estiloPie(context),
                        ),
                        if (!compacto) ...[
                          SizedBox(width: 18),
                          Text(
                            t('{cantidad} caracteres', {
                              'cantidad': nota.contenido.characters.length,
                            }),
                            style: _estiloPie(context),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            );
            final minimo = _buscarVisible
                ? 520.0
                : widget.sinDistracciones
                ? 180.0
                : 320.0;
            return CallbackShortcuts(
              bindings: {
                if (_buscarVisible)
                  const SingleActivator(LogicalKeyboardKey.escape):
                      _cerrarBusqueda,
              },
              child: constraints.maxHeight >= minimo
                  ? contenido
                  : SingleChildScrollView(
                      child: SizedBox(height: minimo, child: contenido),
                    ),
            );
          },
        ),
      ),
    );
  }

  Widget _botonModo(
    BuildContext context,
    IconData icon,
    String label,
    ModoEditor value,
    ModoEditor selected,
    bool compacto,
  ) {
    final color = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: EdgeInsets.only(left: 3),
      child: Tooltip(
        message: t(label),
        child: Material(
          color: value == selected
              ? color.withValues(alpha: .13)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
          child: InkWell(
            borderRadius: BorderRadius.circular(7),
            onTap: () => widget.controller.cambiarModoEditor(value),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  Icon(icon, size: 16, color: value == selected ? color : null),
                  if (!compacto) ...[
                    SizedBox(width: 6),
                    Text(
                      t(label),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: value == selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: value == selected
                            ? color
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _botonFormato(
    IconData icon,
    String tooltip,
    String before,
    String after,
    String placeholder,
  ) => IconButton(
    tooltip: t(tooltip),
    icon: Icon(icon, size: 18),
    onPressed: () => format(before, after, placeholder),
    visualDensity: VisualDensity.compact,
  );

  Widget _botonLineas(
    IconData icono,
    String etiqueta,
    FormatoLinea formato,
    String relleno,
  ) => IconButton(
    tooltip: t(etiqueta),
    icon: Icon(icono, size: 18),
    onPressed: () => _formatearLineas(formato, relleno),
    visualDensity: VisualDensity.compact,
  );

  Widget _titulo(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: InkWell(
          onTap: widget.nota.eliminada ? null : widget.alRenombrar,
          child: Text(
            widget.nota.titulo,
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w700,
              letterSpacing: -.7,
              height: 1.25,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      ),
      if (!widget.sinDistracciones && !widget.nota.eliminada)
        IconButton(
          tooltip: t(
            widget.nota.favorita ? 'Quitar de favoritas' : 'Añadir a favoritas',
          ),
          onPressed: () => widget.controller.alternarFavorita(widget.nota.id),
          icon: Icon(
            widget.nota.favorita
                ? Icons.star_rounded
                : Icons.star_outline_rounded,
            color: widget.nota.favorita
                ? Theme.of(context).colorScheme.primary
                : null,
            size: 21,
          ),
        ),
    ],
  );

  TextStyle _estiloPie(BuildContext context) => TextStyle(
    fontSize: 11.5,
    fontFeatures: TemaAplicacion.cifrasTabulares,
    color: TemaAplicacion.tenue(context),
  );

  /// Ancho máximo del texto: la línea no crece con la ventana.
  static const _medida = 720.0;

  static const _estiloEdicion = TextStyle(
    fontFamily: 'JetBrainsMono',
    fontSize: 13.5,
    height: 1.75,
    letterSpacing: 0,
  );

  /// El campo conserva su estado al mostrar u ocultar los números.
  Widget _conNumeros(Widget campo) => Stack(
    children: [
      Padding(
        padding: EdgeInsetsDirectional.only(
          start: widget.controller.numerosLinea
              ? NumerosLinea.ancho(context, _texto.text, _estiloNumeros)
              : 0,
        ),
        child: KeyedSubtree(key: _campoTexto, child: campo),
      ),
      if (widget.controller.numerosLinea)
        PositionedDirectional(
          start: 0,
          top: 0,
          bottom: 0,
          child: NumerosLinea(
            key: const Key('numeros-linea'),
            texto: _texto,
            campo: _campoTexto,
            desplazamiento: _desplazamientoEditor,
            estilo: _estiloNumeros,
            color: TemaAplicacion.tenue(context).withValues(alpha: .75),
            colorActual: Theme.of(context).colorScheme.primary,
          ),
        ),
    ],
  );

  static const _estiloNumeros = TextStyle(
    fontFamily: 'JetBrainsMono',
    fontSize: 11.5,
    letterSpacing: 0,
  );

  /// El título se desplaza con el texto, como en la lectura.
  Widget _panelEdicion(BuildContext context, bool estrecho) {
    _texto.esquema = EsquemaEditor.valido(
      widget.controller.preferencias['colores_editor'],
    );
    return _edicion(context, estrecho);
  }

  Widget _edicion(BuildContext context, bool estrecho) => LayoutBuilder(
    key: _campoEdicion,
    builder: (context, limites) => SingleChildScrollView(
      controller: _desplazamientoEditor,
      padding: EdgeInsets.fromLTRB(
        estrecho ? 24 : 48,
        28,
        estrecho ? 24 : 48,
        40,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _medida),
          child: Column(
            children: [
              _titulo(context),
              const SizedBox(height: 20),
              KeyedSubtree(
                key: ValueKey('edicion-${widget.nota.id}'),
                child: CallbackShortcuts(
                  // En web algunos atajos se delegan al navegador. El historial de
                  // la nota debe recibirlos también después de un reemplazo.
                  bindings: {
                    const SingleActivator(
                      LogicalKeyboardKey.keyZ,
                      control: true,
                    ): _restaurarEdicion,
                    const SingleActivator(LogicalKeyboardKey.keyZ, meta: true):
                        _restaurarEdicion,
                    const SingleActivator(
                      LogicalKeyboardKey.keyZ,
                      control: true,
                      shift: true,
                    ): () =>
                        _restaurarEdicion(rehacer: true),
                    const SingleActivator(
                      LogicalKeyboardKey.keyZ,
                      meta: true,
                      shift: true,
                    ): () =>
                        _restaurarEdicion(rehacer: true),
                    const SingleActivator(
                      LogicalKeyboardKey.keyY,
                      control: true,
                    ): () =>
                        _restaurarEdicion(rehacer: true),
                  },
                  child: Actions(
                    actions: {
                      UndoTextIntent: CallbackAction<UndoTextIntent>(
                        onInvoke: (_) {
                          _restaurarEdicion();
                          return null;
                        },
                      ),
                      RedoTextIntent: CallbackAction<RedoTextIntent>(
                        onInvoke: (_) {
                          _restaurarEdicion(rehacer: true);
                          return null;
                        },
                      ),
                    },
                    child: _conNumeros(
                      TextField(
                        key: Key('markdown-editor'),
                        readOnly: widget.nota.eliminada,
                        controller: _texto,
                        focusNode: _foco,
                        contextMenuBuilder: _menuTexto,
                        // Ocupa lo que se ve para poder pulsar en cualquier parte.
                        minLines:
                            ((limites.maxHeight - 130) /
                                    (_estiloEdicion.fontSize! *
                                        _estiloEdicion.height!))
                                .floor()
                                .clamp(1, 200),
                        maxLines: null,
                        textAlignVertical: TextAlignVertical.top,
                        keyboardType: TextInputType.multiline,
                        autocorrect: false,
                        enableSuggestions: false,
                        smartDashesType: SmartDashesType.disabled,
                        smartQuotesType: SmartQuotesType.disabled,
                        style: _estiloEdicion.copyWith(
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                        decoration: InputDecoration(
                          hintText: t(
                            'Empieza a escribir…\n\nUsa # para títulos y [[ para conectar ideas.',
                          ),
                          hintStyle: _estiloEdicion.copyWith(
                            color: TemaAplicacion.tenue(context),
                          ),
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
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
    ),
  );

  Widget _vistaPrevia(
    BuildContext context,
    bool compacto, {
    bool dividida = false,
  }) {
    // Junto al editor, sin la fecha, el texto queda a la altura del suyo.
    final conDatos = !widget.sinDistracciones && !dividida;
    final theme = Theme.of(context);
    final color = theme.colorScheme;
    return SingleChildScrollView(
      key: PageStorageKey('preview-${widget.nota.id}'),
      padding: EdgeInsets.fromLTRB(
        compacto ? 24 : 48,
        28,
        compacto ? 24 : 48,
        60,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _medida),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _titulo(context),
              if (conDatos) SizedBox(height: 8),
              if (conDatos)
                Text(
                  '${_fecha(widget.nota.modificadaEl)}  ·  ${t('{cantidad} palabras', {'cantidad': widget.nota.numeroPalabras})}',
                  style: TextStyle(
                    fontSize: 12,
                    color: TemaAplicacion.tenue(context),
                  ),
                ),
              SizedBox(height: dividida ? 20 : 28),
              if (widget.nota.contenido.trim().isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 50),
                  child: Text(
                    t(
                      'Todo empieza con una idea.\nPulsa Editar para escribir la tuya.',
                    ),
                    style: TextStyle(
                      fontSize: 15,
                      color: TemaAplicacion.tenue(context),
                      height: 1.7,
                    ),
                  ),
                ),
              LayoutBuilder(
                builder: (context, limites) {
                  var casillas = 0;
                  return MarkdownBody(
                    data: widget.nota.contenido,
                    selectable: true,
                    // Un Intro basta para pasar a la línea siguiente.
                    softLineBreak: true,
                    extensionSet: md.ExtensionSet.gitHubFlavored,
                    blockSyntaxes: Casillas.sintaxis,
                    builders: {
                      'pre': CodigoAjustado(
                        TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 13.5,
                          height: 1.6,
                          letterSpacing: 0,
                          color: color.onSurface,
                        ),
                      ),
                    },
                    inlineSyntaxes: [SintaxisEnlaceInterno()],
                    checkboxBuilder: (marcada) =>
                        _casilla(context, marcada, casillas++),
                    imageBuilder: (uri, titulo, alternativa) {
                      if (uri.scheme == 'adjunto') {
                        final adjunto = widget.controller.adjuntoPorId(
                          uri.path,
                        );
                        if (adjunto == null) {
                          return Text(t('Adjunto no disponible.'));
                        }
                        return InkWell(
                          onTap: () => mostrarAdjunto(context, adjunto),
                          child: Image.memory(
                            adjunto.bytes,
                            fit: BoxFit.contain,
                            semanticLabel: alternativa ?? adjunto.nombre,
                            errorBuilder: (_, _, _) => TextButton.icon(
                              onPressed: () => mostrarAdjunto(context, adjunto),
                              icon: const Icon(Icons.image_outlined),
                              label: Text(adjunto.nombre),
                            ),
                          ),
                        );
                      }
                      if (uri.scheme == 'https' || uri.scheme == 'http') {
                        return Image.network(
                          uri.toString(),
                          semanticLabel: alternativa,
                          errorBuilder: (_, _, _) => Text(
                            alternativa ??
                                t('No hay vista previa para este archivo.'),
                          ),
                        );
                      }
                      return Text(
                        alternativa ??
                            t('No hay vista previa para este archivo.'),
                      );
                    },
                    onTapLink: (label, href, title) => _abrirEnlace(href),
                    styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
                      // Tamaño de lectura: mayor que el de la interfaz.
                      p: TextStyle(fontSize: 16, height: 1.7),
                      h1: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.5,
                        height: 1.3,
                        color: color.onSurface,
                      ),
                      h2: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -.3,
                        height: 1.35,
                        color: color.onSurface,
                      ),
                      h3: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                        color: color.onSurface,
                      ),
                      // Más aire sobre un título que bajo él: pertenece a lo que sigue.
                      h1Padding: EdgeInsets.only(top: 12, bottom: 4),
                      h2Padding: EdgeInsets.only(top: 22, bottom: 2),
                      h3Padding: EdgeInsets.only(top: 14),
                      blockSpacing: 16,
                      listBullet: TextStyle(fontSize: 16, color: color.primary),
                      listIndent: 26,
                      // El subrayado distingue el enlace sin depender del color.
                      a: TextStyle(
                        color: color.primary,
                        decoration: TextDecoration.underline,
                        decorationColor: color.primary.withValues(alpha: .45),
                      ),
                      strong: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: color.onSurface,
                      ),
                      code: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 13.5,
                        letterSpacing: 0,
                        color: color.primary,
                        backgroundColor: color.primary.withValues(alpha: .09),
                      ),
                      codeblockDecoration: BoxDecoration(
                        color: TemaAplicacion.sidebar(context),
                        border: Border.all(color: theme.dividerColor),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      codeblockPadding: EdgeInsets.all(16),
                      blockquote: TextStyle(
                        color: color.onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                        fontSize: 16,
                        height: 1.7,
                      ),
                      blockquoteDecoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(color: color.outline, width: 2),
                        ),
                      ),
                      blockquotePadding: EdgeInsets.fromLTRB(18, 2, 0, 2),
                      horizontalRuleDecoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(color: theme.dividerColor),
                        ),
                      ),
                      // Un píxel de margen evita una barra por el redondeo.
                      tableColumnWidth: AnchoColumna(limites.maxWidth - 1),
                      tableScrollbarThumbVisibility: true,
                      tablePadding: const EdgeInsets.only(bottom: 10),
                      tableBorder: TableBorder.all(color: theme.dividerColor),
                      tableCellsPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      tableHead: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: color.onSurface,
                      ),
                      tableBody: TextStyle(fontSize: 14, height: 1.5),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Se marca al pulsarla, sin pasar por el editor.
  Widget _casilla(BuildContext context, bool marcada, int indice) {
    final editable = !widget.nota.eliminada;
    return Semantics(
      checked: marcada,
      enabled: editable,
      child: InkWell(
        key: ValueKey('casilla-$indice'),
        borderRadius: BorderRadius.circular(4),
        onTap: editable ? () => _alternarCasilla(indice) : null,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: 1,
          heightFactor: 1,
          child: Transform.translate(
            offset: const Offset(0, 3),
            child: Icon(
              marcada ? Icons.check_box : Icons.check_box_outline_blank,
              size: 20,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
      ),
    );
  }

  void _alternarCasilla(int indice) {
    if (widget.nota.eliminada) return;
    final contenido = Casillas.alternar(_texto.text, indice);
    if (contenido == null) return;
    // Se puede deshacer desde el editor y no abandona la lectura. El texto
    // conserva su longitud y, con ella, la posición del cursor.
    _historial.separarGrupo();
    _texto.value = _texto.value.copyWith(text: contenido);
    _historial.separarGrupo();
  }

  Future<void> _abrirEnlace(String? href) async {
    if (href == null) return;
    if (href.startsWith('adjunto:')) {
      final adjunto = widget.controller.adjuntoPorId(href.substring(8));
      if (adjunto == null) {
        _mensaje('Adjunto no disponible.');
      } else {
        await mostrarAdjunto(context, adjunto);
      }
      return;
    }
    if (href.startsWith('notekat:')) {
      widget.controller.abrirEnlaceInterno(
        Uri.decodeComponent(href.substring(8)),
      );
      return;
    }
    final uri = Uri.tryParse(href);
    if (uri == null || !{'https', 'http', 'mailto'}.contains(uri.scheme)) {
      _mensaje(
        'Este enlace no se puede abrir. Usa [[Título]] para enlazar una nota.',
      );
      return;
    }
    try {
      if (!await launchUrl(uri)) _mensaje('No se ha podido abrir el enlace.');
    } catch (_) {
      _mensaje('No se ha podido abrir el enlace.');
    }
  }

  void _mensaje(String text) {
    if (mounted) mostrarAviso(context, text);
  }

  String _fecha(DateTime fecha) =>
      MaterialLocalizations.of(context).formatMediumDate(fecha.toLocal());
}
