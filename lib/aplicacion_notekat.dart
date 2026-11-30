// Compatibilidad con el renderizador Markdown hasta su migración a material_ui.
// ignore_for_file: deprecated_member_use

import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'aplicacion/controlador_boveda.dart';
import 'datos/fabrica_repositorio.dart';
import 'interfaz/tema_aplicacion.dart';
import 'interfaz/pantalla_espacio.dart';
import 'interfaz/ventana_escritorio.dart';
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
      final repositorio = await crearRepositorioBoveda();
      final controller = ControladorBoveda(repositorio);
      await controller.inicializar();
      for (final codigo in GestorIdiomas.disponibles.keys) {
        final fuente = controller.preferencias['idioma_xml_$codigo'];
        if (fuente is String) {
          final gestor = GestorIdiomas.instancia;
          gestor.aplicar(codigo, gestor.completarCatalogo(codigo, fuente));
        }
      }
      final idioma = controller.preferencias['idioma'] as String? ?? 'es';
      GestorIdiomas.instancia.actual =
          GestorIdiomas.disponibles.containsKey(idioma) ? idioma : 'es';
      if (!mounted) {
        controller.dispose();
        return;
      }
      setState(() => _controlador = controller);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  void dispose() {
    _controlador?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_controlador != null) {
      return AplicacionNotekat(controller: _controlador!);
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
                      const Text('No se ha podido abrir el almacenamiento.'),
                      const SizedBox(height: 12),
                      SelectableText('$_error'),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _inicializar,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

class AplicacionNotekat extends StatelessWidget {
  const AplicacionNotekat({super.key, required this.controller});
  final ControladorBoveda controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => MaterialApp(
      title: 'Notekat',
      debugShowCheckedModeBanner: false,
      builder: (context, child) => BordeVentana(child: child!),
      locale: Locale(GestorIdiomas.instancia.actual),
      supportedLocales: GestorIdiomas.disponibles.keys.map(Locale.new).toList(),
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
      home: PantallaEspacio(controller: controller),
    ),
  );
}
