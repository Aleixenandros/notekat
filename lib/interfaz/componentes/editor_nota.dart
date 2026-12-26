import '../../plugins/paquetes/manifiesto_plugin.dart';
import '../../plugins/paquetes/paquete_plugin.dart';
import '../../idiomas/gestor_idiomas.dart';
// Compatibilidad con el renderizador Markdown hasta su migración a material_ui.
// ignore_for_file: deprecated_member_use

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../edicion/adjuntos_entrantes.dart';
import '../edicion/autocompletado.dart';
import '../edicion/controlador_texto_nota.dart';
import '../edicion/edicion_tablas.dart';
import '../edicion/operaciones_markdown.dart';
import '../edicion/historial_edicion.dart';
import '../edicion/portapapeles_html.dart';
import '../edicion/resaltado_markdown.dart';

import 'package:url_launcher/url_launcher.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/adjunto.dart';
import '../../dominio/aviso_destacado.dart';
import '../../dominio/casillas.dart';
import '../../dominio/color_resaltado.dart';
import '../../dominio/destino_enlace.dart';
import '../../dominio/formatos_markdown.dart';
import '../../dominio/html_a_markdown.dart';
import '../../dominio/nota.dart';
import 'apertura_rapida.dart';
import 'aviso_lectura.dart';
import 'aviso_solo_lectura.dart';
import 'busqueda_en_lectura.dart';
import 'dialogos_insercion.dart';
import 'lectura_markdown.dart';
import 'menu_contextual.dart';
import 'nota_incrustada.dart';
import 'botones_telefono.dart';
import 'numeros_linea.dart';
import 'panel_formato.dart';
import 'ruta_nota.dart';
import 'selector_emoticonos.dart';
import 'dialogo_adjuntos.dart';
import 'visor_adjunto.dart';
import 'zona_soltar_adjuntos.dart';
import 'elementos_comunes.dart';
import '../tema_aplicacion.dart';

typedef _AccionFormato = (IconData icono, String etiqueta, VoidCallback accion);

class EditorNota extends StatefulWidget {
  const EditorNota({
    super.key,
    this.sinDistracciones = false,
    this.conHerramientas = true,
    this.conPie = true,
    this.espacioInferior = 0,
    this.alCambiarPanel,
    required this.nota,
    required this.controller,
    required this.alRenombrar,
    required this.acciones,
    this.compartir,
  });

  /// Por debajo de este ancho el editor es el de un teléfono: la barra de
  /// formato cabe en una línea y, con el teclado en pantalla, baja hasta él.
  static const anchoCompacto = 580.0;

  final bool sinDistracciones;

  /// La fila con la carpeta, los modos y las acciones. En el teléfono va en
  /// la cabecera de la pantalla.
  final bool conHerramientas;

  /// El recuento de palabras y caracteres, al pie.
  final bool conPie;

  /// Lo que tapan por abajo los botones que flotan sobre la nota: el texto
  /// se puede desplazar hasta dejarlos atrás.
  final double espacioInferior;

  /// En el teléfono, el panel de formato ocupa el sitio del teclado o lo
  /// deja: mientras está, se sigue escribiendo.
  final ValueChanged<bool>? alCambiarPanel;

  final Nota nota;
  final ControladorBoveda controller;
  final VoidCallback alRenombrar;
  final List<Widget> acciones;

  /// Botón de compartir de la cabecera, si la nota se puede compartir.
  final Widget? compartir;

  @override
  State<EditorNota> createState() => EstadoEditorNota();
}

typedef _Recuerdo = ({
  TextSelection seleccion,
  double? editor,
  double? lectura,
});

/// Lo que hay en lo alto de una nota, para seguir en ello al cambiar de
/// modo. Entre escribir y dividir es un renglón del texto y cuánto asoma
/// por arriba, aunque se reparta en otro ancho. La lectura no tiene
/// posiciones de texto: con ella se iguala la proporción recorrida, como
/// entre las dos mitades.
typedef _Sitio = ({double recorrido, TextPosition? renglon, double asoma});

class EstadoEditorNota extends State<EditorNota> with WidgetsBindingObserver {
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
  final _desplazamientoLectura = ScrollController();

  /// Una mitad de la vista dividida está siguiendo a la otra: su movimiento
  /// no debe arrastrar de vuelta a la primera.
  bool _acompanando = false;

  /// El modo y la nota que se enseñaron la última vez: si cambia el modo y
  /// no la nota, lo que se veía arriba sigue arriba.
  ModoEditor? _modoVisto;
  String? _notaVista;

  /// Dentro de la lectura, para dar con lo que la desplaza cuando va a solas.
  final _dentroLectura = GlobalKey();

  /// Adónde se llevó la nota en el último cambio de modo y qué había allí:
  /// mientras no se desplace, de ahí se vuelve justo a donde se estaba.
  ({_Sitio sitio, double pixeles})? _sitioPuesto;

  /// Cómo se dejó cada nota: al volver a su pestaña el cursor y las dos
  /// vistas siguen donde estaban. Dura lo que la sesión, aunque el editor se
  /// rehaga al cambiar de módulo.
  static final _recuerdosPorBoveda = Expando<Map<String, _Recuerdo>>();
  Map<String, _Recuerdo> get _recuerdos =>
      _recuerdosPorBoveda[widget.controller] ??= {};

  /// Lo que se puede deshacer en cada nota visitada, mientras su texto no
  /// cambie por otro lado.
  final _historiales = <String, HistorialEdicion>{};

  final _capaSugerencias = OverlayPortalController();
  DisparoSugerencia? _disparo;
  List<String> _sugerencias = const [];
  int _indiceSugerencia = 0;

  /// Dónde empieza lo que se completa, en coordenadas de la ventana.
  Rect? _anclaSugerencias;

  /// Principio del disparo cerrado a mano: no vuelve a abrirse solo.
  int? _disparoDescartado;

  /// La tabla en la que está el cursor: de ella dependen su botón y su menú.
  final _tabla = ValueNotifier<TablaEnTexto?>(null);

  /// En el navegador, lo pegado llega por su propio evento.
  late final void Function() _dejarDeEscucharPegado;

