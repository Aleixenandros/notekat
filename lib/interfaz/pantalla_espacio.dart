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
        extensionesTexto,
        leerLote;
import 'componentes/escucha_diferida.dart';
import 'componentes/menu_color.dart';
import 'edicion/adjuntos_entrantes.dart';
import 'componentes/dialogo_guardar_entrada.dart';
import 'componentes/dialogo_importacion.dart';
import 'componentes/dialogo_incrustadas.dart';
import 'componentes/selector_carpeta.dart';
import '../avisos/aviso.dart';
import '../avisos/servicio_avisos.dart';
import '../compartir/compartir.dart';
import '../entrada/archivo_externo.dart';
import '../entrada/entrada_externa.dart';
import '../datos/ubicacion_boveda.dart';
import 'tema_aplicacion.dart';
import 'componentes/vista_mapa.dart';
import 'componentes/editor_nota.dart';
import 'componentes/inspector_nota.dart';
import 'componentes/panel_boveda.dart';
import 'componentes/controles_ventana.dart';
import 'componentes/boton_crear.dart';
import 'componentes/botones_telefono.dart';
import 'componentes/tarjetas_pestanas.dart';
import 'componentes/cabecera_boveda.dart';
import 'componentes/menu_contextual.dart';
import 'componentes/ruta_nota.dart';
import 'componentes/compartir_nota.dart';
import 'componentes/separador_panel.dart';
import 'componentes/pestanas_notas.dart';
import 'componentes/grupos_pestanas.dart';
import 'modulos/panel_pestanas.dart';
import 'componentes/apertura_rapida.dart';
import 'componentes/busqueda_en_lectura.dart';
import 'componentes/aviso_solo_lectura.dart';
import 'componentes/cambios_por_revisar.dart';
import 'componentes/dialogo_ayuda.dart';
import 'componentes/dialogo_historial.dart';
import 'componentes/resolver_conflictos.dart';
import 'componentes/elementos_comunes.dart';
import 'componentes/recordatorios.dart';
import 'componentes/logotipo_notekat.dart';
import 'ventana_escritorio.dart';
import '../idiomas/gestor_idiomas.dart';
import 'modulos/panel_calendario.dart';
import 'modulos/planificacion/panel_origenes.dart';
import 'modulos/panel_casillas.dart';
import 'modulos/panel_modulo_plugin.dart';
import 'modulos/panel_tareas.dart';
import 'modulos/planificacion/dialogos_plan.dart';
import 'modulos/planificacion/panel_planificacion.dart';
import 'modulos/panel_opciones.dart';
import '../datos/notas_bienvenida.dart';
import '../dominio/clave_busqueda.dart';
import '../dominio/coincidencias_busqueda.dart';
import '../dominio/enlace_notekat.dart';
import '../dominio/espacio.dart';
import '../dominio/evento_calendario.dart';
import '../dominio/nota.dart';
import '../dominio/ruta_carpeta.dart';
import '../dominio/tarea.dart';
import '../plugins/ajustes_exportacion.dart';
import '../plugins/paquetes/manifiesto_plugin.dart';
import '../plugins/paquetes/paquete_plugin.dart';
import '../plugins/planificacion/plan.dart';
import '../plugins/plugin_exportacion.dart';
import '../plugins/registro_plugins.dart';
import '../sincronizacion/gestor_calendario.dart';
import '../sincronizacion/gestor_origenes_tareas.dart';
import '../sincronizacion/gestor_sincronizacion.dart';
import 'componentes/dialogo_texto.dart';
import 'componentes/selector_emoticonos.dart';
import 'componentes/selector_espacio.dart';
import 'componentes/icono_espacio.dart';

