// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../datos/ubicacion_boveda.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../../plugins/registro_plugins.dart';
import '../componentes/botones_telefono.dart';
import '../componentes/elementos_comunes.dart';
import 'almacen_adjuntos.dart';
import 'panel_plugins.dart';
import 'panel_ajustes_calendario.dart';
import 'panel_ajustes_casillas.dart';
import 'panel_ajustes_planificacion.dart';
import 'panel_exportacion.dart';
import 'panel_ubicacion.dart';
import 'panel_copia_seguridad.dart';
import 'panel_recordatorios.dart';
import 'panel_sincronizacion.dart';
import 'panel_acerca.dart';
import '../edicion/resaltado_markdown.dart';
import '../tema_aplicacion.dart';
import '../../sincronizacion/gestor_calendario.dart';
import '../../sincronizacion/gestor_origenes_tareas.dart';
import '../../sincronizacion/gestor_sincronizacion.dart';

class PanelOpciones extends StatefulWidget {
  const PanelOpciones({
    super.key,
    required this.controlador,
    required this.alAbrirNotas,
    this.alAbrirModulo,
    required this.sincronizacion,
    required this.calendario,
    required this.origenesTareas,
    this.seccionInicial = 'apariencia',
    this.ubicacion,
    this.alAbrirBoveda,
  });
  final ControladorBoveda controlador;
  final VoidCallback alAbrirNotas;

  /// Abre un módulo importado por su clave.
  final ValueChanged<String>? alAbrirModulo;
  final GestorSincronizacion sincronizacion;
  final GestorCalendario calendario;
  final GestorOrigenesTareas origenesTareas;
  final String seccionInicial;
  final UbicacionBoveda? ubicacion;
  final Future<void> Function(String ruta)? alAbrirBoveda;
  @override
  State<PanelOpciones> createState() => _EstadoPanelOpciones();
}

