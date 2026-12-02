// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../actualizaciones/servicio_actualizaciones.dart';
import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/nota.dart';
import '../../dominio/proyecto.dart';
import '../../dominio/ruta_carpeta.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../../plugins/paquetes/manifiesto_plugin.dart';
import '../../plugins/paquetes/paquete_plugin.dart';
import '../../plugins/planificacion/plan.dart';
import '../../plugins/planificacion/proyecto_tipo.dart';
import '../componentes/icono_espacio.dart';
import '../tema_aplicacion.dart';
import 'panel_modulo_plugin.dart';

const nombresAporte = {
  TipoAporte.plantilla: 'Plantillas de nota',
  TipoAporte.fragmento: 'Fragmentos para el editor',
  TipoAporte.proyecto: 'Proyectos tipo',
};

/// Los integrados se traducen con el catálogo; los demás, con su ficha.
String nombreVisible(ManifiestoPlugin ficha) =>
    ficha.tipo == TipoPlugin.integrado
    ? t(ficha.nombre)
    : ficha.nombreEn(GestorIdiomas.instancia.actual);

/// Datos de la ficha de un plugin.
class FichaPlugin extends StatelessWidget {
  const FichaPlugin(this.ficha, {super.key});
  final ManifiestoPlugin ficha;

  @override
  Widget build(BuildContext context) {
    final descripcion = ficha.tipo == TipoPlugin.integrado
        ? t(ficha.descripcion)
        : ficha.descripcionEn(GestorIdiomas.instancia.actual);
    Widget dato(String rotulo, String valor) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              t(rotulo),
              style: TextStyle(
                fontSize: 12.5,
                color: TemaAplicacion.tenue(context),
              ),
            ),
          ),
          Expanded(
            child: SelectableText(valor, style: const TextStyle(fontSize: 13)),
          ),
        ],
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (descripcion.isNotEmpty) ...[
          Text(descripcion),
          const SizedBox(height: 14),
        ],
        dato('Autor', ficha.autor),
        dato('Versión', '${ficha.version}'),
        dato('Identificador', ficha.id),
        if (ficha.licencia.isNotEmpty) dato('Licencia', ficha.licencia),
        if (ficha.web.isNotEmpty) dato('Web', ficha.web),
        if (ficha.minima != null) dato('Necesita', 'Notekat ${ficha.minima}'),
        if (ficha.modulos.isNotEmpty)
          dato(
            'Módulos',
            ficha.modulos
                .map(
                  (m) =>
                      '${m.tituloEn(GestorIdiomas.instancia.actual)}: ${alcanceModulo(m)}',
                )
                .join('\n'),
          ),
        for (final tipo in TipoAporte.values)
          if (ficha.aportes.where((a) => a.tipo == tipo).toList()
              case final aportes when aportes.isNotEmpty)
            dato(
              nombresAporte[tipo]!,
              aportes
                  .map(
                    (a) => a.descripcion.isEmpty
                        ? a.titulo
                        : '${a.titulo}: ${a.descripcion}',
                  )
                  .join('\n'),
            ),
        if (ficha.novedades.isNotEmpty) dato('Novedades', ficha.novedades),
      ],
    );
  }
}

/// Muestra qué se va a importar antes de guardarlo.
class DialogoImportarPlugin extends StatelessWidget {
  const DialogoImportarPlugin({
    super.key,
    required this.paquete,
    required this.ajustes,
    this.instalado,
  });
  final PaquetePlugin paquete;

  /// Ajustes que se aplicarán si es un plugin integrado.
  final int ajustes;
  final ManifiestoPlugin? instalado;

