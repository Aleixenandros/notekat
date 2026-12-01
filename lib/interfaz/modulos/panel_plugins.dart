// ignore_for_file: deprecated_member_use
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../actualizaciones/servicio_actualizaciones.dart';
import '../../aplicacion/controlador_boveda.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../../plugins/paquetes/fichas_integradas.dart';
import '../../plugins/paquetes/manifiesto_plugin.dart';
import '../../plugins/paquetes/paquete_plugin.dart';
import '../../plugins/plugin_notekat.dart';
import '../../plugins/registro_plugins.dart';
import '../componentes/elementos_comunes.dart';
import '../tema_aplicacion.dart';
import 'dialogos_plugins.dart';

/// Sección de Opciones que activa, importa y exporta los plugins.
class PanelPlugins extends StatefulWidget {
  const PanelPlugins({
    super.key,
    required this.controlador,
    required this.alConfigurar,
  });
  final ControladorBoveda controlador;
  final ValueChanged<String> alConfigurar;

  @override
  State<PanelPlugins> createState() => _EstadoPanelPlugins();
}

class _EstadoPanelPlugins extends State<PanelPlugins> {
  ControladorBoveda get c => widget.controlador;
  Map<String, ManifiestoPlugin> _fichas = const {};
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    FichasIntegradas.cargar().then((fichas) {
      if (mounted) setState(() => _fichas = fichas);
    });
  }

  Future<void> _conArchivo(Future<void> Function() accion) async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      await accion();
    } on FormatException catch (error) {
      if (mounted) mostrarAviso(context, t(error.message));
    } catch (error) {
      if (mounted) mostrarAviso(context, '$error');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _importar() => _conArchivo(() async {
    final archivo = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['zip', 'xml'],
    );
    if (archivo == null) return;
    final tamano = archivo.lengthSync() ?? await archivo.length();
    if ((tamano ?? 0) > PaquetePlugin.maximoComprimido) {
      throw const FormatException('El plugin es demasiado grande.');
    }
    final paquete = PaquetePlugin.leer(await archivo.readAsBytes());
    final ficha = paquete.manifiesto;
    final minima = ficha.minima;
    if (minima != null &&
        VersionPlugin.leer(versionAplicacion).compareTo(minima) < 0) {
      throw const FormatException(
        'Este plugin necesita una versión más reciente de Notekat.',
      );
    }
    final integrado = RegistroPlugins.porId(ficha.id);
    if ((integrado == null) == (ficha.tipo == TipoPlugin.integrado)) {
      throw FormatException(
        integrado == null
            ? 'Este plugin necesita una versión más reciente de Notekat.'
            : 'Ese identificador es de un plugin de Notekat.',
      );
    }
    if (!mounted) return;
    final aceptado = await showDialog<bool>(
      context: context,
      builder: (_) => DialogoImportarPlugin(
        paquete: paquete,
        ajustes: integrado == null
            ? 0
            : ajustesAdmitidos(integrado, ficha).length,
        instalado: PluginsInstalados.desde(c.preferencias)
            .where((p) => p.manifiesto.id == ficha.id)
            .firstOrNull
            ?.manifiesto,
      ),
    );
    if (aceptado != true || !mounted) return;
    c.importarPlugin(paquete);
    mostrarAviso(
      context,
      t(integrado == null ? 'Plugin importado.' : 'Ajustes aplicados.'),
    );
  });

  Future<void> _exportar(PaquetePlugin paquete) => _conArchivo(() async {
    final destino = await FilePicker.saveFile(
      fileName: paquete.nombreArchivo,
      bytes: paquete.aZip(),
      mimeType: 'application/zip',
    );
    if (destino != null && mounted) {
      mostrarAviso(context, t('Exportación completada.'));
    }
  });

  Future<void> _crear() async {
    final paquete = await showDialog<PaquetePlugin>(
      context: context,
      builder: (_) => DialogoCrearPlugin(controlador: c),
    );
    if (paquete != null && mounted) await _exportar(paquete);
  }

  Future<void> _desinstalar(ManifiestoPlugin ficha) async {
    final quitar = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: Text(t('Desinstalar plugin')),
        content: Text(
          t(
            'Se quitará «{titulo}». Las notas y los proyectos creados con él se conservan.',
            {'titulo': ficha.nombre},
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(contexto, false),
            child: Text(t('Cancelar')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(contexto, true),
            child: Text(t('Desinstalar')),
          ),
        ],
      ),
    );
    if (quitar == true) c.desinstalarPlugin(ficha.id);
  }

  void _detalles(ManifiestoPlugin ficha) => showDialog<void>(
    context: context,
    builder: (contexto) => AlertDialog(
      title: Text(ficha.nombreEn(GestorIdiomas.instancia.actual)),
      scrollable: true,
      content: SizedBox(width: 460, child: FichaPlugin(ficha)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(contexto),
          child: Text(t('Cerrar')),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final explicacion = TextStyle(
      fontSize: 13,
      height: 1.6,
      color: TemaAplicacion.tenue(context),
    );
    final importados = PluginsInstalados.desde(c.preferencias);
    Widget apartado(String texto) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 10),
      child: Text(
        t(texto),
        style: TemaAplicacion.tituloApartado.copyWith(
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t('Plugins'),
          style: TemaAplicacion.tituloPagina.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            OutlinedButton.icon(
              key: const Key('importar-plugin'),
              onPressed: _ocupado ? null : _importar,
              icon: const Icon(Icons.file_upload_outlined, size: 18),
              label: Text(t('Importar plugin')),
            ),
            OutlinedButton.icon(
              key: const Key('crear-plugin'),
              onPressed: _ocupado ? null : _crear,
              icon: const Icon(Icons.add, size: 18),
              label: Text(t('Crear plugin')),
            ),
          ],
        ),
        if (importados.isNotEmpty) ...[
          apartado('Importados'),
          for (final paquete in importados) ...[
            _tarjetaImportado(context, paquete),
            const SizedBox(height: 14),
          ],
        ],
        apartado('Incluidos en Notekat'),
        for (final plugin in RegistroPlugins.integrados) ...[
          _tarjeta(context, plugin, explicacion),
          const SizedBox(height: 14),
        ],
        Text(
          t(
            'Los plugins importados aportan plantillas, fragmentos y proyectos tipo. No se ejecuta código descargado de terceros.',
          ),
          style: explicacion,
        ),
      ],
    );
  }

  Widget _credito(BuildContext context, ManifiestoPlugin ficha) => Text(
    t('Versión {version} · {autor}', {
      'version': '${ficha.version}',
      'autor': ficha.autor,
    }),
    style: TextStyle(
      fontSize: 12,
      fontFeatures: TemaAplicacion.cifrasTabulares,
      color: TemaAplicacion.tenue(context),
    ),
  );

  Widget _boton(
    String clave,
    IconData icono,
    String texto,
    VoidCallback alPulsar,
  ) => OutlinedButton.icon(
    key: Key(clave),
    onPressed: _ocupado ? null : alPulsar,
    icon: Icon(icono, size: 18),
    label: Text(t(texto)),
  );

  Widget _tarjetaImportado(BuildContext context, PaquetePlugin paquete) {
    final ficha = paquete.manifiesto;
    final idioma = GestorIdiomas.instancia.actual;
    return Card(
      key: ValueKey('importado-${ficha.id}'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 12, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              key: Key('activar-importado-${ficha.id}'),
              contentPadding: EdgeInsets.zero,
              title: Text(ficha.nombreEn(idioma)),
              subtitle: ficha.descripcionEn(idioma).isEmpty
                  ? null
                  : Text(ficha.descripcionEn(idioma)),
              value: PluginsInstalados.activo(ficha.id, c.preferencias),
              onChanged: (valor) =>
                  c.configurar(PluginsInstalados.claveActivo(ficha.id), valor),
            ),
            _credito(context, ficha),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _boton(
                  'detalles-${ficha.id}',
                  Icons.info_outline,
                  'Detalles',
                  () => _detalles(ficha),
                ),
                _boton(
                  'exportar-plugin-${ficha.id}',
                  Icons.file_download_outlined,
                  'Exportar',
                  () => _exportar(paquete),
                ),
                _boton(
                  'desinstalar-${ficha.id}',
                  Icons.delete_outline,
                  'Desinstalar',
                  () => _desinstalar(ficha),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _tarjeta(
    BuildContext context,
    PluginNotekat plugin,
    TextStyle explicacion,
  ) {
    final activo = c.pluginHabilitado(plugin.identificador);
    final ficha = _fichas[plugin.identificador];
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 12, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              key: Key('activar-plugin-${plugin.identificador}'),
              contentPadding: EdgeInsets.zero,
              title: Text(t(plugin.nombre)),
              subtitle: Text(t(plugin.descripcion)),
              value: activo,
              onChanged: (valor) =>
                  c.configurar(plugin.clavePreferencia, valor),
            ),
            if (plugin.ayudaActivacion.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(t(plugin.ayudaActivacion), style: explicacion),
            ],
            if (ficha != null) ...[
              const SizedBox(height: 8),
              _credito(context, ficha),
            ],
            if ((activo && plugin.tieneAjustes) || ficha != null) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (activo && plugin.tieneAjustes)
                    _boton(
                      'configurar-${plugin.identificador}',
                      Icons.tune,
                      'Configurar',
                      () => widget.alConfigurar(plugin.identificador),
                    ),
                  if (ficha != null)
                    _boton(
                      'exportar-plugin-${plugin.identificador}',
                      Icons.file_download_outlined,
                      'Exportar',
                      () => _exportar(
                        paqueteIntegrado(plugin, ficha, c.preferencias),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
