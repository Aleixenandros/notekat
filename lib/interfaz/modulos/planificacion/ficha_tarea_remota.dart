// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../dominio/clave_busqueda.dart';
import '../../../dominio/tablero_remoto.dart';
import '../../../dominio/tarea.dart';
import '../../../idiomas/gestor_idiomas.dart';
import '../../../sincronizacion/gestor_origenes_tareas.dart';
import '../../componentes/visor_adjunto.dart';
import '../../componentes/visor_diferencias.dart';
import '../../tema_aplicacion.dart';
import 'ayuda_formato_origen.dart';
import 'comunes_plan.dart';
import 'dialogos_plan.dart';

/// La ficha de una tarea ajena, siempre con lo último que se sabe de ella. Lo
/// que se puede cambiar lo decide el origen; el resto solo se lee.
Future<void> verTareaRemota(
  BuildContext context,
  GestorOrigenesTareas gestor,
  String origen,
  TareaRemota tarea,
) => showDialog<void>(
  context: context,
  builder: (_) =>
      _FichaTareaRemota(gestor: gestor, origen: origen, pulsada: tarea),
);

/// Pregunta a quién se le asigna. Devuelve `null` si se cancela y, dentro,
/// `persona: null` para dejarla sin responsable.
Future<({PersonaRemota? persona})?> elegirPersona(
  BuildContext context,
  List<PersonaRemota> personas,
  TareaRemota tarea,
) => showDialog<({PersonaRemota? persona})>(
  context: context,
  builder: (_) => _SelectorPersona(personas: personas, tarea: tarea),
);

/// Los datos breves de una tarea ajena, menos los que ya tengan su campo.
List<Widget> detallesRemotos(
  BuildContext context,
  TableroRemoto tablero,
  TareaRemota tarea, {
  Set<CampoTarea> sin = const {},
}) {
  final vence = tarea.vencimiento;
  final hecha = tablero.columnas.any(
    (c) => c.id == tarea.columna && c.estado == EstadoTarea.completada,
  );
  final hoy = DateUtils.dateOnly(DateTime.now());
  return [
    if (tarea.grupo.isNotEmpty && tarea.grupo != tablero.nombre)
      DatoPlan(Icons.apartment_rounded, tarea.grupo),
    if (tarea.prioridad != PrioridadTarea.ninguna &&
        !sin.contains(CampoTarea.prioridad))
      DatoPlan(
        Icons.flag_rounded,
        EstiloPlan.nombrePrioridad(tarea.prioridad),
        color: EstiloPlan.colorPrioridad(context, tarea.prioridad),
      ),
    if (vence != null && !sin.contains(CampoTarea.vencimiento))
      DatoPlan(
        Icons.event_outlined,
        EstiloPlan.fecha(context, vence),
        color: !hecha && vence.isBefore(hoy)
            ? Theme.of(context).colorScheme.error
            : null,
      ),
    if (tarea.responsable.isNotEmpty && !sin.contains(CampoTarea.responsable))
      DatoPlan(Icons.person_outline, tarea.responsable),
    for (final etiqueta in tarea.etiquetas)
      DatoPlan(Icons.sell_outlined, etiqueta),
  ];
}

class _FichaTareaRemota extends StatefulWidget {
  const _FichaTareaRemota({
    required this.gestor,
    required this.origen,
    required this.pulsada,
  });
  final GestorOrigenesTareas gestor;
  final String origen;
  final TareaRemota pulsada;

  @override
  State<_FichaTareaRemota> createState() => _EstadoFichaTareaRemota();
}

class _EstadoFichaTareaRemota extends State<_FichaTareaRemota> {
  GestorOrigenesTareas get g => widget.gestor;
  EstadoOrigen get e => g.estado(widget.origen);
  String get _id => widget.pulsada.id;
  EstadoDetalle get _detalle => e.detalle(_id);
  TareaRemota get _tarea =>
      e.tablero?.tareas.where((t) => t.id == _id).firstOrNull ?? widget.pulsada;