class _EstadoPanelOpciones extends State<PanelOpciones> {
  late String _seccion = widget.seccionInicial;
  final _xml = TextEditingController();
  late final _carpetaDiario = TextEditingController(
    text: widget.controlador.carpetaDiario,
  );
  late final _plantillaNota = TextEditingController(
    text: widget.controlador.plantillaNota,
  );
  late final _plantillaDiario = TextEditingController(
    text: widget.controlador.plantillaDiario,
  );
  String _catalogo = GestorIdiomas.instancia.actual;
  String? _mensaje;
  bool _modificado = false;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _cargarCatalogo();
  }

  @override
  void dispose() {
    _xml.dispose();
    _carpetaDiario.dispose();
    _plantillaNota.dispose();
    _plantillaDiario.dispose();
    super.dispose();
  }

  void _cargarCatalogo() {
    final guardado = widget.controlador.preferencias['idioma_xml_$_catalogo'];
    final gestor = GestorIdiomas.instancia;
    _xml.text = guardado is String
        ? gestor.completarCatalogo(_catalogo, guardado)
        : gestor.original(_catalogo);
    _modificado = false;
  }

  void _guardar() {
    try {
      GestorIdiomas.instancia.aplicar(_catalogo, _xml.text);
      widget.controlador.configurar('idioma_xml_$_catalogo', _xml.text);
      setState(() {
        _mensaje = t('Traducción guardada.');
        _modificado = false;
      });
    } catch (error) {
      setState(() => _mensaje = '${t('XML no válido.')} $error');
    }
  }

  bool get _catalogoPersonal =>
      widget.controlador.preferencias['idioma_xml_$_catalogo'] is String;

  /// Vuelve a la traducción que trae Notekat para este idioma, tras
  /// confirmarlo: se pierde lo cambiado, guardado o no.
  Future<void> _restablecer() async {
    final nombre = GestorIdiomas.disponibles[_catalogo] ?? _catalogo;
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: Text(t('¿Restablecer {idioma}?', {'idioma': nombre})),
        content: Text(
          t(
            'Se pierden tus cambios en este idioma y vuelve la traducción que trae Notekat. Exporta el XML antes si quieres conservarlos.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(contexto, false),
            child: Text(t('Cancelar')),
          ),
          FilledButton(
            key: const Key('confirmar-restablecer-idioma'),
            onPressed: () => Navigator.pop(contexto, true),
            child: Text(t('Restablecer')),
          ),
        ],
      ),
    );
    if (confirmado != true || !mounted) return;
    final gestor = GestorIdiomas.instancia;
    gestor.aplicar(_catalogo, gestor.original(_catalogo));
    widget.controlador.olvidarPreferencia('idioma_xml_$_catalogo');
    setState(() {
      _cargarCatalogo();
      _mensaje = t('Traducción original restablecida.');
    });
  }

  Future<void> _cambiarCatalogo(String codigo) async {
    if (_modificado) {
      final descartar = await showDialog<bool>(
        context: context,
        builder: (contexto) => AlertDialog(
          title: Text(t('Hay cambios sin guardar.')),
          content: Text(t('¿Quieres descartar los cambios del XML?')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(contexto, false),
              child: Text(t('Cancelar')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(contexto, true),
              child: Text(t('Descartar')),
            ),
          ],
        ),
      );
      if (descartar != true) return;
    }
    if (mounted) {
      setState(() {
        _catalogo = codigo;
        _cargarCatalogo();
        _mensaje = null;
      });
    }
  }

  Future<void> _archivo(bool importar) async {
    setState(() => _ocupado = true);
    try {
      if (importar) {
        final archivo = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: ['xml'],
        );
        if (archivo == null) return;
        final contenido = utf8.decode(await archivo.readAsBytes());
        GestorIdiomas.instancia.validar(contenido, _catalogo);
        if (mounted) {
          setState(() {
            _xml.text = contenido;
            _modificado = true;
            _mensaje = t(
              'XML importado. Pulsa Guardar traducción para aplicarlo.',
            );
          });
        }
      } else {
        await FilePicker.saveFile(
          fileName: '$_catalogo.xml',
          mimeType: 'application/xml',
          bytes: Uint8List.fromList(utf8.encode(_xml.text)),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _mensaje = '$error');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _elegirBotones(
    String clave, {
    required String titulo,
    required String ayuda,
    required Map<String, (IconData, String)> disponibles,
    required List<String> elegidos,
    required List<String> deFabrica,
    int? maximo,
  }) async {
    final nuevos = await showDialog<List<String>>(
      context: context,
      builder: (_) => DialogoBotones(
        titulo: t(titulo),
        ayuda: ayuda,
        disponibles: disponibles,
        elegidos: elegidos,
        deFabrica: deFabrica,
        maximo: maximo,
      ),
    );
    if (nuevos == null || !mounted) return;
    listEquals(nuevos, deFabrica)
        ? widget.controlador.olvidarPreferencia(clave)
        : widget.controlador.configurar(clave, nuevos);
  }

  static const _secciones = {
    'apariencia': (Icons.palette_outlined, 'Apariencia'),
    'escritura': (Icons.edit_note_outlined, 'Escritura'),
    'recordatorios': (Icons.notifications_outlined, 'Recordatorios'),
    'idiomas': (Icons.translate_rounded, 'Idiomas'),
    'boveda': (Icons.folder_outlined, 'Almacenamiento'),
    'plugins': (Icons.extension_outlined, 'Plugins'),
    'exportacion': (Icons.file_download_outlined, 'Exportación'),
    'sincronizacion': (Icons.sync_rounded, 'Sincronización'),
    'casillas': (Icons.fact_check_outlined, 'Casillas'),
    'calendario': (Icons.calendar_month_outlined, 'Calendario'),
    'planificacion': (Icons.view_timeline_outlined, 'Tareas avanzadas'),
    'acerca': (Icons.info_outline_rounded, 'Acerca de'),
  };

  /// Los menús de los plugins aparecen al activarlos.
  Iterable<String> get _visibles => _secciones.keys.where((clave) {
    final plugin = RegistroPlugins.porId(clave);
    return plugin == null ||
        widget.controlador.pluginHabilitado(plugin.identificador);
  });

  bool get _sincronizacion => widget.controlador.sincronizacionHabilitada;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limites) {
      final compacto = limites.maxWidth < 700;
      final seccion = _visibles.contains(_seccion) ? _seccion : 'apariencia';
      final contenido = switch (seccion) {
        'escritura' => _escritura(),
        'recordatorios' => _pagina([
          PanelRecordatorios(controlador: widget.controlador),
        ]),
        'idiomas' => _idiomas(),
        'boveda' => _boveda(),
        'plugins' => _pagina([
          PanelPlugins(
            controlador: widget.controlador,
            alConfigurar: (id) => setState(() => _seccion = id),
            alAbrirModulo: widget.alAbrirModulo,
          ),
        ]),
        'acerca' => const PanelAcerca(),
        'exportacion' when widget.controlador.exportacionHabilitada => _pagina([
          PanelExportacion(controlador: widget.controlador),
        ]),
        'sincronizacion' when _sincronizacion => PanelSincronizacion(
          gestor: widget.sincronizacion,
        ),
        'casillas' when widget.controlador.casillasHabilitadas => _pagina([
          PanelAjustesCasillas(controlador: widget.controlador),
        ]),
        'calendario' when widget.controlador.calendarioHabilitado => _pagina([
          PanelAjustesCalendario(gestor: widget.calendario),
        ]),
        'planificacion' when widget.controlador.planificacionHabilitada =>
          _pagina([
            PanelAjustesPlanificacion(
              controlador: widget.controlador,
              origenes: widget.origenesTareas,
            ),
          ]),
        _ => _apariencia(),
      };
      if (compacto) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              // Se recrea si la sección cambia desde otro sitio.
              child: KeyedSubtree(
                key: ValueKey(seccion),
                child: DropdownButtonFormField<String>(
                  key: const Key('seccion-opciones'),
                  initialValue: seccion,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: t('Opciones')),
                  items: [
                    for (final clave in _visibles)
                      DropdownMenuItem(
                        value: clave,
                        child: Text(t(_secciones[clave]!.$2)),
                      ),
                  ],
                  onChanged: (valor) {
                    if (valor != null) setState(() => _seccion = valor);
                  },
                ),
              ),
            ),
            Expanded(child: contenido),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 216,
            child: Material(
              color: TemaAplicacion.sidebar(context),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final clave in _visibles) ...[
                      if (clave == 'acerca') const Divider(height: 17),
                      _destino(clave),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: contenido),
        ],
      );
    },
  );

  Widget _destino(String clave) {
    final (icono, titulo) = _secciones[clave]!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: ListTile(
        key: ValueKey('opciones-$clave'),
        dense: true,
        visualDensity: VisualDensity.compact,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        leading: Icon(icono, size: 18),
        title: Text(t(titulo)),
        selected: _seccion == clave,
        selectedTileColor: Theme.of(context).colorScheme.primary
            .withValues(alpha: .12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        onTap: () => setState(() => _seccion = clave),
      ),
    );
  }

  /// Los ajustes no se estiran con la ventana: se leen en una columna.
  Widget _pagina(List<Widget> contenido) => ListView(
    key: ValueKey('contenido-$_seccion'),
    padding: const EdgeInsets.fromLTRB(32, 32, 32, 40),
    children: [
      Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: contenido,
          ),
        ),
      ),
    ],
  );

  Widget _titulo(String texto) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Text(
      t(texto),
      style: TemaAplicacion.tituloPagina.copyWith(
        color: Theme.of(context).colorScheme.onSurface,
      ),
    ),
  );

  Widget _apartado(String texto) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      t(texto),
      style: TemaAplicacion.tituloApartado.copyWith(
        color: Theme.of(context).colorScheme.onSurface,
      ),
    ),
  );

  TextStyle get _explicacion => TextStyle(
    fontSize: 13,
    height: 1.6,
    color: TemaAplicacion.tenue(context),
  );

  /// Opción excluyente con una muestra delante; se reparte en varias líneas
  /// cuando no cabe, a diferencia de un control segmentado.
  Widget _opcion({
    required Key key,
    required Widget muestra,
    required String nombre,
    required bool elegida,
    required VoidCallback alElegir,
  }) {
    final tema = Theme.of(context);
    return Semantics(
      button: true,
      selected: elegida,
      child: Material(
        color: elegida
            ? tema.colorScheme.primary.withValues(alpha: .1)
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: elegida ? tema.colorScheme.primary : tema.dividerColor,
            width: elegida ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(8),
          onTap: alElegir,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 9, 14, 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                muestra,
                const SizedBox(width: 9),
                Flexible(
                  child: Text(
                    t(nombre),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: elegida ? FontWeight.w600 : FontWeight.w500,
                      color: tema.colorScheme.onSurface,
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

  /// Cada tema se elige viendo su color, no solo su nombre.
  Widget _muestraTema(String clave, String nombre, bool elegido) => _opcion(
    key: ValueKey('tema-$clave'),
    nombre: nombre,
    elegida: elegido,
    alElegir: () => widget.controlador.configurar('tema', clave),
    muestra: Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: TemaAplicacion.semillas[clave],
      ),
      child: elegido
          ? const Icon(Icons.check, size: 13, color: Colors.white)
          : null,
    ),
  );

  static const _ejemploEditor =
      '## Notekat\n'
      '* **Markdown**: `código`, *cursiva* y ~~tachado~~\n'
      '- [ ] [[Bienvenido a Notekat]] #ideas\n'
      '> https://aleixenandros.github.io/notekat\n'
      '---';

  String get _esquemaEditor =>
      EsquemaEditor.valido(widget.controlador.preferencias['colores_editor']);

  Widget _muestraEsquema(String clave, String nombre) {
    final c = widget.controlador;
    final estilos = EsquemaEditor.estilos(context, clave);
    final cuerpo = Theme.of(context).colorScheme.onSurface;
    return _opcion(
      key: ValueKey('colores-editor-$clave'),
      nombre: nombre,
      elegida: _esquemaEditor == clave,
      alElegir: () => c.configurar('colores_editor', clave),
      muestra: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final parte in const [
            ParteMarkdown.encabezado,
            ParteMarkdown.marca,
            ParteMarkdown.codigo,
          ])
            Container(
              width: 9,
              height: 9,
              margin: const EdgeInsetsDirectional.only(end: 3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: estilos[parte]?.color ?? cuerpo,
              ),
            ),
        ],
      ),
    );
  }

  Widget _opcionListado(bool arbol, IconData icono, String nombre) {
    final c = widget.controlador;
    final elegida = c.listadoEnArbol == arbol;
    return _opcion(
      key: ValueKey(arbol ? 'listado-arbol' : 'listado-separado'),
      nombre: nombre,
      elegida: elegida,
      alElegir: () => c.cambiarListado(enArbol: arbol),
      muestra: Icon(
        icono,
        size: 18,
        color: elegida ? Theme.of(context).colorScheme.primary : null,
      ),
    );
  }

  Widget _escritura() {
    final c = widget.controlador;
    return _pagina([
      _titulo('Escritura'),
      SwitchListTile(
        key: const Key('sugerencias-editor-opcion'),
        contentPadding: EdgeInsets.zero,
        title: Text(t('Sugerencias al escribir')),
        subtitle: Text(
          t(
            'Propone notas al escribir [[ y etiquetas al escribir #. Se eligen con las flechas y se insertan con Intro o Tab.',
          ),
        ),
        value: c.sugerenciasEditor,
        onChanged: (valor) => c.configurar('sugerencias_editor', valor),
      ),
      const SizedBox(height: 28),
      _apartado('Notas nuevas'),
      const SizedBox(height: 10),
      TextField(
        key: const Key('plantilla-nota'),
        controller: _plantillaNota,
        minLines: 3,
        maxLines: 10,
        style: const TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 13,
          height: 1.6,
          letterSpacing: 0,
        ),
        decoration: InputDecoration(
          labelText: t('Plantilla de las notas nuevas'),
          helperText: t(
            'Texto con el que empieza cada nota nueva. Puedes usar {{fecha}}, {{hora}} y {{titulo}}. Vacía, la nota empieza en blanco.',
          ),
          helperMaxLines: 3,
          alignLabelWithHint: true,
          floatingLabelBehavior: FloatingLabelBehavior.always,
        ),
        onChanged: (texto) => c.configurar('nota_plantilla', texto),
      ),
      const SizedBox(height: 28),
      _apartado('Plantillas propias'),
      Text(
        t(
          'Cualquier nota puede ser una plantilla: elige Usar como plantilla en su menú. Las notas que crees con ella empiezan con su texto, y también valen {{fecha}}, {{hora}} y {{titulo}}. Para cambiarla, edita la nota.',
        ),
        style: _explicacion,
      ),
      const SizedBox(height: 8),
      for (final plantilla in c.plantillas)
        ListTile(
          key: ValueKey('opcion-plantilla-${plantilla.id}'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: const Icon(iconoPlantilla, size: 18),
          title: Text(plantilla.titulo),
          trailing: IconButton(
            tooltip: t('Dejar de usar como plantilla'),
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => c.marcarPlantilla(plantilla.id, false),
          ),
        ),
      const SizedBox(height: 28),
      _apartado('Nota diaria'),
      Text(
        t(
          'La nota de hoy lleva la fecha como título. Se abre con el botón del calendario, junto al de nueva nota, o desde los comandos; si no existe, se crea.',
        ),
        style: _explicacion,
      ),
      const SizedBox(height: 22),
      TextField(
        key: const Key('carpeta-diario'),
        controller: _carpetaDiario,
        decoration: InputDecoration(
          labelText: t('Carpeta de las notas diarias'),
          helperText: t('Déjala vacía para no usar ninguna carpeta.'),
          floatingLabelBehavior: FloatingLabelBehavior.always,
        ),
        onChanged: (texto) => c.configurar('diario_carpeta', texto),
      ),
      // La etiqueta del campo siguiente sobresale por arriba.
      const SizedBox(height: 28),
      TextField(
        key: const Key('plantilla-diario'),
        controller: _plantillaDiario,
        minLines: 4,
        maxLines: 10,
        style: const TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 13,
          height: 1.6,
          letterSpacing: 0,
        ),
        decoration: InputDecoration(
          labelText: t('Plantilla de la nota diaria'),
          helperText: t(
            'Texto con el que empieza cada nota diaria. Puedes usar {{fecha}}, {{hora}} y {{titulo}}.',
          ),
          helperMaxLines: 3,
          alignLabelWithHint: true,
          floatingLabelBehavior: FloatingLabelBehavior.always,
        ),
        onChanged: (texto) => c.configurar('diario_plantilla', texto),
      ),
    ]);
  }

  /// Tamaño, ancho de línea y letra del texto de las notas. No toca el resto
  /// de la interfaz, que sigue el tamaño que pida el sistema.
  List<Widget> _textoNotas() {
    final c = widget.controlador;
    const tamanos = ControladorBoveda.tamanosTexto;
    final tamano = c.tamanoTexto;
    final tenue = TemaAplicacion.tenue(context);
    return [
      Row(
        children: [
          Icon(Icons.text_fields, size: 14, color: tenue),
          Expanded(
            child: Slider(
              key: const Key('texto-tamano'),
              min: 0,
              max: tamanos.length - 1,
              divisions: tamanos.length - 1,
              value: tamanos.indexOf(tamano).toDouble(),
              label: '$tamano %',
              semanticFormatterCallback: (valor) =>
                  '${tamanos[valor.round()]} %',
              onChanged: (valor) =>
                  c.configurar('texto_tamano', tamanos[valor.round()]),
            ),
          ),
          Icon(Icons.text_fields, size: 22, color: tenue),
          const SizedBox(width: 12),
          SizedBox(
            width: 52,
            child: Text(
              '$tamano %',
              key: const Key('texto-tamano-valor'),
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontSize: 13,
                fontFeatures: TemaAplicacion.cifrasTabulares,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border.all(color: Theme.of(context).dividerColor),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          t('Así se verá el texto de tus notas.'),
          key: const Key('texto-muestra'),
          textScaler: TextScaler.linear(
            MediaQuery.textScalerOf(context).scale(100) / 100 * tamano / 100,
          ),
          style: const TextStyle(fontSize: 16, height: 1.7),
        ),
      ),
      const SizedBox(height: 22),
      Text(t('Ancho de la línea'), style: _explicacion),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (clave, icono, nombre) in const [
            ('estrecho', Icons.crop_portrait_outlined, 'Estrecho'),
            ('normal', Icons.width_normal_outlined, 'Normal'),
            ('ancho', Icons.width_wide_outlined, 'Ancho'),
            ('completo', Icons.width_full_outlined, 'Completo'),
          ])
            _opcion(
              key: ValueKey('texto-ancho-$clave'),
              nombre: nombre,
              elegida: c.anchoTexto == clave,
              alElegir: () => c.configurar('texto_ancho', clave),
              muestra: Icon(
                icono,
                size: 18,
                color: c.anchoTexto == clave
                    ? Theme.of(context).colorScheme.primary
                    : null,
              ),
            ),
        ],
      ),
      const SizedBox(height: 22),
      Text(t('Letra al escribir'), style: _explicacion),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (proporcional, icono, nombre) in const [
            (false, Icons.code, 'Ancho fijo'),
            (true, Icons.notes, 'Proporcional'),
          ])
            _opcion(
              key: ValueKey(
                'texto-editor-${proporcional ? 'proporcional' : 'fijo'}',
              ),
              nombre: nombre,
              elegida: c.editorProporcional == proporcional,
              alElegir: () => c.configurar(
                'texto_editor',
                proporcional ? 'proporcional' : 'fijo',
              ),
              muestra: Icon(
                icono,
                size: 18,
                color: c.editorProporcional == proporcional
                    ? Theme.of(context).colorScheme.primary
                    : null,
              ),
            ),
        ],
      ),
      const SizedBox(height: 10),
      Text(
        t(
          'El tamaño y el ancho valen para leer y para escribir; el resto de la aplicación no cambia. La línea se mide en letras: al agrandar el texto, se ensancha con él. Con la letra de ancho fijo, las tablas y las sangrías quedan alineadas al escribir.',
        ),
        style: _explicacion,
      ),
    ];
  }

  Widget _apariencia() {
    final c = widget.controlador;
    return _pagina([
      _titulo('Apariencia'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final entrada in {
            'oscuro': (Icons.dark_mode_outlined, 'Oscuro'),
            'claro': (Icons.light_mode_outlined, 'Claro'),
            'sistema': (Icons.brightness_auto_outlined, 'Sistema'),
          }.entries)
            Builder(
              builder: (context) {
                final elegida =
                    ((c.preferencias['apariencia'] as String?) ??
                        (c.modoOscuro ? 'oscuro' : 'claro')) ==
                    entrada.key;
                return _opcion(
                  key: ValueKey('apariencia-${entrada.key}'),
                  nombre: entrada.value.$2,
                  elegida: elegida,
                  alElegir: () => c.configurar('apariencia', entrada.key),
                  muestra: Icon(
                    entrada.value.$1,
                    size: 18,
                    color: elegida
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                );
              },
            ),
        ],
      ),
      const SizedBox(height: 28),
      _apartado('Tema de color'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final entrada in {
            'zafiro': 'Zafiro',
            'esmeralda': 'Esmeralda',
            'amatista': 'Amatista',
            'bosque': 'Bosque',
            'oceano': 'Océano',
            'ambar': 'Ámbar',
          }.entries)
            _muestraTema(
              entrada.key,
              entrada.value,
              (c.preferencias['tema'] ?? TemaAplicacion.predeterminado) ==
                  entrada.key,
            ),
        ],
      ),
      const SizedBox(height: 28),
      _apartado('Lista de notas'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _opcionListado(
            true,
            Icons.account_tree_outlined,
            'Árbol de carpetas',
          ),
          _opcionListado(
            false,
            Icons.view_agenda_outlined,
            'Carpetas y notas separadas',
          ),
        ],
      ),
      const SizedBox(height: 10),
      Text(
        t(
          'El árbol muestra cada nota bajo su carpeta. La vista separada filtra la lista al elegir una carpeta.',
        ),
        style: _explicacion,
      ),
      if (c.listadoEnArbol)
        SwitchListTile(
          key: const Key('guias-arbol-opcion'),
          contentPadding: EdgeInsets.zero,
          title: Text(t('Líneas del árbol')),
          subtitle: Text(
            t(
              'Une cada carpeta con lo que contiene, con su color si lo tiene.',
            ),
          ),
          value: c.guiasArbol,
          onChanged: (valor) => c.configurar('guias_arbol', valor),
        ),
      const SizedBox(height: 28),
      _apartado('Texto de las notas'),
      ..._textoNotas(),
      const SizedBox(height: 28),
      _apartado('Editor'),
      SwitchListTile(
        key: const Key('numeros-linea-opcion'),
        contentPadding: EdgeInsets.zero,
        title: Text(t('Números de línea')),
        subtitle: Text(
          t('Numera las líneas en el margen izquierdo al editar.'),
        ),
        value: c.numerosLinea,
        onChanged: (valor) => c.configurar('numeros_linea', valor),
      ),
      SwitchListTile(
        key: const Key('vista-viva-opcion'),
        contentPadding: EdgeInsets.zero,
        title: Text(t('Vista viva')),
        subtitle: Text(
          t(
            'Al editar, el texto se ve con su formato y las marcas de Markdown solo asoman en la línea del cursor.',
          ),
        ),
        value: c.vistaViva,
        onChanged: (valor) => c.configurar('vista_viva', valor),
      ),
      const SizedBox(height: 18),
      _apartado('Botones del teléfono'),
      ListTile(
        key: const Key('elegir-botones-telefono'),
        contentPadding: EdgeInsets.zero,
        title: Text(t('Barra inferior')),
        subtitle: Text(
          [
            for (final id in BotonesTelefono.enCapsula(c))
              t(BotonesTelefono.capsula[id]!.$2),
            t('Módulos'),
          ].join(' · '),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _elegirBotones(
          BotonesTelefono.claveCapsula,
          titulo: 'Barra inferior',
          ayuda: t(
            'Elige hasta {cantidad} botones. «Módulos» está siempre, porque lleva a las opciones.',
            {'cantidad': BotonesTelefono.maximoCapsula},
          ),
          disponibles: BotonesTelefono.capsula,
          elegidos: BotonesTelefono.enCapsula(c),
          deFabrica: BotonesTelefono.capsulaDeFabrica,
          maximo: BotonesTelefono.maximoCapsula,
        ),
      ),
      ListTile(
        key: const Key('elegir-botones-formato'),
        contentPadding: EdgeInsets.zero,
        title: Text(t('Barra de formato')),
        subtitle: Text(
          BotonesTelefono.enFormato(c).isEmpty
              ? t('Los de fábrica')
              : BotonesTelefono.enFormato(c).map(t).join(' · '),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _elegirBotones(
          BotonesTelefono.claveFormato,
          titulo: 'Barra de formato',
          ayuda: t(
            'Se ven los que caben, en este orden; los demás esperan en «Más». Sin ninguno, vuelven los de fábrica.',
          ),
          disponibles: BotonesTelefono.formato,
          elegidos: BotonesTelefono.enFormato(c),
          deFabrica: const [],
        ),
      ),
      const SizedBox(height: 18),
      _apartado('Colores del editor'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final entrada in EsquemaEditor.todos.entries)
            _muestraEsquema(entrada.key, entrada.value.nombre),
        ],
      ),
      const SizedBox(height: 12),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border.all(color: Theme.of(context).dividerColor),
          borderRadius: BorderRadius.circular(8),
        ),
        child: ExcludeSemantics(
          child: Text.rich(
            ResaltadoMarkdown.muestra(
              context,
              _ejemploEditor,
              _esquemaEditor,
              estilo: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 13,
                height: 1.75,
                letterSpacing: 0,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            key: const Key('ejemplo-editor'),
          ),
        ),
      ),
    ]);
  }

  Widget _idiomas() {
    final c = widget.controlador;
    return _pagina([
      _titulo('Idiomas'),
      _apartado('Idioma de la aplicación'),
      DropdownButtonFormField<String>(
        initialValue: GestorIdiomas.instancia.actual,
        items: GestorIdiomas.disponibles.entries
            .map(
              (entrada) => DropdownMenuItem(
                value: entrada.key,
                child: Text(entrada.value),
              ),
            )
            .toList(),
        onChanged: (valor) {
          if (valor == null) return;
          GestorIdiomas.instancia.actual = valor;
          c.configurar('idioma', valor);
        },
      ),
      const SizedBox(height: 32),
      _apartado('Editor de traducciones XML'),
      Text(
        t(
          'Edita los valores de texto, conserva las claves y los marcadores {cantidad} o {fecha}. Los cambios se aplican al guardar.',
        ),
        style: _explicacion,
      ),
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(
        key: ValueKey(_catalogo),
        initialValue: _catalogo,
        items: GestorIdiomas.disponibles.entries
            .map(
              (entrada) => DropdownMenuItem(
                value: entrada.key,
                child: Text(entrada.value),
              ),
            )
            .toList(),
        onChanged: _ocupado
            ? null
            : (valor) {
                if (valor != null) _cambiarCatalogo(valor);
              },
      ),
      const SizedBox(height: 16),
      TextField(
        key: const Key('editor-xml'),
        controller: _xml,
        minLines: 12,
        maxLines: 18,
        autocorrect: false,
        enableSuggestions: false,
        style: const TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 12,
          height: 1.6,
          letterSpacing: 0,
        ),
        onChanged: (_) {
          if (!_modificado) setState(() => _modificado = true);
        },
      ),
      const SizedBox(height: 16),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          FilledButton(
            onPressed: _ocupado ? null : _guardar,
            child: Text(t('Guardar traducción')),
          ),
          OutlinedButton(
            onPressed: _ocupado ? null : () => _archivo(true),
            child: Text(t('Importar XML')),
          ),
          OutlinedButton(
            onPressed: _ocupado ? null : () => _archivo(false),
            child: Text(t('Exportar XML')),
          ),
          TextButton.icon(
            key: const Key('restablecer-idioma'),
            icon: const Icon(Icons.restart_alt, size: 18),
            onPressed: _ocupado || !(_catalogoPersonal || _modificado)
                ? null
                : _restablecer,
            label: Text(t('Restablecer el original')),
          ),
        ],
      ),
      if (_mensaje != null)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: SelectableText(_mensaje!),
        ),
    ]);
  }

  Widget _boveda() {
    final c = widget.controlador;
    return _pagina([
      _titulo('Almacenamiento'),
      _apartado('Notas de ejemplo'),
      Text(
        t(
          'Añade tres notas con ejemplos de Markdown y un toque de Chiquito Ipsum.',
        ),
        style: _explicacion,
      ),
      const SizedBox(height: 14),
      OutlinedButton.icon(
        icon: const Icon(Icons.auto_stories_outlined, size: 18),
        label: Text(t('Añadir notas de ejemplo')),
        onPressed: () {
          c.anadirNotasEjemplo();
          widget.alAbrirNotas();
        },
      ),
      const SizedBox(height: 28),
      const Divider(),
      const SizedBox(height: 28),
      AlmacenAdjuntos(controlador: c),
      const SizedBox(height: 28),
      const Divider(),
      const SizedBox(height: 28),
      _apartado('Ubicación de la bóveda'),
      SelectableText(
        c.repositorio.location,
        style: const TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 12.5,
          height: 1.6,
          letterSpacing: 0,
        ),
      ),
      const SizedBox(height: 10),
      Text(
        t(
          'Las notas y tareas se guardan en este dispositivo. Exporta tus notas o sincroniza para conservar otra copia.',
        ),
        style: _explicacion,
      ),
      if (widget.ubicacion case final ubicacion?)
        PanelUbicacion(
          ubicacion: ubicacion,
          controlador: c,
          sincronizacion: widget.sincronizacion,
          alAbrirBoveda: widget.alAbrirBoveda,
        ),
      const SizedBox(height: 28),
      const Divider(),
      const SizedBox(height: 28),
      _apartado('Copia de seguridad'),
      PanelCopiaSeguridad(
        controlador: c,
        sincronizacion: widget.sincronizacion,
      ),
    ]);
  }
}
