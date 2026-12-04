import 'dart:ui' show AppExitResponse;
// Compatibilidad con el renderizador Markdown hasta su migración a material_ui.
// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:math' show min;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

import '../ubicacion/archivo_nota.dart';
import '../aplicacion/controlador_boveda.dart';
import '../aplicacion/carpeta_importacion.dart';
import '../aplicacion/importacion.dart'
    show
        ArchivoOrigen,
        CarpetaDemasiadoGrande,
        LoteImportacion,
        PlanImportacion,
        archivosDeZip,
        leerLote;
import 'componentes/escucha_diferida.dart';
import 'componentes/dialogo_importacion.dart';
import '../compartir/compartir.dart';
import '../datos/ubicacion_boveda.dart';
import 'tema_aplicacion.dart';
import 'componentes/vista_mapa.dart';
import 'componentes/editor_nota.dart';
import 'componentes/inspector_nota.dart';
import 'componentes/panel_boveda.dart';
import 'componentes/controles_ventana.dart';
import 'componentes/cabecera_boveda.dart';
import 'componentes/compartir_nota.dart';
import 'componentes/separador_panel.dart';
import 'componentes/pestanas_notas.dart';
import 'componentes/grupos_pestanas.dart';
import 'modulos/panel_pestanas.dart';
import 'componentes/apertura_rapida.dart';
import 'componentes/aviso_solo_lectura.dart';
import 'componentes/dialogo_ayuda.dart';
import 'componentes/dialogo_historial.dart';
import 'componentes/resolver_conflictos.dart';
import 'componentes/elementos_comunes.dart';
import 'componentes/logotipo_notekat.dart';
import 'ventana_escritorio.dart';
import '../idiomas/gestor_idiomas.dart';
import 'modulos/panel_calendario.dart';
import 'modulos/panel_casillas.dart';
import 'modulos/panel_modulo_plugin.dart';
import 'modulos/panel_tareas.dart';
import 'modulos/planificacion/dialogos_plan.dart';
import 'modulos/planificacion/panel_planificacion.dart';
import 'modulos/panel_opciones.dart';
import '../datos/notas_bienvenida.dart';
import '../dominio/clave_busqueda.dart';
import '../dominio/espacio.dart';
import '../dominio/nota.dart';
import '../dominio/ruta_carpeta.dart';
import '../plugins/ajustes_exportacion.dart';
import '../plugins/paquetes/manifiesto_plugin.dart';
import '../plugins/paquetes/paquete_plugin.dart';
import '../plugins/plugin_exportacion.dart';
import '../plugins/registro_plugins.dart';
import '../sincronizacion/gestor_calendario.dart';
import '../sincronizacion/gestor_sincronizacion.dart';
import 'componentes/dialogo_texto.dart';
import 'componentes/selector_emoticonos.dart';
import 'componentes/selector_espacio.dart';
import 'componentes/icono_espacio.dart';

class PantallaEspacio extends StatefulWidget {
  const PantallaEspacio({
    super.key,
    required this.controller,
    this.ubicacion,
    this.alAbrirBoveda,
  });
  final ControladorBoveda controller;
  final UbicacionBoveda? ubicacion;
  final Future<void> Function(String ruta)? alAbrirBoveda;

  @override
  State<PantallaEspacio> createState() => _EstadoPantallaEspacio();
}