  @override
  Widget build(BuildContext context) {
    final ficha = paquete.manifiesto;
    final anterior = instalado;
    final cambio = anterior == null
        ? 0
        : ficha.version.compareTo(anterior.version);
    final integrado = ficha.tipo == TipoPlugin.integrado;
    return AlertDialog(
      title: Text(nombreVisible(ficha)),
      scrollable: true,
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FichaPlugin(ficha),
            const Divider(height: 24),
            if (integrado)
              Text(
                t(
                  'Este plugin ya forma parte de Notekat. Se aplicarán los {cantidad} ajustes del paquete.',
                  {'cantidad': ajustes},
                ),
              )
            else ...[
              if (anterior != null) ...[
                Text(
                  t(
                    cambio > 0
                        ? 'Se actualizará de la versión {actual} a la {nueva}.'
                        : cambio < 0
                        ? 'Se volverá de la versión {actual} a la {nueva}, más antigua.'
                        : 'La versión {actual} ya está instalada y se sustituirá por la {nueva}.',
                    {
                      'actual': '${anterior.version}',
                      'nueva': '${ficha.version}',
                    },
                  ),
                ),
                if (anterior.autor != ficha.autor) ...[
                  const SizedBox(height: 8),
                  Text(
                    t('El plugin instalado es de otro autor: {autor}.', {
                      'autor': anterior.autor,
                    }),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
              ],
              Text(
                t(
                  'Los plugins importados no ejecutan código: solo aportan textos y la descripción de sus módulos. El autor lo declara el propio paquete y Notekat no lo comprueba.',
                ),
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.5,
                  color: TemaAplicacion.tenue(context),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(t('Cancelar')),
        ),
        FilledButton(
          key: const Key('confirmar-importar-plugin'),
          onPressed: () => Navigator.pop(context, true),
          child: Text(
            t(
              integrado
                  ? 'Aplicar ajustes'
                  : anterior == null
                  ? 'Importar'
                  : 'Sustituir',
            ),
          ),
        ),
      ],
    );
  }
}

/// Reúne notas y proyectos en un plugin para compartirlo.
class DialogoCrearPlugin extends StatefulWidget {
  const DialogoCrearPlugin({super.key, required this.controlador});
  final ControladorBoveda controlador;

  @override
  State<DialogoCrearPlugin> createState() => _EstadoDialogoCrearPlugin();
}

class _EstadoDialogoCrearPlugin extends State<DialogoCrearPlugin> {
  ControladorBoveda get c => widget.controlador;
  final _campos = {
    for (final clave in const [
      'nombre',
      'id',
      'version',
      'autor',
      'licencia',
      'web',
      'descripcion',
    ])
      clave: TextEditingController(text: clave == 'version' ? '1.0.0' : ''),
  };
  bool _idPropio = false;
  final _plantillas = <String>{};
  final _fragmentos = <String>{};
  final _proyectos = <String>{};

  /// El módulo que el plugin añade a la barra lateral, si se rellena.
  final _modulo = {
    for (final clave in const ['titulo', 'etiqueta', 'carpeta'])
      clave: TextEditingController(),
  };
  String _iconoModulo = '';
  String? _plantillaModulo;
  String? _error;

  @override
  void dispose() {
    for (final campo in [..._campos.values, ..._modulo.values]) {
      campo.dispose();
    }
    super.dispose();
  }

  static String _simplificar(String texto) {
    const con = 'áàäâãéèëêíìïîóòöôõúùüûñç';
    const sin = 'aaaaaeeeeiiiiooooouuuunc';
    final llano = texto.toLowerCase().split('').map((letra) {
      final i = con.indexOf(letra);
      return i < 0 ? letra : sin[i];
    }).join();
    final id = llano
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return id.length > 50 ? id.substring(0, 50) : id;
  }

  void _crear() {
    String campo(String clave) => _campos[clave]!.text.trim();
    try {
      if (campo('nombre').isEmpty) {
        throw const FormatException('El plugin no indica su nombre.');
      }
      if (campo('autor').isEmpty) {
        throw const FormatException('El plugin no indica su autor.');
      }
      if (c.pluginIntegrado(campo('id'))) {
        throw const FormatException(
          'Ese identificador es de un plugin de Notekat.',
        );
      }
      final aportes = <AportePlugin>[];
      final archivos = <String, String>{};
      void anadir(TipoAporte tipo, String titulo, String texto, String ext) {
        final ruta = '${tipo.name}s/${aportes.length + 1}.$ext';
        if (texto.trim().isEmpty) {
          throw const FormatException('Una de las notas elegidas está vacía.');
        }
        archivos[ruta] = texto;
        aportes.add(AportePlugin(tipo: tipo, titulo: titulo, archivo: ruta));
      }

      for (final (tipo, ids) in [
        (TipoAporte.plantilla, _plantillas),
        (TipoAporte.fragmento, _fragmentos),
      ]) {
        for (final id in ids) {
          final nota = c.notaPorId(id);
          if (nota != null) anadir(tipo, nota.titulo, nota.contenido, 'md');
        }
      }
      final plan = Plan(c.tareas, hitos: c.hitos, proyectos: c.proyectos);
      for (final proyecto in c.proyectos) {
        if (!_proyectos.contains(proyecto.id)) continue;
        anadir(
          TipoAporte.proyecto,
          proyecto.nombre,
          ProyectoTipo.aXml(proyecto, plan),
          'xml',
        );
      }
      final modulos = <ModuloPlugin>[];
      final titulo = _modulo['titulo']!.text.trim();
      final etiqueta = _modulo['etiqueta']!.text.trim().replaceFirst('#', '');
      final carpeta = RutaCarpeta.normalizar(_modulo['carpeta']!.text);
      final plantilla = c.notaPorId(_plantillaModulo ?? '');
      if (titulo.isNotEmpty ||
          etiqueta.isNotEmpty ||
          carpeta.isNotEmpty ||
          plantilla != null) {
        if (titulo.isEmpty) {
          throw const FormatException('El módulo no indica su título.');
        }
        const ruta = 'modulos/1.md';
        if (plantilla != null) {
          if (plantilla.contenido.trim().isEmpty) {
            throw const FormatException(
              'Una de las notas elegidas está vacía.',
            );
          }
          archivos[ruta] = plantilla.contenido;
        }
        final id = _simplificar(titulo);
        modulos.add(
          ModuloPlugin(
            // Un título de una letra, o solo con signos, no da para un
            // identificador.
            id: ManifiestoPlugin.idValido(id) ? id : 'modulo',
            titulo: titulo,
            icono: _iconoModulo,
            etiqueta: etiqueta,
            carpeta: carpeta,
            plantilla: plantilla == null ? '' : ruta,
          ),
        );
      }
      final paquete = PaquetePlugin(
        ManifiestoPlugin(
          id: campo('id'),
          version: VersionPlugin.leer(campo('version')),
          nombre: campo('nombre'),
          autor: campo('autor'),
          descripcion: campo('descripcion'),
          licencia: campo('licencia'),
          web: campo('web'),
          minima: VersionPlugin.leer(versionAplicacion),
          aportes: aportes,
          modulos: modulos,
        ),
        archivos,
      );
      // Si no se puede volver a leer, quien lo reciba tampoco podría.
      final bytes = paquete.aZip();
      Navigator.pop(context, PaquetePlugin.leer(bytes));
    } on FormatException catch (error) {
      setState(() => _error = t(error.message));
    }
  }

  Widget _campo(String clave, String rotulo, {int lineas = 1, int? maximo}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          key: Key('plugin-$clave'),
          controller: _campos[clave],
          maxLength: maximo,
          maxLines: lineas,
          decoration: InputDecoration(labelText: t(rotulo), counterText: ''),
          onChanged: (valor) {
            if (clave == 'id') _idPropio = true;
            if (clave == 'nombre' && !_idPropio) {
              _campos['id']!.text = _simplificar(valor);
            }
          },
        ),
      );

  Widget _lista<T>(
    String titulo,
    String vacio,
    List<T> opciones,
    String Function(T) id,
    String Function(T) nombre,
    Set<String> elegidos,
  ) => ExpansionTile(
    key: Key('plugin-lista-$titulo'),
    tilePadding: EdgeInsets.zero,
    shape: const Border(),
    title: Text(
      elegidos.isEmpty ? t(titulo) : '${t(titulo)} · ${elegidos.length}',
      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
    ),
    children: [
      if (opciones.isEmpty)
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            t(vacio),
            style: TextStyle(
              fontSize: 12.5,
              color: TemaAplicacion.tenue(context),
            ),
          ),
        )
      else
        SizedBox(
          height: (opciones.length * 44.0).clamp(44, 200),
          child: Material(
            type: MaterialType.transparency,
            child: ListView.builder(
              itemExtent: 44,
              itemCount: opciones.length,
              itemBuilder: (context, i) {
                final opcion = opciones[i];
                return CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(
                    nombre(opcion),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  value: elegidos.contains(id(opcion)),
                  onChanged: (valor) => setState(() {
                    if (valor ?? false) {
                      elegidos.add(id(opcion));
                    } else {
                      elegidos.remove(id(opcion));
                    }
                  }),
                );
              },
            ),
          ),
        ),
    ],
  );

  Widget _campoModulo(
    String clave,
    String rotulo, {
    int? maximo,
    String? pre,
  }) => TextField(
    key: Key('plugin-modulo-$clave'),
    controller: _modulo[clave],
    maxLength: maximo,
    decoration: InputDecoration(
      labelText: t(rotulo),
      prefixText: pre,
      counterText: '',
    ),
    // El rótulo cuenta si hay módulo: cambia al escribir el título.
    onChanged: clave == 'titulo' ? (_) => setState(() {}) : null,
  );

  Widget _seccionModulo(List<Nota> notas) {
    final primario = Theme.of(context).colorScheme.primary;
    final conTitulo = _modulo['titulo']!.text.trim().isNotEmpty;
    return ExpansionTile(
      key: const Key('plugin-lista-Módulo'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      shape: const Border(),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      title: Text(
        conTitulo ? '${t('Módulo')} · 1' : t('Módulo'),
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
      ),
      children: [
        Text(
          t(
            'Añade una entrada a la barra de módulos que reúne las notas de una etiqueta o de una carpeta y crea las nuevas con una plantilla.',
          ),
          style: TextStyle(
            fontSize: 12.5,
            height: 1.5,
            color: TemaAplicacion.tenue(context),
          ),
        ),
        const SizedBox(height: 12),
        _campoModulo('titulo', 'Título del módulo', maximo: 40),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _campoModulo('etiqueta', 'Etiqueta', maximo: 60, pre: '#'),
            ),
            const SizedBox(width: 12),
            Expanded(child: _campoModulo('carpeta', 'Carpeta', maximo: 120)),
          ],
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: const Key('plugin-modulo-plantilla'),
          initialValue: _plantillaModulo ?? '',
          isExpanded: true,
          decoration: InputDecoration(
            labelText: t('Plantilla de sus notas nuevas'),
          ),
          items: [
            DropdownMenuItem(value: '', child: Text(t('Sin plantilla'))),
            for (final nota in notas)
              DropdownMenuItem(
                value: nota.id,
                child: Text(nota.titulo, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (id) =>
              setState(() => _plantillaModulo = (id ?? '').isEmpty ? null : id),
        ),
        const SizedBox(height: 12),
        Text(
          t('Icono'),
          style: TextStyle(
            fontSize: 12.5,
            color: TemaAplicacion.tenue(context),
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 2,
          runSpacing: 2,
          children: [
            for (final (indice, entrada) in [
              const MapEntry('', Icons.extension_outlined),
              ...iconosEspacio.entries,
            ].indexed)
              IconButton(
                key: ValueKey('plugin-modulo-icono-${entrada.key}'),
                tooltip: t('Icono {numero}', {'numero': indice + 1}),
                isSelected: entrada.key == _iconoModulo,
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(
                  backgroundColor: entrada.key == _iconoModulo
                      ? primario.withValues(alpha: .14)
                      : null,
                ),
                icon: Icon(
                  entrada.value,
                  size: 20,
                  color: entrada.key == _iconoModulo ? primario : null,
                ),
                onPressed: () => setState(() => _iconoModulo = entrada.key),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final notas = c.notasActivas.toList()
      ..sort((a, b) => a.titulo.compareTo(b.titulo));
    return AlertDialog(
      title: Text(t('Crear plugin')),
      scrollable: true,
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 6),
            _campo('nombre', 'Nombre', maximo: 80),
            _campo('id', 'Identificador', maximo: 50),
            _campo('version', 'Versión', maximo: 17),
            _campo('autor', 'Autor', maximo: 120),
            _campo('descripcion', 'Descripción', lineas: 3, maximo: 1000),
            _campo('licencia', 'Licencia (opcional)', maximo: 80),
            _campo('web', 'Web (opcional)', maximo: 300),
            _seccionModulo(notas),
            _lista<Nota>(
              'Plantillas de nota',
              'No hay notas en este espacio.',
              notas,
              (n) => n.id,
              (n) => n.titulo,
              _plantillas,
            ),
            _lista<Nota>(
              'Fragmentos para el editor',
              'No hay notas en este espacio.',
              notas,
              (n) => n.id,
              (n) => n.titulo,
              _fragmentos,
            ),
            _lista<Proyecto>(
              'Proyectos tipo',
              'No hay proyectos en este espacio.',
              c.proyectos,
              (p) => p.id,
              (p) => p.nombre,
              _proyectos,
            ),
            const SizedBox(height: 10),
            Text(
              t(
                'El paquete incluirá el contenido de lo que elijas, sin adjuntos. En los textos puedes usar {{fecha}}, {{hora}} y {{titulo}}.',
              ),
              style: TextStyle(
                fontSize: 12.5,
                height: 1.5,
                color: TemaAplicacion.tenue(context),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                key: const Key('error-plugin'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('Cancelar')),
        ),
        FilledButton(
          key: const Key('crear-plugin-aceptar'),
          onPressed: _crear,
          child: Text(t('Exportar plugin')),
        ),
      ],
    );
  }
}