  @override
  void initState() {
    super.initState();
    _prepararTexto();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(_alCambiarBoveda);
    // Al volver de otro módulo, la nota sigue donde se dejó.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _volverAlSitio();
    });
    _foco.addListener(_actualizarSugerencias);
    _dejarDeEscucharPegado = escucharPegado(
      activo: () => _foco.hasFocus && !widget.nota.eliminada,
      alPegarImagenes: (imagenes) => _adjuntarImagenes(imagenes),
      alPegarHtml: _pegarHtml,
    );
    _desplazamientoEditor.addListener(_situarSugerencias);
    _desplazamientoEditor.addListener(
      () => _acompanar(_desplazamientoEditor, _desplazamientoLectura),
    );
    _desplazamientoLectura.addListener(
      () => _acompanar(_desplazamientoLectura, _desplazamientoEditor),
    );
  }

  // --- Panel de formato, en el sitio del teclado del teléfono ---

  /// Lo que medía el teclado al abrir el panel; sin panel, nada.
  double? _altoPanel;
  double _tecladoPrevio = 0;
  Timer? _cierrePanel;

  double get _teclado =>
      MediaQueryData.fromView(View.of(context)).viewInsets.bottom;

  bool get panelAbierto => _altoPanel != null;

  /// El teclado se esconde sin que el texto pierda el foco ni la selección,
  /// y el panel va ocupando lo que deja.
  void _abrirPanel() {
    setState(() {
      _tecladoPrevio = _teclado;
      _altoPanel = math.max(220, _tecladoPrevio);
    });
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    widget.alCambiarPanel?.call(true);
  }

  void cerrarPanel({bool conTeclado = false}) {
    if (_altoPanel == null) return;
    if (conTeclado) {
      // Al salir, el teclado empuja al panel y lo cierra.
      _foco.requestFocus();
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
      _cerrarPanelPronto();
      return;
    }
    _cierrePanel?.cancel();
    _cierrePanel = null;
    if (!mounted) return;
    setState(() => _altoPanel = null);
    widget.alCambiarPanel?.call(false);
  }

  /// Si el teclado que sale es más bajo que el de antes, o no llega a salir,
  /// el panel no se queda a medias.
  void _cerrarPanelPronto() =>
      _cierrePanel ??= Timer(const Duration(milliseconds: 400), cerrarPanel);

  @override
  void didChangeMetrics() {
    if (_altoPanel == null || !mounted) return;
    final ahora = _teclado;
    final sale = ahora > _tecladoPrevio + 1;
    _tecladoPrevio = ahora;
    if (!sale) return setState(() {});
    ahora >= _altoPanel! - 1 ? cerrarPanel() : _cerrarPanelPronto();
    setState(() {});
  }

  /// En la vista dividida, la mitad que se desplaza lleva a la otra a la
  /// misma altura relativa. El texto y su lectura no miden lo mismo, así que
  /// se iguala la proporción recorrida y no los puntos.
  void _acompanar(ScrollController origen, ScrollController destino) {
    // Solo en la vista dividida están las dos mitades en pantalla.
    if (_acompanando ||
        origen.positions.length != 1 ||
        destino.positions.length != 1) {
      return;
    }
    final desde = origen.position;
    final hasta = destino.position;
    if (!desde.hasContentDimensions ||
        !hasta.hasContentDimensions ||
        desde.maxScrollExtent <= 0) {
      return;
    }
    final recorrido = (desde.pixels / desde.maxScrollExtent).clamp(0.0, 1.0);
    final punto = recorrido * hasta.maxScrollExtent;
    if ((punto - hasta.pixels).abs() < .5) return;
    _acompanando = true;
    destino.jumpTo(punto);
    _acompanando = false;
  }

  void _prepararTexto() {
    _ultimoContenido = widget.nota.contenido;
    _texto = ControladorTextoNota(text: _ultimoContenido)
      ..foco = _foco
      ..imagen = _imagenViva
      ..alAlternarCasilla = _alternarCasillaViva;
    _texto.buscar(
      _buscarVisible ? _consulta.text : '',
      distinguirMayusculas: _distinguirMayusculas,
    );
    final recuerdo = _recuerdos[widget.nota.id]?.seleccion;
    final largo = _ultimoContenido.length;
    _texto.selection =
        recuerdo != null && recuerdo.isValid && recuerdo.end <= largo
        ? recuerdo
        : const TextSelection.collapsed(offset: 0);
    final guardado = _historiales.remove(widget.nota.id);
    if (guardado != null && guardado.texto == _ultimoContenido) {
      _historial = guardado..separarGrupo();
    } else {
      guardado?.dispose();
      _historial = HistorialEdicion(_texto.value);
    }
    _texto.addListener(_alEditarTexto);
  }

  void _recordar(String id) {
    double? donde(ScrollController desplazamiento) =>
        desplazamiento.positions.length == 1 ? desplazamiento.offset : null;
    final previo = _recuerdos.remove(id);
    _recuerdos[id] = (
      seleccion: _texto.selection,
      editor: donde(_desplazamientoEditor) ?? previo?.editor,
      lectura: donde(_desplazamientoLectura) ?? previo?.lectura,
    );
    if (_recuerdos.length > 200) _recuerdos.remove(_recuerdos.keys.first);
  }

  void _guardarHistorial(String id, HistorialEdicion historial) {
    _historiales.remove(id)?.dispose();
    _historiales[id] = historial;
    if (_historiales.length > 20) {
      _historiales.remove(_historiales.keys.first)!.dispose();
    }
  }

  /// Devuelve las vistas adonde se dejaron, sin que una arrastre a la otra.
  void _volverAlSitio() {
    final recuerdo = _recuerdos[widget.nota.id];
    _acompanando = true;
    for (final (desplazamiento, punto) in [
      (_desplazamientoEditor, recuerdo?.editor),
      (_desplazamientoLectura, recuerdo?.lectura),
    ]) {
      if (desplazamiento.positions.length != 1) continue;
      final posicion = desplazamiento.position;
      if (!posicion.hasContentDimensions) continue;
      desplazamiento.jumpTo((punto ?? 0).clamp(0.0, posicion.maxScrollExtent));
    }
    _acompanando = false;
  }

  ScrollPosition? get _sitioEdicion =>
      _desplazamientoEditor.positions.length == 1
      ? _desplazamientoEditor.position
      : null;

  /// A solas, la lectura no usa [_desplazamientoLectura]: se busca desde
  /// dentro.
  ScrollPosition? get _sitioLectura => _dentroLectura.currentContext
      ?.findAncestorStateOfType<ScrollableState>()
      ?.position;

  /// Al pasar de [antes] a [ahora] se sigue en el mismo sitio de la nota.
  /// Se llama con lo de [antes] todavía en pantalla.
  void _conservarSitio(ModoEditor antes, ModoEditor ahora) {
    final leyendo = antes == ModoEditor.leer;
    final origen = leyendo ? _sitioLectura : _sitioEdicion;
    if (origen == null || !origen.hasContentDimensions) return;
    final puesto = _sitioPuesto;
    final sitio = puesto != null && (puesto.pixeles - origen.pixels).abs() < .5
        ? puesto.sitio
        : _sitioDe(origen, conRenglon: !leyendo);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final destino = ahora == ModoEditor.leer ? _sitioLectura : _sitioEdicion;
      if (destino == null || !destino.hasContentDimensions) return;
      final renglon = ahora == ModoEditor.leer ? null : sitio.renglon;
      final punto = renglon == null
          ? sitio.recorrido * destino.maxScrollExtent
          : _alturaDeRenglon(renglon) + sitio.asoma;
      _acompanando = true;
      destino.jumpTo(punto.clamp(0.0, destino.maxScrollExtent));
      _acompanando = false;
      _sitioPuesto = (sitio: sitio, pixeles: destino.pixels);
      if (ahora == ModoEditor.dividir) {
        _acompanar(_desplazamientoEditor, _desplazamientoLectura);
      }
    });
  }

  /// Lo que hay en lo alto de [origen]. La proporción recorrida vale para
  /// cualquier vista; [conRenglon], al escribir, se anota además el renglón.
  _Sitio _sitioDe(ScrollPosition origen, {required bool conRenglon}) {
    final recorrido = origen.maxScrollExtent <= 0
        ? 0.0
        : (origen.pixels / origen.maxScrollExtent).clamp(0.0, 1.0);
    final render = conRenglon ? _renderTexto : null;
    final vista = render == null
        ? null
        : RenderAbstractViewport.maybeOf(render);
    if (render == null || vista == null) {
      return (recorrido: recorrido, renglon: null, asoma: 0);
    }
    final oculto = origen.pixels - vista.getOffsetToReveal(render, 0).offset;
    if (oculto <= 0) {
      // Aún se ve dónde empieza el texto: se vuelve al principio de la nota,
      // por mucho que ocupe el título encima.
      return (
        recorrido: recorrido,
        renglon: const TextPosition(offset: 0),
        asoma: double.negativeInfinity,
      );
    }
    final renglon = render.getPositionForPoint(
      render.localToGlobal(Offset(0, oculto)),
    );
    return (
      recorrido: recorrido,
      renglon: renglon,
      asoma: oculto - render.getLocalRectForCaret(renglon).top,
    );
  }

  /// Lo que dibuja el texto que se escribe. Como `_campo?.renderEditable`,
  /// pero sin recorrer los elementos: sirve mientras se construye la pantalla.
  RenderEditable? get _renderTexto {
    RenderEditable? hallado;
    void visitar(RenderObject objeto) {
      if (hallado != null) return;
      if (objeto is RenderEditable) {
        hallado = objeto;
      } else {
        objeto.visitChildren(visitar);
      }
    }

    final raiz = _campoTexto.currentContext?.findRenderObject();
    if (raiz != null) visitar(raiz);
    return hallado;
  }

  /// Desplazamiento que deja el renglón de [posicion] en lo alto del texto.
  double _alturaDeRenglon(TextPosition posicion) {
    final render = _renderTexto;
    final vista = render == null
        ? null
        : RenderAbstractViewport.maybeOf(render);
    if (render == null || vista == null) return 0;
    final dentro = TextPosition(
      offset: math.min(posicion.offset, _texto.text.length),
    );
    return vista
        .getOffsetToReveal(render, 0, rect: render.getLocalRectForCaret(dentro))
        .offset;
  }

  void _alEditarTexto() {
    if (!_restaurandoHistorial) _historial.registrar(_texto.value);
    _actualizarSugerencias();
    _tabla.value = _tablaActual;
    if (_texto.text == _ultimoContenido) return;
    _ultimoContenido = _texto.text;
    if (!widget.nota.eliminada) {
      widget.controller.actualizarContenido(widget.nota.id, _texto.text);
    }
    if (_buscarVisible && mounted) setState(() => _coincidencia = 0);
  }

  TablaEnTexto? get _tablaActual =>
      widget.nota.eliminada ? null : TablaEnTexto.en(_texto.value);

  /// La nota tal como está ahora en la bóveda. Escribir no reconstruye el
  /// editor entero (AUD-25): lo que muestra el texto la lee de aquí.
  Nota get _viva => widget.controller.notaPorId(widget.nota.id) ?? widget.nota;

  /// Un cambio de texto que no viene de este editor (una casilla marcada en
  /// la lectura o desde otro sitio) llega sin reconstruirlo.
  void _alCambiarBoveda() {
    if (!mounted) return;
    final viva = widget.controller.notaPorId(widget.nota.id);
    if (viva != null && viva.contenido != _texto.text) {
      _aplicarExterno(viva.contenido);
      if (_buscarVisible) setState(() {});
    }
  }

  @override
  void didUpdateWidget(covariant EditorNota oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_alCambiarBoveda);
      widget.controller.addListener(_alCambiarBoveda);
    }
    if (oldWidget.nota.id != widget.nota.id) {
      final anterior = _texto;
      _recordar(oldWidget.nota.id);
      anterior.removeListener(_alEditarTexto);
      _guardarHistorial(oldWidget.nota.id, _historial);
      _prepararTexto();
      _coincidencia = 0;
      _disparoDescartado = null;
      _actualizarSugerencias();
      _tabla.value = _tablaActual;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        anterior.dispose();
        if (mounted) _volverAlSitio();
      });
    } else if (_texto.text != widget.nota.contenido) {
      _aplicarExterno(widget.nota.contenido);
    }
  }

  void _aplicarExterno(String contenido) {
    // Los cambios externos reinician la base del historial de esta nota.
    _historial.separarGrupo();
    _ultimoContenido = contenido;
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

  @override
  void dispose() {
    widget.controller.removeListener(_alCambiarBoveda);
    _dejarDeEscucharPegado();
    _recordar(widget.nota.id);
    _texto.removeListener(_alEditarTexto);
    _texto.dispose();
    _historial.dispose();
    for (final historial in _historiales.values) {
      historial.dispose();
    }
    _tabla.dispose();
    _consulta.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _cierrePanel?.cancel();
    _reemplazo.dispose();
    _focoBusqueda.dispose();
    _foco.dispose();
    _desplazamientoEditor.dispose();
    _desplazamientoLectura.dispose();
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

  /// Deja el cursor al final del texto, con el teclado en él, para seguir
  /// escribiendo donde se dejó. En lectura no hace nada.
  void escribirAlFinal() {
    if (widget.controller.modoEditor == ModoEditor.leer ||
        widget.nota.eliminada) {
      return;
    }
    _texto.selection = TextSelection.collapsed(offset: _texto.text.length);
    _foco.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _campo?.bringIntoView(_texto.selection.extent);
    });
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
          _insertarAdjuntos(adjuntos, enfocar: false);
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

  /// Guarda los adjuntos y escribe sus referencias donde está el cursor, o al
  /// final si no lo hay.
  void _insertarAdjuntos(List<Adjunto> adjuntos, {bool enfocar = true}) {
    widget.controller.registrarAdjuntos(adjuntos);
    final seleccion = _texto.selection;
    final inicio = seleccion.isValid ? seleccion.start : _texto.text.length;
    final fin = seleccion.isValid ? seleccion.end : inicio;
    final enlaces = '\n\n${adjuntos.map((a) => a.markdown).join('\n\n')}\n\n';
    _aplicar(
      TextEditingValue(
        text: _texto.text.replaceRange(inicio, fin, enlaces),
        selection: TextSelection.collapsed(offset: inicio + enlaces.length),
      ),
      enfocar: enfocar,
    );
  }

  /// Pegados o soltados: los mismos límites que el selector de adjuntos. Un
  /// lote que no cabe no deja ni archivos ni enlaces a medias.
  void _adjuntarArchivos(
    List<ArchivoEntrante> archivos, {
    bool reutilizarIgual = false,
  }) {
    if (!mounted || widget.nota.eliminada || archivos.isEmpty) return;
    try {
      final lote = LoteAdjuntos(widget.controller.adjuntos);
      for (final archivo in archivos) {
        lote.anadir(
          archivo.nombre,
          archivo.bytes,
          reutilizarIgual: reutilizarIgual,
        );
      }
      _insertarAdjuntos(lote.nuevos);
    } on FormatException catch (error) {
      mostrarAviso(context, error.message);
    }
  }

  Future<void> _adjuntarImagenes(List<Uint8List> imagenes) async {
    final id = widget.nota.id;
    final fecha = DateTime.now();
    final archivos = [
      for (final bytes in imagenes) ?await imagenPegada(bytes, fecha),
    ];
    if (!mounted || widget.nota.id != id) return;
    if (archivos.isEmpty) {
      _mensaje('No hay ninguna imagen en el portapapeles.');
      return;
    }
    _adjuntarArchivos(archivos, reutilizarIgual: true);
  }

  /// Pega la imagen del portapapeles como adjunto. Devuelve si había una.
  Future<bool> _pegarImagen({bool avisar = false}) async {
    if (widget.nota.eliminada) return false;
    final imagen = await imagenPortapapeles();
    if (imagen == null) {
      if (avisar) _mensaje('No hay ninguna imagen en el portapapeles.');
      return false;
    }
    if (mounted) await _adjuntarImagenes([imagen]);
    return true;
  }

  Future<String> _textoPortapapeles() async {
    try {
      final datos = await Clipboard.getData(Clipboard.kTextPlain);
      return datos?.text ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Pega lo copiado con su formato, o la imagen si no hay texto. Devuelve si
  /// lo ha hecho; si no, queda pegar [plano], el texto tal cual.
  Future<bool> _pegar([String? plano]) async {
    if (widget.nota.eliminada) return false;
    final id = widget.nota.id;
    final texto = plano ?? await _textoPortapapeles();
    if (texto.isEmpty) return _pegarImagen();
    if (!mounted || widget.nota.id != id || !_admiteFormato(texto)) {
      return false;
    }
    final html = await htmlPortapapeles();
    if (html == null || !mounted || widget.nota.id != id) return false;
    return _pegarHtml(html, texto);
  }

  /// Una dirección suelta sigue su propio camino, que la enlaza a lo elegido,
  /// y en el código las marcas se verían como texto.
  bool _admiteFormato(String plano) {
    final seleccion = _texto.selection;
    if (widget.nota.eliminada ||
        !seleccion.isValid ||
        EnlazadorPegado.esDireccion(plano)) {
      return false;
    }
    final antes = _texto.text.substring(0, seleccion.start);
    return !OperacionesMarkdown.dentroDeCodigo(antes) &&
        '`'.allMatches(antes.split('\n').last).length.isEven;
  }

  bool _pegarHtml(String html, String plano) {
    if (!_admiteFormato(plano)) return false;
    final pegado = HtmlAMarkdown.convertir(html);
    if (pegado == null) return false;
    final valor = OperacionesMarkdown.pegar(
      _texto.value,
      pegado.texto,
      enLinea: pegado.enLinea,
    );
    if (valor == null) return false;
    _aplicar(valor);
    return true;
  }

  /// Pega desde el menú o con Ctrl+Mayús+V, que no pasan por el atajo de
  /// siempre.
  Future<void> _pegarDelMenu({bool conFormato = true}) async {
    final id = widget.nota.id;
    final plano = await _textoPortapapeles();
    if (!mounted || widget.nota.id != id) return;
    if (conFormato && await _pegar(plano)) return;
    if (!mounted || widget.nota.id != id || widget.nota.eliminada) return;
    final valor = _texto.value;
    if (plano.isEmpty || !valor.selection.isValid) return;
    _campo?.userUpdateTextEditingValue(
      valor
          .replaced(valor.selection, plano)
          .copyWith(
            selection: TextSelection.collapsed(
              offset: valor.selection.start + plano.length,
            ),
          ),
      SelectionChangedCause.toolbar,
    );
    _mostrarCursor();
  }

  void format(String apertura, String cierre, String relleno) {
    _aplicar(
      OperacionesMarkdown.rodear(_texto.value, apertura, cierre, t(relleno)),
    );
  }

  /// Sin [color], pone o quita el resaltado; con él, también lo cambia.
  void _resaltar([ColorResaltado? color]) => _aplicar(
    OperacionesMarkdown.resaltar(_texto.value, t('texto'), color: color),
  );

  Future<void> _insertarAviso() async {
    final clase = await showDialog<ClaseAviso>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(t('Aviso destacado')),
        children: [
          for (final clase in ClaseAviso.values)
            SimpleDialogOption(
              key: ValueKey('aviso-${clase.name}'),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              onPressed: () => Navigator.pop(context, clase),
              child: Row(
                children: [
                  Icon(
                    iconoAviso(clase),
                    size: 20,
                    color: TemaAplicacion.aviso(context, clase),
                  ),
                  const SizedBox(width: 14),
                  Flexible(child: Text(t(clase.nombre))),
                ],
              ),
            ),
        ],
      ),
    );
    if (clase == null || !mounted) return;
    _aplicar(
      OperacionesMarkdown.aviso(
        _texto.value,
        clase.escrita,
        t('Escribe aquí el aviso.'),
      ),
    );
  }

  void _formatearLineas(
    FormatoLinea formato,
    String relleno, {
    int nivel = 2,
  }) => _aplicar(
    OperacionesMarkdown.formatearLineas(
      _texto.value,
      formato,
      t(relleno),
      nivel: nivel,
    ),
  );

  void _encabezado(int nivel) => nivel == 0
      ? _aplicar(OperacionesMarkdown.textoNormal(_texto.value))
      : _formatearLineas(FormatoLinea.encabezado, 'Encabezado', nivel: nivel);

  /// Un cambio en la tabla del cursor. Devuelve si estaba en una.
  bool _enTabla(AccionTabla accion) {
    if (_tablaActual == null) return false;
    final valor = EdicionTablas.aplicar(
      _texto.value,
      accion,
      // En inglés «1.500» es uno y medio; en los demás idiomas, mil quinientos.
      comaDecimal: GestorIdiomas.instancia.actual != 'en',
    );
    if (valor != null) _aplicar(valor);
    return true;
  }

  /// En una tabla se mueve la fila: la línea suelta podría acabar encima de
  /// la cabecera o de los guiones y deshacerla.
  bool get _filaSuelta => _tablaActual?.variasFilas == false;

  void _moverLineas(bool arriba) {
    if (_filaSuelta) {
      _enTabla(arriba ? AccionTabla.subirFila : AccionTabla.bajarFila);
      return;
    }
    final valor = OperacionesMarkdown.moverLineas(_texto.value, arriba: arriba);
    if (valor != null) _aplicar(valor);
  }

  String get _seleccionado {
    final seleccion = _texto.selection;
    return seleccion.isValid ? seleccion.textInside(_texto.text) : '';
  }

  Future<void> _insertarEnlace() async {
    final id = widget.nota.id;
    final elegido = _seleccionado.replaceAll('\n', ' ').trim();
    final esDireccion = RegExp(r'^https?://\S+$').hasMatch(elegido);
    final enlace = await showDialog<({String texto, String direccion})>(
      context: context,
      builder: (_) => DialogoEnlace(
        texto: esDireccion ? '' : elegido,
        direccion: esDireccion ? elegido : '',
      ),
    );
    if (enlace == null || !mounted || widget.nota.id != id) return;
    _aplicar(
      OperacionesMarkdown.insertar(
        _texto.value,
        OperacionesMarkdown.enlace(enlace.texto, enlace.direccion),
      ),
    );
  }

  /// Con texto seleccionado enlaza ese título; si no, ofrece las notas.
  Future<void> _enlazarNota() async {
    final id = widget.nota.id;
    final otras = widget.controller.notasActivas
        .where((nota) => nota.id != id)
        .toList();
    if (_seleccionado.isNotEmpty || otras.isEmpty) {
      format('[[', ']]', 'Título de la nota');
      return;
    }
    final elegida = await showDialog<ResultadoPaleta>(
      context: context,
      builder: (_) => AperturaRapida(notas: otras),
    );
    if (elegida == null || !mounted || widget.nota.id != id) return;
    final titulo = widget.controller.notaPorId(elegida.nota)?.titulo;
    if (titulo == null) return;
    _aplicar(OperacionesMarkdown.insertar(_texto.value, '[[$titulo]]'));
  }

  Future<void> _insertarTabla() async {
    final id = widget.nota.id;
    final tamano = await showDialog<({int columnas, int filas})>(
      context: context,
      builder: (_) => const DialogoTabla(),
    );
    if (tamano == null || !mounted || widget.nota.id != id) return;
    final titulo = t('Columna');
    _aplicar(
      OperacionesMarkdown.insertarBloque(
        _texto.value,
        OperacionesMarkdown.tabla(tamano.columnas, tamano.filas, titulo),
        // El primer título queda seleccionado para escribir encima.
        elegir: TextRange(start: 2, end: 4 + titulo.length),
      ),
    );
  }

  void _insertarSeparador() =>
      _aplicar(OperacionesMarkdown.insertarBloque(_texto.value, '---'));

  void _bloqueCodigo() =>
      _aplicar(OperacionesMarkdown.bloqueCodigo(_texto.value, t('código')));

  /// Código en la línea o, si la selección abarca varias, un bloque: entre
  /// comillas simples los saltos de línea se pierden al leer.
  void _codigo() {
    final seleccion = _texto.selection;
    if (seleccion.isValid && seleccion.textInside(_texto.text).contains('\n')) {
      _bloqueCodigo();
    } else {
      format('`', '`', 'código');
    }
  }

  void _insertarFecha({bool hora = false}) {
    final textos = MaterialLocalizations.of(context);
    final ahora = DateTime.now();
    _aplicar(
      OperacionesMarkdown.insertar(
        _texto.value,
        hora
            ? textos.formatTimeOfDay(
                TimeOfDay.fromDateTime(ahora),
                alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(
                  context,
                ),
              )
            : textos.formatFullDate(ahora),
      ),
    );
  }

  /// Formatos que rodean la selección.
  List<_AccionFormato> get _formatosTexto => [
    (Icons.format_bold, 'Negrita', () => format('**', '**', 'texto')),
    (Icons.format_italic, 'Cursiva', () => format('*', '*', 'texto')),
    (
      Icons.format_underlined,
      'Subrayado',
      () => format('<u>', '</u>', 'texto'),
    ),
    (Icons.strikethrough_s, 'Tachado', () => format('~~', '~~', 'texto')),
    (Icons.border_color, 'Resaltado', _resaltar),
    (Icons.code, 'Código', _codigo),
  ];

  /// Formatos que actúan sobre líneas enteras.
  List<_AccionFormato> get _formatosLinea => [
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
    (
      Icons.format_indent_decrease,
      'Reducir sangría',
      () => _aplicar(OperacionesMarkdown.quitarSangria(_texto.value)),
    ),
    (
      Icons.format_indent_increase,
      'Aumentar sangría',
      () => _aplicar(OperacionesMarkdown.sangrar(_texto.value)),
    ),
  ];

  List<_AccionFormato> get _inserciones => [
    (Icons.description_outlined, 'Enlazar una nota', _enlazarNota),
    (Icons.link, 'Enlace web', _insertarEnlace),
    (Icons.table_chart_outlined, 'Tabla', _insertarTabla),
    (Icons.data_object, 'Bloque de código', _bloqueCodigo),
    (Icons.horizontal_rule, 'Línea divisoria', _insertarSeparador),
    (Icons.attach_file, 'Imagen o archivo', abrirAdjuntos),
    (Icons.lightbulb_outline, 'Aviso destacado', _insertarAviso),
  ];

  static const _niveles = [1, 2, 3, 4, 5, 6];

  Map<ShortcutActivator, VoidCallback> get _atajos {
    // En macOS, Control mueve el cursor dentro del texto.
    final apple = Theme.of(context).platform == TargetPlatform.macOS;
    SingleActivator con(LogicalKeyboardKey tecla, {bool mayus = false}) =>
        SingleActivator(tecla, control: !apple, meta: apple, shift: mayus);
    return {
      for (final (nivel, tecla) in const [
        (0, LogicalKeyboardKey.digit0),
        (1, LogicalKeyboardKey.digit1),
        (2, LogicalKeyboardKey.digit2),
        (3, LogicalKeyboardKey.digit3),
        (4, LogicalKeyboardKey.digit4),
        (5, LogicalKeyboardKey.digit5),
        (6, LogicalKeyboardKey.digit6),
      ])
        con(tecla): () => _encabezado(nivel),
      // Solo con el cursor en el texto: fuera de él cambiarían la nota sin
      // que se esté escribiendo en ella.
      con(LogicalKeyboardKey.keyB): () => format('**', '**', 'texto'),
      con(LogicalKeyboardKey.keyI): () => format('*', '*', 'texto'),
      con(LogicalKeyboardKey.keyU): () => format('<u>', '</u>', 'texto'),
      con(LogicalKeyboardKey.keyE): _codigo,
      con(LogicalKeyboardKey.keyK): _insertarEnlace,
      con(LogicalKeyboardKey.keyK, mayus: true): _enlazarNota,
      con(LogicalKeyboardKey.keyX, mayus: true): () =>
          format('~~', '~~', 'texto'),
      con(LogicalKeyboardKey.keyH, mayus: true): _resaltar,
      con(LogicalKeyboardKey.keyD, mayus: true): () => _filaSuelta
          ? _enTabla(AccionTabla.duplicarFila)
          : _aplicar(OperacionesMarkdown.duplicarLineas(_texto.value)),
      // En el navegador ya lo hace él, y sin pedir permiso.
      if (!kIsWeb)
        con(LogicalKeyboardKey.keyV, mayus: true): () =>
            _pegarDelMenu(conFormato: false),
      const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () =>
          _moverLineas(true),
      const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () =>
          _moverLineas(false),
      const SingleActivator(LogicalKeyboardKey.tab): () => _aplicar(
        EdicionTablas.pasarCelda(_texto.value) ??
            OperacionesMarkdown.tabular(_texto.value),
      ),
      const SingleActivator(LogicalKeyboardKey.tab, shift: true): () {
        final celda = EdicionTablas.pasarCelda(_texto.value, atras: true);
        if (celda != null) return _aplicar(celda);
        final valor = OperacionesMarkdown.quitarSangria(_texto.value);
        // Sin sangría que quitar, el teclado puede salir del editor.
        if (valor.text == _texto.text) {
          _foco.previousFocus();
        } else {
          _aplicar(valor);
        }
      },
    };
  }

  Widget _menuTexto(BuildContext context, EditableTextState campo) {
    var basicas = campo.contextMenuButtonItems;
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

    // Sin texto que pegar puede haber una imagen, como una captura.
    if (!basicas.any((b) => b.type == ContextMenuButtonType.paste)) {
      basicas = [
        ...basicas,
        ContextMenuButtonItem(
          label: t('Pegar imagen'),
          onPressed: () => elegir(() => _pegarImagen(avisar: true)),
        ),
      ];
    } else {
      final sinFormato = ContextMenuButtonItem(
        label: t('Pegar sin formato'),
        onPressed: () => elegir(() => _pegarDelMenu(conFormato: false)),
      );
      final tactil = switch (Theme.of(context).platform) {
        TargetPlatform.android || TargetPlatform.iOS => true,
        _ => false,
      };
      basicas = [
        for (final boton in basicas)
          if (boton.type == ContextMenuButtonType.paste) ...[
            boton.copyWith(onPressed: () => elegir(_pegarDelMenu)),
            if (!tactil) sinFormato,
          ] else
            boton,
        // En la barra táctil, lo primero es lo que se ve sin pasar página.
        if (tactil) sinFormato,
      ];
    }

    // Lo más usado de las tablas; el resto está en el botón de la barra.
    if (_tablaActual case final tabla?) {
      basicas = [
        ...basicas,
        for (final (etiqueta, accion) in const [
          ('Insertar fila debajo', AccionTabla.filaDebajo),
          ('Insertar columna a la derecha', AccionTabla.columnaDerecha),
          ('Eliminar fila', AccionTabla.eliminarFila),
          ('Eliminar columna', AccionTabla.eliminarColumna),
        ])
          if (tabla.puede(accion))
            ContextMenuButtonItem(
              label: t(etiqueta),
              onPressed: () => elegir(() => _enTabla(accion)),
            ),
      ];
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
          for (final (_, etiqueta, accion) in [
            ..._formatosTexto,
            for (final nivel in _niveles.take(3))
              (null, 'Título $nivel', () => _encabezado(nivel)),
            ..._formatosLinea,
            ..._inserciones,
          ])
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
              for (final grupo in <List<(IconData?, String, VoidCallback)>>[
                [
                  for (final nivel in _niveles)
                    (null, 'Título $nivel', () => _encabezado(nivel)),
                ],
                _formatosTexto,
                _formatosLinea,
                _inserciones,
              ])
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final (indice, (icono, etiqueta, accion))
                        in grupo.indexed)
                      IconButton(
                        key: ValueKey('menu-$etiqueta'),
                        tooltip: t(etiqueta),
                        icon: icono == null
                            ? Text(
                                'T${indice + 1}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              )
                            : Icon(icono, size: 18),
                        padding: EdgeInsets.zero,
                        // Siete no caben a su ancho en la barra del menú.
                        constraints: BoxConstraints.tightFor(
                          width: grupo.length > 6 ? 29 : 34,
                          height: 34,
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
      _mostrarCursor();
    }
  }

  /// Tras un cambio hecho desde un botón o un atajo, lleva la vista al
  /// cursor: el campo solo lo hace cuando se teclea, y con el teclado en
  /// pantalla lo cambiado puede quedar fuera de lo poco que se ve.
  void _mostrarCursor() => WidgetsBinding.instance
    ..addPostFrameCallback((_) {
      final seleccion = _texto.selection;
      if (mounted && seleccion.isValid) {
        _campo?.bringIntoView(seleccion.extent);
      }
    })
    ..ensureVisualUpdate();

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
    _mostrarCursor();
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
    // Las coincidencias se marcan en el texto: la vista dividida lo tiene.
    if (!widget.nota.eliminada &&
        widget.controller.modoEditor == ModoEditor.leer) {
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

  /// Abre la búsqueda con [consulta] ya escrita y va a su primera aparición.
  void buscarTexto(String consulta) {
    _texto.selection = const TextSelection.collapsed(offset: 0);
    // Quien la encontró no distinguía mayúsculas.
    _distinguirMayusculas = false;
    _consulta.text = consulta;
    abrirBusqueda();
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

  /// El campo de edición, que sabe dónde está cada carácter.
  EditableTextState? get _campo {
    EditableTextState? hallado;
    void visitar(Element elemento) {
      if (hallado != null) return;
      if (elemento is StatefulElement && elemento.state is EditableTextState) {
        hallado = elemento.state as EditableTextState;
      } else {
        elemento.visitChildElements(visitar);
      }
    }

    _campoEdicion.currentContext?.visitChildElements(visitar);
    return hallado;
  }

  bool get _sugerenciasActivas => _disparo != null && _sugerencias.isNotEmpty;

  /// Fuera de la construcción de la pantalla, el cambio se aplica al momento.
  void _trasConstruir(VoidCallback cambio) {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) cambio();
      });
    } else {
      cambio();
    }
  }

  /// Ofrece notas tras `[[` y etiquetas tras `#`, según se escribe.
  void _actualizarSugerencias() {
    final c = widget.controller;
    var disparo =
        c.sugerenciasEditor &&
            !widget.nota.eliminada &&
            c.modoEditor != ModoEditor.leer &&
            _foco.hasFocus
        ? Autocompletado.disparo(_texto.value)
        : null;
    if (disparo == null) {
      _disparoDescartado = null;
    } else if (disparo.inicio == _disparoDescartado) {
      disparo = null;
    }
    var sugerencias = const <String>[];
    // Tras `[[Nota#`, las secciones de esa nota, si existe y las tiene.
    final enlace = disparo == null ? null : Autocompletado.seccion(disparo);
    if (enlace != null) {
      final nota = enlace.nota.isEmpty
          ? _viva
          : c.notaPorTitulo(enlace.nota, espacio: widget.nota.espacio);
      final secciones = Autocompletado.filtrar(
        {
          for (final encabezado in nota?.encabezados ?? const [])
            Autocompletado.textoSeccion(encabezado.text),
        }.where((seccion) => seccion.isNotEmpty),
        enlace.disparo.consulta,
      );
      if (secciones.isNotEmpty) {
        disparo = enlace.disparo;
        sugerencias = secciones;
      }
    }
    if (disparo != null && sugerencias.isEmpty) {
      final consulta = disparo.consulta;
      sugerencias = switch (disparo.tipo) {
        TipoSugerencia.nota => Autocompletado.filtrar([
          for (final nota
              in c.notasActivas
                  .where((nota) => nota.id != widget.nota.id)
                  .toList()
                ..sort((a, b) => b.modificadaEl.compareTo(a.modificadaEl)))
            nota.titulo,
        ], consulta),
        TipoSugerencia.seccion => const <String>[],
        // La etiqueta a medio escribir ya figura entre las de la bóveda.
        TipoSugerencia.etiqueta => Autocompletado.filtrar(
          c.etiquetas.where((etiqueta) => etiqueta != consulta),
          consulta,
        ),
      };
    }
    if (sugerencias.isEmpty) disparo = null;
    final mismas =
        disparo == _disparo &&
        sugerencias.length == _sugerencias.length &&
        Iterable<int>.generate(sugerencias.length)
            .every((i) => sugerencias[i] == _sugerencias[i]);
    if (mismas) return;
    final elegida = _sugerencias.elementAtOrNull(_indiceSugerencia);
    _trasConstruir(() {
      setState(() {
        if (disparo?.inicio != _disparo?.inicio) _anclaSugerencias = null;
        _disparo = disparo;
        _sugerencias = sugerencias;
        // La elegida se conserva mientras siga en la lista.
        final indice = elegida == null ? -1 : sugerencias.indexOf(elegida);
        _indiceSugerencia = indice < 0 ? 0 : indice;
      });
      if (_sugerenciasActivas) {
        _capaSugerencias.show();
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _situarSugerencias(),
        );
      } else {
        _capaSugerencias.hide();
      }
    });
  }

  void _situarSugerencias() {
    if (!mounted || !_sugerenciasActivas) return;
    final caja = _campo?.renderEditable;
    if (caja == null || !caja.attached) return;
    final cursor = caja.getLocalRectForCaret(
      TextPosition(offset: _disparo!.inicio.clamp(0, _texto.text.length)),
    );
    final ancla = Rect.fromPoints(
      caja.localToGlobal(cursor.topLeft),
      caja.localToGlobal(cursor.bottomRight),
    );
    if (ancla != _anclaSugerencias) setState(() => _anclaSugerencias = ancla);
  }

  void _moverSugerencia(int paso) {
    if (!_sugerenciasActivas) return;
    setState(
      () =>
          _indiceSugerencia = (_indiceSugerencia + paso) % _sugerencias.length,
    );
  }

  void _aceptarSugerencia([int? indice]) {
    final disparo = _disparo;
    if (disparo == null || _sugerencias.isEmpty) return;
    final elegida =
        _sugerencias[(indice ?? _indiceSugerencia).clamp(
          0,
          _sugerencias.length - 1,
        )];
    // Tras elegir no se ofrece otra vez en el mismo sitio.
    _disparoDescartado = disparo.inicio;
    _aplicar(Autocompletado.aceptar(_texto.value, disparo, elegida));
  }

  void _descartarSugerencias() {
    _disparoDescartado = _disparo?.inicio;
    _actualizarSugerencias();
  }

  Widget _listaSugerencias(BuildContext contexto) {
    final ancla = _anclaSugerencias;
    final disparo = _disparo;
    final capa = Overlay.maybeOf(contexto)?.context.findRenderObject();
    if (ancla == null ||
        disparo == null ||
        _sugerencias.isEmpty ||
        capa is! RenderBox) {
      return const SizedBox.shrink();
    }
    final tema = Theme.of(context);
    return CustomSingleChildLayout(
      delegate: _SitioSugerencias(
        Rect.fromPoints(
          capa.globalToLocal(ancla.topLeft),
          capa.globalToLocal(ancla.bottomRight),
        ),
      ),
      // Pulsar una sugerencia no quita el cursor del texto.
      child: TextFieldTapRegion(
        child: Material(
          key: const Key('sugerencias-editor'),
          elevation: 6,
          color: TemaAplicacion.elevada(context),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: tema.dividerColor),
          ),
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (indice, texto) in _sugerencias.indexed)
                  Semantics(
                    button: true,
                    selected: indice == _indiceSugerencia,
                    child: Material(
                      color: indice == _indiceSugerencia
                          ? tema.colorScheme.primary.withValues(alpha: .12)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                      child: InkWell(
                        key: ValueKey('sugerencia-$indice'),
                        canRequestFocus: false,
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => _aceptarSugerencia(indice),
                        onHover: (encima) {
                          if (encima && _indiceSugerencia != indice) {
                            setState(() => _indiceSugerencia = indice);
                          }
                        },
                        child: SizedBox(
                          height: 34,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 9),
                            child: Row(
                              children: [
                                Icon(
                                  switch (disparo.tipo) {
                                    TipoSugerencia.nota =>
                                      Icons.description_outlined,
                                    TipoSugerencia.seccion =>
                                      Icons.subject_rounded,
                                    TipoSugerencia.etiqueta => Icons.tag,
                                  },
                                  size: 15,
                                  color: indice == _indiceSugerencia
                                      ? tema.colorScheme.primary
                                      : TemaAplicacion.tenue(context),
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Text(
                                    texto,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: tema.colorScheme.onSurface,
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
              ],
            ),
          ),
        ),
      ),
    );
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
      _campo?.bringIntoView(
        TextPosition(offset: rango.start.clamp(0, _texto.text.length)),
      );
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

  /// Lleva al encabezado que empieza en [offset] sin cambiar de modo. En la
  /// lectura se desplaza hasta él; al escribir, el cursor queda en él. Sin
  /// [enfocar] no se abre el teclado en pantalla.
  void irAEncabezado(int offset, {bool enfocar = true}) {
    final posicion = offset.clamp(0, _texto.text.length);
    if (widget.controller.modoEditor == ModoEditor.leer ||
        widget.nota.eliminada) {
      WidgetsBinding.instance
        ..addPostFrameCallback((_) {
          if (mounted) _irEnLectura(posicion);
        })
        ..ensureVisualUpdate();
      return;
    }
    _texto.selection = TextSelection.collapsed(offset: posicion);
    // El campo enseña el cursor lo justo al cambiar la selección o recibir el
    // foco: primero se deja que lo haga, después se desplaza y, con el
    // cursor ya a la vista, se enfoca sin que vuelva a moverse.
    void despues(VoidCallback accion) => WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted) accion();
      })
      ..ensureVisualUpdate();
    despues(
      () => despues(() async {
        await _desplazarAlCursor(posicion);
        if (enfocar && mounted) _foco.requestFocus();
      }),
    );
  }

  Future<void> _desplazarAlCursor(int posicion) async {
    final campo = _campo;
    final render = campo?.renderEditable;
    final vista = render == null
        ? null
        : RenderAbstractViewport.maybeOf(render);
    if (render != null && vista != null && _desplazamientoEditor.hasClients) {
      // El título arriba, con su sección debajo; no pegado al borde.
      final caret = render.getLocalRectForCaret(TextPosition(offset: posicion));
      final destino =
          vista.getOffsetToReveal(render, 0, rect: caret).offset - 24;
      final posicionDesplazamiento = _desplazamientoEditor.position;
      await _desplazamientoEditor.animateTo(
        destino.clamp(
          posicionDesplazamiento.minScrollExtent,
          posicionDesplazamiento.maxScrollExtent,
        ),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
      return;
    }
    campo?.bringIntoView(TextPosition(offset: posicion));
  }

  static String _sinMarcas(String texto) => texto
      .replaceAll(RegExp(r'[*_`~\[\]#=]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .toLowerCase();

  /// En la lectura no hay posiciones de texto: se busca el párrafo con el
  /// texto del encabezado, contando los que se repiten antes que él.
  void _irEnLectura(int posicion) {
    final encabezados = widget.nota.encabezados;
    final elegido =
        encabezados.where((e) => e.offset <= posicion).lastOrNull ??
        encabezados.firstOrNull;
    if (elegido == null) return;
    final buscado = _sinMarcas(elegido.text);
    var saltar = encabezados
        .takeWhile((e) => e != elegido)
        .where((e) => _sinMarcas(e.text) == buscado)
        .length;
    Element? hallado;
    void visitar(Element elemento) {
      // Los encabezados de una nota incrustada no son de esta.
      if (hallado != null || elemento.widget is MarcoIncrustada) return;
      final render = elemento.renderObject;
      if (elemento is RenderObjectElement &&
          render is RenderParagraph &&
          _sinMarcas(render.text.toPlainText()) == buscado) {
        if (saltar-- == 0) {
          hallado = elemento;
          return;
        }
      }
      elemento.visitChildElements(visitar);
    }

    (context as Element).visitChildElements(visitar);
    final destino = hallado;
    if (destino == null) return;
    Scrollable.ensureVisible(
      destino,
      alignment: 0.02,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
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
            final compacto = constraints.maxWidth < EditorNota.anchoCompacto;
            final mode = nota.eliminada
                ? (_buscarVisible ? ModoEditor.editar : ModoEditor.leer)
                : c.modoEditor == ModoEditor.dividir &&
                      (widget.sinDistracciones || constraints.maxWidth < 700)
                ? ModoEditor.editar
                : c.modoEditor;
            // También cambia el modo al plegar un panel o estrechar la
            // ventana: se mira aquí, con el ancho ya sabido.
            final previo = _modoVisto;
            if (_notaVista != nota.id) {
              _sitioPuesto = null;
            } else if (previo != null && previo != mode) {
              _conservarSitio(previo, mode);
            }
            _modoVisto = mode;
            _notaVista = nota.id;
            final conFormato =
                !widget.sinDistracciones &&
                mode != ModoEditor.leer &&
                !nota.eliminada;
            // En el teléfono, mientras se escribe con el teclado en pantalla,
            // la barra de formato baja a tocarlo y el pie se aparta: lo poco
            // que queda a la vista es para el texto. Los modos, arriba,
            // siguen siendo la salida. El `Scaffold` ya descuenta el teclado
            // de su `MediaQuery`: se lee de la ventana.
            final ventana = MediaQueryData.fromView(View.of(context));
            final teclado = ventana.viewInsets.bottom;
            final conPanel = _altoPanel != null && compacto && conFormato;
            if (_altoPanel != null && !conPanel) {
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => cerrarPanel(),
              );
            }
            final sobreTeclado =
                compacto && conFormato && (teclado > 0 || conPanel);
            // Con el teclado a medio esconder, el panel ocupa el resto.
            final altoPanel = conPanel
                ? math.max(0.0, _altoPanel! - teclado)
                : 0.0;
            final conHerramientas =
                widget.conHerramientas && !widget.sinDistracciones;
            final conPie = widget.conPie && !widget.sinDistracciones;
            final contenido = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (conHerramientas)
                  Padding(
                    key: const Key('herramientas-nota'),
                    padding: EdgeInsets.symmetric(
                      horizontal: compacto ? 14 : 22,
                      vertical: 9,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _cabecera(
                            context,
                            conTitulo: mode == ModoEditor.dividir,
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
                        // En estrecho va en el menú de la nota y deja sitio al
                        // título.
                        if (!compacto)
                          IconButton(
                            tooltip: t('Buscar en esta nota (Ctrl/Cmd+F)'),
                            icon: const Icon(Icons.search, size: 18),
                            onPressed: abrirBusqueda,
                          ),
                        IconButton(
                          tooltip: t('Adjuntos'),
                          onPressed: abrirAdjuntos,
                          icon: ListenableBuilder(
                            listenable: c,
                            builder: (_, _) {
                              final adjuntos = _viva.idsAdjuntos;
                              return Badge(
                                isLabelVisible: adjuntos.isNotEmpty,
                                label: Text('${adjuntos.length}'),
                                child: const Icon(Icons.attach_file, size: 18),
                              );
                            },
                          ),
                        ),
                        ?widget.compartir,
                        SizedBox(width: 5),
                        MenuContextual(
                          descripcion: t('Opciones de la nota'),
                          acciones: widget.acciones,
                        ),
                      ],
                    ),
                  ),
                if (conHerramientas) Divider(),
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
                // Leyendo, lo buscado al llegar desde unos resultados.
                if (mode == ModoEditor.leer)
                  BarraBusquedaLectura(
                    busqueda: BusquedaLectura.de(c),
                    nota: nota.id,
                  ),
                if (_buscarVisible) _barraBusqueda(),
                if (conFormato && !sobreTeclado)
                  _barraFormato(
                    context,
                    compacto,
                    dividida: mode == ModoEditor.dividir,
                  ),
                Expanded(
                  // Con clave, el texto sigue siendo el mismo cuando la
                  // barra de formato cambia de sitio al salir el teclado.
                  key: const ValueKey('texto-nota'),
                  child: ZonaSoltarAdjuntos(
                    habilitada: !nota.eliminada,
                    alSoltar: _adjuntarArchivos,
                    alFallar: (mensaje) => mostrarAviso(context, mensaje),
                    child: mode == ModoEditor.dividir
                        ? Row(
                            // Las dos mitades empiezan a la misma altura.
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: _MitadDividida(
                                  clave: 'mitad-markdown',
                                  rotulo: t('Markdown'),
                                  child: _panelEdicion(
                                    context,
                                    true,
                                    dividida: true,
                                  ),
                                ),
                              ),
                              VerticalDivider(width: 1),
                              Expanded(
                                child: _MitadDividida(
                                  clave: 'mitad-vista-previa',
                                  rotulo: t('Vista previa'),
                                  child: _vistaPrevia(
                                    context,
                                    true,
                                    dividida: true,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : mode == ModoEditor.leer
                        ? _vistaPrevia(context, compacto)
                        : _panelEdicion(context, compacto),
                  ),
                ),
                if (sobreTeclado || conPie) Divider(),
                if (sobreTeclado)
                  // Sus menús se abren hacia arriba y caben en lo que el
                  // teclado deja libre; lo que no quepa se desplaza.
                  MenuTheme(
                    data: MenuThemeData(
                      style: (MenuTheme.of(context).style ?? const MenuStyle())
                          .copyWith(
                            maximumSize: WidgetStatePropertyAll(
                              Size(
                                double.infinity,
                                math.max(
                                  120,
                                  ventana.size.height -
                                      math.max(teclado, _altoPanel ?? 0) -
                                      ventana.padding.top -
                                      _altoBarraCompacta -
                                      8,
                                ),
                              ),
                            ),
                          ),
                    ),
                    child: _barraFormato(context, compacto, conPanel: true),
                  )
                else if (conPie)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 22, vertical: 8),
                    child: Row(
                      children: [
                        Text(t('Markdown'), style: _estiloPie(context)),
                        Spacer(),
                        ListenableBuilder(
                          listenable: c,
                          builder: (context, _) {
                            final viva = _viva;
                            return Row(
                              children: [
                                Text(
                                  t('{cantidad} palabras', {
                                    'cantidad': viva.numeroPalabras,
                                  }),
                                  style: _estiloPie(context),
                                ),
                                if (!compacto) ...[
                                  SizedBox(width: 18),
                                  Text(
                                    t('{cantidad} caracteres', {
                                      'cantidad':
                                          viva.contenido.characters.length,
                                    }),
                                    style: _estiloPie(context),
                                  ),
                                ],
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
              ],
            );
            if (altoPanel > 0) {
              contenido.children.add(_panelFormato(context, altoPanel));
            }
            final completo = _buscarVisible
                ? 520.0
                : widget.sinDistracciones
                ? 180.0
                // Sin pie ni navegación, cabe sin desplazar todo el editor.
                : sobreTeclado
                ? 240.0
                : (compacto ? 320.0 : 360.0);
            // La fila de herramientas, si está en otra parte, no cuenta.
            final minimo = widget.sinDistracciones || conHerramientas
                ? completo
                : completo - 60 + altoPanel;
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
    // Con el dedo, cada modo ocupa al menos 48 × 48 para no fallar el toque.
    final tactil = const {
      TargetPlatform.android,
      TargetPlatform.iOS,
    }.contains(Theme.of(context).platform);
    return Padding(
      padding: EdgeInsets.only(left: tactil ? 4 : 3),
      child: Tooltip(
        message: t(label),
        child: Material(
          key: ValueKey('modo-${value.name}'),
          color: value == selected
              ? color.withValues(alpha: .13)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
          child: InkWell(
            borderRadius: BorderRadius.circular(7),
            onTap: () => widget.controller.cambiarModoEditor(value),
            child: ConstrainedBox(
              constraints: tactil
                  ? const BoxConstraints(minWidth: 48, minHeight: 48)
                  : const BoxConstraints(),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      size: 16,
                      color: value == selected ? color : null,
                    ),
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
      ),
    );
  }

  /// En pantallas anchas ocupa las líneas que necesite, para que todo quede a
  /// la vista; en las estrechas caben las acciones más usadas y el resto
  /// espera en «Más».
  Widget _barraFormato(
    BuildContext context,
    bool compacto, {
    bool dividida = false,
    bool conPanel = false,
  }) {
    final c = widget.controller;
    Widget boton(_AccionFormato accion, {String? atajo, String? ayuda}) =>
        IconButton(
          key: ValueKey('formato-${accion.$2}'),
          tooltip: ayuda != null
              ? t(ayuda)
              : atajo == null
              ? t(accion.$2)
              : '${t(accion.$2)} ($atajo)',
          icon: Icon(accion.$1, size: 18),
          onPressed: accion.$3,
        );
    const separador = SizedBox(height: 18, child: VerticalDivider(width: 11));
    final mayus = t('Mayús');
    final atajos = {
      'Subrayado': 'Ctrl/Cmd+U',
      'Tachado': 'Ctrl/Cmd+$mayus+X',
      'Resaltado': 'Ctrl/Cmd+$mayus+H',
      'Código': 'Ctrl/Cmd+E',
    };
    Widget botonTexto(_AccionFormato accion) => switch (accion.$2) {
      // Sus nombres ya llevan el atajo.
      'Negrita' => boton(accion, ayuda: 'Negrita (Ctrl/Cmd+B)'),
      'Cursiva' => boton(accion, ayuda: 'Cursiva (Ctrl/Cmd+I)'),
      _ => boton(accion, atajo: atajos[accion.$2]),
    };
    final historial = ValueListenableBuilder<UndoHistoryValue>(
      valueListenable: _historial,
      builder: (context, valor, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: t('Deshacer'),
            icon: const Icon(Icons.undo, size: 18),
            onPressed: valor.canUndo ? _restaurarEdicion : null,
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
    );
    final quitarFormato = _quitarFormato;
    final emoticono = _emoticono;
    final numeros = IconButton(
      key: const Key('alternar-numeros'),
      tooltip: t('Números de línea'),
      isSelected: c.numerosLinea,
      icon: Icon(
        Icons.tag,
        size: 18,
        color: c.numerosLinea ? Theme.of(context).colorScheme.primary : null,
      ),
      onPressed: () => c.configurar('numeros_linea', !c.numerosLinea),
    );
    final vistaViva = IconButton(
      key: const Key('alternar-vista-viva'),
      tooltip: t('Vista viva'),
      isSelected: c.vistaViva,
      icon: Icon(
        Icons.auto_awesome_outlined,
        size: 18,
        color: c.vistaViva ? Theme.of(context).colorScheme.primary : null,
      ),
      onPressed: () => c.configurar('vista_viva', !c.vistaViva),
    );
    Widget conTema(double lado, Widget hijo) => IconButtonTheme(
      data: IconButtonThemeData(
        style: IconButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: Size(lado, lado),
          maximumSize: Size(lado, lado),
          visualDensity: VisualDensity.standard,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ).merge(IconButtonTheme.of(context).style),
      ),
      child: hijo,
    );
    if (compacto) {
      final elegidos = BotonesTelefono.enFormato(c);
      Widget barra(bool enTabla) => conTema(
        _ladoCompacto,
        _barraCompacta(
          context,
          conPanel: conPanel,
          elegidos: elegidos.isEmpty
              ? elegidos
              : [
                  if (enTabla && !elegidos.contains('Tabla')) 'Tabla',
                  ...elegidos,
                ],
          historial: historial,
          numeros: numeros,
          separador: separador,
          grupos: [
            [
              for (final accion in [..._formatosTexto, quitarFormato])
                (accion.$2, botonTexto(accion), [_entradaMas(accion)]),
            ],
            [
              for (final accion in _formatosLinea)
                (accion.$2, boton(accion), [_entradaMas(accion)]),
            ],
            [
              for (final accion in [..._inserciones.take(2), emoticono])
                (accion.$2, boton(accion), [_entradaMas(accion)]),
              ('Insertar', _menuInsertar(), _entradasInsertar()),
              // Con el cursor en una tabla, el primero en tener sitio.
              if (enTabla || elegidos.contains('Tabla'))
                ('Tabla', _botonTabla(), const []),
            ],
            [
              (
                'Números de línea',
                numeros,
                [
                  // CheckboxMenuButton repite su clave en el botón de dentro.
                  KeyedSubtree(
                    key: const ValueKey('mas-Números de línea'),
                    child: CheckboxMenuButton(
                      value: c.numerosLinea,
                      onChanged: (_) =>
                          c.configurar('numeros_linea', !c.numerosLinea),
                      child: Text(t('Números de línea')),
                    ),
                  ),
                ],
              ),
              // Al dividir, el Markdown se ve tal cual: al lado está la lectura.
              if (!dividida)
                (
                  'Vista viva',
                  vistaViva,
                  [
                    KeyedSubtree(
                      key: const ValueKey('mas-Vista viva'),
                      child: CheckboxMenuButton(
                        value: c.vistaViva,
                        onChanged: (_) =>
                            c.configurar('vista_viva', !c.vistaViva),
                        child: Text(t('Vista viva')),
                      ),
                    ),
                  ],
                ),
            ],
          ],
        ),
      );
      return ValueListenableBuilder(
        valueListenable: _tabla,
        builder: (context, tabla, _) => barra(tabla != null),
      );
    }
    // Más estrecho que en la compacta: al dividir una ventana de 1440 puntos,
    // la barra cabe justo en una fila.
    const separadorAncho = SizedBox(
      height: 18,
      child: VerticalDivider(width: 9),
    );
    final botones = <Widget>[
      historial,
      separadorAncho,
      _menuEncabezados(context),
      for (final accion in _formatosTexto) botonTexto(accion),
      boton(quitarFormato),
      separadorAncho,
      for (final accion in _formatosLinea) boton(accion),
      separadorAncho,
      boton(_inserciones.first),
      boton(_inserciones[1], atajo: 'Ctrl/Cmd+K'),
      boton(emoticono),
      _botonTabla(),
      _menuInsertar(),
      separadorAncho,
      numeros,
      if (!dividida) vistaViva,
    ];
    return conTema(
      36,
      Padding(
        key: const Key('barra-formato'),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 3),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: botones,
        ),
      ),
    );
  }

  /// Lado de cada botón de la barra estrecha: cómodo para el dedo.
  static const _ladoCompacto = 40.0;
  static const _altoBarraCompacta = 43.0;
  static const _anchoSeparador = 11.0;
  static const _anchoEncabezados = 60.0;

  /// Lo que se ve primero cuando no cabe todo; lo que no está aquí va al
  /// final.
  static const _prioridadCompacta = [
    'Tabla',
    'Lista',
    'Enlace web',
    'Negrita',
    'Cursiva',
    'Tarea',
    'Enlazar una nota',
    'Insertar',
    'Código',
    'Tachado',
    'Resaltado',
    'Lista numerada',
    'Cita',
    'Subrayado',
    'Insertar emoticono',
    'Reducir sangría',
    'Aumentar sangría',
    'Quitar formato',
    'Números de línea',
  ];

  Widget _entradaMas(_AccionFormato accion) => MenuItemButton(
    key: ValueKey('mas-${accion.$2}'),
    leadingIcon: Icon(accion.$1, size: 18),
    onPressed: accion.$3,
    child: Text(t(accion.$2)),
  );

  /// Una sola línea sin desplazamiento: deshacer, rehacer y el encabezado
  /// siempre; después, por [_prioridadCompacta], lo que quepa. Cada grupo
  /// guarda su sitio y su separador, y lo demás se ofrece en «Más», en el
  /// mismo orden que en la barra ancha.
  Widget _barraCompacta(
    BuildContext context, {
    required Widget historial,
    required Widget numeros,
    required Widget separador,
    required List<List<(String, Widget, List<Widget>)>> grupos,
    required List<String> elegidos,
    required bool conPanel,
  }) => LayoutBuilder(
    builder: (context, limites) {
      if (elegidos.isNotEmpty) {
        // Los que se han elegido, en su orden y sin separar; los demás, en
        // «Más».
        final todos = [for (final grupo in grupos) ...grupo];
        grupos = [
          [
            for (final nombre in elegidos)
              ...todos.where((elemento) => elemento.$1 == nombre),
          ],
          for (final grupo in grupos)
            [
              for (final elemento in grupo)
                if (!elegidos.contains(elemento.$1)) elemento,
            ],
        ];
      }
      const margen = 8.0;
      final fijo =
          2 * _ladoCompacto + _anchoSeparador + _anchoEncabezados + 2 * margen;
      final todos = [for (final grupo in grupos) ...grupo];
      final completo =
          fijo +
          todos.length * _ladoCompacto +
          (grupos.length - 1) * _anchoSeparador;
      final visibles = <String>{};
      if (completo <= limites.maxWidth && elegidos.isEmpty) {
        visibles.addAll(todos.map((elemento) => elemento.$1));
      } else {
        var libre = limites.maxWidth - fijo - _ladoCompacto;
        int orden(String nombre) {
          final lugar = _prioridadCompacta.indexOf(nombre);
          return lugar < 0 ? _prioridadCompacta.length : lugar;
        }

        final candidatos = elegidos.isNotEmpty
            ? grupos.first
            : ([...todos]..sort((a, b) => orden(a.$1).compareTo(orden(b.$1))));
        for (final (nombre, _, _) in candidatos) {
          final grupo = grupos.indexWhere(
            (g) => g.any((elemento) => elemento.$1 == nombre),
          );
          // El primer grupo va tras el encabezado, sin separador propio.
          final abreGrupo =
              grupo > 0 &&
              !grupos[grupo].any((elemento) => visibles.contains(elemento.$1));
          final coste = _ladoCompacto + (abreGrupo ? _anchoSeparador : 0);
          if (coste > libre) continue;
          libre -= coste;
          visibles.add(nombre);
        }
      }
      final ocultos = [
        for (final grupo in grupos)
          [
            for (final (nombre, _, menu) in grupo)
              if (!visibles.contains(nombre)) ...menu,
          ],
      ].where((menu) => menu.isNotEmpty).toList();
      return SizedBox(
        key: const Key('barra-formato'),
        height: _altoBarraCompacta,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: margen),
          child: Row(
            children: [
              historial,
              separador,
              SizedBox(
                width: _anchoEncabezados,
                child: Center(child: _menuEncabezados(context)),
              ),
              for (final (indice, grupo) in grupos.indexed)
                if (grupo.any(
                  (elemento) => visibles.contains(elemento.$1),
                )) ...[
                  if (indice > 0) separador,
                  for (final (nombre, boton, _) in grupo)
                    if (visibles.contains(nombre)) boton,
                ],
              if (ocultos.isNotEmpty) ...[
                const Spacer(),
                if (conPanel)
                  IconButton(
                    key: const Key('formato-mas'),
                    tooltip: t(panelAbierto ? 'Teclado' : 'Más'),
                    icon: Icon(
                      panelAbierto ? Icons.keyboard_outlined : Icons.more_horiz,
                      size: 20,
                    ),
                    onPressed: () => panelAbierto
                        ? cerrarPanel(conTeclado: true)
                        : _abrirPanel(),
                  )
                else
                  MenuAnchor(
                    consumeOutsideTap: true,
                    menuChildren: [
                      for (final (indice, menu) in ocultos.indexed) ...[
                        if (indice > 0) const Divider(height: 8),
                        ...menu,
                      ],
                    ],
                    builder: (context, menu, _) => IconButton(
                      key: const Key('formato-mas'),
                      tooltip: t('Más'),
                      icon: const Icon(Icons.more_horiz, size: 20),
                      onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                    ),
                  ),
              ],
            ],
          ),
        ),
      );
    },
  );

  Widget _panelFormato(BuildContext context, double alto) {
    final c = widget.controller;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _texto,
      builder: (context, valor, _) => PanelFormato(
        alto: alto,
        nivel: OperacionesMarkdown.nivelEncabezado(valor),
        alElegirNivel: _encabezado,
        texto: [..._formatosTexto, _quitarFormato],
        colores: [
          for (final color in ColorResaltado.values)
            (
              TemaAplicacion.resaltado(context, color),
              color.nombre,
              () => _resaltar(color),
            ),
        ],
        parrafo: _formatosLinea,
        insertar: [
          ..._inserciones,
          _emoticono,
          (Icons.today_outlined, 'Fecha de hoy', _insertarFecha),
          (
            Icons.schedule_outlined,
            'Hora actual',
            () => _insertarFecha(hora: true),
          ),
        ],
        fragmentos: [
          for (final (aporte, texto) in _fragmentos)
            (aporte.titulo, () => _insertarFragmento(texto)),
        ],
        ajustes: [
          (
            Icons.tag,
            'Números de línea',
            c.numerosLinea,
            () => c.configurar('numeros_linea', !c.numerosLinea),
          ),
          (
            Icons.auto_awesome_outlined,
            'Vista viva',
            c.vistaViva,
            () => c.configurar('vista_viva', !c.vistaViva),
          ),
        ],
      ),
    );
  }

  _AccionFormato get _quitarFormato => (
    Icons.format_clear,
    'Quitar formato',
    () => _aplicar(OperacionesMarkdown.quitarFormato(_texto.value)),
  );

  _AccionFormato get _emoticono =>
      (Icons.emoji_emotions_outlined, 'Insertar emoticono', _insertarEmoticono);

  /// Muestra el nivel de la línea del cursor.
  Widget _menuEncabezados(BuildContext context) => MenuAnchor(
    consumeOutsideTap: true,
    menuChildren: [
      for (final nivel in [..._niveles, 0])
        MenuItemButton(
          key: ValueKey('encabezado-$nivel'),
          onPressed: () => _encabezado(nivel),
          leadingIcon: SizedBox(
            width: 24,
            child: nivel == 0
                ? const Icon(Icons.notes, size: 18)
                : Text(
                    'T$nivel',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
          ),
          trailingIcon: Text(
            'Ctrl/Cmd+$nivel',
            style: TextStyle(
              fontSize: 11,
              color: TemaAplicacion.tenue(context),
            ),
          ),
          child: Text(
            t(nivel == 0 ? 'Texto normal' : 'Título $nivel'),
            style: nivel == 0
                ? null
                : TextStyle(
                    fontSize: const [
                      20.0,
                      18.0,
                      16.0,
                      15.0,
                      14.0,
                      13.0,
                    ][nivel - 1],
                    fontWeight: FontWeight.w600,
                  ),
          ),
        ),
    ],
    builder: (context, menu, _) => ValueListenableBuilder<TextEditingValue>(
      valueListenable: _texto,
      builder: (context, valor, _) {
        final nivel = OperacionesMarkdown.nivelEncabezado(valor);
        final color = nivel == 0
            ? Theme.of(context).colorScheme.onSurfaceVariant
            : Theme.of(context).colorScheme.primary;
        return Tooltip(
          message: t('Encabezado'),
          child: TextButton(
            key: const Key('menu-encabezados'),
            style: TextButton.styleFrom(
              foregroundColor: color,
              minimumSize: const Size(48, 36),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              visualDensity: VisualDensity.compact,
            ),
            onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (nivel == 0)
                  const Icon(Icons.title, size: 18)
                else
                  // Hace de icono: con el texto del sistema ampliado se
                  // encoge hasta caber en su hueco de la barra.
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'T$nivel',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                const Icon(Icons.arrow_drop_down, size: 18),
              ],
            ),
          ),
        );
      },
    ),
  );

  List<(AportePlugin, String)> get _fragmentos => PluginsInstalados.aportes(
    widget.controller.preferencias,
    TipoAporte.fragmento,
  );

  void _insertarFragmento(String texto) {
    final relleno = rellenar(texto, DateTime.now(), titulo: widget.nota.titulo);
    final seleccion = _texto.selection;
    final inicio = seleccion.isValid ? seleccion.start : _texto.text.length;
    final fin = seleccion.isValid ? seleccion.end : inicio;
    _aplicar(
      TextEditingValue(
        text: _texto.text.replaceRange(inicio, fin, relleno),
        selection: TextSelection.collapsed(offset: inicio + relleno.length),
      ),
    );
  }

  /// Fuera de una tabla inserta una; dentro, abre lo que se puede hacer con
  /// ella desde la celda del cursor.
  Widget _botonTabla() => ValueListenableBuilder(
    valueListenable: _tabla,
    builder: (context, tabla, _) => MenuAnchor(
      consumeOutsideTap: true,
      menuChildren: tabla == null ? const [] : _entradasTabla(tabla),
      builder: (context, menu, _) => IconButton(
        key: const Key('menu-tabla'),
        tooltip: t(tabla == null ? 'Insertar tabla' : 'Tabla'),
        icon: Icon(
          Icons.table_chart_outlined,
          size: 18,
          color: tabla == null ? null : Theme.of(context).colorScheme.primary,
        ),
        onPressed: tabla == null
            ? _insertarTabla
            : () => menu.isOpen ? menu.close() : menu.open(),
      ),
    ),
  );

  List<Widget> _entradasTabla(TablaEnTexto tabla) {
    Widget entrada(
      IconData? icono,
      String etiqueta,
      AccionTabla accion, {
      bool elegida = false,
    }) => MenuItemButton(
      key: ValueKey('tabla-${accion.name}'),
      leadingIcon: SizedBox(
        width: 18,
        child: icono == null ? null : Icon(icono, size: 18),
      ),
      trailingIcon: elegida ? const Icon(Icons.check, size: 16) : null,
      onPressed: tabla.puede(accion) ? () => _enTabla(accion) : null,
      child: Text(t(etiqueta)),
    );
    final alineacion = tabla.alineacion;
    return [
      entrada(null, 'Insertar fila encima', AccionTabla.filaEncima),
      entrada(Icons.add, 'Insertar fila debajo', AccionTabla.filaDebajo),
      entrada(null, 'Duplicar fila', AccionTabla.duplicarFila),
      entrada(Icons.arrow_upward, 'Subir fila', AccionTabla.subirFila),
      entrada(Icons.arrow_downward, 'Bajar fila', AccionTabla.bajarFila),
      entrada(null, 'Eliminar fila', AccionTabla.eliminarFila),
      const Divider(height: 8),
      entrada(
        null,
        'Insertar columna a la izquierda',
        AccionTabla.columnaIzquierda,
      ),
      entrada(
        Icons.add,
        'Insertar columna a la derecha',
        AccionTabla.columnaDerecha,
      ),
      entrada(
        Icons.arrow_back,
        'Mover columna a la izquierda',
        AccionTabla.moverIzquierda,
      ),
      entrada(
        Icons.arrow_forward,
        'Mover columna a la derecha',
        AccionTabla.moverDerecha,
      ),
      entrada(null, 'Eliminar columna', AccionTabla.eliminarColumna),
      const Divider(height: 8),
      entrada(
        Icons.format_align_left,
        'Alinear a la izquierda',
        AccionTabla.alinearIzquierda,
        elegida: alineacion == AlineacionColumna.izquierda,
      ),
      entrada(
        Icons.format_align_center,
        'Centrar',
        AccionTabla.alinearCentro,
        elegida: alineacion == AlineacionColumna.centro,
      ),
      entrada(
        Icons.format_align_right,
        'Alinear a la derecha',
        AccionTabla.alinearDerecha,
        elegida: alineacion == AlineacionColumna.derecha,
      ),
      const Divider(height: 8),
      entrada(
        Icons.sort_by_alpha,
        'Ordenar de menor a mayor',
        AccionTabla.ordenarAscendente,
      ),
      entrada(null, 'Ordenar de mayor a menor', AccionTabla.ordenarDescendente),
      const Divider(height: 8),
      entrada(
        Icons.delete_outline,
        'Eliminar tabla',
        AccionTabla.eliminarTabla,
      ),
    ];
  }

  Widget _menuInsertar() => MenuAnchor(
    consumeOutsideTap: true,
    menuChildren: _entradasInsertar(),
    builder: (context, menu, _) => IconButton(
      key: const Key('menu-insertar'),
      tooltip: t('Insertar'),
      icon: const Icon(Icons.add_box_outlined, size: 18),
      onPressed: () => menu.isOpen ? menu.close() : menu.open(),
    ),
  );

  List<Widget> _entradasInsertar() => [
    for (final (icono, etiqueta, accion) in [
      ..._inserciones.skip(2),
      (Icons.today_outlined, 'Fecha de hoy', () => _insertarFecha()),
      (
        Icons.schedule_outlined,
        'Hora actual',
        () => _insertarFecha(hora: true),
      ),
    ])
      MenuItemButton(
        key: ValueKey('insertar-$etiqueta'),
        leadingIcon: Icon(icono, size: 18),
        onPressed: accion,
        child: Text(t(etiqueta)),
      ),
    SubmenuButton(
      key: const Key('resaltar-en-color'),
      leadingIcon: const Icon(Icons.border_color, size: 18),
      menuChildren: [
        for (final color in ColorResaltado.values)
          MenuItemButton(
            key: ValueKey('resaltar-${color.name}'),
            leadingIcon: Icon(
              Icons.circle,
              size: 18,
              color: TemaAplicacion.resaltado(context, color),
            ),
            onPressed: () => _resaltar(color),
            child: Text(t(color.nombre)),
          ),
      ],
      child: Text(t('Resaltar en color')),
    ),
    if (_fragmentos case final fragmentos when fragmentos.isNotEmpty)
      SubmenuButton(
        leadingIcon: const Icon(Icons.extension_outlined, size: 18),
        menuChildren: [
          for (final (aporte, texto) in fragmentos)
            MenuItemButton(
              onPressed: () => _insertarFragmento(texto),
              child: Text(aporte.titulo),
            ),
        ],
        child: Text(t('Fragmentos')),
      ),
  ];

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
        _favorita(context),
    ],
  );

  Widget _favorita(BuildContext context) => IconButton(
    tooltip: t(
      widget.nota.favorita ? 'Quitar de favoritas' : 'Añadir a favoritas',
    ),
    onPressed: () => widget.controller.alternarFavorita(widget.nota.id),
    icon: Icon(
      widget.nota.favorita ? Icons.star_rounded : Icons.star_outline_rounded,
      color: widget.nota.favorita
          ? Theme.of(context).colorScheme.primary
          : null,
      size: 21,
    ),
  );

  /// Lo que dice de qué nota son las herramientas: su carpeta y, en la
  /// vista dividida, también el título y la favorita. Así van una sola vez,
  /// sobre las dos mitades, y dejan su altura al texto.
  Widget _cabecera(BuildContext context, {required bool conTitulo}) {
    final nota = widget.nota;
    final ruta = RutaNota(nota: nota, controlador: widget.controller);
    if (!conTitulo) return ruta;
    final estilo = TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w700,
      letterSpacing: -.2,
      height: 1.25,
      color: Theme.of(context).colorScheme.onSurface,
    );
    return Row(
      children: [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ruta,
              const SizedBox(height: 2),
              LayoutBuilder(
                builder: (context, limites) {
                  final titulo = Text(
                    nota.titulo,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: estilo,
                  );
                  // Solo si no cabe entero hace falta leerlo aparte.
                  final medidor = TextPainter(
                    text: TextSpan(
                      text: nota.titulo,
                      style: DefaultTextStyle.of(context).style.merge(estilo),
                    ),
                    maxLines: 2,
                    textDirection: Directionality.of(context),
                    textScaler: MediaQuery.textScalerOf(context),
                  )..layout(maxWidth: limites.maxWidth);
                  final cortado = medidor.didExceedMaxLines;
                  medidor.dispose();
                  return InkWell(
                    onTap: widget.alRenombrar,
                    child: cortado
                        ? Tooltip(message: nota.titulo, child: titulo)
                        : titulo,
                  );
                },
              ),
            ],
          ),
        ),
        _favorita(context),
      ],
    );
  }

  TextStyle _estiloPie(BuildContext context) => TextStyle(
    fontSize: 11.5,
    fontFeatures: TemaAplicacion.cifrasTabulares,
    color: TemaAplicacion.tenue(context),
  );

  /// Ancho máximo del texto: la línea no crece con la ventana, salvo que así
  /// se elija en las opciones.
  double get _medida => widget.controller.medidaTexto;

  /// La letra de ancho fijo alinea tablas y sangrías; la proporcional es la
  /// de la lectura, algo mayor para que ocupe lo mismo.
  TextStyle get _estiloEdicion => widget.controller.editorProporcional
      ? const TextStyle(
          fontFamily: 'Inter',
          fontSize: 15,
          height: 1.7,
          letterSpacing: 0,
        )
      : const TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 13.5,
          height: 1.75,
          letterSpacing: 0,
        );

  /// El texto de la nota se amplía aparte del resto de la interfaz, sobre lo
  /// que ya pida el sistema.
  Widget _conTamano(BuildContext context, Widget texto) {
    final tamano = widget.controller.tamanoTexto;
    if (tamano == 100) return texto;
    final medios = MediaQuery.of(context);
    return MediaQuery(
      data: medios.copyWith(
        textScaler: TextScaler.linear(
          medios.textScaler.scale(100) / 100 * tamano / 100,
        ),
      ),
      child: texto,
    );
  }

  /// El campo conserva su estado al mostrar u ocultar los números.
  /// [context] es el de dentro del texto ampliado: de él sale el ancho que
  /// necesitan los números.
  Widget _conNumeros(BuildContext context, Widget campo) => Stack(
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

  /// El título se desplaza con el texto, como en la lectura. En la vista
  /// [dividida] va en la cabecera común y aquí solo queda el texto.
  Widget _panelEdicion(
    BuildContext context,
    bool estrecho, {
    bool dividida = false,
  }) {
    _texto
      ..esquema = EsquemaEditor.valido(
        widget.controller.preferencias['colores_editor'],
      )
      ..vistaViva = widget.controller.vistaViva && !dividida;
    return _conTamano(context, _edicion(context, estrecho, dividida: dividida));
  }

  /// Hueco sobre el texto de cada mitad de la vista dividida.
  static const _margenDividida = 16.0;

  Widget _edicion(
    BuildContext context,
    bool estrecho, {
    bool dividida = false,
  }) => LayoutBuilder(
    key: _campoEdicion,
    builder: (context, limites) {
      // Lo que ocupa una línea del texto: hasta ahí llegan las líneas
      // divisorias y las imágenes de la vista viva.
      _texto.ancho =
          math.min(_medida, limites.maxWidth - (estrecho ? 48 : 96)) -
          (widget.controller.numerosLinea
              ? NumerosLinea.ancho(context, _texto.text, _estiloNumeros)
              : 0);
      return _desplazableEdicion(context, limites, estrecho, dividida);
    },
  );

  Widget _desplazableEdicion(
    BuildContext context,
    BoxConstraints limites,
    bool estrecho,
    bool dividida,
  ) => SingleChildScrollView(
    controller: _desplazamientoEditor,
    padding: EdgeInsets.fromLTRB(
      estrecho ? 24 : 48,
      dividida ? _margenDividida : 28,
      estrecho ? 24 : 48,
      40 + widget.espacioInferior,
    ),
    child: Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: _medida),
        child: Column(
          children: [
            if (!dividida) ...[_titulo(context), const SizedBox(height: 20)],
            KeyedSubtree(
              key: ValueKey('edicion-${widget.nota.id}'),
              child: CallbackShortcuts(
                // En web algunos atajos se delegan al navegador. El historial de
                // la nota debe recibirlos también después de un reemplazo.
                bindings: {
                  if (!widget.nota.eliminada) ..._atajos,
                  // Con sugerencias a la vista, estas teclas las recorren.
                  if (_sugerenciasActivas) ...{
                    const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                        _moverSugerencia(1),
                    const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                        _moverSugerencia(-1),
                    const SingleActivator(LogicalKeyboardKey.enter):
                        _aceptarSugerencia,
                    const SingleActivator(LogicalKeyboardKey.numpadEnter):
                        _aceptarSugerencia,
                    const SingleActivator(LogicalKeyboardKey.tab):
                        _aceptarSugerencia,
                    const SingleActivator(LogicalKeyboardKey.escape):
                        _descartarSugerencias,
                  },
                  const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
                      _restaurarEdicion,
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
                    PasteTextIntent: AccionPegar(_pegar),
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
                    context,
                    OverlayPortal(
                      controller: _capaSugerencias,
                      overlayChildBuilder: _listaSugerencias,
                      child: TextField(
                        key: Key('markdown-editor'),
                        // Sin el control de la bóveda no se acepta texto.
                        readOnly:
                            widget.nota.eliminada ||
                            AmbitoControlEscritura.soloLectura(context),
                        controller: _texto,
                        focusNode: _foco,
                        contextMenuBuilder: _menuTexto,
                        // Ocupa lo que se ve para poder pulsar en cualquier parte.
                        minLines:
                            ((limites.maxHeight -
                                        widget.espacioInferior -
                                        (dividida
                                            ? _margenDividida + 40
                                            : 130)) /
                                    (MediaQuery.textScalerOf(context)
                                            .scale(_estiloEdicion.fontSize!) *
                                        _estiloEdicion.height!))
                                .floor()
                                .clamp(1, 200),
                        maxLines: null,
                        // La línea en la que se escribe no queda tapada.
                        scrollPadding: EdgeInsets.fromLTRB(
                          20,
                          20,
                          20,
                          20 + widget.espacioInferior,
                        ),
                        inputFormatters: const [
                          ContinuadorListas(),
                          EnlazadorPegado(),
                        ],
                        // Imágenes que ofrecen los teclados táctiles.
                        contentInsertionConfiguration:
                            ContentInsertionConfiguration(
                              onContentInserted: (contenido) {
                                if (contenido.data case final datos?) {
                                  _adjuntarImagenes([datos]);
                                }
                              },
                            ),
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
            ),
          ],
        ),
      ),
    ),
  );

  Widget _vistaPrevia(
    BuildContext context,
    bool compacto, {
    bool dividida = false,
  }) => ListenableBuilder(
    // La lectura sigue cada pulsación; el resto del editor, no.
    listenable: widget.controller,
    builder: (context, _) =>
        _conTamano(context, _lectura(context, compacto, dividida: dividida)),
  );

  Widget _lectura(
    BuildContext context,
    bool compacto, {
    bool dividida = false,
  }) {
    // Junto al editor, sin título ni fecha, el texto queda a la altura del
    // suyo.
    final conDatos = !widget.sinDistracciones && !dividida;
    return SingleChildScrollView(
      key: PageStorageKey('preview-${widget.nota.id}'),
      // A solas, la lectura sigue con el desplazamiento del sistema.
      controller: dividida ? _desplazamientoLectura : null,
      padding: EdgeInsets.fromLTRB(
        compacto ? 24 : 48,
        dividida ? _margenDividida : 28,
        compacto ? 24 : 48,
        60 + widget.espacioInferior,
      ),
      child: Center(
        key: _dentroLectura,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _medida),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // En la vista dividida el título va en la cabecera común.
              if (!dividida) _titulo(context),
              if (conDatos) SizedBox(height: 8),
              if (conDatos)
                Text(
                  '${_fecha(_viva.modificadaEl)}  ·  ${t('{cantidad} palabras', {'cantidad': _viva.numeroPalabras})}',
                  style: TextStyle(
                    fontSize: 12,
                    color: TemaAplicacion.tenue(context),
                  ),
                ),
              if (!dividida) SizedBox(height: 28),
              if (_viva.contenido.trim().isEmpty)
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
              // Lo buscado al llegar desde unos resultados se señala encima.
              ResaltadoLectura(
                busqueda: BusquedaLectura.de(widget.controller),
                nota: widget.nota.id,
                texto: _viva.contenido,
                // Una sola zona de selección para toda la nota: arrastrando
                // se pasa de un párrafo, una lista o una tabla a lo siguiente.
                child: SelectionArea(
                  child: LayoutBuilder(
                    builder: (context, limites) => _cuerpoLectura(
                      context,
                      _viva.contenido,
                      origen: _viva,
                      ancho: limites.maxWidth,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// El Markdown de [texto] tal como se lee. [origen] es la nota de la que
  /// sale, para los enlaces `[[#Sección]]`; [cadena], las notas y secciones
  /// que ya se están incrustando, para no repetirlas sin fin.
  Widget _cuerpoLectura(
    BuildContext context,
    String texto, {
    required Nota origen,
    required double ancho,
    Set<String> cadena = const {},
  }) {
    final theme = Theme.of(context);
    final color = theme.colorScheme;
    final principal = cadena.isEmpty;
    void abrir(String? href) => _abrirEnlace(href, origen: origen);
    var casillas = 0;
    final hoja = _hojaLectura(theme, ancho);
    final marcado = TextoMarcado({
      ...hoja.styles,
      'mark': TextStyle(
        backgroundColor: TemaAplicacion.resaltado(context),
        color: color.onSurface,
      ),
      for (final tinta in ColorResaltado.values)
        'mark:${tinta.name}': TextStyle(
          backgroundColor: TemaAplicacion.resaltado(context, tinta),
          color: color.onSurface,
        ),
      'u': const TextStyle(decoration: TextDecoration.underline),
    }, abrir);
    final codigo = CodigoCopiable(
      estiloBloque: TextStyle(
        fontFamily: 'JetBrainsMono',
        fontSize: 13.5,
        height: 1.6,
        letterSpacing: 0,
        color: color.onSurface,
      ),
      alCopiar: _copiarCodigo,
    );
    return CuerpoLectura(
      texto: texto,
      constructores: {
        'mark': marcado,
        'u': marcado,
        'pre': codigo,
        'code': codigo,
        ConstructorIncrustada.etiqueta: ConstructorIncrustada(
          (destino) => _incrustacion(destino, origen, cadena),
        ),
      },
      // Las casillas de una nota incrustada se marcan en la suya.
      casilla: (marcada) => principal
          ? _casilla(context, marcada, casillas++)
          : _casillaAjena(context, marcada),
      imagen: (direccion, titulo, alternativa) {
        final (uri, invertida) = ImagenInvertida.de(direccion);
        if (uri.scheme == 'adjunto') {
          final adjunto = widget.controller.adjuntoPorId(uri.path);
          if (adjunto == null) {
            return Text(t('Adjunto no disponible.'));
          }
          return InkWell(
            onTap: () => mostrarAdjunto(context, adjunto),
            child: _segunFondo(
              context,
              invertida,
              Image.memory(
                adjunto.bytes,
                fit: BoxFit.contain,
                semanticLabel: alternativa ?? adjunto.nombre,
                errorBuilder: (_, _, _) => TextButton.icon(
                  onPressed: () => mostrarAdjunto(context, adjunto),
                  icon: const Icon(Icons.image_outlined),
                  label: Text(adjunto.nombre),
                ),
              ),
            ),
          );
        }
        if (uri.scheme == 'https' || uri.scheme == 'http') {
          return _segunFondo(
            context,
            invertida,
            Image.network(
              uri.toString(),
              semanticLabel: alternativa,
              errorBuilder: (_, _, _) => Text(
                alternativa ?? t('No hay vista previa para este archivo.'),
              ),
            ),
          );
        }
        return Text(alternativa ?? t('No hay vista previa para este archivo.'));
      },
      alAbrirEnlace: abrir,
      hoja: hoja,
    );
  }

  /// Un esquema en negro sobre blanco deslumbra con el tema oscuro: con
  /// `#invert` al final de su dirección, ahí se ve al revés. Al invertir se
  /// gira también el tono, para que el rojo siga siendo rojo.
  static Widget _segunFondo(
    BuildContext context,
    bool invertida,
    Widget imagen,
  ) => !invertida || Theme.of(context).brightness != Brightness.dark
      ? imagen
      : ColorFiltered(
          key: const Key('imagen-invertida'),
          colorFilter: const ColorFilter.matrix([
            .574, -1.43, -.144, 0, 255, //
            -.426, -.43, -.144, 0, 255, //
            -.426, -1.43, .856, 0, 255, //
            0, 0, 0, 1, 0,
          ]),
          child: imagen,
        );

  /// Hasta cuántas notas, una dentro de otra, se incrustan.
  static const _profundidadIncrustadas = 4;

  /// `![[destino]]`: la nota o la sección enlazada, dentro de un recuadro.
  /// Sigue a la bóveda, así que cambia si se edita la incrustada.
  Widget _incrustacion(String destino, Nota origen, Set<String> cadena) {
    final previa = cadena.isEmpty ? {origen.id} : cadena;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final resuelto = widget.controller.resolverEnlace(
          destino,
          origen: origen,
        );
        if (resuelto == null) {
          final titulo = DestinoEnlace.tituloNuevo(destino);
          return MarcoIncrustada(
            titulo: titulo,
            aviso: t('«{titulo}» no existe todavía.', {'titulo': titulo}),
            alAbrir: () => _abrirEnlace(
              'notekat:${Uri.encodeComponent(destino)}',
              origen: origen,
            ),
          );
        }
        final nota = resuelto.nota;
        final seccion = resuelto.seccion;
        final encabezado = seccion == null
            ? null
            : DestinoEnlace.encabezado(nota, seccion);
        final clave = encabezado == null
            ? nota.id
            : '${nota.id}#${encabezado.offset}';
        void abrirla() => _irANota(nota, encabezado?.offset);
        MarcoIncrustada marco(String aviso) => MarcoIncrustada(
          titulo: nota.titulo,
          seccion: seccion,
          alAbrir: abrirla,
          aviso: aviso,
        );
        if (seccion != null && encabezado == null) {
          return marco(
            t('No hay ninguna sección «{seccion}» en esta nota.', {
              'seccion': seccion,
            }),
          );
        }
        // Una nota no se incluye dentro de sí misma: solo otra sección suya.
        final repetida = encabezado == null
            ? previa.any((c) => c == nota.id || c.startsWith('${nota.id}#'))
            : previa.contains(clave) ||
                  previa.contains(nota.id) && cadena.isNotEmpty;
        if (repetida) return marco(t('Ya se muestra más arriba.'));
        if (previa.length >= _profundidadIncrustadas) {
          return marco(
            t('Hay demasiadas notas incrustadas una dentro de otra.'),
          );
        }
        final texto = seccion == null
            ? nota.contenido
            : DestinoEnlace.textoSeccion(nota, seccion)!;
        if (texto.trim().isEmpty) return marco(t('La nota está vacía.'));
        return MarcoIncrustada(
          titulo: nota.titulo,
          seccion: seccion,
          alAbrir: abrirla,
          contenido: LayoutBuilder(
            builder: (context, limites) => _cuerpoLectura(
              context,
              texto,
              origen: nota,
              ancho: limites.maxWidth,
              cadena: {...previa, clave},
            ),
          ),
        );
      },
    );
  }

  /// Una casilla de otra nota: se ve, pero se marca en la suya.
  Widget _casillaAjena(BuildContext context, bool marcada) => Align(
    alignment: AlignmentDirectional.centerStart,
    widthFactor: 1,
    heightFactor: 1,
    child: Transform.translate(
      offset: const Offset(0, 3),
      child: Icon(
        marcada ? Icons.check_box : Icons.check_box_outline_blank,
        size: 20,
        color: TemaAplicacion.tenue(context),
      ),
    ),
  );

  /// Abre [nota] y, si se da, la lleva al encabezado de [offset].
  void _irANota(Nota nota, int? offset) {
    if (nota.id != widget.nota.id) widget.controller.seleccionarNota(nota.id);
    if (offset != null) _llevarA(offset);
  }

  /// Tras cambiar de nota y recuperar su sitio, lleva a [offset].
  void _llevarA(int offset) {
    void despues(VoidCallback accion) => WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted) accion();
      })
      ..ensureVisualUpdate();
    despues(() => despues(() => irAEncabezado(offset, enfocar: false)));
  }

  MarkdownStyleSheet _hojaLectura(ThemeData theme, double ancho) {
    final color = theme.colorScheme;
    return MarkdownStyleSheet.fromTheme(theme).copyWith(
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
      h4: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        height: 1.45,
        color: color.onSurface,
      ),
      h5: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        height: 1.45,
        color: color.onSurfaceVariant,
      ),
      h6: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w700,
        letterSpacing: .2,
        height: 1.45,
        color: color.onSurfaceVariant,
      ),
      // Más aire sobre un título que bajo él: pertenece a lo que sigue.
      h1Padding: EdgeInsets.only(top: 12, bottom: 4),
      h2Padding: EdgeInsets.only(top: 22, bottom: 2),
      h3Padding: EdgeInsets.only(top: 14),
      h4Padding: EdgeInsets.only(top: 10),
      h5Padding: EdgeInsets.only(top: 8),
      h6Padding: EdgeInsets.only(top: 8),
      blockSpacing: 16,
      listBullet: TextStyle(fontSize: 16, color: color.primary),
      listIndent: 26,
      // El subrayado distingue el enlace sin depender del color.
      a: TextStyle(
        color: color.primary,
        decoration: TextDecoration.underline,
        decorationColor: color.primary.withValues(alpha: .45),
      ),
      strong: TextStyle(fontWeight: FontWeight.w600, color: color.onSurface),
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
        border: Border(left: BorderSide(color: color.outline, width: 2)),
      ),
      blockquotePadding: EdgeInsets.fromLTRB(18, 2, 0, 2),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      // Un píxel de margen evita una barra por el redondeo.
      tableColumnWidth: AnchoColumna(ancho - 1),
      tableScrollbarThumbVisibility: true,
      tablePadding: const EdgeInsets.only(bottom: 10),
      tableBorder: TableBorder.all(color: theme.dividerColor),
      tableCellsPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      tableHead: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: color.onSurface,
      ),
      tableBody: TextStyle(fontSize: 14, height: 1.5),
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

  /// La casilla de la vista viva: cambia el espacio o la equis de su
  /// posición. Como en la lectura, no mueve el cursor y se puede deshacer.
  void _alternarCasillaViva(int posicion) {
    if (widget.nota.eliminada ||
        !mounted ||
        AmbitoControlEscritura.soloLectura(context)) {
      return;
    }
    final texto = _texto.text;
    if (posicion >= texto.length) return;
    final marca = texto[posicion] == ' ' ? 'x' : ' ';
    _historial.separarGrupo();
    _texto.value = _texto.value.copyWith(
      text: texto.replaceRange(posicion, posicion + 1, marca),
      composing: TextRange.empty,
    );
    _historial.separarGrupo();
  }

  /// La imagen de la vista viva. Pulsarla deja ver su Markdown, así que no
  /// abre el adjunto como en la lectura.
  Widget? _imagenViva(String destino, String? alternativa) {
    final direccion = Uri.tryParse(destino);
    if (direccion == null) return null;
    final (uri, invertida) = ImagenInvertida.de(direccion);
    if (uri.scheme == 'adjunto') {
      final adjunto = widget.controller.adjuntoPorId(uri.path);
      if (adjunto == null) return null;
      return _segunFondo(
        context,
        invertida,
        Image.memory(
          adjunto.bytes,
          fit: BoxFit.contain,
          semanticLabel: alternativa ?? adjunto.nombre,
          errorBuilder: (_, _, _) => Text(adjunto.nombre),
        ),
      );
    }
    if (uri.scheme == 'https' || uri.scheme == 'http') {
      return _segunFondo(
        context,
        invertida,
        Image.network(
          uri.toString(),
          fit: BoxFit.contain,
          semanticLabel: alternativa,
          errorBuilder: (_, _, _) => Text(alternativa ?? destino),
        ),
      );
    }
    return null;
  }

  /// [origen] es la nota en la que está el enlace: la abierta o una
  /// incrustada en ella.
  Future<void> _abrirEnlace(String? href, {Nota? origen}) async {
    if (href == null) return;
    if (href.startsWith('adjunto:')) {
      final adjunto = widget.controller.adjuntoPorId(Adjunto.idDeEnlace(href));
      if (adjunto == null) {
        _mensaje('Adjunto no disponible.');
      } else {
        await mostrarAdjunto(context, adjunto);
      }
      return;
    }
    if (href.startsWith('notekat:')) {
      final offset = widget.controller.abrirEnlaceInterno(
        Uri.decodeComponent(href.substring(8)),
        origen: origen ?? _viva,
      );
      if (offset != null) _llevarA(offset);
      return;
    }
    // Las notas al pie las mueve la propia lectura.
    if (NotasAlPie.esEnlace(href)) return;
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

  void _mensaje(String clave) {
    if (mounted) mostrarAviso(context, t(clave));
  }

  Future<void> _copiarCodigo(String codigo) async {
    if (codigo.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: codigo));
    _mensaje('Código copiado.');
  }

  String _fecha(DateTime fecha) =>
      MaterialLocalizations.of(context).formatMediumDate(fecha.toLocal());
}