  late final _comentario = TextEditingController(text: _detalle.borrador);
  final _subtarea = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(g.abrirDetalle(widget.origen, _id));
    });
  }

  @override
  void dispose() {
    _comentario.dispose();
    _subtarea.dispose();
    super.dispose();
  }

  /// Devuelve si ha ido bien; si no, el motivo se ve en la propia ficha.
  Future<bool> _hacer(Future<String?> operacion) async {
    if (_error != null) setState(() => _error = null);
    final error = await operacion;
    if (mounted && error != null) setState(() => _error = error);
    return error == null;
  }

  Future<bool> _cambiar(TareaRemota antes, TareaRemota despues) =>
      _hacer(g.cambiar(widget.origen, antes, despues));

  Future<void> _asignar(List<PersonaRemota> personas) async {
    final elegida = await elegirPersona(context, personas, _tarea);
    if (elegida == null || !mounted) return;
    final tarea = _tarea;
    await _cambiar(tarea, tarea.copiar(responsable: () => elegida.persona));
  }

  Future<void> _anadirSubtarea() async {
    final titulo = _subtarea.text.trim();
    final tarea = _tarea;
    if (titulo.isEmpty || e.moviendo.contains(_id)) return;
    final bien = await _cambiar(
      tarea,
      tarea.copiar(
        subtareas: [...tarea.subtareas, (id: '', titulo: titulo, hecha: false)],
      ),
    );
    if (bien && mounted) _subtarea.clear();
  }

  Future<void> _comentar() async {
    final bien = await _hacer(g.comentar(widget.origen, _id, _comentario.text));
    if (bien && mounted) _comentario.clear();
  }

  Future<void> _abrir(Uri direccion) async {
    final abierta = await launchUrl(
      direccion,
      mode: LaunchMode.externalApplication,
    ).catchError((_) => false);
    if (!abierta && mounted) {
      setState(() => _error = t('No se ha podido abrir el enlace.'));
    }
  }

  void _editar() => showDialog<void>(
    context: context,
    builder: (_) =>
        _EditarTareaRemota(gestor: g, origen: widget.origen, tarea: _tarea),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: g,
    builder: (context, _) {
      final tarea = _tarea;
      final campos = e.tablero?.campos ?? const {};
      final editar =
          campos.contains(CampoTarea.titulo) ||
              campos.contains(CampoTarea.descripcion) ||
              campos.contains(CampoTarea.etiquetas)
          ? IconButton(
              key: const Key('editar-tarea-remota'),
              tooltip: t('Editar tarea'),
              icon: const Icon(Icons.edit_outlined, size: 20),
              onPressed: e.moviendo.contains(_id) ? null : _editar,
            )
          : null;
      final enlace = tarea.enlace;
      final contenido = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _contenido(context, tarea),
      );
      if (MediaQuery.sizeOf(context).width < 640) {
        return Dialog.fullscreen(
          child: Scaffold(
            appBar: AppBar(
              leading: IconButton(
                key: const Key('cerrar-ficha-remota'),
                tooltip: t('Cerrar'),
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
              title: Text(t('Tarea'), style: const TextStyle(fontSize: 16)),
              actions: [
                if (enlace != null)
                  IconButton(
                    tooltip: t('Abrir en su programa'),
                    icon: const Icon(Icons.open_in_new_rounded, size: 20),
                    onPressed: () => _abrir(enlace),
                  ),
                ?editar,
                const SizedBox(width: 4),
              ],
            ),
            body: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    tarea.titulo,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  contenido,
                ],
              ),
            ),
          ),
        );
      }
      return AlertDialog(
        title: Row(
          children: [
            Expanded(child: Text(tarea.titulo)),
            ?editar,
          ],
        ),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(child: contenido),
        ),
        actions: [
          if (enlace != null)
            TextButton.icon(
              onPressed: () => _abrir(enlace),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: Text(t('Abrir en su programa')),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t('Cerrar')),
          ),
        ],
      );
    },
  );

  List<Widget> _contenido(BuildContext context, TareaRemota tarea) {
    final tablero = e.tablero;
    final detalle = _detalle;
    final personas = e.personasPara(_id);
    final libre = !e.moviendo.contains(_id);
    // Sin saber a quién se puede asignar, el responsable solo se lee.
    final campos = {...?tablero?.campos}
      ..removeWhere((c) => c == CampoTarea.responsable && personas.isEmpty);
    final formulario = tablero == null
        ? const <Widget>[]
        : _formulario(tablero, tarea, campos, personas, libre);
    final detalles = tablero == null
        ? const <Widget>[]
        : detallesRemotos(context, tablero, tarea, sin: campos);
    final adjuntos = detalle.datos?.adjuntos ?? const <AdjuntoRemoto>[];
    final pie = [
      if (tarea.creador.isNotEmpty)
        t('Creada por {nombre}', {'nombre': tarea.creador}),
      if (tarea.creada case final dia?)
        t('Creada: {fecha}', {'fecha': fechaVersion(context, dia)}),
      if (tarea.actualizada case final dia?)
        t('Último cambio: {fecha}', {'fecha': fechaVersion(context, dia)}),
    ];
    final soloEstado =
        tablero != null && !tablero.conDetalle && tablero.campos.isEmpty;
    return [
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Semantics(
            liveRegion: true,
            child: Text(
              _error!,
              key: const Key('error-ficha-remota'),
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ),
      const SizedBox(height: 6),
      for (var i = 0; i < formulario.length; i += 2) ...[
        if (i > 0) const SizedBox(height: 14),
        if (i + 1 < formulario.length)
          ParejaCampos(formulario[i], formulario[i + 1])
        else
          formulario[i],
      ],
      if (detalles.isNotEmpty) ...[
        const SizedBox(height: 14),
        Wrap(spacing: 14, runSpacing: 6, children: detalles),
      ],
      if (tarea.descripcion.isNotEmpty) ...[
        const SizedBox(height: 16),
        SelectableText(
          tarea.descripcion,
          style: const TextStyle(fontSize: 14, height: 1.5),
        ),
      ],
      ..._subtareas(context, tarea, campos, libre),
      if (adjuntos.isNotEmpty) ...[
        _apartado(context, t('Adjuntos')),
        for (final adjunto in adjuntos) _filaAdjunto(context, adjunto),
      ],
      if (tablero?.conDetalle ?? false) ..._comentarios(context, tablero!),
      if (pie.isNotEmpty) ...[
        const SizedBox(height: 18),
        Text(
          pie.join('\n'),
          style: TextStyle(
            fontSize: 12,
            height: 1.6,
            color: TemaAplicacion.tenue(context),
          ),
        ),
      ],
      if (soloEstado) ...[
        const SizedBox(height: 18),
        Text(
          t(
            'Este origen no ofrece comentarios ni deja cambiar más datos desde Notekat.',
          ),
          style: TextStyle(
            fontSize: 12.5,
            height: 1.5,
            color: TemaAplicacion.tenue(context),
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const Key('ayuda-ficha-remota'),
            onPressed: () => mostrarFormatoOrigen(context),
            child: Text(t('Qué tiene que ofrecer')),
          ),
        ),
      ],
    ];
  }

  List<Widget> _formulario(
    TableroRemoto tablero,
    TareaRemota tarea,
    Set<CampoTarea> campos,
    List<PersonaRemota> personas,
    bool libre,
  ) => [
    DropdownButtonFormField<String>(
      key: ValueKey('estado-remoto-${tarea.columna}'),
      initialValue: tablero.columnas.any((c) => c.id == tarea.columna)
          ? tarea.columna
          : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: t('Estado')),
      items: [
        for (final c in tablero.columnas)
          DropdownMenuItem(
            value: c.id,
            child: Text(
              c.nombre,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
      ],
      onChanged: !tablero.editable || !libre
          ? null
          : (valor) {
              if (valor != null) _hacer(g.mover(widget.origen, tarea, valor));
            },
    ),
    if (campos.contains(CampoTarea.responsable))
      InkWell(
        key: const Key('responsable-remoto'),
        borderRadius: BorderRadius.circular(9),
        onTap: libre ? () => _asignar(personas) : null,
        child: InputDecorator(
          isEmpty: tarea.responsable.isEmpty,
          decoration: InputDecoration(
            labelText: t('Responsable'),
            enabled: libre,
            suffixIcon: const Icon(Icons.person_outline, size: 18),
          ),
          child: Text(
            tarea.responsable,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13.5),
          ),
        ),
      ),
    if (campos.contains(CampoTarea.prioridad))
      desplegable<PrioridadTarea>(
        key: ValueKey('prioridad-remota-${tarea.prioridad.name}'),
        rotulo: 'Prioridad',
        valor: tarea.prioridad,
        opciones: {
          for (final p in PrioridadTarea.values)
            if (p == tarea.prioridad ||
                tablero.prioridades.isEmpty ||
                tablero.prioridades.contains(p))
              p: EstiloPlan.nombrePrioridad(p),
        },
        alCambiar: libre
            ? (p) => _cambiar(tarea, tarea.copiar(prioridad: p))
            : null,
      ),
    if (campos.contains(CampoTarea.vencimiento))
      CampoFecha(
        key: const Key('fecha-remota'),
        rotulo: 'Fecha límite',
        valor: tarea.vencimiento,
        alCambiar: libre
            ? (dia) => _cambiar(tarea, tarea.copiar(vencimiento: () => dia))
            : null,
      ),
  ];

  Widget _apartado(BuildContext context, String titulo) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 6),
    child: Text(
      titulo,
      style: TemaAplicacion.tituloApartado.copyWith(
        color: Theme.of(context).colorScheme.onSurface,
      ),
    ),
  );

  List<Widget> _subtareas(
    BuildContext context,
    TareaRemota tarea,
    Set<CampoTarea> campos,
    bool libre,
  ) {
    final editables = campos.contains(CampoTarea.subtareas);
    if (tarea.subtareas.isEmpty && !editables) return const [];
    void poner(List<SubtareaRemota> subtareas) =>
        _cambiar(tarea, tarea.copiar(subtareas: subtareas));
    return [
      _apartado(context, t('Subtareas')),
      for (final (i, subtarea) in tarea.subtareas.indexed)
        Row(
          children: [
            Expanded(
              child: editables
                  ? CheckboxListTile(
                      key: ValueKey('subtarea-remota-$i'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: subtarea.hecha,
                      title: Text(
                        subtarea.titulo,
                        style: const TextStyle(fontSize: 14),
                      ),
                      onChanged: libre
                          ? (hecha) => poner([
                              for (final (j, s) in tarea.subtareas.indexed)
                                j == i
                                    ? (
                                        id: s.id,
                                        titulo: s.titulo,
                                        hecha: hecha ?? false,
                                      )
                                    : s,
                            ])
                          : null,
                    )
                  : Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            subtarea.hecha
                                ? Icons.check_circle_outline_rounded
                                : Icons.radio_button_unchecked,
                            size: 17,
                            color: subtarea.hecha
                                ? TemaAplicacion.exito(context)
                                : TemaAplicacion.tenue(context),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(subtarea.titulo)),
                        ],
                      ),
                    ),
            ),
            if (editables)
              IconButton(
                key: ValueKey('quitar-subtarea-remota-$i'),
                tooltip: t('Quitar «{nombre}»', {'nombre': subtarea.titulo}),
                icon: const Icon(Icons.close, size: 16),
                onPressed: libre
                    ? () => poner([
                        for (final (j, s) in tarea.subtareas.indexed)
                          if (j != i) s,
                      ])
                    : null,
              ),
          ],
        ),
      if (editables)
        TextField(
          key: const Key('nueva-subtarea-remota'),
          controller: _subtarea,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _anadirSubtarea(),
          decoration: InputDecoration(
            isDense: true,
            hintText: t('Nueva subtarea'),
            suffixIcon: IconButton(
              tooltip: t('Añadir'),
              icon: const Icon(Icons.add, size: 18),
              onPressed: libre ? _anadirSubtarea : null,
            ),
          ),
        ),
    ];
  }

  Widget _filaAdjunto(BuildContext context, AdjuntoRemoto adjunto) {
    final direccion = adjunto.direccion;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.attach_file_rounded, size: 18),
      title: Text(adjunto.nombre, style: const TextStyle(fontSize: 14)),
      subtitle: adjunto.tamano == null
          ? null
          : Text(tamanoAdjunto(adjunto.tamano!)),
      trailing: direccion == null
          ? null
          : const Icon(Icons.open_in_new_rounded, size: 16),
      onTap: direccion == null ? null : () => _abrir(direccion),
    );
  }

  List<Widget> _comentarios(BuildContext context, TableroRemoto tablero) {
    final detalle = _detalle;
    final comentarios = detalle.datos?.comentarios;
    final tenue = TextStyle(fontSize: 13, color: TemaAplicacion.tenue(context));
    // El origen tiene ficha, pero no comentarios.
    final sinComentarios =
        detalle.datos != null && comentarios == null && !tablero.comentable;
    return [
      if (!sinComentarios)
        _apartado(
          context,
          comentarios == null || comentarios.isEmpty
              ? t('Comentarios')
              : '${t('Comentarios')} · ${comentarios.length}',
        ),
      if (detalle.error case final error?)
        Row(
          children: [
            Expanded(
              child: Text(
                error,
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
            TextButton(
              onPressed: () => g.abrirDetalle(widget.origen, _id),
              child: Text(t('Reintentar')),
            ),
          ],
        )
      else if (detalle.datos == null)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: LinearProgressIndicator(minHeight: 2),
        )
      else if (!sinComentarios && (comentarios ?? const []).isEmpty)
        Text(t('Todavía no hay comentarios.'), style: tenue),
      for (final comentario in comentarios ?? const <ComentarioRemoto>[])
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    if (comentario.autor.isNotEmpty)
                      TextSpan(
                        text: comentario.autor,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    if (comentario.fecha case final fecha?)
                      TextSpan(
                        text:
                            '${comentario.autor.isEmpty ? '' : ' · '}'
                            '${fechaVersion(context, fecha)}',
                        style: TextStyle(color: TemaAplicacion.tenue(context)),
                      ),
                  ],
                ),
                style: const TextStyle(fontSize: 12.5),
              ),
              const SizedBox(height: 3),
              SelectableText(
                comentario.texto,
                style: const TextStyle(fontSize: 14, height: 1.5),
              ),
            ],
          ),
        ),
      if (tablero.comentable) ...[
        const SizedBox(height: 8),
        TextField(
          key: const Key('comentario-remoto'),
          controller: _comentario,
          enabled: !detalle.enviando,
          minLines: 2,
          maxLines: 6,
          onChanged: (texto) => setState(() => detalle.borrador = texto),
          decoration: InputDecoration(hintText: t('Escribe un comentario…')),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: FilledButton(
            key: const Key('enviar-comentario'),
            onPressed: detalle.enviando || _comentario.text.trim().isEmpty
                ? null
                : _comentar,
            child: Text(t('Comentar')),
          ),
        ),
      ],
    ];
  }
}