part 'pantalla_espacio/acciones_notas.dart';
part 'pantalla_espacio/barras.dart';
part 'pantalla_espacio/busquedas_guardadas.dart';
part 'pantalla_espacio/comandos.dart';
part 'pantalla_espacio/entrada.dart';
part 'pantalla_espacio/importacion.dart';
part 'pantalla_espacio/recordatorios.dart';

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

  /// El panel de formato está en el sitio del teclado.
  bool _panelFormato = false;
  String _modulo = 'notas';
  String _seccionOpciones = 'apariencia';
  int _aperturasOpciones = 0;

  /// El día que enseña el calendario al abrirlo desde un recordatorio.
  DateTime? _diaCalendario;
  Route<AccionRecordatorio>? _rutaRecordatorio;
  late final _sincronizacion = GestorSincronizacion(c);
  late final _calendario = GestorCalendario(c);
  late final _origenesTareas = GestorOrigenesTareas(c);
  ControladorBoveda get c => widget.controller;
  bool get _concentracionActiva =>
      _sinDistracciones &&
      _modulo == 'notas' &&
      !c.mapaVisible &&
      c.notaSeleccionada != null;

  /// Desde las notas, el botón Atrás sale; desde lo demás, vuelve a ellas.
  bool get _enInicio =>
      !c.cargada ||
      (_modulo == 'notas' &&
          !c.mapaVisible &&
          !_concentracionActiva &&
          !_panelFormato);

  void _retroceder() {
    final estructura = _estructura.currentState;
    if (estructura?.isDrawerOpen ?? false) {
      estructura!.closeDrawer();
    } else if (_editor.currentState?.panelAbierto ?? false) {
      _editor.currentState!.cerrarPanel();
    } else if (_concentracionActiva) {
      _alternarConcentracion();
    } else if (_modulo != 'notas') {
      setState(() => _modulo = 'notas');
    } else if (c.mapaVisible) {
      c.mostrarMapa(false);
    }
  }

  final _focoPantalla = FocusNode(debugLabel: 'pantalla');

  /// El de la bóveda de esta pantalla, aunque después se abra otra.
  late final ServicioAvisos? _avisos =
      identical(ServicioAvisos.actual?.controlador, c)
      ? ServicioAvisos.actual
      : null;

  /// Siempre la misma función: el buzón la compara al dejar de escuchar.
  late final Future<void> Function(EntradaExterna) _alEntrar = _atenderEntrada;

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
        const SingleActivator(LogicalKeyboardKey.f3): _siguienteCoincidencia,
        const SingleActivator(LogicalKeyboardKey.f3, shift: true): () =>
            _siguienteCoincidencia(anterior: true),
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
    c.avisosDisco.addListener(_avisarCambiosExternos);
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_teclaSinFoco);
    VentanaEscritorio.instancia.antesDeCerrar = _guardarAntesDeCerrar;
    // Lo que se abra desde fuera necesita la pantalla ya puesta.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      BuzonEntrada.instancia.escuchar(_alEntrar);
      _avisos?.porAbrir.addListener(_abrirRecordatorioPulsado);
      _abrirRecordatorioPulsado();
      _avisos?.addListener(_ofrecerAvisos);
      _ofrecerAvisos();
    });
  }

  /// Lo que llega de otra aplicación se aplica solo; se avisa de lo que pide
  /// atención: una nota cambiada en los dos sitios o un archivo borrado. Si
  /// llegan las dos cosas a la vez se dicen las dos. El aviso dura poco: lo
  /// pendiente sigue en «Cambios por revisar», en la cabecera.
  void _avisarCambiosExternos() {
    final cambios = c.avisosDisco.value;
    if (cambios == null || !mounted) return;
    final copias = cambios.copias;
    final borradas = cambios.aPapelera;
    if (copias.isEmpty && borradas.isEmpty) return;
    mostrarAviso(
      context,
      [
        if (copias.length == 1)
          t(
            '«{titulo}» ha cambiado aquí y en otra aplicación a la vez: tienes las dos versiones.',
            {'titulo': copias.single},
          )
        else if (copias.isNotEmpty)
          t(
            '{cantidad} notas han cambiado aquí y en otra aplicación a la vez: tienes las dos versiones de cada una.',
            {'cantidad': copias.length},
          ),
        if (borradas.length == 1)
          t(
            'El archivo de «{titulo}» se ha borrado fuera de Notekat: la nota está en la papelera.',
            {'titulo': borradas.single},
          )
        else if (borradas.isNotEmpty)
          t(
            'Los archivos de {cantidad} notas se han borrado fuera de Notekat: están en la papelera.',
            {'cantidad': borradas.length},
          ),
      ].join(' '),
      accion: copias.isEmpty
          ? SnackBarAction(label: t('Ver papelera'), onPressed: _verPapelera)
          : SnackBarAction(
              label: t('Revisar'),
              onPressed: () => mostrarCambiosPorRevisar(
                context,
                c,
                alVerPapelera: _verPapelera,
              ),
            ),
    );
  }

  void _verPapelera() {
    _cambiarModulo('notas');
    c.cambiarFiltro(FiltroNotas.papelera);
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
    _origenesTareas.dispose();
    c.avisosDisco.removeListener(_avisarCambiosExternos);
    BuzonEntrada.instancia.dejar(_alEntrar);
    _avisos?.porAbrir.removeListener(_abrirRecordatorioPulsado);
    _avisos?.removeListener(_ofrecerAvisos);
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_teclaSinFoco);
    _focoPantalla.dispose();
    _vueltaALista.dispose();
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
        // Lo que se haya cambiado en los archivos mientras se usaba otra
        // aplicación, aunque se perdiera algún aviso del sistema.
        unawaited(c.traerCambiosExternos(completo: true));
        _sincronizacion.alVolver();
        unawaited(_avisos?.reanudar());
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

  bool _preguntandoCierre = false;

  /// No se cierra con cambios sin escribir: si el guardado falla, se dice y
  /// se ofrece reintentar. Lo escrito sigue en pantalla mientras tanto.
  Future<bool> _guardarAntesDeCerrar() async {
    if (_preguntandoCierre) return false;
    while (true) {
      await c.guardarPendientes();
      if (c.estadoGuardado != EstadoGuardado.error) {
        await _sincronizacion.alCerrar();
        await c.guardarPendientes();
        if (c.estadoGuardado != EstadoGuardado.error) return true;
      }
      if (!mounted) return false;
      _preguntandoCierre = true;
      final bool? reintentar;
      try {
        reintentar = await showDialog<bool>(
          context: context,
          builder: (contexto) => AlertDialog(
            key: const Key('cierre-sin-guardar'),
            scrollable: true,
            title: Text(t('No se han podido guardar los últimos cambios')),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t(
                      'Notekat sigue abierto para que no se pierdan: lo que has escrito está en pantalla. Comprueba que la carpeta de la bóveda está disponible y vuelve a intentarlo.',
                    ),
                  ),
                  if (c.errorGuardado case final error?) ...[
                    const SizedBox(height: 12),
                    SelectableText(
                      error,
                      style: Theme.of(contexto).textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(contexto, false),
                child: Text(t('Seguir en Notekat')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(contexto, true),
                child: Text(t('Reintentar')),
              ),
            ],
          ),
        );
      } finally {
        _preguntandoCierre = false;
      }
      if (reintentar != true) return false;
    }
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
            // Al escribir con el teclado en pantalla, el sitio es del texto:
            // vuelven al guardarlo o al pasar a leer.
            final conFlotantes =
                !amplio &&
                !_concentracionActiva &&
                !_panelFormato &&
                !_escribiendoConTeclado(context);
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
                accionesBusqueda: _accionesBusqueda,
                accionesEtiqueta: _accionesEtiqueta,
                alGuardarBusqueda: _guardarBusqueda,
                vueltaALista: _vueltaALista,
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
                    _abrirResultado(nota, coincidencia);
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
                    // En el teléfono, la cabecera es parte de la nota.
                    if (!(_esTelefono && _enNota)) Divider(),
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
                      child: Stack(
                        children: [
                          Positioned.fill(
                            // La nota pasa por debajo de los botones y deja
                            // hueco al final; lo demás termina antes.
                            bottom: conFlotantes && !_enNota
                                ? _BarrasPantalla._altoFlotante
                                : 0,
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
                                            alCambiar: (ancho) => setState(
                                              () => _anchoBoveda = ancho,
                                            ),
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
                                  // Solo con la estructura: lo que muestra el
                                  // texto escucha por su cuenta (AUD-25).
                                  child: Column(
                                    children: [
                                      if (_modulo == 'notas' &&
                                          !c.mapaVisible &&
                                          _soloEjemplos)
                                        _primerosPasos(context),
                                      Expanded(
                                        child: _modulo != 'notas'
                                            // Un módulo puede mostrar texto de
                                            // las notas (casillas, menciones).
                                            ? ListenableBuilder(
                                                listenable: c,
                                                builder: (_, _) =>
                                                    _panelModulo(),
                                              )
                                            : c.mapaVisible
                                            ? VistaMapa(controller: c)
                                            : c.notaSeleccionada == null
                                            ? _estadoVacio(context)
                                            : EditorNota(
                                                key: _editor,
                                                sinDistracciones:
                                                    _concentracionActiva,
                                                conHerramientas: !_esTelefono,
                                                conPie: amplio,
                                                alCambiarPanel: (abierto) =>
                                                    setState(
                                                      () => _panelFormato =
                                                          abierto,
                                                    ),
                                                espacioInferior: conFlotantes
                                                    ? _BarrasPantalla
                                                          ._altoFlotante
                                                    : 0,
                                                nota: c.notaSeleccionada!,
                                                controller: c,
                                                alRenombrar: () =>
                                                    _renombrarNota(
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
                          if (conFlotantes)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: _botonesFlotantes(context),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// Con [plantilla], que es una nota, la nueva empieza como ella.
  void _crearNota({
    String? enCarpeta,
    String? titulo,
    String contenido = '',
    String? plantilla,
  }) {
    _cambiarModulo('notas');
    _estructura.currentState?.closeDrawer();
    if (enCarpeta != null) c.desplegarCarpeta(enCarpeta);
    final copia = plantilla == null
        ? null
        : c.crearNotaDePlantilla(plantilla, enCarpeta: enCarpeta);
    final nota =
        copia ??
        c.crearNota(
          titulo: titulo,
          contenido: contenido,
          enCarpeta: enCarpeta,
          conPlantilla: true,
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
        if (cuerpo.indexOf(patronClave(palabra)) case final lugar
            when lugar >= 0)
          lugar,
    ];
    return posiciones.isEmpty ? null : posiciones.reduce(min);
  }

  /// Lo buscado al llegar a una nota desde unos resultados mientras se lee.
  BusquedaLectura get _busquedaLectura => BusquedaLectura.de(c);

  /// Pide a la lista de notas que lleve el foco a la nota abierta.
  final _vueltaALista = VueltaALista();

  /// Abre un resultado de la búsqueda de la lista donde aparece lo buscado.
  /// Quien está leyendo sigue leyendo, con las coincidencias señaladas y la
  /// lista a la que volver; al escribir, el cursor queda en la primera.
  void _abrirResultado(Nota nota, int offset) {
    final consulta = c.busqueda;
    final filtro = c.filtro;
    final carpeta = c.carpeta;
    final etiqueta = c.tag;
    _cambiarModulo('notas');
    c.seleccionarNota(nota.id);
    final leyendo = _busquedaLectura.abrir(
      nota: nota.id,
      consulta: consulta,
      terminos: palabrasBusqueda(consulta),
      alVolver: () => _volverALista(consulta, filtro, carpeta, etiqueta),
    );
    if (!leyendo) {
      _abrirEnPosicion(nota.id, offset);
      return;
    }
    // En una pantalla táctil ancha la lista sigue al lado con su buscador:
    // se le quita el foco para que el teclado no tape lo que se va a leer.
    final tactil =
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    if (tactil) FocusManager.instance.primaryFocus?.unfocus();
  }

  /// «Volver a resultados»: la lista de notas como estaba al abrir el
  /// resultado, con el foco en él. En estrecho la lista está en el cajón; en
  /// ancho sigue a la vista y, si se había ocultado, vuelve a mostrarse.
  void _volverALista(
    String consulta,
    FiltroNotas filtro,
    String? carpeta,
    String? etiqueta,
  ) {
    // Solo si ha cambiado entretanto: ponerlos de nuevo desmarcaría las
    // notas seleccionadas.
    if (c.filtro != filtro || c.carpeta != carpeta || c.tag != etiqueta) {
      c.cambiarFiltro(filtro, enCarpeta: carpeta, conEtiqueta: etiqueta);
    }
    if (c.busqueda != consulta) c.cambiarBusqueda(consulta);
    final estructura = _estructura.currentState;
    if (estructura?.hasDrawer ?? false) {
      estructura!.openDrawer();
    } else {
      if (_concentracionActiva) _alternarConcentracion();
      if (!_bovedaVisible) _alternarBoveda();
    }
    // La lista puede no estar aún en pantalla: se le pide cuando ya lo está.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted) _vueltaALista.pedir();
      })
      ..ensureVisualUpdate();
  }

  /// F3 recorre lo que se esté buscando: leyendo, lo que trajo hasta la
  /// nota; al escribir, lo del buscador de la nota.
  void _siguienteCoincidencia({bool anterior = false}) {
    final lectura = _busquedaLectura;
    if (!lectura.activaEn(c.notaSeleccionada?.id ?? '')) {
      _editor.currentState?.siguienteCoincidencia(anterior: anterior);
    } else if (anterior) {
      lectura.anterior();
    } else {
      lectura.siguiente();
    }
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
      _diaCalendario = null;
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
    if (c.busquedaGuardable)
      MenuItemButton(
        leadingIcon: const Icon(Icons.bookmark_add_outlined, size: 18),
        onPressed: _guardarBusqueda,
        child: Text(t('Guardar búsqueda')),
      ),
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

  /// Las plantillas propias, que son notas, y las de los plugins importados.
  List<Widget> _accionesPlantilla({String? enCarpeta}) {
    final propias = c.plantillas;
    final plantillas = PluginsInstalados.aportes(
      c.preferencias,
      TipoAporte.plantilla,
    );
    if (propias.isEmpty && plantillas.isEmpty) return const [];
    return [
      SubmenuButton(
        key: const Key('crear-con-plantilla'),
        leadingIcon: const Icon(iconoPlantilla, size: 18),
        menuChildren: [
          for (final nota in propias)
            MenuItemButton(
              key: ValueKey('plantilla-${nota.id}'),
              onPressed: () =>
                  _crearNota(enCarpeta: enCarpeta, plantilla: nota.id),
              child: Text(nota.titulo),
            ),
          if (propias.isNotEmpty && plantillas.isNotEmpty) const Divider(),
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
    'tareas' when c.planificacionHabilitada => PanelOrigenes(
      key: ValueKey('origenes-${c.espacioActivo}'),
      gestor: _origenesTareas,
      propias: (alAnadirOrigen) => PanelPlanificacion(
        key: ValueKey('plan-${c.espacioActivo}'),
        controlador: c,
        alAbrirNota: (id) {
          c.seleccionarNota(id);
          _cambiarModulo('notas');
        },
        alAbrirAjustes: () => _abrirOpciones('planificacion'),
        alAnadirOrigen: alAnadirOrigen,
      ),
    ),
    'tareas' => PanelTareas(controlador: c),
    'casillas' when c.casillasHabilitadas => PanelCasillas(
      controlador: c,
      alAbrirNota: _abrirEnPosicion,
    ),
    'calendario' when c.calendarioHabilitado => PanelCalendario(
      key: ValueKey('calendario-$_diaCalendario'),
      controlador: c,
      dia: _diaCalendario,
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
      origenesTareas: _origenesTareas,
      ubicacion: widget.ubicacion,
      alAbrirBoveda: widget.alAbrirBoveda,
      seccionInicial: _seccionOpciones,
      alAbrirNotas: () => _cambiarModulo('notas'),
      alAbrirModulo: _cambiarModulo,
    ),
    _ => _estadoVacio(context),
  };

  /// Para las extensiones de `pantalla_espacio/`, que no pueden llamar a
  /// [setState] directamente.
  void _actualizar(VoidCallback cambio) => setState(cambio);
}