/// Sitúa las sugerencias bajo el texto que completan, o encima si no caben, y
/// siempre dentro de la ventana.
class _SitioSugerencias extends SingleChildLayoutDelegate {
  const _SitioSugerencias(this.ancla);
  final Rect ancla;

  static const _margen = 8.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints limites) =>
      BoxConstraints(
        maxWidth: math.max(0, math.min(320, limites.maxWidth - _margen * 2)),
        maxHeight: math.max(0, limites.maxHeight - _margen * 2),
      );

  @override
  Offset getPositionForChild(Size espacio, Size lista) {
    final debajo = ancla.bottom + 4;
    final cabeDebajo = debajo + lista.height <= espacio.height - _margen;
    return Offset(
      ancla.left.clamp(
        _margen,
        math.max(_margen, espacio.width - lista.width - _margen),
      ),
      cabeDebajo ? debajo : math.max(_margen, ancla.top - 4 - lista.height),
    );
  }

  @override
  bool shouldRelayout(_SitioSugerencias anterior) => anterior.ancla != ancla;
}

/// Una mitad de la vista dividida: su rótulo, siempre a la vista, y debajo
/// su texto. El rótulo de la que tiene el foco se distingue por algo más que
/// el color: la letra gruesa y una raya debajo; a quien no ve se le dice.
class _MitadDividida extends StatefulWidget {
  _MitadDividida({
    required this.clave,
    required this.rotulo,
    required this.child,
  }) : super(key: ValueKey(clave));