class _EstadoPantallaEspacio extends State<PantallaEspacio>
    with WidgetsBindingObserver {
  final _estructura = GlobalKey<ScaffoldState>();
  final _editor = GlobalKey<EstadoEditorNota>();
  final _botonCompartir = GlobalKey();
  bool _inspector = true;
  bool _bovedaVisible = true;
  double _anchoBoveda = 256;
  bool _operacionArchivo = false;
  bool _sinDistracciones = false;
  String _modulo = 'notas';
  String _seccionOpciones = 'apariencia';
  int _aperturasOpciones = 0;
  late final _sincronizacion = GestorSincronizacion(c);
  late final _calendario = GestorCalendario(c);
  ControladorBoveda get c => widget.controller;
  bool get _concentracionActiva =>
      _sinDistracciones &&
      _modulo == 'notas' &&
      !c.mapaVisible &&
      c.notaSeleccionada != null;

  /// Desde las notas, el botón Atrás sale; desde lo demás, vuelve a ellas.
  bool get _enInicio =>
      !c.cargada ||
      (_modulo == 'notas' && !c.mapaVisible && !_concentracionActiva);

  void _retroceder() {
    final estructura = _estructura.currentState;
    if (estructura?.isDrawerOpen ?? false) {
      estructura!.closeDrawer();
    } else if (_concentracionActiva) {
      _alternarConcentracion();
    } else if (_modulo != 'notas') {
      setState(() => _modulo = 'notas');
    } else if (c.mapaVisible) {
      c.mostrarMapa(false);
    }
  }

  final _focoPantalla = FocusNode(debugLabel: 'pantalla');

  /// En macOS, Control mueve el cursor dentro de cualquier texto: allí los
  /// atajos van con Cmd; en los demás sistemas, con Control.
  Map<ShortcutActivator, VoidCallback> _atajos() {
    final apple = Theme.of(context).platform == TargetPlatform.macOS;
    SingleActivator con(LogicalKeyboardKey tecla, {bool mayus = false}) =>
        SingleActivator(tecla, control: !apple, meta: apple, shift: mayus);
    final hayNota =
        _modulo == 'notas' && !c.mapaVisible && c.notaSeleccionada != null;
    return {
      con(LogicalKeyboardKey.keyN): _crearNota,
      con(LogicalKeyboardKey.keyD): _abrirNotaDiaria,
      con(LogicalKeyboardKey.keyP): _aperturaRapida,
      con(LogicalKeyboardKey.keyP, mayus: true): () =>
          _aperturaRapida(comandos: true),
      if (_modulo == 'notas') ...{
        if (hayNota) con(LogicalKeyboardKey.keyW): _cerrarPestana,
        con(LogicalKeyboardKey.keyT, mayus: true): _reabrirPestana,
        // Como en los navegadores, también en macOS va con Control.
        const SingleActivator(LogicalKeyboardKey.tab, control: true):
            c.recorrerPestanas,
        const SingleActivator(
          LogicalKeyboardKey.tab,
          control: true,
          shift: true,
        ): () =>
            c.recorrerPestanas(atras: true),
        apple
                ? const SingleActivator(
                    LogicalKeyboardKey.arrowRight,
                    meta: true,
                    alt: true,
                  )
                : const SingleActivator(
                    LogicalKeyboardKey.pageDown,
                    control: true,
                  ):
            c.recorrerPestanas,
        apple
            ? const SingleActivator(
                LogicalKeyboardKey.arrowLeft,
                meta: true,
                alt: true,
              )
            : const SingleActivator(
                LogicalKeyboardKey.pageUp,
                control: true,
              ): () =>
            c.recorrerPestanas(atras: true),
      },
      if (hayNota) ...{
        con(LogicalKeyboardKey.keyF, mayus: true): _alternarConcentracion,
        if (_concentracionActiva)
          const SingleActivator(LogicalKeyboardKey.escape):
              _alternarConcentracion,
        con(LogicalKeyboardKey.keyF): () =>
            _editor.currentState?.abrirBusqueda(),
        apple
            ? const SingleActivator(
                LogicalKeyboardKey.keyF,
                meta: true,
                alt: true,
              )
            : const SingleActivator(
                LogicalKeyboardKey.keyH,
                control: true,
              ): () =>
            _editor.currentState?.abrirBusqueda(reemplazar: true),
        const SingleActivator(LogicalKeyboardKey.f3): () =>
            _editor.currentState?.siguienteCoincidencia(),
        const SingleActivator(LogicalKeyboardKey.f3, shift: true): () =>
            _editor.currentState?.siguienteCoincidencia(anterior: true),
      },
      con(LogicalKeyboardKey.keyS): () => unawaited(c.guardarPendientes()),
    };
  }

  /// Los atajos viven en el árbol del foco. Si nada lo tiene —en el
  /// escritorio basta pulsar fuera de un texto—, las teclas no les llegan:
  /// aquí se atienden entonces.
  bool _teclaSinFoco(KeyEvent tecla) {
    if (!mounted || !c.cargada) return false;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    final foco = FocusManager.instance.primaryFocus;
    if (foco == _focoPantalla ||
        (foco?.ancestors.contains(_focoPantalla) ?? false)) {
      return false;
    }
    for (final atajo in _atajos().entries) {
      if (ShortcutActivator.isActivatedBy(atajo.key, tecla)) {
        atajo.value();
        return true;
      }
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _bovedaVisible = c.preferencias['mostrar_boveda'] != false;
    _inspector = c.preferencias['mostrar_detalles'] != false;
    final ancho = c.preferencias['ancho_boveda'];
    if (ancho is num && ancho.isFinite) {
      _anchoBoveda = ancho.toDouble().clamp(240, 480);
    }
    _sincronizacion.prepararCuenta();
    _calendario.prepararCuenta();
    _sincronizacion.alAvisar = (mensaje) {
      if (mounted) {
        mostrarAviso(
          context,
          mensaje,
          accion: accionRevisarConflictos(context, c),
        );
      }
    };
    if (c.cargada) unawaited(_sincronizacion.iniciar());
    if (c.archivosIgnorados.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _avisarIgnorados();
      });
    }
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_teclaSinFoco);
    VentanaEscritorio.instancia.antesDeCerrar = _guardarAntesDeCerrar;
  }

  /// Lo que no se pudo leer al abrir sigue en el disco: se dice dónde, para
  /// que se pueda revisar o restaurar desde una copia.
  void _avisarIgnorados() {
    final rutas = c.archivosIgnorados;
    mostrarAviso(
      context,
      t('No se han podido leer {cantidad} archivos de la bóveda.', {
        'cantidad': rutas.length,
      }),
      accion: SnackBarAction(
        label: t('Ver'),
        onPressed: () => showDialog<void>(
          context: context,
          builder: (contexto) => AlertDialog(
            scrollable: true,
            title: Text(t('Archivos sin leer')),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t(
                      'Notekat no los ha cambiado ni borrado. El resto de la bóveda se ha abierto con normalidad.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  SelectableText(rutas.join('\n')),
                ],
              ),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(contexto),
                child: Text(t('Cerrar')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _sincronizacion.dispose();
    _calendario.dispose();
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_teclaSinFoco);
    _focoPantalla.dispose();
    // Al abrir otra bóveda, la pantalla nueva ya ha puesto el suyo.
    if (VentanaEscritorio.instancia.antesDeCerrar == _guardarAntesDeCerrar) {
      VentanaEscritorio.instancia.antesDeCerrar = null;
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(c.guardarPendientes());
    switch (state) {
      case AppLifecycleState.resumed:
        _sincronizacion.alVolver();
      // Una ventana de escritorio minimizada sigue comprobando.
      case AppLifecycleState.paused:
        _sincronizacion.alOcultar();
      default:
    }
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    return await _guardarAntesDeCerrar()
        ? AppExitResponse.exit
        : AppExitResponse.cancel;
  }

  Future<bool> _guardarAntesDeCerrar() async {
    await c.guardarPendientes();
    if (c.estadoGuardado == EstadoGuardado.error) return false;
    await _sincronizacion.alCerrar();
    await c.guardarPendientes();
    return c.estadoGuardado != EstadoGuardado.error;
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _enInicio,
    onPopInvokedWithResult: (salida, _) {
      if (!salida) _retroceder();
    },
    child: _pantalla(context),
  );

  Widget _pantalla(BuildContext context) {
    if (!c.cargada) {
      return Scaffold(
        appBar: VentanaEscritorio.instancia.activa
            ? PreferredSize(
                preferredSize: const Size.fromHeight(
                  TemaAplicacion.altoCabecera,
                ),
                child: _barraSuperior(context, true),
              )
            : null,
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.folder_off_outlined, size: 36),
                SizedBox(height: 18),
                Text(t('No se ha podido leer tu bóveda.')),
                SizedBox(height: 12),
                SelectableText(
                  c.errorLectura ?? t('Abriendo notas…'),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 18),
                FilledButton(
                  onPressed: () async {
                    await c.inicializar();
                    if (mounted && c.cargada) {
                      unawaited(_sincronizacion.iniciar());
                    }
                  },
                  child: Text(t('Reintentar')),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return CallbackShortcuts(
      bindings: _atajos(),
      child: Focus(
        focusNode: _focoPantalla,
        autofocus: true,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final amplio = constraints.maxWidth >= 900;
            final mostrarBoveda =
                amplio && _modulo == 'notas' && _bovedaVisible;
            final anchoPestanas =
                amplio &&
                    _modulo == 'notas' &&
                    !c.mapaVisible &&
                    !_concentracionActiva &&
                    c.pestanasVerticales &&
                    c.notasAbiertas.isNotEmpty
                ? (constraints.maxWidth - 50 - (mostrarBoveda ? 246 : 1) - 440)
                      .clamp(0.0, 184.0)
                : 0.0;
            final inspectorAcoplable =
                amplio &&
                constraints.maxWidth >=
                    50 + anchoPestanas + (mostrarBoveda ? 246 : 0) + 243 + 440;
            final mostrarInspector =
                _modulo == 'notas' &&
                _inspector &&
                inspectorAcoplable &&
                c.notaSeleccionada != null &&
                !c.mapaVisible;
            // Reservar al menos 440 px para escribir y leer la nota.
            final maximoBoveda =
                (constraints.maxWidth -
                        50 -
                        anchoPestanas -
                        6 -
                        440 -
                        (mostrarInspector ? 243 : 0))
                    .clamp(240.0, 480.0);
            final anchoBoveda = _anchoBoveda.clamp(240.0, maximoBoveda);
            // Extractos, orden y etiquetas se ponen al día al dejar de escribir.
            final sidebar = EscuchaDiferida(
              controlador: c,
              construir: (_) => PanelBoveda(
                controller: c,
                mostrarCabecera: !amplio,
                alCrear: _crearNota,
                alAbrirDiaria: _abrirNotaDiaria,
                accionesNotas: _accionesNotas,
                accionesCarpeta: _accionesCarpeta,
                accionesColumna: _accionesColumna(),
                alMoverCarpeta: _moverCarpeta,
                alVaciarPapelera: _vaciarPapelera,
                sincronizacion: _sincronizacion,
                alAbrirOpciones: _abrirOpciones,
                alCrearCarpeta: _crearCarpeta,
                alImportar: _importarMarkdown,
                alSoltar: _importarSoltados,
                alSeleccionar: (nota) {
                  _estructura.currentState?.closeDrawer();
                  // Con una búsqueda escrita, la nota se abre donde aparece.
                  final coincidencia = _primeraCoincidencia(nota, c.busqueda);
                  if (coincidencia != null) {
                    _abrirEnPosicion(nota.id, coincidencia);
                    return;
                  }
                  setState(() => _modulo = 'notas');
                  c.seleccionarNota(nota.id);
                },
              ),
            );
            return Scaffold(
              key: _estructura,
              drawerEnableOpenDragGesture: !_concentracionActiva,
              drawer: amplio
                  ? null
                  : Drawer(width: 300, child: SafeArea(child: sidebar)),
              body: SafeArea(
                child: Column(
                  children: [
                    _barraSuperior(
                      context,
                      amplio,
                      anchoBoveda: anchoBoveda,
                      mostrarBoveda: mostrarBoveda,
                      mostrarInspector: mostrarInspector,
                      inspectorAcoplable: inspectorAcoplable,
                    ),
                    Divider(),
                    if (_operacionArchivo)
                      LinearProgressIndicator(minHeight: 2),
                    AvisoSoloLectura(controlador: c),
                    if (c.estadoGuardado == EstadoGuardado.error &&
                        !AmbitoControlEscritura.soloLectura(context))
                      MaterialBanner(
                        content: Text(
                          '${t('No se han guardado los últimos cambios.')} ${c.errorGuardado ?? ''}',
                          maxLines: 3,
                        ),
                        leading: Icon(Icons.cloud_off_rounded),
                        actions: [
                          TextButton(
                            onPressed: () => c.guardarPendientes(),
                            child: Text(t('Reintentar')),
                          ),
                        ],
                      ),
                    Expanded(
                      child: Row(
                        children: [
                          if (amplio)
                            Visibility(
                              visible: !_concentracionActiva,
                              maintainState: true,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _barraLateral(context),
                                  if (mostrarBoveda) ...[
                                    SizedBox(
                                      key: const Key('columna-boveda'),
                                      width: anchoBoveda,
                                      child: sidebar,
                                    ),
                                    SeparadorPanel(
                                      key: const Key('separador-boveda'),
                                      ancho: anchoBoveda,
                                      minimo: 240,
                                      maximo: maximoBoveda,
                                      alCambiar: (ancho) =>
                                          setState(() => _anchoBoveda = ancho),
                                      alTerminar: () => c.configurar(
                                        'ancho_boveda',
                                        _anchoBoveda,
                                      ),
                                    ),
                                  ] else
                                    VerticalDivider(width: 1),
                                  if (anchoPestanas > 0)
                                    SizedBox(
                                      width: anchoPestanas,
                                      child: _columnaPestanas(),
                                    ),
                                ],
                              ),
                            ),
                          Expanded(
                            // El editor, la lectura y los módulos muestran
                            // el texto: se reconstruyen en cada pulsación.
                            child: ListenableBuilder(
                              listenable: c,
                              builder: (context, _) => Column(
                                children: [
                                  if (_modulo == 'notas' &&
                                      !c.mapaVisible &&
                                      _soloEjemplos)
                                    _primerosPasos(context),
                                  Expanded(
                                    child: _modulo != 'notas'
                                        ? _panelModulo()
                                        : c.mapaVisible
                                        ? VistaMapa(controller: c)
                                        : c.notaSeleccionada == null
                                        ? _estadoVacio(context)
                                        : EditorNota(
                                            key: _editor,
                                            sinDistracciones:
                                                _concentracionActiva,
                                            nota: c.notaSeleccionada!,
                                            controller: c,
                                            alRenombrar: () => _renombrarNota(
                                              c.notaSeleccionada!,
                                            ),
                                            acciones: _accionesNotas([
                                              c.notaSeleccionada!,
                                            ]),
                                            compartir: BotonCompartir(
                                              key: _botonCompartir,
                                              formas: _formasCompartir(
                                                c.notaSeleccionada!,
                                              ),
                                            ),
                                          ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (mostrarInspector)
                            Visibility(
                              visible: !_concentracionActiva,
                              maintainState: true,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  VerticalDivider(width: 1),
                                  SizedBox(
                                    key: const Key('columna-detalles'),
                                    width: 242,
                                    child: EscuchaDiferida(
                                      controlador: c,
                                      construir: (_) => InspectorNota(
                                        alOcultar: _alternarInspector,
                                        controller: c,
                                        nota: c.notaSeleccionada!,
                                        alEncabezado: (offset) => _editor
                                            .currentState
                                            ?.irAEncabezado(offset),
                                        alMencion: _abrirEnPosicion,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (!amplio && !_concentracionActiva)
                      _navegacionMovil(context),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _barraLateral(BuildContext context) => Container(
    width: 50,
    color: TemaAplicacion.rail(context),
    padding: EdgeInsets.symmetric(vertical: 10),
    child: Column(
      children: [
        // Los módulos importados pueden ser muchos: si no caben, se desplazan
        // sin llevarse la ayuda ni las opciones.
        Expanded(
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context)
                .copyWith(scrollbars: false),
            child: SingleChildScrollView(
              child: Column(
                children: [
                  _botonLateral(
                    Icons.description_outlined,
                    t('Notas'),
                    _modulo == 'notas' && !c.mapaVisible,
                    () {
                      _cambiarModulo('notas');
                      c.mostrarMapa(false);
                    },
                  ),
                  SizedBox(height: 12),
                  _botonLateral(
                    Icons.search_rounded,
                    t('Abrir nota (Ctrl/Cmd+P)'),
                    false,
                    _aperturaRapida,
                  ),
                  if (c.pestanasAvanzadas) ...[
                    SizedBox(height: 12),
                    _botonLateral(
                      Icons.tab_outlined,
                      t('Pestañas'),
                      _modulo == 'pestanas',
                      () => _cambiarModulo('pestanas'),
                    ),
                  ],
                  SizedBox(height: 12),
                  _botonLateral(
                    Icons.hub_outlined,
                    t('Mapa de ideas'),
                    _modulo == 'notas' && c.mapaVisible,
                    () {
                      _cambiarModulo('notas');
                      c.mostrarMapa(true);
                    },
                  ),
                  SizedBox(height: 12),
                  _botonLateral(
                    Icons.checklist_rounded,
                    t('Tareas'),
                    _modulo == 'tareas',
                    () => _cambiarModulo('tareas'),
                  ),
                  if (c.casillasHabilitadas) ...[
                    SizedBox(height: 12),
                    _botonLateral(
                      Icons.fact_check_outlined,
                      t('Casillas'),
                      _modulo == 'casillas',
                      () => _cambiarModulo('casillas'),
                    ),
                  ],
                  if (c.calendarioHabilitado) ...[
                    SizedBox(height: 12),
                    _botonLateral(
                      Icons.calendar_month_outlined,
                      t('Calendario'),
                      _modulo == 'calendario',
                      () => _cambiarModulo('calendario'),
                    ),
                  ],
                  for (final instalado in c.modulosImportados) ...[
                    SizedBox(height: 12),
                    _botonLateral(
                      iconoModulo(instalado.modulo),
                      _tituloModulo(instalado),
                      _modulo == instalado.clave,
                      () => _cambiarModulo(instalado.clave),
                      clave: ValueKey('modulo-${instalado.clave}'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        SizedBox(height: 12),
        _botonLateral(
          Icons.help_outline_rounded,
          t('Ayuda y atajos'),
          false,
          _ayuda,
        ),
        SizedBox(height: 12),
        _botonLateral(
          Icons.settings_outlined,
          t('Opciones'),
          _modulo == 'opciones',
          () => _cambiarModulo('opciones'),
        ),
      ],
    ),
  );

  Widget _botonLateral(
    IconData icon,
    String tooltip,
    bool selected,
    VoidCallback onPressed, {
    Key? clave,
  }) => Container(
    key: clave,
    width: 38,
    height: 38,
    decoration: BoxDecoration(
      color: selected
          ? Theme.of(context).colorScheme.primary.withValues(alpha: .15)
          : null,
      borderRadius: BorderRadius.circular(10),
    ),
    child: IconButton(
      tooltip: t(tooltip),
      onPressed: onPressed,
      style: IconButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      icon: Icon(
        icon,
        size: 20,
        color: selected ? Theme.of(context).colorScheme.primary : null,
      ),
      padding: EdgeInsets.zero,
    ),
  );

  /// El guardado correcto es discreto; un fallo se nombra junto al icono.
  /// Escucha solo el estado del guardado, que cambia en cada pulsación.
  Widget _indicadorGuardado() => ValueListenableBuilder(
    valueListenable: c.avisosGuardado,
    builder: (context, _, _) => _iconoGuardado(context),
  );

  Widget _iconoGuardado(BuildContext context) {
    final estado = t(switch (c.estadoGuardado) {
      EstadoGuardado.guardado => 'Guardado',
      EstadoGuardado.guardando => 'Guardando…',
      EstadoGuardado.error => 'Sin guardar',
    });
    final error = c.estadoGuardado == EstadoGuardado.error;
    final color = error
        ? Theme.of(context).colorScheme.error
        : c.estadoGuardado == EstadoGuardado.guardando
        ? TemaAplicacion.tenue(context)
        : TemaAplicacion.exito(context);
    return Tooltip(
      message: estado,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              error
                  ? Icons.error_outline
                  : c.estadoGuardado == EstadoGuardado.guardando
                  ? Icons.more_horiz
                  : Icons.check_circle_outline,
              semanticLabel: estado,
              size: 15,
              color: color,
            ),
            if (error) ...[
              const SizedBox(width: 6),
              Text(
                estado,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _alternarConcentracion() {
    if (_modulo != 'notas' || c.mapaVisible || c.notaSeleccionada == null) {
      return;
    }
    _estructura.currentState?.closeDrawer();
    setState(() => _sinDistracciones = !_sinDistracciones);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _editor.currentState?.enfocarContenido();
    });
  }

  Widget _barraConcentracion(BuildContext context) => SizedBox(
    key: const Key('cabecera-concentracion'),
    height: TemaAplicacion.altoCabecera,
    child: Row(
      children: [
        Expanded(
          child: ZonaArrastreVentana(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  c.notaSeleccionada!.titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: TemaAplicacion.tenue(context),
                  ),
                ),
              ),
            ),
          ),
        ),
        _indicadorGuardado(),
        if (!c.notaSeleccionada!.eliminada)
          IconButton(
            tooltip: t(c.modoEditor == ModoEditor.leer ? 'Editar' : 'Leer'),
            onPressed: () {
              c.cambiarModoEditor(
                c.modoEditor == ModoEditor.leer
                    ? ModoEditor.editar
                    : ModoEditor.leer,
              );
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _editor.currentState?.enfocarContenido();
              });
            },
            icon: Icon(
              c.modoEditor == ModoEditor.leer
                  ? Icons.edit_outlined
                  : Icons.chrome_reader_mode_outlined,
              size: 18,
            ),
          ),
        Tooltip(
          message: t('Salir del modo sin distracciones (Esc)'),
          child: TextButton.icon(
            key: const Key('salir-concentracion'),
            onPressed: _alternarConcentracion,
            icon: const Icon(Icons.center_focus_weak, size: 18),
            label: Text(t('Salir')),
          ),
        ),
        if (VentanaEscritorio.instancia.activa) const ControlesVentana(),
      ],
    ),
  );

  void _alternarBoveda() {
    setState(() => _bovedaVisible = !_bovedaVisible);
    c.configurar('mostrar_boveda', _bovedaVisible);
  }

  void _alternarInspector() {
    setState(() => _inspector = !_inspector);
    c.configurar('mostrar_detalles', _inspector);
  }

  Widget _listaPestanas({
    bool vertical = false,
    ValueChanged<String>? alSeleccionar,
  }) {
    // Fijar, agrupar y plegar son del plugin de pestañas avanzadas.
    final avanzadas = c.pestanasAvanzadas;
    return PestanasNotas(
      notas: c.notasAbiertas,
      seleccionada: c.notaSeleccionada?.id,
      alSeleccionar: alSeleccionar ?? c.seleccionarNota,
      alCerrar: c.cerrarPestana,
      alColocar: (nota, detrasDe, grupo) =>
          c.colocarPestana(nota, detrasDe: detrasDe, grupo: grupo),
      alCerrarOtras: c.cerrarOtrasPestanas,
      alCerrarDerecha: c.cerrarPestanasALaDerecha,
      vertical: vertical,
      grupoDe: avanzadas ? c.grupoDePestana : null,
      fijada: avanzadas ? c.pestanaFijada : null,
      alFijar: avanzadas
          ? (nota, fijada) => c.fijarPestana(nota, fijada: fijada)
          : null,
      destinos: avanzadas ? (nota) => destinosGrupo(context, c, nota) : null,
      alPlegarGrupo: avanzadas ? (grupo) => c.plegarGrupoPestanas(grupo) : null,
      accionesGrupo: avanzadas
          ? (grupo) => accionesGrupo(context, c, grupo, vertical: vertical)
          : null,
    );
  }

  Widget _columnaPestanas() => DecoratedBox(
    decoration: BoxDecoration(
      color: TemaAplicacion.sidebar(context),
      border: Border(right: BorderSide(color: Theme.of(context).dividerColor)),
    ),
    child: Column(
      children: [
        ListTile(
          dense: true,
          title: Text(t('Pestañas')),
          trailing: IconButton(
            tooltip: t('Organizar pestañas'),
            icon: const Icon(Icons.tune, size: 18),
            onPressed: () => _cambiarModulo('pestanas'),
          ),
        ),
        Expanded(child: _listaPestanas(vertical: true)),
      ],
    ),
  );

  Future<void> _mostrarPestanasVerticales() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (hoja) => FractionallySizedBox(
      heightFactor: .68,
      child: SafeArea(
        child: ListenableBuilder(
          listenable: c,
          builder: (_, _) => Column(
            children: [
              ListTile(
                title: Text(t('Pestañas')),
                trailing: IconButton(
                  tooltip: t('Organizar pestañas'),
                  icon: const Icon(Icons.tune),
                  onPressed: () {
                    Navigator.pop(hoja);
                    _cambiarModulo('pestanas');
                  },
                ),
              ),
              Expanded(
                child: _listaPestanas(
                  vertical: true,
                  alSeleccionar: (id) {
                    c.seleccionarNota(id);
                    Navigator.pop(hoja);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _barraSuperior(
    BuildContext context,
    bool amplio, {
    double anchoBoveda = 256,
    bool mostrarBoveda = false,
    bool mostrarInspector = false,
    bool inspectorAcoplable = false,
  }) {
    final conPestanas =
        _modulo == 'notas' && !c.mapaVisible && c.notasAbiertas.isNotEmpty;
    final escritorio = VentanaEscritorio.instancia.activa;
    if (_concentracionActiva) return _barraConcentracion(context);
    return SizedBox(
      key: const Key('cabecera-espacio'),
      height: amplio ? TemaAplicacion.altoCabecera : 44,
      child: Row(
        children: [
          if (amplio && _modulo == 'notas')
            SizedBox(
              width: 50,
              child: IconButton(
                tooltip: t(
                  _bovedaVisible ? 'Ocultar bóveda' : 'Mostrar bóveda',
                ),
                isSelected: mostrarBoveda,
                icon: const Icon(Icons.vertical_split_outlined, size: 18),
                selectedIcon: Icon(
                  Icons.vertical_split,
                  size: 18,
                  color: Theme.of(context).colorScheme.primary,
                ),
                onPressed: _alternarBoveda,
              ),
            ),
          if (!amplio)
            IconButton(
              tooltip: t('Abrir bóveda'),
              icon: const Icon(Icons.menu_rounded),
              onPressed: () => _estructura.currentState?.openDrawer(),
            ),
          if (mostrarBoveda)
            SizedBox(
              width: anchoBoveda + 6,
              child: CabeceraBoveda(
                compacta: true,
                alCrear: _crearNota,
                alAbrirDiaria: _abrirNotaDiaria,
              ),
            ),
          Expanded(
            child: conPestanas && !c.pestanasVerticales
                ? _listaPestanas()
                : conPestanas && !amplio
                ? Tooltip(
                    message: t('Ver pestañas'),
                    child: InkWell(
                      onTap: _mostrarPestanasVerticales,
                      child: Row(
                        children: [
                          const Icon(Icons.expand_more, size: 18),
                          Expanded(
                            child: Text(
                              c.notaSeleccionada?.titulo ?? t('Pestañas'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ZonaArrastreVentana(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          conPestanas && c.pestanasVerticales
                              ? c.notaSeleccionada?.titulo ?? t('Pestañas')
                              : t(
                                  _modulo == 'notas'
                                      ? c.mapaVisible
                                            ? 'Mapa de ideas'
                                            : 'Notas'
                                      : _modulosDisponibles[_modulo] ?? 'Notas',
                                ),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
          if (conPestanas && !mostrarBoveda)
            IconButton(
              tooltip: t('Nueva nota'),
              onPressed: _crearNota,
              icon: const Icon(Icons.add, size: 18),
            ),
          if (conPestanas && escritorio)
            const ZonaArrastreVentana(
              child: SizedBox(
                key: Key('arrastre-cabecera'),
                width: 64,
                height: double.infinity,
              ),
            ),
          _indicadorGuardado(),
          if (_modulo == 'notas' &&
              !c.mapaVisible &&
              c.notaSeleccionada != null)
            IconButton(
              tooltip: t(
                mostrarInspector ? 'Ocultar detalles' : 'Mostrar detalles',
              ),
              isSelected: mostrarInspector,
              onPressed: inspectorAcoplable
                  ? _alternarInspector
                  : _mostrarDetalles,
              icon: const Icon(Icons.view_sidebar_outlined, size: 18),
              selectedIcon: Icon(
                Icons.view_sidebar,
                size: 18,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          if (_modulo == 'notas' &&
              !c.mapaVisible &&
              c.notaSeleccionada != null)
            IconButton(
              key: const Key('activar-concentracion'),
              tooltip: t('Modo sin distracciones (Ctrl/Cmd+Mayús+F)'),
              onPressed: _alternarConcentracion,
              icon: const Icon(Icons.center_focus_strong, size: 18),
            ),
          if (escritorio) const ControlesVentana(),
        ],
      ),
    );
  }

  Widget _botonRotulado({
    required Key clave,
    required IconData icono,
    required String texto,
    required String descripcion,
    required VoidCallback alPulsar,
  }) => Tooltip(
    message: descripcion,
    child: InkWell(
      key: clave,
      onTap: alPulsar,
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icono, size: 22),
              const SizedBox(height: 2),
              Text(
                texto,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _navegacionMovil(BuildContext context) {
    final primario = Theme.of(context).colorScheme.primary;
    final enMapa = _modulo == 'notas' && c.mapaVisible;
    return ColoredBox(
      color: TemaAplicacion.sidebar(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Divider(),
          SizedBox(
            height: 56,
            child: Row(
              // Cuatro huecos iguales: en 320 px y en alemán los nombres se
              // recortan en vez de desbordar la barra.
              children: [
                // Las dos acciones de siempre, con su nombre: buscar aquí es
                // buscar entre las notas, no dentro de la abierta.
                Expanded(
                  child: Center(
                    child: _botonRotulado(
                      clave: const Key('movil-nueva'),
                      icono: Icons.note_add_outlined,
                      texto: t('Nueva'),
                      descripcion: t('Nueva nota'),
                      alPulsar: _crearNota,
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: _botonRotulado(
                      clave: const Key('movil-buscar'),
                      icono: Icons.search_rounded,
                      texto: t('Buscar notas'),
                      descripcion: t('Buscar notas'),
                      alPulsar: _aperturaRapida,
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: IconButton(
                      tooltip: t('Mapa de ideas'),
                      isSelected: enMapa,
                      onPressed: () {
                        _cambiarModulo('notas');
                        c.mostrarMapa(!c.mapaVisible);
                      },
                      icon: Icon(Icons.hub_outlined, size: 22),
                      selectedIcon: Icon(Icons.hub, size: 22, color: primario),
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: PopupMenuButton<String>(
                      tooltip: t('Módulos'),
                      icon: Icon(Icons.apps_rounded, size: 22),
                      initialValue: _modulosDisponibles.containsKey(_modulo)
                          ? _modulo
                          : 'notas',
                      onSelected: _cambiarModulo,
                      itemBuilder: (_) => _modulosDisponibles.entries
                          .map(
                            (entrada) => PopupMenuItem(
                              value: entrada.key,
                              child: Text(t(entrada.value)),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static final _idsEjemplo = {
    for (final nota in bovedaBienvenida().notas) nota.id,
  };

  /// La bóveda recién estrenada: solo están las notas de ejemplo.
  bool get _soloEjemplos =>
      c.notaSeleccionada?.id == 'welcome' &&
      c.todasLasNotas.every((nota) => _idsEjemplo.contains(nota.id));

  /// Lo primero que se ve en una bóveda nueva, antes del texto de
  /// bienvenida: empezar a escribir o curiosear los ejemplos.
  Widget _primerosPasos(BuildContext context) {
    final tema = Theme.of(context);
    return Container(
      key: const Key('primeros-pasos'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      decoration: BoxDecoration(
        color: tema.colorScheme.primary.withValues(alpha: .06),
        border: Border(bottom: BorderSide(color: tema.dividerColor)),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilledButton.icon(
            onPressed: _crearNota,
            icon: const Icon(Icons.edit_note, size: 20),
            label: Text(t('Crear mi primera nota')),
          ),
          OutlinedButton.icon(
            onPressed: () {
              c.cambiarFiltro(
                FiltroNotas.todas,
                enCarpeta: c.notaSeleccionada?.carpeta,
              );
              if (MediaQuery.sizeOf(context).width < 900) {
                _estructura.currentState?.openDrawer();
              }
            },
            icon: const Icon(Icons.auto_stories_outlined, size: 20),
            label: Text(t('Ver ejemplos')),
          ),
        ],
      ),
    );
  }

  Widget _estadoVacio(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const LogotipoNotekat(tamano: 56),
          SizedBox(height: 24),
          Text(
            t('Espacio para tu próxima idea.'),
            textAlign: TextAlign.center,
            style: TemaAplicacion.tituloPagina.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          SizedBox(height: 10),
          Text(
            t('Abre una nota o empieza una nueva historia.'),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: TemaAplicacion.tenue(context),
              fontSize: 14,
            ),
          ),
          SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _crearNota,
            icon: Icon(Icons.add, size: 18),
            label: Text(t('Crear una nota')),
          ),
          SizedBox(height: 16),
          Text(
            t('Ctrl / Cmd + P para abrir una nota'),
            style: TextStyle(
              fontSize: 12,
              color: TemaAplicacion.tenue(context),
            ),
          ),
        ],
      ),
    ),
  );

  void _crearNota({String? enCarpeta, String? titulo, String contenido = ''}) {
    _cambiarModulo('notas');
    _estructura.currentState?.closeDrawer();
    if (enCarpeta != null) c.desplegarCarpeta(enCarpeta);
    final nota = c.crearNota(
      titulo: titulo,
      contenido: contenido,
      enCarpeta: enCarpeta,
    );
    // Se crea para escribir: lo primero que se teclee va al cuerpo.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted && c.notaSeleccionada?.id == nota.id) {
          _editor.currentState?.escribirAlFinal();
        }
      })
      ..ensureVisualUpdate();
  }

  void _abrirNotaDiaria() {
    _cambiarModulo('notas');
    _estructura.currentState?.closeDrawer();
    final nota = c.abrirNotaDiaria();
    // Se abre para apuntar algo: el cursor espera al final.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && c.notaSeleccionada?.id == nota.id) {
        _editor.currentState?.escribirAlFinal();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Los módulos que se pueden abrir, con su nombre. Los importados ya lo
  /// traen en el idioma de la aplicación.
  Map<String, String> get _modulosDisponibles => {
    'notas': 'Notas',
    if (c.pestanasAvanzadas) 'pestanas': 'Pestañas',
    'tareas': 'Tareas',
    if (c.casillasHabilitadas) 'casillas': 'Casillas',
    if (c.calendarioHabilitado) 'calendario': 'Calendario',
    for (final instalado in c.modulosImportados)
      instalado.clave: _tituloModulo(instalado),
    'opciones': 'Opciones',
  };

  String _tituloModulo(ModuloInstalado instalado) =>
      instalado.modulo.tituloEn(GestorIdiomas.instancia.actual);

  /// El módulo importado que está a la vista, si lo hay y sigue activo.
  ModuloInstalado? get _moduloImportado =>
      _modulo.startsWith(ModuloInstalado.prefijo)
      ? c.modulosImportados.where((m) => m.clave == _modulo).firstOrNull
      : null;

  /// Pide el título y abre la nota nueva del módulo en el editor.
  Future<void> _crearNotaDeModulo(ModuloInstalado instalado) =>
      _dialogoNombre('Nueva nota', '', 'Título de la nota', (titulo) {
        c.crearNotaDeModulo(instalado, titulo);
        _cambiarModulo('notas');
        return null;
      });

  void _verAlrededor(Nota nota) {
    _cambiarModulo('notas');
    c.mostrarMapaAlrededor(nota.id);
  }

  /// Dónde aparece por primera vez en el cuerpo alguna palabra de la
  /// búsqueda, sin distinguir tildes ni mayúsculas.
  static int? _primeraCoincidencia(Nota nota, String busqueda) {
    final palabras = claveBusqueda(busqueda)
        .split(RegExp(r'\s+'))
        .where((palabra) => palabra.isNotEmpty);
    if (palabras.isEmpty) return null;
    final cuerpo = claveBusqueda(nota.contenido);
    final posiciones = [
      for (final palabra in palabras)
        if (cuerpo.indexOf(palabra) case final lugar when lugar >= 0) lugar,
    ];
    return posiciones.isEmpty ? null : posiciones.reduce(min);
  }

  void _abrirEnPosicion(String notaId, int offset) {
    _cambiarModulo('notas');
    c.seleccionarNota(notaId);
    // Una línea concreta solo se señala en el texto; Dividir lo conserva.
    if (c.modoEditor == ModoEditor.leer) c.cambiarModoEditor(ModoEditor.editar);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _editor.currentState?.irAEncabezado(offset);
    });
  }

  void _cambiarModulo(String modulo) {
    _estructura.currentState?.closeDrawer();
    setState(() {
      if (modulo == 'opciones' && _modulo != modulo) {
        _seccionOpciones = 'apariencia';
      }
      _modulo = modulo;
      if (modulo != 'notas') _sinDistracciones = false;
    });
  }

  void _abrirOpciones(String seccion) {
    _cambiarModulo('opciones');
    setState(() {
      _seccionOpciones = seccion;
      _aperturasOpciones++;
    });
  }

  Future<void> _crearTarea() async {
    final titulo = await showDialog<String>(
      context: context,
      builder: (_) => DialogoTexto(titulo: t('Nueva tarea')),
    );
    if (titulo == null || !mounted) return;
    c.anadirTarea(titulo);
    _estructura.currentState?.closeDrawer();
    mostrarAviso(
      context,
      t('Tarea añadida.'),
      accion: SnackBarAction(
        label: t('Ver tareas'),
        onPressed: () => _cambiarModulo('tareas'),
      ),
    );
  }

  Future<void> _crearTareaDeNota(Nota nota) async {
    final creada = await showDialog<bool>(
      context: context,
      builder: (_) =>
          DialogoTarea(controlador: c, titulo: nota.titulo, notas: [nota.id]),
    );
    if (creada != true || !mounted) return;
    mostrarAviso(
      context,
      t('Tarea añadida.'),
      accion: SnackBarAction(
        label: t('Ver tareas'),
        onPressed: () => _cambiarModulo('tareas'),
      ),
    );
  }

  List<Widget> _accionesColumna() => [
    MenuItemButton(
      leadingIcon: const Icon(Icons.note_add_outlined, size: 18),
      onPressed: _crearNota,
      child: Text(t('Nueva nota')),
    ),
    MenuItemButton(
      leadingIcon: const Icon(Icons.today_outlined, size: 18),
      onPressed: _abrirNotaDiaria,
      child: Text(t('Nota de hoy')),
    ),
    ..._accionesPlantilla(),
    ..._accionesCrear(dentroDe: c.carpeta ?? ''),
    if (c.notas.any((nota) => nota.eliminada)) ...[
      const Divider(),
      MenuItemButton(
        leadingIcon: const Icon(Icons.delete_forever_outlined, size: 18),
        onPressed: _vaciarPapelera,
        child: Text(t('Vaciar papelera')),
      ),
    ],
    const Divider(),
    MenuItemButton(
      leadingIcon: const Icon(Icons.workspaces_outlined, size: 18),
      onPressed: () => crearEspacio(context, c),
      child: Text(t('Nuevo espacio')),
    ),
    MenuItemButton(
      leadingIcon: const Icon(Icons.file_upload_outlined, size: 18),
      onPressed: _importarMarkdown,
      child: Text(t('Importar Markdown')),
    ),
    MenuItemButton(
      key: const Key('importar-carpeta'),
      leadingIcon: const Icon(Icons.drive_folder_upload_outlined, size: 18),
      onPressed: _importarCarpeta,
      child: Text(
        t(puedeImportarCarpeta ? 'Importar carpeta' : 'Importar carpeta (ZIP)'),
      ),
    ),
  ];

  /// Plantillas de los plugins importados.
  List<Widget> _accionesPlantilla({String? enCarpeta}) {
    final plantillas = PluginsInstalados.aportes(
      c.preferencias,
      TipoAporte.plantilla,
    );
    if (plantillas.isEmpty) return const [];
    return [
      SubmenuButton(
        leadingIcon: const Icon(Icons.extension_outlined, size: 18),
        menuChildren: [
          for (final (aporte, texto) in plantillas)
            MenuItemButton(
              onPressed: () => _crearNota(
                enCarpeta: enCarpeta,
                titulo: aporte.titulo,
                contenido: rellenar(
                  texto,
                  DateTime.now(),
                  titulo: aporte.titulo,
                ),
              ),
              child: Text(aporte.titulo),
            ),
        ],
        child: Text(t('Nueva nota con plantilla')),
      ),
    ];
  }

  /// Una carpeta nueva queda dentro de aquella desde la que se crea.
  List<Widget> _accionesCrear({String dentroDe = ''}) => [
    MenuItemButton(
      leadingIcon: const Icon(Icons.create_new_folder_outlined, size: 18),
      onPressed: () =>
          _crearCarpeta(dentroDe: RutaCarpeta.esRuta(dentroDe) ? dentroDe : ''),
      child: Text(t('Nueva carpeta')),
    ),
    MenuItemButton(
      leadingIcon: const Icon(Icons.add_task, size: 18),
      onPressed: _crearTarea,
      child: Text(t('Nueva tarea')),
    ),
  ];

  Widget _panelModulo() => switch (_modulo) {
    'pestanas' when c.pestanasAvanzadas => PanelPestanas(
      controlador: c,
      alAbrir: (id) {
        c.seleccionarNota(id);
        _cambiarModulo('notas');
      },
    ),
    'tareas' when c.planificacionHabilitada => PanelPlanificacion(
      key: ValueKey('plan-${c.espacioActivo}'),
      controlador: c,
      alAbrirNota: (id) {
        c.seleccionarNota(id);
        _cambiarModulo('notas');
      },
      alAbrirAjustes: () => _abrirOpciones('planificacion'),
    ),
    'tareas' => PanelTareas(controlador: c),
    'casillas' when c.casillasHabilitadas => PanelCasillas(
      controlador: c,
      alAbrirNota: _abrirEnPosicion,
    ),
    'calendario' when c.calendarioHabilitado => PanelCalendario(
      controlador: c,
      gestor: _calendario,
      alAbrirAjustes: () => _abrirOpciones('calendario'),
    ),
    _ when _moduloImportado != null => PanelModuloPlugin(
      key: ValueKey('$_modulo-${c.espacioActivo}'),
      controlador: c,
      instalado: _moduloImportado!,
      alAbrirNota: (id) {
        c.seleccionarNota(id);
        _cambiarModulo('notas');
      },
      alCrear: () => _crearNotaDeModulo(_moduloImportado!),
      accionesNota: (nota) => _accionesNotas([nota]),
    ),
    'opciones' => PanelOpciones(
      key: ValueKey('opciones-$_aperturasOpciones'),
      controlador: c,
      sincronizacion: _sincronizacion,
      calendario: _calendario,
      ubicacion: widget.ubicacion,
      alAbrirBoveda: widget.alAbrirBoveda,
      seccionInicial: _seccionOpciones,
      alAbrirNotas: () => _cambiarModulo('notas'),
      alAbrirModulo: _cambiarModulo,
    ),
    _ => _estadoVacio(context),
  };

  Future<void> _crearCarpeta({String dentroDe = ''}) => _dialogoNombre(
    'Nueva carpeta',
    '',
    'Nombre de la carpeta',
    (nombre) => c.anadirCarpeta(nombre, dentroDe: dentroDe),
  );

  void _moverCarpeta(String carpeta, String destino) {
    final error = c.moverCarpeta(carpeta, destino);
    if (error != null) _mensaje(t(error));
  }

  /// Ruta elegida, vacía para la raíz, o nula si se cancela.
  Future<String?> _elegirCarpeta(
    String titulo, {
    required String raiz,
    bool Function(String carpeta)? admite,
    List<String>? carpetas,
    Map<String, Object> valores = const {},
  }) => showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(t(titulo, valores)),
      children: [
        for (final carpeta in ['', ...(carpetas ?? c.carpetas)])
          if (admite == null || admite(carpeta))
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, carpeta),
              child: Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  carpeta.isEmpty
                      ? 0
                      : 18.0 * RutaCarpeta.nivel(carpeta).clamp(0, 6),
                  8,
                  0,
                  8,
                ),
                child: Row(
                  children: [
                    Icon(
                      carpeta.isEmpty
                          ? Icons.home_outlined
                          : Icons.folder_outlined,
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        carpeta.isEmpty ? t(raiz) : RutaCarpeta.nombre(carpeta),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ],
    ),
  );

  Future<void> _elegirDestinoCarpeta(String carpeta) async {
    final destino = await _elegirCarpeta(
      'Mover carpeta',
      raiz: 'Raíz',
      admite: (otra) =>
          !RutaCarpeta.contiene(carpeta, otra) &&
          otra != RutaCarpeta.padre(carpeta) &&
          RutaCarpeta.esRuta(otra),
    );
    if (destino != null) _moverCarpeta(carpeta, destino);
  }

  Future<void> _renombrarNota(Nota nota) async {
    await _dialogoNombre(
      'Renombrar nota',
      nota.titulo,
      'Título de la nota',
      (value) => c.renombrarNota(nota.id, value),
    );
  }

  Future<void> _dialogoNombre(
    String title,
    String initial,
    String label,
    String? Function(String) save,
  ) async {
    final text = TextEditingController(text: initial);
    text.selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        String? error;
        return StatefulBuilder(
          builder: (context, update) {
            void submit() {
              final message = save(text.text);
              if (message == null) {
                Navigator.pop(dialogContext);
              } else {
                update(() => error = message);
              }
            }

            return AlertDialog(
              title: Text(t(title)),
              content: SizedBox(
                width: 350,
                child: TextField(
                  controller: text,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: t(label),
                    errorText: error == null ? null : t(error!),
                    suffixIcon: BotonEmoticono(texto: text),
                  ),
                  onSubmitted: (_) => submit(),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text(t('Cancelar')),
                ),
                FilledButton(onPressed: submit, child: Text(t('Guardar'))),
              ],
            );
          },
        );
      },
    );
    // La transición de la ruta puede seguir utilizando el controlador.
    await Future<void>.delayed(Duration(milliseconds: 300));
    text.dispose();
  }

  Future<void> _moverNotas(List<Nota> notas) async {
    final destino = await _elegirCarpeta(
      'Mover a carpeta',
      raiz: 'Sin carpeta',
    );
    if (destino == null) return;
    c.moverNotas(notas.map((nota) => nota.id), destino);
    // Que no desaparezcan dentro de una carpeta plegada.
    if (destino.isNotEmpty) c.desplegarCarpeta(destino);
  }

  Future<void> _eliminarDefinitivamente(List<String> ids) async {
    if (ids.isEmpty) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: Text(t('Eliminar definitivamente')),
        content: Text(
          ids.length == 1
              ? t(
                  'Se eliminará «{titulo}» y su historial. No se puede deshacer y, si sincronizas, también desaparecerá de tus otros dispositivos.',
                  {'titulo': c.notaPorId(ids.single)?.titulo ?? ''},
                )
              : t(
                  'Se eliminarán {cantidad} notas y su historial. No se puede deshacer y, si sincronizas, también desaparecerán de tus otros dispositivos.',
                  {'cantidad': ids.length},
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(contexto, false),
            child: Text(t('Cancelar')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(contexto).colorScheme.error,
              foregroundColor: Theme.of(contexto).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(contexto, true),
            child: Text(t('Eliminar')),
          ),
        ],
      ),
    );
    if (confirmar == true) c.eliminarDefinitivamente(ids);
  }

  void _vaciarPapelera() => _eliminarDefinitivamente([
    for (final nota in c.notas)
      if (nota.eliminada) nota.id,
  ]);

  /// Los espacios a los que se puede llevar algo desde este.
  List<Espacio> get _otrosEspacios => [
    for (final espacio in c.espacios)
      if (espacio.id != c.espacioActivo && c.espacioDisponible(espacio.id))
        espacio,
  ];

  Widget _menuOtroEspacio(ValueChanged<Espacio> alElegir) => SubmenuButton(
    leadingIcon: const Icon(Icons.workspaces_outlined, size: 18),
    menuChildren: [
      for (final espacio in _otrosEspacios)
        MenuItemButton(
          leadingIcon: Icon(iconoEspacio(espacio), size: 18),
          onPressed: () => alElegir(espacio),
          child: Text(nombreEspacio(espacio)),
        ),
    ],
    child: Text(t('Mover a otro espacio')),
  );

  /// Carpeta de otro espacio, vacía para su raíz, o nula si se cancela. Si
  /// allí no hay carpetas, no hace falta preguntar.
  Future<String?> _carpetaEnEspacio(Espacio destino, {required String raiz}) {
    final carpetas = c.carpetasDe(destino.id);
    if (carpetas.isEmpty) return Future.value('');
    return _elegirCarpeta(
      'Mover a «{espacio}»',
      raiz: raiz,
      carpetas: carpetas,
      valores: {'espacio': nombreEspacio(destino)},
    );
  }

  Future<void> _moverAEspacio(List<String> ids, Espacio destino) async {
    final carpeta = await _carpetaEnEspacio(destino, raiz: 'Sin carpeta');
    if (carpeta == null || !mounted) return;
    c.moverNotasAEspacio(ids, destino.id, carpeta: carpeta);
    mostrarAviso(
      context,
      t('Movido a «{espacio}».', {'espacio': nombreEspacio(destino)}),
      accion: SnackBarAction(
        label: t('Abrir'),
        onPressed: () => c.seleccionarNota(ids.first),
      ),
    );
  }

  Future<void> _moverCarpetaAEspacio(String carpeta, Espacio destino) async {
    final dentroDe = await _carpetaEnEspacio(destino, raiz: 'Raíz');
    if (dentroDe == null || !mounted) return;
    final error = c.moverCarpetaAEspacio(
      carpeta,
      destino.id,
      dentroDe: dentroDe,
    );
    if (error != null) return _mensaje(t(error));
    mostrarAviso(
      context,
      t('Movido a «{espacio}».', {'espacio': nombreEspacio(destino)}),
      accion: SnackBarAction(
        label: t('Abrir'),
        onPressed: () => c.cambiarEspacio(destino.id),
      ),
    );
  }

  /// Enseña el archivo Markdown de la nota en el gestor de archivos. Antes
  /// se guarda, para que exista y tenga lo último.
  Future<void> _abrirUbicacion(Nota nota) async {
    final ruta = rutaArchivoNota(c.repositorio, nota);
    if (ruta == null) return;
    await c.guardarPendientes();
    final abierta = await mostrarEnCarpeta(ruta);
    if (!abierta && mounted) {
      _mensaje(
        '${t('No se ha podido abrir la carpeta. El archivo está en:')}\n$ruta',
      );
    }
  }

  /// `[[Título]]` es lo que enlaza una nota desde otra: el aviso lo enseña,
  /// porque fuera de Notekat ese texto no dice nada.
  void _copiarEnlace(Nota nota) {
    final enlace = '[[${nota.titulo}]]';
    Clipboard.setData(ClipboardData(text: enlace));
    _estructura.currentState?.closeDrawer();
    _mensaje(
      t('Copiado {enlace}. Pégalo en otra nota para enlazarla con esta.', {
        'enlace': enlace,
      }),
    );
  }

  /// Maneras de sacar una nota de Notekat. Donde hay hoja de compartir, la del
  /// sistema, con el texto o con un archivo exportado; donde no (Linux y
  /// algunos navegadores), el portapapeles y el correo.
  List<FormaCompartir> _formasCompartir(Nota nota) {
    final id = nota.id;
    final compartidor = Compartidor.instancia;
    if (!compartidor.conHoja) {
      return [
        FormaCompartir(
          'copiar',
          Icons.copy_all_outlined,
          t('Copiar el texto'),
          t('Copiar el texto de la nota'),
          () => _copiarTexto(id),
        ),
        FormaCompartir(
          'correo',
          Icons.mail_outline,
          t('Enviar por correo'),
          t('Enviar la nota por correo'),
          () => _enviarPorCorreo(id),
        ),
      ];
    }
    return [
      FormaCompartir(
        'texto',
        Icons.notes,
        t('Texto'),
        t('Compartir el texto de la nota'),
        () => _compartirTexto(id),
      ),
      if (compartidor.conArchivos && c.exportacionHabilitada)
        for (final formato in FormatoExportacion.values)
          FormaCompartir(
            formato.name,
            Icons.insert_drive_file_outlined,
            // Si saldrá un ZIP (por los adjuntos), lo dice antes.
            t('Archivo {formato}', {
              'formato': RegistroPlugins.exportacion.etiquetaFormato(formato, [
                nota,
              ], adjuntos: c.adjuntos),
            }),
            t('Compartir la nota como archivo {formato}', {
              'formato': RegistroPlugins.exportacion.etiquetaFormato(formato, [
                nota,
              ], adjuntos: c.adjuntos),
            }),
            () => _compartirArchivo(id, formato),
          ),
    ];
  }

  /// En iPad y en Mac la hoja sale del botón de compartir; si no está a la
  /// vista, del centro de la ventana.
  Rect _origenCompartir() {
    final boton = _botonCompartir.currentContext?.findRenderObject();
    if (boton is RenderBox && boton.attached && boton.hasSize) {
      return boton.localToGlobal(Offset.zero) & boton.size;
    }
    return Rect.fromCenter(
      center: MediaQuery.sizeOf(context).center(Offset.zero),
      width: 1,
      height: 1,
    );
  }

  /// Resolver por identificador recoge lo último escrito en el editor.
  String? _textoCompartible(String id) {
    final nota = c.notaPorId(id);
    return nota == null ? null : textoCompartible(nota, c.adjuntosDe(nota));
  }

  Future<void> _compartirTexto(String id) async {
    final nota = c.notaPorId(id);
    final texto = _textoCompartible(id);
    if (nota == null || texto == null) return;
    _estructura.currentState?.closeDrawer();
    try {
      await Compartidor.instancia.texto(
        texto,
        titulo: nota.titulo,
        origen: _origenCompartir(),
      );
    } catch (error) {
      _mensaje('${t('No se ha podido compartir.')} $error');
    }
  }

  Future<void> _compartirArchivo(String id, FormatoExportacion formato) async {
    final nota = c.notaPorId(id);
    if (nota == null || _operacionArchivo) return;
    _estructura.currentState?.closeDrawer();
    final origen = _origenCompartir();
    setState(() => _operacionArchivo = true);
    try {
      final archivo = await RegistroPlugins.exportacion.exportar(
        [nota],
        formato,
        adjuntos: c.adjuntos,
        ajustes: AjustesExportacion.desde(c.preferencias),
      );
      await Compartidor.instancia.archivo(
        archivo.nombre,
        archivo.tipoMime,
        archivo.bytes,
        titulo: nota.titulo,
        origen: origen,
      );
    } catch (error) {
      _mensaje('${t('No se ha podido compartir.')} $error');
    } finally {
      if (mounted) setState(() => _operacionArchivo = false);
    }
  }

  void _copiarTexto(String id) {
    final texto = _textoCompartible(id);
    if (texto == null) return;
    Clipboard.setData(ClipboardData(text: texto));
    _estructura.currentState?.closeDrawer();
    _mensaje(t('Texto de la nota copiado.'));
  }

  /// El texto viaja en el propio enlace `mailto:`. Si no cabe, se copia y el
  /// mensaje se abre vacío: un programa de correo lo cortaría sin avisar.
  Future<void> _enviarPorCorreo(String id) async {
    final nota = c.notaPorId(id);
    final texto = _textoCompartible(id);
    if (nota == null || texto == null) return;
    _estructura.currentState?.closeDrawer();
    final largo =
        enlaceCorreo(nota.titulo, texto).toString().length > maximoCorreo;
    if (largo) await Clipboard.setData(ClipboardData(text: texto));
    var abierto = false;
    try {
      abierto = await Compartidor.instancia.correo(
        nota.titulo,
        largo ? '' : texto,
      );
    } catch (_) {
      // Sin programa de correo: se dice abajo.
    }
    if (!abierto) {
      _mensaje(t('No se ha podido abrir el programa de correo.'));
    } else if (largo) {
      _mensaje(
        t(
          'La nota es larga para abrirla en el correo: su texto está copiado, pégalo en el mensaje.',
        ),
      );
    }
  }

  void _enviarPapelera(List<Nota> notas) {
    _estructura.currentState?.closeDrawer();
    final ids = notas.map((nota) => nota.id).toList();
    c.enviarNotasPapelera(ids);
    mostrarAviso(
      context,
      notas.length == 1
          ? t('«{titulo}» está en la papelera.', {
              'titulo': notas.single.titulo,
            })
          : t('{cantidad} notas enviadas a la papelera.', {
              'cantidad': notas.length,
            }),
      accion: SnackBarAction(
        label: t('Deshacer'),
        onPressed: () => c.restaurarNotas(ids),
      ),
    );
  }

  Future<void> _abrirHistorial(String id) async {
    final nota = c.notaPorId(id);
    if (nota == null) return;
    final restaurada = await showDialog<bool>(
      context: context,
      builder: (context) => DialogoHistorial(controlador: c, nota: nota),
    );
    if (restaurada == true && mounted) {
      mostrarAviso(
        context,
        t('Versión restaurada. La anterior sigue en el historial.'),
      );
    }
  }

  List<Widget> _accionesNotas(List<Nota> notas) {
    if (notas.isEmpty) return [];
    final ids = notas.map((nota) => nota.id).toList();
    final enPapelera = notas.every((nota) => nota.eliminada);
    final todasFavoritas = notas.every((nota) => nota.favorita);
    return [
      if (notas.length > 1)
        MenuItemButton(
          child: Text(
            t('{cantidad} notas seleccionadas', {'cantidad': notas.length}),
          ),
        ),
      if (notas.length == 1) ...[
        MenuItemButton(
          leadingIcon: const Icon(Icons.open_in_new, size: 18),
          onPressed: () {
            c.limpiarSeleccion();
            c.seleccionarNota(notas.single.id);
            _cambiarModulo('notas');
          },
          child: Text(t('Abrir nota')),
        ),
        // Lo que en una pantalla estrecha no cabe junto al título.
        if (notas.single.id == c.notaSeleccionada?.id &&
            _modulo == 'notas') ...[
          MenuItemButton(
            key: const Key('buscar-en-nota-menu'),
            leadingIcon: const Icon(Icons.search, size: 18),
            onPressed: () => _editor.currentState?.abrirBusqueda(),
            child: Text(t('Buscar en esta nota')),
          ),
          if (MediaQuery.sizeOf(context).width < 900)
            MenuItemButton(
              key: const Key('detalles-menu'),
              leadingIcon: const Icon(Icons.subject_rounded, size: 18),
              onPressed: _mostrarDetalles,
              child: Text(t('Detalles de la nota')),
            ),
        ],
        if (!enPapelera)
          MenuItemButton(
            leadingIcon: const Icon(Icons.edit_outlined, size: 18),
            onPressed: () => _renombrarNota(notas.single),
            child: Text(t('Renombrar')),
          ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.history, size: 18),
          onPressed: () => _abrirHistorial(notas.single.id),
          child: Text(t('Historial')),
        ),
      ],
      if (!enPapelera) ...[
        MenuItemButton(
          leadingIcon: const Icon(Icons.copy_outlined, size: 18),
          onPressed: () {
            final copias = c.duplicarNotas(ids);
            if (copias.length == 1) _estructura.currentState?.closeDrawer();
            _mensaje(
              t('{cantidad} notas duplicadas.', {'cantidad': copias.length}),
            );
          },
          child: Text(t('Duplicar')),
        ),
        if (notas.length == 1)
          MenuItemButton(
            key: const Key('copiar-enlace'),
            leadingIcon: const Icon(Icons.link, size: 18),
            onPressed: () => _copiarEnlace(notas.single),
            child: Text(t('Copiar enlace interno')),
          ),
        if (notas.length == 1 && !notas.single.eliminada)
          MenuItemButton(
            key: const Key('mapa-alrededor'),
            leadingIcon: const Icon(Icons.hub_outlined, size: 18),
            onPressed: () => _verAlrededor(notas.single),
            child: Text(t('Ver alrededor en el mapa')),
          ),
        if (notas.length == 1 && puedeMostrarArchivo)
          MenuItemButton(
            key: const Key('abrir-ubicacion'),
            leadingIcon: const Icon(Icons.folder_open_outlined, size: 18),
            onPressed: () => _abrirUbicacion(notas.single),
            child: Text(t('Abrir ubicación del archivo')),
          ),
        if (notas.length == 1 && c.planificacionHabilitada)
          MenuItemButton(
            leadingIcon: const Icon(Icons.add_task, size: 18),
            onPressed: () => _crearTareaDeNota(notas.single),
            child: Text(t('Crear tarea vinculada')),
          ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.drive_file_move_outline, size: 18),
          onPressed: () => _moverNotas(notas),
          child: Text(t('Mover a carpeta')),
        ),
        if (_otrosEspacios.isNotEmpty)
          _menuOtroEspacio((espacio) => _moverAEspacio(ids, espacio)),
        MenuItemButton(
          leadingIcon: Icon(
            todasFavoritas ? Icons.star : Icons.star_border,
            size: 18,
          ),
          onPressed: () => c.marcarFavoritas(ids, !todasFavoritas),
          child: Text(
            t(todasFavoritas ? 'Quitar de favoritas' : 'Añadir a favoritas'),
          ),
        ),
      ],
      if (notas.length == 1) menuCompartir(_formasCompartir(notas.single)),
      if (c.exportacionHabilitada) _menuExportar(ids),
      const Divider(),
      MenuItemButton(
        leadingIcon: Icon(
          enPapelera ? Icons.restore_from_trash : Icons.delete_outline,
          size: 18,
        ),
        onPressed: () =>
            enPapelera ? c.restaurarNotas(ids) : _enviarPapelera(notas),
        child: Text(t(enPapelera ? 'Restaurar' : 'Mover a la papelera')),
      ),
      if (enPapelera)
        MenuItemButton(
          leadingIcon: const Icon(Icons.delete_forever_outlined, size: 18),
          onPressed: () => _eliminarDefinitivamente(ids),
          child: Text(t('Eliminar definitivamente')),
        ),
    ];
  }

  Widget _menuExportar(List<String> ids) => SubmenuButton(
    leadingIcon: const Icon(Icons.file_download_outlined, size: 18),
    menuChildren: [
      for (final formato in FormatoExportacion.values)
        MenuItemButton(
          onPressed: _operacionArchivo
              ? null
              : () => _exportarNotas(ids, formato),
          child: Text(
            RegistroPlugins.exportacion.etiquetaFormato(
              formato,
              ids.map(c.notaPorId).whereType<Nota>().toList(),
              adjuntos: c.adjuntos,
            ),
          ),
        ),
    ],
    child: Text(t('Exportar a…')),
  );

  List<Widget> _accionesCarpeta(String carpeta) => [
    MenuItemButton(
      leadingIcon: const Icon(Icons.note_add_outlined, size: 18),
      onPressed: () => _crearNota(enCarpeta: carpeta),
      child: Text(t('Nueva nota')),
    ),
    ..._accionesPlantilla(enCarpeta: carpeta),
    ..._accionesCrear(dentroDe: carpeta),
    const Divider(),
    if (c.exportacionHabilitada)
      if (c.notasDeCarpeta(carpeta) case final notas when notas.isNotEmpty)
        _menuExportar(notas.map((nota) => nota.id).toList()),
    if (RutaCarpeta.esRuta(carpeta))
      MenuItemButton(
        leadingIcon: const Icon(Icons.drive_file_move_outline, size: 18),
        onPressed: () => _elegirDestinoCarpeta(carpeta),
        child: Text(t('Mover carpeta')),
      ),
    if (RutaCarpeta.padre(carpeta).isNotEmpty)
      MenuItemButton(
        leadingIcon: const Icon(Icons.home_outlined, size: 18),
        onPressed: () => _moverCarpeta(carpeta, ''),
        child: Text(t('Mover a la raíz')),
      ),
    if (_otrosEspacios.isNotEmpty)
      _menuOtroEspacio((espacio) => _moverCarpetaAEspacio(carpeta, espacio)),
    MenuItemButton(
      leadingIcon: const Icon(Icons.edit_outlined, size: 18),
      onPressed: () => _dialogoNombre(
        'Renombrar carpeta',
        RutaCarpeta.nombre(carpeta),
        'Nombre de la carpeta',
        (nombre) => c.renombrarCarpeta(carpeta, nombre),
      ),
      child: Text(t('Renombrar carpeta')),
    ),
    MenuItemButton(
      leadingIcon: const Icon(Icons.delete_outline, size: 18),
      onPressed: () => _eliminarCarpeta(carpeta),
      child: Text(t('Eliminar carpeta')),
    ),
  ];

  Future<void> _eliminarCarpeta(String carpeta) async {
    final eliminar = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: Text(t('Eliminar carpeta')),
        content: Text(
          RutaCarpeta.padre(carpeta).isEmpty
              ? t(
                  'Se eliminará la carpeta «{carpeta}». Sus notas y subcarpetas se conservarán, fuera de ella.',
                  {'carpeta': RutaCarpeta.nombre(carpeta)},
                )
              : t(
                  'Se eliminará la carpeta «{carpeta}». Sus notas y subcarpetas pasarán a «{destino}».',
                  {
                    'carpeta': RutaCarpeta.nombre(carpeta),
                    'destino': RutaCarpeta.legible(RutaCarpeta.padre(carpeta)),
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(contexto, false),
            child: Text(t('Cancelar')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(contexto, true),
            child: Text(t('Eliminar')),
          ),
        ],
      ),
    );
    if (eliminar == true) c.eliminarCarpeta(carpeta);
  }

  Future<void> _exportarNotas(
    List<String> ids,
    FormatoExportacion formato,
  ) async {
    if (_operacionArchivo || !c.exportacionHabilitada) return;
    setState(() => _operacionArchivo = true);
    try {
      // Resolver por identificador recoge el contenido más reciente del editor.
      final notas = ids.map(c.notaPorId).whereType<Nota>().toList();
      final archivo = await RegistroPlugins.exportacion.exportar(
        notas,
        formato,
        adjuntos: c.adjuntos,
        ajustes: AjustesExportacion.desde(c.preferencias),
      );
      final destino = await FilePicker.saveFile(
        fileName: archivo.nombre,
        bytes: archivo.bytes,
        mimeType: archivo.tipoMime,
      );
      if (destino != null) _mensaje(t('Exportación completada.'));
    } catch (error) {
      _mensaje('${t('No se ha podido exportar.')} $error');
    } finally {
      if (mounted) setState(() => _operacionArchivo = false);
    }
  }

  Future<void> _importarMarkdown() async {
    if (_operacionArchivo) return;
    setState(() => _operacionArchivo = true);
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['md', 'markdown', 'txt'],
        dialogTitle: t('Importar notas Markdown'),
      );
      await _importar([
        for (final file in files)
          (nombre: file.name, carpeta: '', leer: file.readAsBytes),
      ]);
    } catch (error) {
      _mensaje('${t('No se han podido importar las notas.')} $error');
    } finally {
      if (mounted) setState(() => _operacionArchivo = false);
    }
  }

  Future<void> _importarSoltados(
    List<ArchivoSoltado> archivos, {
    required int descartados,
  }) async {
    if (_operacionArchivo) return;
    setState(() => _operacionArchivo = true);
    try {
      await _importar(archivos);
      if (archivos.isEmpty && descartados > 0) {
        _mensaje(t('Solo se importan archivos .md, .markdown y .txt.'));
      }
    } catch (error) {
      _mensaje('${t('No se han podido importar las notas.')} $error');
    } finally {
      if (mounted) setState(() => _operacionArchivo = false);
    }
  }

  /// Lee todo antes de tocar la bóveda y lo importa de una vez: un archivo
  /// que falla se omite y se avisa, sin perder el resto.
  Future<void> _importar(List<ArchivoSoltado> archivos) async {
    final lote = await leerLote([
      for (final archivo in archivos)
        (
          ruta: RutaCarpeta.unir(archivo.carpeta, archivo.nombre),
          tamano: null,
          leer: archivo.leer,
        ),
    ]);
    if (!mounted) return;
    _avisarImportacion(c.importarNotasEnLote(lote));
  }

  // --- Importar una carpeta ---

  /// Una carpeta en escritorio y móvil; en la web, que no deja elegirlas, un
  /// ZIP con ella. Antes de importar se enseña lo que va a entrar.
  Future<void> _importarCarpeta() async {
    if (_operacionArchivo) return;
    setState(() => _operacionArchivo = true);
    LoteImportacion? lote;
    try {
      final List<ArchivoOrigen> archivos;
      if (puedeImportarCarpeta) {
        final ruta = await FilePicker.getDirectoryPath(
          dialogTitle: t('Importar carpeta'),
        );
        if (ruta == null) return;
        archivos = await archivosDeCarpeta(ruta);
      } else {
        final elegidos = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['zip'],
          dialogTitle: t('Importar carpeta (ZIP)'),
        );
        final zip = elegidos.firstOrNull;
        if (zip == null) return;
        archivos = archivosDeZip(await zip.readAsBytes(), zip.name);
      }
      lote = await leerLote(archivos);
    } on CarpetaDemasiadoGrande {
      _mensaje(t('La carpeta tiene demasiados archivos.'));
    } catch (error) {
      _mensaje('${t('No se han podido importar las notas.')} $error');
    } finally {
      if (mounted) setState(() => _operacionArchivo = false);
    }
    if (lote == null || !mounted) return;
    if (lote.textos.isEmpty) {
      _mensaje(t('No hay notas Markdown en la carpeta.'));
      return;
    }
    final plan = c.planificarImportacion(lote);
    final confirmada = await mostrarVistaPreviaImportacion(context, plan);
    if (confirmada != true || !mounted) return;
    try {
      // El destino es el que se ha enseñado, aunque cambie el filtro.
      _avisarImportacion(c.importarNotasEnLote(lote, dentroDe: plan.destino));
    } catch (error) {
      _mensaje('${t('No se han podido importar las notas.')} $error');
    }
  }

  /// Cuántas han entrado y qué se ha quedado fuera o se ha convertido.
  void _avisarImportacion(PlanImportacion plan) {
    if (!mounted) return;
    final partes = [
      if (plan.nuevas.isNotEmpty)
        t('{cantidad} notas importadas.', {'cantidad': plan.nuevas.length}),
      if (plan.repetidas.isNotEmpty)
        t('{cantidad} ya estaban importadas.', {
          'cantidad': plan.repetidas.length,
        }),
      if (plan.convertidos.isNotEmpty)
        t('{cantidad} convertidas a UTF-8.', {
          'cantidad': plan.convertidos.length,
        }),
      if (plan.omitidos.isNotEmpty)
        t('{cantidad} archivos omitidos.', {'cantidad': plan.omitidos.length}),
    ];
    if (partes.isEmpty) return;
    final detalles =
        plan.omitidos.isNotEmpty ||
        plan.convertidos.isNotEmpty ||
        plan.renombradas.isNotEmpty;
    mostrarAviso(
      context,
      partes.join(' '),
      accion: detalles
          ? SnackBarAction(
              label: t('Ver'),
              onPressed: () =>
                  mostrarVistaPreviaImportacion(context, plan, informe: true),
            )
          : null,
    );
  }

  Future<void> _aperturaRapida({bool comandos = false}) async {
    final elegido = await showDialog<ResultadoPaleta>(
      context: context,
      builder: (_) => AperturaRapida(
        notas: c.notasActivas,
        comandos: _comandos(),
        soloComandos: comandos,
      ),
    );
    if (elegido == null || !mounted) return;
    if (elegido.comando case final comando?) {
      comando.accion();
      return;
    }
    final nota = c.notaPorId(elegido.nota);
    if (nota == null) return;
    _cambiarModulo('notas');
    c.seleccionarNota(nota.id);
    // Hallada por su contenido, se abre en el pasaje que coincide.
    final consulta = elegido.consulta;
    if (consulta.isEmpty ||
        nota.titulo.toLowerCase().contains(consulta.toLowerCase()) ||
        !nota.contenido.toLowerCase().contains(consulta.toLowerCase())) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && c.notaSeleccionada?.id == nota.id) {
        _editor.currentState?.buscarTexto(consulta);
      }
    });
  }

  Future<void> _sincronizarAhora() async {
    if (!_sincronizacion.configurada || _sincronizacion.faltaContrasena) {
      _abrirOpciones('sincronizacion');
      return;
    }
    await _sincronizacion.sincronizar();
    if (mounted) avisarSincronizacion(context, _sincronizacion);
  }

  void _cerrarPestana() {
    final nota = c.notaSeleccionada;
    if (nota != null) c.cerrarPestana(nota.id);
  }

  void _reabrirPestana() => c.reabrirPestana();

  /// Lo que se puede pedir desde la paleta, según lo que hay a la vista.
  List<ComandoPaleta> _comandos() {
    ComandoPaleta comando(
      IconData icono,
      String titulo,
      VoidCallback accion, {
      String? atajo,
    }) => ComandoPaleta(icono, t(titulo), accion, atajo: atajo);
    final amplio = MediaQuery.sizeOf(context).width >= 900;
    final enNotas = _modulo == 'notas' && !c.mapaVisible;
    final nota = enNotas ? c.notaSeleccionada : null;
    final editable = nota != null && !nota.eliminada;
    final mayus = t('Mayús');
    return [
      comando(
        Icons.note_add_outlined,
        'Nueva nota',
        _crearNota,
        atajo: 'Ctrl/Cmd+N',
      ),
      comando(
        Icons.today_outlined,
        'Nota de hoy',
        _abrirNotaDiaria,
        atajo: 'Ctrl/Cmd+D',
      ),
      comando(Icons.create_new_folder_outlined, 'Nueva carpeta', _crearCarpeta),
      comando(Icons.add_task, 'Nueva tarea', _crearTarea),
      comando(
        Icons.workspaces_outlined,
        'Nuevo espacio',
        () => crearEspacio(context, c),
      ),
      comando(
        Icons.file_upload_outlined,
        'Importar Markdown',
        _importarMarkdown,
      ),
      comando(
        Icons.drive_folder_upload_outlined,
        puedeImportarCarpeta ? 'Importar carpeta' : 'Importar carpeta (ZIP)',
        _importarCarpeta,
      ),
      if (editable) ...[
        for (final (icono, titulo, modo) in const [
          (Icons.edit_outlined, 'Editar', ModoEditor.editar),
          (Icons.vertical_split_outlined, 'Dividir', ModoEditor.dividir),
          (Icons.chrome_reader_mode_outlined, 'Leer', ModoEditor.leer),
        ])
          if (c.modoEditor != modo && (amplio || modo != ModoEditor.dividir))
            comando(icono, titulo, () => c.cambiarModoEditor(modo)),
        comando(
          Icons.edit_note_outlined,
          'Renombrar nota',
          () => _renombrarNota(nota),
        ),
        comando(
          nota.favorita ? Icons.star : Icons.star_border,
          nota.favorita ? 'Quitar de favoritas' : 'Añadir a favoritas',
          () => c.alternarFavorita(nota.id),
        ),
        comando(
          Icons.drive_file_move_outline,
          'Mover a carpeta',
          () => _moverNotas([nota]),
        ),
        for (final espacio in _otrosEspacios)
          ComandoPaleta(
            Icons.workspaces_outlined,
            t('Mover la nota al espacio «{espacio}»', {
              'espacio': nombreEspacio(espacio),
            }),
            () => _moverAEspacio([nota.id], espacio),
          ),
        comando(Icons.link, 'Copiar enlace interno', () => _copiarEnlace(nota)),
        comando(
          Icons.hub_outlined,
          'Ver alrededor en el mapa',
          () => _verAlrededor(nota),
        ),
        if (puedeMostrarArchivo)
          comando(
            Icons.folder_open_outlined,
            'Abrir ubicación del archivo',
            () => _abrirUbicacion(nota),
          ),
        comando(
          Icons.attach_file,
          'Adjuntos',
          () => _editor.currentState?.abrirAdjuntos(),
        ),
        comando(
          Icons.delete_outline,
          'Mover a la papelera',
          () => _enviarPapelera([nota]),
        ),
      ],
      if (nota != null) ...[
        comando(
          Icons.search,
          'Buscar en esta nota',
          () => _editor.currentState?.abrirBusqueda(),
          atajo: 'Ctrl/Cmd+F',
        ),
        comando(Icons.history, 'Historial', () => _abrirHistorial(nota.id)),
        comando(
          Icons.center_focus_strong,
          'Modo sin distracciones',
          _alternarConcentracion,
          atajo: 'Ctrl/Cmd+$mayus+F',
        ),
        for (final forma in _formasCompartir(nota))
          ComandoPaleta(forma.icono, forma.comando, forma.accion),
        if (c.exportacionHabilitada)
          for (final formato in FormatoExportacion.values)
            ComandoPaleta(
              Icons.file_download_outlined,
              t('Exportar a {formato}', {
                'formato': RegistroPlugins.exportacion.etiquetaFormato(
                  formato,
                  [nota],
                  adjuntos: c.adjuntos,
                ),
              }),
              () => _exportarNotas([nota.id], formato),
            ),
      ],
      // En la web, estos atajos son del navegador.
      if (c.pestanasAvanzadas)
        comando(
          Icons.tab_outlined,
          'Organizar pestañas',
          () => _cambiarModulo('pestanas'),
        ),
      if (nota != null)
        comando(
          Icons.tab_unselected_outlined,
          'Cerrar pestaña',
          _cerrarPestana,
          atajo: kIsWeb ? null : 'Ctrl/Cmd+W',
        ),
      if (c.hayPestanaCerrada)
        comando(Icons.restore_page_outlined, 'Reabrir pestaña cerrada', () {
          _cambiarModulo('notas');
          _reabrirPestana();
        }, atajo: kIsWeb ? null : 'Ctrl/Cmd+$mayus+T'),
      comando(Icons.description_outlined, 'Notas', () {
        _cambiarModulo('notas');
        c.mostrarMapa(false);
      }),
      comando(Icons.hub_outlined, 'Mapa de ideas', () {
        _cambiarModulo('notas');
        c.mostrarMapa(true);
      }),
      comando(
        Icons.checklist_rounded,
        'Tareas',
        () => _cambiarModulo('tareas'),
      ),
      if (c.casillasHabilitadas)
        comando(
          Icons.fact_check_outlined,
          'Casillas',
          () => _cambiarModulo('casillas'),
        ),
      if (c.calendarioHabilitado)
        comando(
          Icons.calendar_month_outlined,
          'Calendario',
          () => _cambiarModulo('calendario'),
        ),
      for (final instalado in c.modulosImportados)
        ComandoPaleta(
          iconoModulo(instalado.modulo),
          _tituloModulo(instalado),
          () => _cambiarModulo(instalado.clave),
        ),
      comando(
        Icons.settings_outlined,
        'Opciones',
        () => _cambiarModulo('opciones'),
      ),
      comando(
        Icons.extension_outlined,
        'Plugins',
        () => _abrirOpciones('plugins'),
      ),
      comando(Icons.help_outline_rounded, 'Ayuda y atajos', _ayuda),
      comando(
        c.modoOscuro ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
        c.modoOscuro
            ? 'Cambiar a apariencia clara'
            : 'Cambiar a apariencia oscura',
        c.alternarTema,
      ),
      if (c.tamanoTexto < ControladorBoveda.tamanosTexto.last)
        comando(
          Icons.text_increase,
          'Texto más grande',
          () => c.cambiarTamanoTexto(1),
        ),
      if (c.tamanoTexto > ControladorBoveda.tamanosTexto.first)
        comando(
          Icons.text_decrease,
          'Texto más pequeño',
          () => c.cambiarTamanoTexto(-1),
        ),
      if (c.tamanoTexto != 100)
        comando(
          Icons.format_size,
          'Tamaño de texto normal',
          () => c.configurar('texto_tamano', 100),
        ),
      if (amplio && _modulo == 'notas')
        comando(
          Icons.vertical_split_outlined,
          _bovedaVisible ? 'Ocultar bóveda' : 'Mostrar bóveda',
          _alternarBoveda,
        ),
      if (amplio && nota != null)
        comando(
          Icons.view_sidebar_outlined,
          _inspector ? 'Ocultar detalles' : 'Mostrar detalles',
          _alternarInspector,
        ),
      if (c.sincronizacionHabilitada)
        comando(Icons.sync_rounded, 'Sincronizar ahora', _sincronizarAhora),
      if (c.notas.any((n) => n.eliminada))
        comando(
          Icons.delete_forever_outlined,
          'Vaciar papelera',
          _vaciarPapelera,
        ),
      for (final espacio in c.espacios)
        if (espacio.id != c.espacioActivo && c.espacioDisponible(espacio.id))
          ComandoPaleta(
            iconoEspacio(espacio),
            t('Cambiar al espacio «{espacio}»', {
              'espacio': nombreEspacio(espacio),
            }),
            () {
              _cambiarModulo('notas');
              c.cambiarEspacio(espacio.id);
            },
          ),
    ];
  }

  void _mostrarDetalles() {
    final nota = c.notaSeleccionada;
    if (nota == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * .75,
        child: InspectorNota(
          alOcultar: () => Navigator.pop(context),
          controller: c,
          nota: nota,
          alEncabezado: (offset) {
            Navigator.pop(context);
            // Desde la hoja, sin abrir el teclado.
            _editor.currentState?.irAEncabezado(offset, enfocar: false);
          },
          alMencion: (origen, offset) {
            Navigator.pop(context);
            _abrirEnPosicion(origen, offset);
          },
        ),
      ),
    );
  }

  void _ayuda() => showDialog<void>(
    context: context,
    builder: (context) => const DialogoAyuda(),
  );

  void _mensaje(String text) {
    if (mounted) mostrarAviso(context, text);
  }
}
