// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../aplicacion/controlador_boveda.dart';
import '../../../dominio/proyecto.dart';
import '../../../dominio/tarea.dart';
import '../../../idiomas/gestor_idiomas.dart';
import '../../../plugins/ajustes_planificacion.dart';
import '../../../plugins/paquetes/manifiesto_plugin.dart';
import '../../../plugins/paquetes/paquete_plugin.dart';
import '../../../plugins/planificacion/exportacion_plan.dart';
import '../../../plugins/planificacion/fechas_plan.dart';
import '../../../plugins/planificacion/operaciones_plan.dart';
import '../../../plugins/planificacion/plan.dart';
import '../../componentes/elementos_comunes.dart';
import '../../componentes/selector_espacio.dart';
import '../../tema_aplicacion.dart';
import 'comunes_plan.dart';
import 'dialogos_plan.dart';
import 'vista_gantt.dart';
import 'vista_hitos.dart';
import 'vista_hoja_ruta.dart';
import 'vista_lista.dart';
import 'vista_resumen.dart';
import 'vista_tablero.dart';

/// Módulo Tareas con el plugin de tareas avanzadas activo.
class PanelPlanificacion extends StatefulWidget {
  const PanelPlanificacion({
    super.key,
    required this.controlador,
    required this.alAbrirNota,
    required this.alAbrirAjustes,
    this.alAnadirOrigen,
    this.ahora,
  });
  final ControladorBoveda controlador;
  final ValueChanged<String> alAbrirNota;
  final VoidCallback alAbrirAjustes;

  /// Conecta el tablero de otro programa.
  final VoidCallback? alAnadirOrigen;
  final DateTime? ahora;

  @override
  State<PanelPlanificacion> createState() => _EstadoPanelPlanificacion();
}