  /// Con ella se dan nombre la mitad y su rótulo.
  final String clave;
  final String rotulo;
  final Widget child;

  @override
  State<_MitadDividida> createState() => _EstadoMitadDividida();
}

class _EstadoMitadDividida extends State<_MitadDividida> {
  final _foco = FocusNode(debugLabel: 'mitad de la vista dividida');
  bool _activa = false;

  @override
  void initState() {
    super.initState();
    // Al dividir con el cursor ya en el texto, el foco no cambia: se mira.
    WidgetsBinding.instance.addPostFrameCallback((_) => _mirarFoco());
  }

  void _mirarFoco() {
    if (mounted && _foco.hasFocus != _activa) {
      setState(() => _activa = _foco.hasFocus);
    }
  }

  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    return Focus(
      focusNode: _foco,
      // Solo sabe si el foco está dentro: ni lo toma ni cuenta al recorrer.
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (_) => _mirarFoco(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            key: ValueKey('rotulo-${widget.clave}'),
            container: true,
            header: true,
            label: _activa
                ? t('{panel}, panel activo', {'panel': widget.rotulo})
                : widget.rotulo,
            child: ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Container(
                    key: _activa ? const Key('raya-mitad-activa') : null,
                    padding: const EdgeInsets.only(bottom: 2),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          width: 2,
                          color: _activa ? color.primary : Colors.transparent,
                        ),
                      ),
                    ),
                    child: Text(
                      widget.rotulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.3,
                        fontWeight: _activa ? FontWeight.w700 : FontWeight.w500,
                        color: _activa
                            ? color.onSurface
                            : TemaAplicacion.tenue(context),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(child: widget.child),
        ],
      ),
    );
  }
}
