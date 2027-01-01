// Compatibilidad con el renderizador Markdown hasta su migración a material_ui.
// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'aplicacion/control_pestanas.dart';
import 'aplicacion/controlador_boveda.dart';
import 'avisos/canal_sistema.dart';
import 'avisos/servicio_avisos.dart';
import 'datos/fabrica_repositorio.dart';
import 'datos/repositorio_boveda.dart';
import 'datos/ubicacion_boveda.dart';
import 'entrada/widget_inicio.dart';
import 'interfaz/tema_aplicacion.dart';
import 'interfaz/pantalla_espacio.dart';
import 'interfaz/ventana_escritorio.dart';
import 'interfaz/componentes/aviso_solo_lectura.dart';
import 'interfaz/componentes/controles_ventana.dart';
import 'idiomas/gestor_idiomas.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) await BrowserContextMenu.disableContextMenu();
  await VentanaEscritorio.instancia.inicializar();
  runApp(const InicioNotekat());
}

class InicioNotekat extends StatefulWidget {
  const InicioNotekat({super.key});

  @override
  State<InicioNotekat> createState() => _EstadoInicioNotekat();
}

class _EstadoInicioNotekat extends State<InicioNotekat> {
  ControladorBoveda? _controlador;
  UbicacionBoveda? _ubicacion;
  WidgetInicio? _widget;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _inicializar();
  }

  Future<void> _inicializar() async {
    setState(() => _error = null);
    try {
      await GestorIdiomas.instancia.cargar();
      final controller = await _abrir(
        await crearAlmacenamiento((ubicacion) => _ubicacion = ubicacion),
      );
      if (!mounted) {
        controller.dispose();
        return;
      }
      _avisarDe(controller);
      setState(() => _controlador = controller);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<ControladorBoveda> _abrir(RepositorioBoveda repositorio) async {
    final controller = ControladorBoveda(repositorio, vigilarDisco: true);
    await controller.inicializar();
    if (controller.cargada) {
      GestorIdiomas.instancia.usarPersonales(controller.preferencias);
      final idioma = controller.preferencias['idioma'] as String? ?? 'es';
      GestorIdiomas.instancia.actual =
          GestorIdiomas.disponibles.containsKey(idioma) ? idioma : 'es';
    }
    return controller;
  }

  /// Cambia a una bóveda que ya existe; la actual se guarda y queda en su sitio.
  Future<void> _abrirBoveda(String ruta) async {
    final anterior = _controlador!;
    await anterior.guardarPendientes();
    if (anterior.estadoGuardado == EstadoGuardado.error) {
      throw StateError(anterior.errorGuardado ?? '');
    }
    final nuevo = await _abrir(await _ubicacion!.abrir(ruta));
    if (!mounted) {
      nuevo.dispose();
      return;
    }
    _avisarDe(nuevo);
    setState(() => _controlador = nuevo);
    // La pantalla anterior todavía lo escucha hasta el próximo fotograma.
    WidgetsBinding.instance.addPostFrameCallback((_) => anterior.dispose());
  }

  /// Los recordatorios son los de la bóveda abierta.
  void _avisarDe(ControladorBoveda controlador) {
    _widget?.cerrar();
    ServicioAvisos.actual?.dispose();
    if (!controlador.cargada) return;
    final control = controlEscrituraDe(controlador);
    final servicio = ServicioAvisos(
      controlador,
      CanalAvisosSistema(),
      puedeAvisar: () => !(control?.soloLectura ?? false),
    );
    ServicioAvisos.actual = servicio;
    unawaited(servicio.iniciar());
    _widget = WidgetInicio(controlador, avisos: servicio);
  }

  Future<void> _usarPredeterminada() async {
    try {
      await _ubicacion!.olvidar();
      await _inicializar();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  void dispose() {
    _widget?.cerrar();
    ServicioAvisos.actual?.dispose();
    _controlador?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_controlador != null) {
      return AplicacionNotekat(
        key: ObjectKey(_controlador),
        controller: _controlador!,
        ubicacion: _ubicacion,
        alAbrirBoveda: _abrirBoveda,
      );
    }
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: TemaAplicacion.build(Brightness.light),
      builder: (context, child) => BordeVentana(child: child!),
      home: Scaffold(
        appBar: VentanaEscritorio.instancia.activa
            ? AppBar(
                toolbarHeight: TemaAplicacion.altoCabecera,
                title: const ZonaArrastreVentana(
                  child: SizedBox(
                    height: TemaAplicacion.altoCabecera,
                    width: double.infinity,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Notekat'),
                    ),
                  ),
                ),
                actions: const [ControlesVentana()],
              )
            : null,
        body: Center(
          child: _error == null
              ? const CircularProgressIndicator()
              : Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _error is UbicacionNoDisponible
                            ? t(
                                'La carpeta de la bóveda no está disponible. Si está en un disco externo o en red, conéctalo y reinténtalo.',
                              )
                            : 'No se ha podido abrir el almacenamiento.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      SelectableText('$_error'),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _inicializar,
                        child: const Text('Reintentar'),
                      ),
                      if (_error is UbicacionNoDisponible) ...[
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: _usarPredeterminada,
                          child: Text(t('Usar la ubicación predeterminada')),
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

class AplicacionNotekat extends StatelessWidget {
  const AplicacionNotekat({
    super.key,
    required this.controller,
    this.ubicacion,
    this.alAbrirBoveda,
  });
  final ControladorBoveda controller;
  final UbicacionBoveda? ubicacion;
  final Future<void> Function(String ruta)? alAbrirBoveda;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // Escribir no reconstruye la aplicación entera: solo lo que muestra el
    // texto, que escucha al controlador.
    listenable: controller.avisosEstructura,
    builder: (context, _) => AmbitoControlEscritura(
      controlador: controller,
      child: MaterialApp(
        title: 'Notekat',
        debugShowCheckedModeBanner: false,
        builder: (context, child) => BordeVentana(child: child!),
        locale: Locale(GestorIdiomas.instancia.actual),
        supportedLocales: GestorIdiomas.disponibles.keys
            .map(Locale.new)
            .toList(),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: TemaAplicacion.build(
          Brightness.light,
          tema:
              controller.preferencias['tema'] as String? ??
              TemaAplicacion.predeterminado,
        ),
        darkTheme: TemaAplicacion.build(
          Brightness.dark,
          tema:
              controller.preferencias['tema'] as String? ??
              TemaAplicacion.predeterminado,
        ),
        themeMode: switch (controller.preferencias['apariencia']) {
          'sistema' => ThemeMode.system,
          'claro' => ThemeMode.light,
          'oscuro' => ThemeMode.dark,
          _ => controller.modoOscuro ? ThemeMode.dark : ThemeMode.light,
        },
        home: PantallaEspacio(
          controller: controller,
          ubicacion: ubicacion,
          alAbrirBoveda: alAbrirBoveda,
        ),
      ),
    ),
  );
}