class _EstadoPanelPlanificacion extends State<PanelPlanificacion>
    implements AccionesPlan {
  ControladorBoveda get c => widget.controlador;
  FiltroPlan _filtro = const FiltroPlan();
  final _busqueda = TextEditingController();
  final _pestanas = {for (final v in VistaPlan.values) v: GlobalKey()};
  VistaPlan? _mostrada;

  DateTime get _hoy => Dias.solo(widget.ahora ?? DateTime.now());
  AjustesPlanificacion get _ajustes =>
      AjustesPlanificacion.desde(c.preferencias);

  @override
  void initState() {
    super.initState();
    _recordado();
  }

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  /// Cada espacio recuerda el proyecto elegido.
  String get _claveProyecto => 'plan_proyecto_${c.espacioActivo}';

  void _recordado() {
    final guardado = c.preferencias[_claveProyecto];
    final id = guardado is String && c.proyectos.any((p) => p.id == guardado)
        ? guardado
        : null;
    _filtro = FiltroPlan(proyecto: id);
  }

  DatosPlan get _datos {
    // El proyecto o el hito del filtro pueden haberse eliminado.
    final elegido = _filtro.proyecto;
    if (elegido != null &&
        elegido.isNotEmpty &&
        !c.proyectos.any((p) => p.id == elegido)) {
      _filtro = _filtro.con(proyecto: () => null);
    }
    if (_filtro.hito != null && !c.hitos.any((h) => h.id == _filtro.hito)) {
      _filtro = _filtro.con(hito: () => null);
    }
    final plan = Plan(c.tareas, hitos: c.hitos, proyectos: c.proyectos);
    return DatosPlan(
      controlador: c,
      plan: plan,
      filtro: _filtro,
      visibles: _filtro.visibles(plan, _hoy),
      hoy: _hoy,
      ajustes: _ajustes,
      acciones: this,
    );
  }

  Proyecto? get _proyecto =>
      c.proyectos.where((p) => p.id == _filtro.proyecto).firstOrNull;

  void _elegirProyecto(String? id) {
    setState(() => _filtro = _filtro.con(proyecto: () => id));
    c.configurar(_claveProyecto, id ?? '');
  }

  void _elegirVista(VistaPlan vista) => c.configurar('plan_vista', vista.name);

  @override
  Widget build(BuildContext context) {
    final datos = _datos;
    final vista = datos.ajustes.vista;
    if (vista != _mostrada) {
      _mostrada = vista;
      WidgetsBinding.instance.addPostFrameCallback((_) => _verPestana());
    }
    return LayoutBuilder(
      builder: (context, limites) {
        // Con poca altura la cabecera se desplaza con la vista.
        final contenido = KeyedSubtree(
          key: ValueKey('vista-${vista.name}'),
          child: switch (vista) {
            VistaPlan.resumen => VistaResumen(datos: datos),
            VistaPlan.lista => VistaLista(
              datos: datos,
              alAnadir: _anadirRapida,
            ),
            VistaPlan.tablero => VistaTablero(datos: datos),
            VistaPlan.gantt => VistaGantt(datos: datos),
            VistaPlan.hojaRuta => VistaHojaRuta(datos: datos),
            VistaPlan.hitos => VistaHitos(datos: datos),
          },
        );
        final cabecera = _cabecera(context, datos, limites.maxWidth);
        if (limites.maxHeight < 480) {
          return SingleChildScrollView(
            child: Column(
              children: [
                cabecera,
                SizedBox(height: 380, child: contenido),
              ],
            ),
          );
        }
        return Column(
          children: [
            cabecera,
            Expanded(child: contenido),
          ],
        );
      },
    );
  }

  /// En pantallas estrechas la pestaña elegida puede quedar fuera.
  void _verPestana() {
    final elemento = _pestanas[_mostrada]?.currentContext;
    if (!mounted || elemento == null) return;
    Scrollable.ensureVisible(elemento, alignment: .5);
  }

  Widget _cabecera(BuildContext context, DatosPlan datos, double ancho) {
    final compacta = ancho < 640;
    final vista = datos.ajustes.vista;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, compacta ? 12 : 18, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: Transform.translate(
                    offset: const Offset(-10, 0),
                    child: SelectorEspacio(controlador: c),
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right,
                size: 16,
                color: TemaAplicacion.tenue(context),
              ),
              Flexible(child: _selectorProyecto(context)),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final entrada in EstiloPlan.nombresVista.entries)
                      Padding(
                        key: _pestanas[entrada.key],
                        padding: const EdgeInsets.only(right: 2),
                        child: _pestana(
                          context,
                          entrada.key,
                          entrada.value,
                          vista == entrada.key,
                        ),
                      ),
                  ],
                ),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: compacta ? 150 : 190,
                    child: TextField(
                      key: const Key('buscar-tarea'),
                      controller: _busqueda,
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: t('Buscar'),
                        prefixIcon: const Icon(Icons.search_rounded, size: 17),
                        suffixIcon: _filtro.texto.isEmpty
                            ? null
                            : IconButton(
                                tooltip: t('Limpiar búsqueda'),
                                icon: const Icon(Icons.close, size: 15),
                                onPressed: () => setState(() {
                                  _busqueda.clear();
                                  _filtro = _filtro.con(texto: '');
                                }),
                              ),
                      ),
                      onChanged: (valor) =>
                          setState(() => _filtro = _filtro.con(texto: valor)),
                    ),
                  ),
                  IconButton(
                    key: const Key('filtrar-plan'),
                    tooltip: t('Filtrar tareas'),
                    onPressed: () => _abrirFiltro(datos.plan),
                    icon: Badge(
                      isLabelVisible: _filtro.activos > 0,
                      label: Text('${_filtro.activos}'),
                      child: const Icon(Icons.filter_list_rounded, size: 20),
                    ),
                  ),
                  _menuMas(datos),
                  _menuNuevo(compacto: compacta),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pestana(
    BuildContext context,
    VistaPlan vista,
    (String, IconData) aspecto,
    bool elegida,
  ) {
    final tema = Theme.of(context);
    final color = elegida
        ? tema.colorScheme.primary
        : tema.colorScheme.onSurfaceVariant;
    return Semantics(
      selected: elegida,
      child: TextButton.icon(
        key: Key('vista-${vista.name}'),
        style: TextButton.styleFrom(
          foregroundColor: color,
          backgroundColor: elegida
              ? tema.colorScheme.primary.withValues(alpha: .13)
              : null,
          padding: const EdgeInsets.symmetric(horizontal: 12),
        ),
        onPressed: () => _elegirVista(vista),
        icon: Icon(aspecto.$2, size: 17, color: color),
        label: Text(t(aspecto.$1)),
      ),
    );
  }

  Widget _selectorProyecto(BuildContext context) {
    final nombre = _filtro.proyecto == null
        ? t('Todos los proyectos')
        : _proyecto?.nombre ?? t('Sin proyecto');
    final archivados = c.proyectos.where((p) => p.archivado).toList();
    MenuItemButton opcion(String? id, String texto, Widget icono) =>
        MenuItemButton(
          leadingIcon: icono,
          trailingIcon: _filtro.proyecto == id
              ? const Icon(Icons.check, size: 17)
              : null,
          onPressed: () => _elegirProyecto(id),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 240),
            child: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        );
    Widget punto(Proyecto p) => CircleAvatar(
      radius: 5,
      backgroundColor: EstiloPlan.colorProyecto(context, p.color),
    );
    return MenuAnchor(
      menuChildren: [
        opcion(
          null,
          t('Todos los proyectos'),
          const Icon(Icons.all_inbox_outlined, size: 17),
        ),
        for (final p in c.proyectos)
          if (!p.archivado) opcion(p.id, p.nombre, punto(p)),
        opcion(
          '',
          t('Sin proyecto'),
          const Icon(Icons.inbox_outlined, size: 17),
        ),
        if (archivados.isNotEmpty)
          SubmenuButton(
            leadingIcon: const Icon(Icons.archive_outlined, size: 17),
            menuChildren: [
              for (final p in archivados) opcion(p.id, p.nombre, punto(p)),
            ],
            child: Text(t('Archivados')),
          ),
        const Divider(),
        MenuItemButton(
          leadingIcon: const Icon(Icons.add, size: 17),
          onPressed: nuevoProyecto,
          child: Text(t('Nuevo proyecto')),
        ),
      ],
      builder: (context, menu, _) => TextButton(
        key: const Key('elegir-proyecto'),
        style: TextButton.styleFrom(
          foregroundColor: Theme.of(context).colorScheme.onSurface,
        ),
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_proyecto case final p?) ...[
              punto(p),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                nombre,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const Icon(Icons.expand_more, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _menuNuevo({required bool compacto}) => MenuAnchor(
    menuChildren: [
      MenuItemButton(
        key: const Key('menu-nueva-tarea'),
        leadingIcon: const Icon(Icons.add_task, size: 18),
        onPressed: () => nuevaTarea(),
        child: Text(t('Nueva tarea')),
      ),
      MenuItemButton(
        key: const Key('menu-nuevo-hito'),
        leadingIcon: const Icon(Icons.flag_outlined, size: 18),
        onPressed: nuevoHito,
        child: Text(t('Nuevo hito')),
      ),
      MenuItemButton(
        key: const Key('menu-nuevo-proyecto'),
        leadingIcon: const Icon(Icons.folder_special_outlined, size: 18),
        onPressed: nuevoProyecto,
        child: Text(t('Nuevo proyecto')),
      ),
      if (PluginsInstalados.aportes(c.preferencias, TipoAporte.proyecto)
          case final tipos when tipos.isNotEmpty)
        SubmenuButton(
          leadingIcon: const Icon(Icons.extension_outlined, size: 18),
          menuChildren: [
            for (final (aporte, xml) in tipos)
              MenuItemButton(
                onPressed: () => _crearTipo(aporte.titulo, xml),
                child: Text(aporte.titulo),
              ),
          ],
          child: Text(t('Proyecto con plantilla')),
        ),
      if (widget.alAnadirOrigen case final anadir?) ...[
        const Divider(),
        MenuItemButton(
          key: const Key('menu-nuevo-origen'),
          leadingIcon: const Icon(Icons.cloud_outlined, size: 18),
          onPressed: anadir,
          child: Text(t('Añadir origen de datos')),
        ),
      ],
    ],
    builder: (context, menu, _) => compacto
        ? IconButton.filled(
            key: const Key('nuevo-plan'),
            tooltip: t('Nuevo'),
            onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            icon: Icon(
              Icons.add,
              size: 20,
              color: Theme.of(context).colorScheme.onPrimary,
            ),
          )
        : FilledButton.icon(
            key: const Key('nuevo-plan'),
            onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            icon: const Icon(Icons.add, size: 18),
            label: Text(t('Nuevo')),
          ),
  );

  Future<void> _crearTipo(String titulo, String xml) async {
    final comienzo = await showDatePicker(
      context: context,
      helpText: t('Comienzo del proyecto'),
      initialDate: _hoy,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (comienzo == null || !mounted) return;
    try {
      _elegirProyecto(c.crearProyectoTipo(xml, comienzo).id);
    } on FormatException catch (error) {
      mostrarAviso(context, t(error.message));
    }
  }

  Widget _menuMas(DatosPlan datos) {
    final proyecto = _proyecto;
    final conFechas = {
      for (final n in datos.nodos)
        if (n.periodo != null) n.id,
    };
    final conBase = {
      for (final n in datos.nodos)
        if (n.tarea.finBase != null) n.id,
    };
    return MenuAnchor(
      menuChildren: [
        if (proyecto != null) ...[
          MenuItemButton(
            leadingIcon: const Icon(Icons.edit_outlined, size: 18),
            onPressed: () => editarProyecto(proyecto),
            child: Text(t('Editar proyecto')),
          ),
          MenuItemButton(
            leadingIcon: const Icon(Icons.archive_outlined, size: 18),
            onPressed: () => c.guardarProyecto(
              proyecto.copiar(archivado: !proyecto.archivado),
            ),
            child: Text(
              t(
                proyecto.archivado ? 'Recuperar proyecto' : 'Archivar proyecto',
              ),
            ),
          ),
          MenuItemButton(
            leadingIcon: const Icon(Icons.delete_outline, size: 18),
            onPressed: () => _eliminarProyecto(proyecto),
            child: Text(t('Eliminar proyecto')),
          ),
          const Divider(),
        ],
        MenuItemButton(
          leadingIcon: const Icon(Icons.bookmark_add_outlined, size: 18),
          onPressed: conFechas.isEmpty
              ? null
              : () {
                  c.cambiarTareas(
                    (l) => OperacionesPlan.fijarBase(l, conFechas),
                  );
                  mostrarAviso(context, t('Línea base guardada.'));
                },
          child: Text(t('Fijar línea base')),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.bookmark_remove_outlined, size: 18),
          onPressed: conBase.isEmpty
              ? null
              : () => c.cambiarTareas(
                  (l) => OperacionesPlan.fijarBase(l, conBase, quitar: true),
                ),
          child: Text(t('Quitar línea base')),
        ),
        const Divider(),
        MenuItemButton(
          key: const Key('exportar-csv'),
          leadingIcon: const Icon(Icons.table_chart_outlined, size: 18),
          onPressed: datos.visibles.isEmpty ? null : () => _exportarCsv(datos),
          child: Text(t('Exportar a CSV')),
        ),
        MenuItemButton(
          key: const Key('crear-nota-plan'),
          leadingIcon: const Icon(Icons.note_add_outlined, size: 18),
          onPressed: datos.visibles.isEmpty ? null : () => _crearNota(datos),
          child: Text(t('Crear una nota con el plan')),
        ),
        const Divider(),
        MenuItemButton(
          leadingIcon: const Icon(Icons.tune, size: 18),
          onPressed: widget.alAbrirAjustes,
          child: Text(t('Configurar')),
        ),
      ],
      builder: (context, menu, _) => IconButton(
        key: const Key('mas-plan'),
        tooltip: t('Más acciones'),
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        icon: const Icon(Icons.more_horiz, size: 20),
      ),
    );
  }

  Future<void> _abrirFiltro(Plan plan) async {
    final nuevo = await showDialog<FiltroPlan>(
      context: context,
      builder: (_) => DialogoFiltro(filtro: _filtro, plan: plan),
    );
    if (nuevo != null && mounted) setState(() => _filtro = nuevo);
  }

  Future<void> _exportarCsv(DatosPlan datos) async {
    try {
      final destino = await FilePicker.saveFile(
        fileName: '${t('Tareas')}.csv',
        mimeType: 'text/csv',
        bytes: Uint8List.fromList(
          utf8.encode(
            ExportacionPlan.csv(datos.plan, datos.nodos, (clave) => t(clave)),
          ),
        ),
      );
      if (destino != null && mounted) {
        mostrarAviso(context, t('Exportación completada.'));
      }
    } catch (error) {
      if (mounted) {
        mostrarAviso(context, '${t('No se ha podido exportar.')} $error');
      }
    }
  }

  void _crearNota(DatosPlan datos) {
    final nota = c.crearNota(
      titulo: t('Plan {fecha}', {'fecha': Dias.iso(_hoy)}),
      contenido: ExportacionPlan.markdown(
        datos.plan,
        datos.visibles,
        (clave) => t(clave),
      ),
    );
    widget.alAbrirNota(nota.id);
  }

  void _anadirRapida(String titulo) => c.guardarTarea(
    Tarea(
      id: const Uuid().v4(),
      titulo: titulo,
      proyecto: _filtro.proyecto ?? '',
    ),
  );

  // Acciones de las vistas.

  @override
  Future<void> editarTarea(NodoPlan nodo) => showDialog<void>(
    context: context,
    builder: (_) => DialogoTarea(
      controlador: c,
      existente: nodo.tarea,
      alAbrirNota: widget.alAbrirNota,
    ),
  );

  @override
  Future<void> nuevaTarea({
    String? padre,
    String? proyecto,
    String? hito,
    EstadoTarea? estado,
  }) => showDialog<void>(
    context: context,
    builder: (_) => DialogoTarea(
      controlador: c,
      padre: padre,
      proyecto: proyecto ?? _filtro.proyecto ?? '',
      hito: hito ?? '',
      estado: estado,
    ),
  );

  @override
  Future<void> editarHito(Hito hito) async {
    final nuevo = await showDialog<Hito>(
      context: context,
      builder: (_) =>
          DialogoHito(proyectos: c.proyectos, hoy: _hoy, existente: hito),
    );
    if (nuevo != null) c.guardarHito(nuevo);
  }

  @override
  Future<void> nuevoHito() async {
    final nuevo = await showDialog<Hito>(
      context: context,
      builder: (_) => DialogoHito(
        proyectos: c.proyectos,
        hoy: _hoy,
        proyecto: _filtro.proyecto ?? '',
      ),
    );
    if (nuevo != null) c.guardarHito(nuevo);
  }

  @override
  Future<void> nuevoProyecto() async {
    final nuevo = await showDialog<Proyecto>(
      context: context,
      builder: (_) => DialogoProyecto(color: c.proyectos.length),
    );
    if (nuevo == null || !mounted) return;
    c.guardarProyecto(nuevo);
    _elegirProyecto(nuevo.id);
  }

  @override
  Future<void> editarProyecto(Proyecto proyecto) async {
    final nuevo = await showDialog<Proyecto>(
      context: context,
      builder: (_) => DialogoProyecto(existente: proyecto),
    );
    if (nuevo != null) c.guardarProyecto(nuevo);
  }

  Future<void> _eliminarProyecto(Proyecto proyecto) async {
    final conservar = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: Text(t('Eliminar proyecto')),
        content: Text(
          t(
            '¿Qué hacer con las tareas y los hitos de «{titulo}»? Puedes conservarlos sin proyecto o eliminarlos también.',
            {'titulo': proyecto.nombre},
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(contexto),
            child: Text(t('Cancelar')),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(contexto).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(contexto, false),
            child: Text(t('Eliminar todo')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(contexto, true),
            child: Text(t('Conservar tareas')),
          ),
        ],
      ),
    );
    if (conservar == null || !mounted) return;
    c.eliminarProyecto(proyecto.id, conservar: conservar);
    _elegirProyecto(null);
  }

  Future<bool> _confirmar(String titulo, String detalle) async =>
      await showDialog<bool>(
        context: context,
        builder: (contexto) => AlertDialog(
          title: Text(t(titulo)),
          content: Text(detalle),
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
      ) ??
      false;

  @override
  Future<void> eliminarHito(Hito hito) async {
    if (await _confirmar(
      'Eliminar hito',
      t('Se eliminará «{titulo}». Sus tareas se conservan.', {
        'titulo': hito.titulo,
      }),
    )) {
      c.eliminarHito(hito.id);
    }
  }

  @override
  void abrirProyecto(String id, VistaPlan vista) {
    _elegirProyecto(id);
    _elegirVista(vista);
  }

  @override
  void filtrar(FiltroPlan filtro, {VistaPlan? vista}) {
    setState(() => _filtro = filtro);
    if (vista != null) _elegirVista(vista);
  }

  @override
  void cambiarEstado(NodoPlan nodo, EstadoTarea estado) {
    c.cambiarEstadoTarea(nodo.id, estado);
    if (estado == EstadoTarea.completada &&
        !nodo.tarea.completada &&
        nodo.tarea.repeticion != RepeticionTarea.ninguna) {
      mostrarAviso(context, t('Se ha creado la siguiente repetición.'));
    }
  }

  @override
  void reprogramar(NodoPlan nodo, Periodo periodo, {bool mover = false}) {
    final previas = OperacionesPlan.fechas(c.tareas);
    final arrastrar = _ajustes.arrastrarDependientes;
    final dias = nodo.periodo == null
        ? 0
        : Dias.entre(nodo.periodo!.inicio, periodo.inicio);
    c.cambiarTareas(
      (tareas) => mover
          ? OperacionesPlan.mover(tareas, nodo.id, dias, arrastrar: arrastrar)
          : OperacionesPlan.programar(
              tareas,
              nodo.id,
              periodo,
              arrastrar: arrastrar,
            ),
    );
    final ahora = OperacionesPlan.fechas(c.tareas);
    final cambiadas = {
      for (final entrada in previas.entries)
        if (ahora[entrada.key] != entrada.value) entrada.key: entrada.value,
    };
    if (cambiadas.isEmpty) return;
    final familia = {nodo.id, ...nodo.descendientes.map((n) => n.id)};
    final otras = cambiadas.keys.where((id) => !familia.contains(id)).length;
    final espacio = c.espacioActivo;
    mostrarAviso(
      context,
      otras == 0
          ? t('«{titulo}»: {periodo}', {
              'titulo': nodo.tarea.titulo,
              'periodo': EstiloPlan.periodo(context, periodo),
            })
          : t(
              'Fechas cambiadas. También se han movido {cantidad} tareas dependientes.',
              {'cantidad': otras},
            ),
      accion: SnackBarAction(
        label: t('Deshacer'),
        onPressed: () {
          if (c.espacioActivo != espacio) return;
          c.cambiarTareas((l) => OperacionesPlan.restaurarFechas(l, cambiadas));
        },
      ),
    );
  }

  @override
  List<Widget> menuTarea(NodoPlan nodo) {
    final tarea = nodo.tarea;
    final hermanas = nodo.padre?.hijos ?? Plan(c.tareas).raices;
    final anterior = nodo.posicion > 0 ? hermanas[nodo.posicion - 1] : null;
    MenuItemButton accion(
      IconData icono,
      String texto,
      VoidCallback? alPulsar,
    ) => MenuItemButton(
      leadingIcon: Icon(icono, size: 18),
      onPressed: alPulsar,
      child: Text(t(texto)),
    );
    return [
      accion(Icons.edit_outlined, 'Editar tarea', () => editarTarea(nodo)),
      accion(
        Icons.subdirectory_arrow_right_rounded,
        'Nueva subtarea',
        () => nuevaTarea(padre: nodo.id),
      ),
      SubmenuButton(
        leadingIcon: const Icon(Icons.timelapse_rounded, size: 18),
        menuChildren: [
          for (final estado in EstadoTarea.values)
            MenuItemButton(
              leadingIcon: Icon(
                EstiloPlan.iconoEstado(estado),
                size: 18,
                color: EstiloPlan.colorEstado(context, estado),
              ),
              trailingIcon: tarea.estadoActual == estado
                  ? const Icon(Icons.check, size: 16)
                  : null,
              onPressed: () => cambiarEstado(nodo, estado),
              child: Text(EstiloPlan.nombreEstado(estado)),
            ),
        ],
        child: Text(t('Estado')),
      ),
      SubmenuButton(
        leadingIcon: const Icon(Icons.flag_outlined, size: 18),
        menuChildren: [
          for (final prioridad in PrioridadTarea.values.reversed)
            MenuItemButton(
              leadingIcon: Icon(
                Icons.flag_rounded,
                size: 18,
                color: EstiloPlan.colorPrioridad(context, prioridad),
              ),
              trailingIcon: tarea.prioridad == prioridad
                  ? const Icon(Icons.check, size: 16)
                  : null,
              onPressed: () => c.cambiarTareas(
                (l) => OperacionesPlan.transformar(
                  l,
                  nodo.id,
                  (t) => t.copiar(prioridad: prioridad),
                ),
              ),
              child: Text(EstiloPlan.nombrePrioridad(prioridad)),
            ),
        ],
        child: Text(t('Prioridad')),
      ),
      if (nodo.padre == null && c.proyectos.any((p) => !p.archivado))
        SubmenuButton(
          leadingIcon: const Icon(Icons.folder_special_outlined, size: 18),
          menuChildren: [
            for (final (id, nombre) in [
              for (final p in c.proyectos)
                if (!p.archivado) (p.id, p.nombre),
              ('', t('Sin proyecto')),
            ])
              MenuItemButton(
                trailingIcon: tarea.proyecto == id
                    ? const Icon(Icons.check, size: 16)
                    : null,
                onPressed: () => c.cambiarTareas(
                  (l) => OperacionesPlan.transformar(
                    l,
                    nodo.id,
                    (t) => t.copiar(proyecto: id),
                  ),
                ),
                child: Text(nombre),
              ),
          ],
          child: Text(t('Proyecto')),
        ),
      const Divider(),
      accion(
        Icons.arrow_upward_rounded,
        'Subir',
        anterior == null ? null : () => _ordenar(nodo, -1),
      ),
      accion(
        Icons.arrow_downward_rounded,
        'Bajar',
        nodo.posicion + 1 >= hermanas.length ? null : () => _ordenar(nodo, 1),
      ),
      if (anterior != null)
        accion(
          Icons.format_indent_increase_rounded,
          'Convertir en subtarea de la anterior',
          () => c.cambiarTareas(
            (l) => OperacionesPlan.cambiarPadre(l, nodo.id, anterior.id),
          ),
        ),
      if (nodo.padre case final padre?)
        accion(
          Icons.format_indent_decrease_rounded,
          'Sacar un nivel',
          () => c.cambiarTareas(
            (l) => OperacionesPlan.cambiarPadre(
              l,
              nodo.id,
              padre.padre?.id,
              posicion: padre.posicion + 1,
            ),
          ),
        ),
      accion(
        Icons.copy_outlined,
        'Duplicar',
        () => c.cambiarTareas(
          (l) => OperacionesPlan.anadir(
            l,
            OperacionesPlan.duplicar(
              tarea,
              const Uuid().v4,
              titulo: t('{titulo} (copia)', {'titulo': tarea.titulo}),
            ),
            padre: nodo.padre?.id,
            posicion: nodo.posicion + 1,
          ),
        ),
      ),
      const Divider(),
      accion(Icons.delete_outline, 'Eliminar tarea', () async {
        if (await _confirmar(
          'Eliminar tarea',
          t('Se eliminarán la tarea y sus subtareas.'),
        )) {
          c.eliminarTarea(nodo.id);
        }
      }),
    ];
  }

  void _ordenar(NodoPlan nodo, int salto) =>
      c.cambiarTareas((l) => OperacionesPlan.reordenar(l, nodo.id, salto));
}