class _SelectorPersona extends StatefulWidget {
  const _SelectorPersona({required this.personas, required this.tarea});
  final List<PersonaRemota> personas;
  final TareaRemota tarea;

  @override
  State<_SelectorPersona> createState() => _EstadoSelectorPersona();
}

class _EstadoSelectorPersona extends State<_SelectorPersona> {
  String _texto = '';

  @override
  Widget build(BuildContext context) {
    final buscado = claveBusqueda(_texto.trim());
    final personas = [
      for (final p in widget.personas)
        if (claveBusqueda('${p.nombre} ${p.grupo}').contains(buscado)) p,
    ];
    final tarea = widget.tarea;
    final marca = Icon(
      Icons.check_rounded,
      size: 18,
      color: Theme.of(context).colorScheme.primary,
    );
    return AlertDialog(
      title: Text(t('Asignar a…')),
      content: SizedBox(
        width: 420,
        height: 360,
        child: Column(
          children: [
            TextField(
              key: const Key('buscar-persona'),
              autofocus: true,
              decoration: InputDecoration(
                hintText: t('Buscar'),
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
              ),
              onChanged: (valor) => setState(() => _texto = valor),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                children: [
                  if (buscado.isEmpty)
                    ListTile(
                      key: const Key('persona-ninguna'),
                      dense: true,
                      title: Text(t('Sin responsable')),
                      trailing: tarea.responsable.isEmpty ? marca : null,
                      onTap: () => Navigator.pop(context, (persona: null)),
                    ),
                  for (final persona in personas)
                    ListTile(
                      key: ValueKey('persona-${persona.id}'),
                      dense: true,
                      title: Text(persona.nombre),
                      subtitle: persona.grupo.isEmpty
                          ? null
                          : Text(persona.grupo),
                      trailing: persona.id == tarea.responsableId
                          ? marca
                          : null,
                      onTap: () => Navigator.pop(context, (persona: persona)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('Cancelar')),
        ),
      ],
    );
  }
}

/// Título, descripción y etiquetas. Si el origen no lo acepta sigue abierto,
/// con lo escrito.
class _EditarTareaRemota extends StatefulWidget {
  const _EditarTareaRemota({
    required this.gestor,
    required this.origen,
    required this.tarea,
  });
  final GestorOrigenesTareas gestor;
  final String origen;
  final TareaRemota tarea;

  @override
  State<_EditarTareaRemota> createState() => _EstadoEditarTareaRemota();
}

class _EstadoEditarTareaRemota extends State<_EditarTareaRemota> {
  /// Lo que había al abrir: solo se envía lo que se haya tocado aquí.
  TareaRemota get _base => widget.tarea;

  /// Sobre qué se guarda. Tras un choque pasa a ser lo que ha dejado la otra
  /// persona, para no deshacer lo suyo.
  late TareaRemota _vista = _base;
  late final _titulo = TextEditingController(text: _base.titulo);
  late final _descripcion = TextEditingController(text: _base.descripcion);
  late final _etiquetas = TextEditingController(
    text: _base.etiquetas.join(', '),
  );
  bool _guardando = false;
  String? _errorTitulo, _error;

  @override
  void dispose() {
    _titulo.dispose();
    _descripcion.dispose();
    _etiquetas.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (_guardando) return;
    final titulo = _titulo.text.trim();
    setState(() {
      _errorTitulo = titulo.isEmpty ? t('Escribe un nombre.') : null;
      _error = null;
      _guardando = _errorTitulo == null;
    });
    if (!_guardando) return;
    final error = await widget.gestor.cambiar(
      widget.origen,
      _vista,
      _vista.copiar(
        titulo: titulo == _base.titulo ? null : titulo,
        descripcion: _descripcion.text == _base.descripcion
            ? null
            : _descripcion.text.trim(),
        etiquetas: _etiquetas.text == _base.etiquetas.join(', ')
            ? null
            : {
                for (final etiqueta in _etiquetas.text.split(','))
                  if (etiqueta.trim().isNotEmpty) etiqueta.trim(),
              }.toList(),
      ),
    );
    if (!mounted) return;
    if (error == null) return Navigator.pop(context);
    setState(() {
      _guardando = false;
      _error = error;
      _vista =
          widget.gestor
              .estado(widget.origen)
              .tablero
              ?.tareas
              .where((t) => t.id == _base.id)
              .firstOrNull ??
          _vista;
    });
  }

  @override
  Widget build(BuildContext context) {
    final campos =
        widget.gestor.estado(widget.origen).tablero?.campos ?? const {};
    return MarcoDialogo(
      titulo: t('Editar tarea'),
      ancho: 520,
      alGuardar: _guardar,
      contenido: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 6),
          if (campos.contains(CampoTarea.titulo)) ...[
            TextField(
              key: const Key('titulo-remoto'),
              controller: _titulo,
              enabled: !_guardando,
              decoration: InputDecoration(
                labelText: t('Título'),
                errorText: _errorTitulo,
              ),
              onSubmitted: (_) => _guardar(),
            ),
            const SizedBox(height: 14),
          ],
          if (campos.contains(CampoTarea.descripcion)) ...[
            TextField(
              key: const Key('descripcion-remota'),
              controller: _descripcion,
              enabled: !_guardando,
              minLines: 4,
              maxLines: 12,
              decoration: InputDecoration(labelText: t('Descripción')),
            ),
            const SizedBox(height: 14),
          ],
          if (campos.contains(CampoTarea.etiquetas))
            TextField(
              key: const Key('etiquetas-remotas'),
              controller: _etiquetas,
              enabled: !_guardando,
              decoration: InputDecoration(
                labelText: t('Etiquetas'),
                hintText: t('Separadas por comas'),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _error!,
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
