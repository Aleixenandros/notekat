// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../aplicacion/controlador_boveda.dart';
import '../../../dominio/proyecto.dart';
import '../../../dominio/tarea.dart';
import '../../../idiomas/gestor_idiomas.dart';
import '../../../plugins/ajustes_planificacion.dart';
import '../../../plugins/planificacion/exportacion_plan.dart';
import '../../../plugins/planificacion/fechas_plan.dart';
import '../../../plugins/planificacion/operaciones_plan.dart';
import '../../../plugins/planificacion/plan.dart';
import '../../componentes/recordatorios.dart';
import '../../tema_aplicacion.dart';
import 'comunes_plan.dart';

/// Formulario que en pantallas estrechas ocupa toda la ventana.
class MarcoDialogo extends StatelessWidget {
  const MarcoDialogo({
    super.key,
    required this.titulo,
    required this.contenido,
    required this.alGuardar,
    this.ancho = 620,
  });
  final String titulo;
  final Widget contenido;
  final VoidCallback alGuardar;
  final double ancho;

  @override
  Widget build(BuildContext context) {
    final guardar = FilledButton(
      key: const Key('guardar-plan'),
      onPressed: alGuardar,
      child: Text(t('Guardar')),
    );
    if (MediaQuery.sizeOf(context).width < 640) {
      return Dialog.fullscreen(
        child: Scaffold(
          appBar: AppBar(
            leading: IconButton(
              tooltip: t('Cancelar'),
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(context),
            ),
            title: Text(titulo, style: const TextStyle(fontSize: 16)),
            actions: [guardar, const SizedBox(width: 12)],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            child: contenido,
          ),
        ),
      );
    }
    return AlertDialog(
      title: Text(titulo),
      scrollable: true,
      content: SizedBox(width: ancho, child: contenido),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('Cancelar')),
        ),
        guardar,
      ],
    );
  }
}

/// Fecha opcional que se elige en el calendario.
class CampoFecha extends StatelessWidget {
  const CampoFecha({
    super.key,
    required this.rotulo,
    required this.valor,
    required this.alCambiar,
    this.obligatoria = false,
    this.error,
  });
  final String rotulo;
  final DateTime? valor;

  /// Con `null`, solo se ve.
  final ValueChanged<DateTime?>? alCambiar;
  final bool obligatoria;
  final String? error;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(9),
    onTap: alCambiar == null
        ? null
        : () async {
            final elegida = await showDatePicker(
              context: context,
              initialDate: valor ?? DateTime.now(),
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
            );
            if (elegida != null) alCambiar!(elegida);
          },
    child: InputDecorator(
      isEmpty: valor == null,
      decoration: InputDecoration(
        labelText: t(rotulo),
        errorText: error,
        suffixIcon: valor == null || obligatoria || alCambiar == null
            ? const Icon(Icons.event_outlined, size: 18)
            : IconButton(
                tooltip: t('Quitar fecha'),
                icon: const Icon(Icons.close, size: 16),
                onPressed: () => alCambiar!(null),
              ),
      ),
      child: Text(
        valor == null ? '' : EstiloPlan.fecha(context, valor!),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 13.5),
      ),
    ),
  );
}

DropdownButtonFormField<T> desplegable<T>({
  Key? key,
  required String rotulo,
  required T valor,
  required Map<T, String> opciones,
  required ValueChanged<T>? alCambiar,
}) => DropdownButtonFormField<T>(
  key: key,
  initialValue: valor,
  isExpanded: true,
  decoration: InputDecoration(labelText: t(rotulo)),
  items: [
    for (final opcion in opciones.entries)
      DropdownMenuItem(
        value: opcion.key,
        child: Text(
          opcion.value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w400),
        ),
      ),
  ],
  onChanged: alCambiar == null ? null : (valor) => alCambiar(valor as T),
);

/// Dos campos por fila cuando caben.
class ParejaCampos extends StatelessWidget {
  const ParejaCampos(this.primero, this.segundo, {super.key});
  final Widget primero, segundo;

  @override
  Widget build(BuildContext context) => MediaQuery.sizeOf(context).width < 480
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [primero, const SizedBox(height: 14), segundo],
        )
      : Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: primero),
            const SizedBox(width: 14),
            Expanded(child: segundo),
          ],
        );
}

class DialogoTarea extends StatefulWidget {
  const DialogoTarea({
    super.key,
    required this.controlador,
    this.existente,
    this.padre,
    this.proyecto = '',
    this.hito = '',
    this.estado,
    this.titulo = '',
    this.notas = const [],
    this.alAbrirNota,
  });
  final ControladorBoveda controlador;
  final Tarea? existente;
  final String? padre;
  final String proyecto;
  final String hito;
  final EstadoTarea? estado;
  final String titulo;
  final List<String> notas;
  final ValueChanged<String>? alAbrirNota;

  @override
  State<DialogoTarea> createState() => _EstadoDialogoTarea();
}

class _EstadoDialogoTarea extends State<DialogoTarea> {
  ControladorBoveda get c => widget.controlador;
  late final _base = widget.existente;
  late final _id = _base?.id ?? const Uuid().v4();
  late final _titulo = TextEditingController(
    text: _base?.titulo ?? widget.titulo,
  );
  late final _descripcion = TextEditingController(text: _base?.descripcion);
  late final _responsable = TextEditingController(text: _base?.responsable);
  final _focoResponsable = FocusNode();
  late final _etiquetas = TextEditingController(
    text: _base?.etiquetas.join(', '),
  );
  late final _estimacion = TextEditingController(
    text: _horas(_base?.estimacion),
  );
  late final _dedicado = TextEditingController(text: _horas(_base?.dedicado));
  late EstadoTarea _estado =
      _base?.estadoActual ?? widget.estado ?? EstadoTarea.pendiente;
  late PrioridadTarea _prioridad = _base?.prioridad ?? PrioridadTarea.ninguna;
  late RepeticionTarea _repeticion =
      _base?.repeticion ?? RepeticionTarea.ninguna;
  late DateTime? _inicio = _dia(_base?.inicio);
  late DateTime? _fin = _dia(_base?.vencimiento);
  late DateTime? _recordatorio = _base?.recordatorio;
  late int _avance = _base?.avance ?? 0;
  late final _dependencias = [...?_base?.dependencias];
  late final _notas = [...?_base?.notas, ...widget.notas];
  late String _proyecto = _existe(_base?.proyecto ?? widget.proyecto);
  late String _hito = _existeHito(_base?.hito ?? widget.hito);
  String? _errorTitulo, _errorFecha, _errorEstimacion, _errorDedicado;

  late final Plan _plan = Plan(
    c.tareas,
    hitos: c.hitos,
    proyectos: c.proyectos,
  );
  late final NodoPlan? _nodo = _plan[_id];
  bool get _esRaiz =>
      widget.padre == null && (_nodo == null || _nodo.padre == null);

  static DateTime? _dia(DateTime? fecha) =>
      fecha == null ? null : Dias.solo(fecha);
  static String _horas(double? valor) =>
      valor == null || valor == 0 ? '' : ExportacionPlan.horas(valor);
  String _existe(String id) => c.proyectos.any((p) => p.id == id) ? id : '';
  String _existeHito(String id) => c.hitos.any((h) => h.id == id) ? id : '';

  @override
  void dispose() {
    for (final campo in [
      _titulo,
      _descripcion,
      _responsable,
      _etiquetas,
      _estimacion,
      _dedicado,
    ]) {
      campo.dispose();
    }
    _focoResponsable.dispose();
    super.dispose();
  }

  /// Horas escritas con coma o punto; nulas si no son un número válido.
  double? _leerHoras(String texto) {
    if (texto.trim().isEmpty) return 0;
    final valor = double.tryParse(texto.trim().replaceAll(',', '.'));
    return valor == null || !valor.isFinite || valor < 0 || valor > 100000
        ? null
        : valor;
  }

  void _guardar() {
    final estimacion = _leerHoras(_estimacion.text);
    final dedicado = _leerHoras(_dedicado.text);
    setState(() {
      _errorTitulo = _titulo.text.trim().isEmpty
          ? t('Escribe un nombre.')
          : null;
      _errorFecha = _inicio != null && _fin != null && _fin!.isBefore(_inicio!)
          ? t('El fin no puede ser anterior al inicio.')
          : null;
      _errorEstimacion = estimacion == null ? t('Escribe un número.') : null;
      _errorDedicado = dedicado == null ? t('Escribe un número.') : null;
    });
    if (_errorTitulo != null ||
        _errorFecha != null ||
        estimacion == null ||
        dedicado == null) {
      return;
    }
    // Se parte de lo guardado ahora, no de lo que había al abrir.
    final actual = Plan(c.tareas)[_id]?.tarea ?? Tarea(id: _id, titulo: '');
    final etiquetas = {
      for (final etiqueta in _etiquetas.text.split(','))
        if (etiqueta.trim().replaceFirst(RegExp('^#+'), '').isNotEmpty)
          etiqueta.trim().replaceFirst(RegExp('^#+'), ''),
    };
    final nueva = actual.copiar(
      titulo: _titulo.text.trim(),
      descripcion: _descripcion.text.trim(),
      responsable: _responsable.text.trim(),
      etiquetas: etiquetas.toList(),
      prioridad: _prioridad,
      repeticion: _repeticion,
      inicio: _inicio,
      quitarInicio: _inicio == null,
      vencimiento: _fin,
      quitarVencimiento: _fin == null,
      recordatorio: _recordatorio,
      quitarRecordatorio: _recordatorio == null,
      estimacion: estimacion,
      dedicado: dedicado,
      avance: _avance,
      dependencias: _dependencias,
      notas: _notas,
      proyecto: _esRaiz ? _proyecto : '',
      hito: _hito,
    );
    c.guardarTarea(nueva, padre: widget.padre);
    if (nueva.estadoActual != _estado) c.cambiarEstadoTarea(_id, _estado);
    final ajustes = AjustesPlanificacion.desde(c.preferencias);
    if (ajustes.arrastrarDependientes) {
      c.cambiarTareas((tareas) {
        var resultado = tareas;
        for (final id in [..._dependencias, _id]) {
          resultado = OperacionesPlan.empujar(resultado, id);
        }
        return resultado;
      });
    }
    final recuerda =
        _recordatorio != null && _recordatorio != _base?.recordatorio;
    final pantalla = Navigator.of(context).context;
    Navigator.pop(context, true);
    if (recuerda) unawaited(comprobarAvisos(pantalla));
  }

  @override
  Widget build(BuildContext context) {
    const hueco = SizedBox(height: 14);
    final hitos = c.hitos.toList()..sort((a, b) => a.fecha.compareTo(b.fecha));
    return MarcoDialogo(
      titulo: t(
        _base != null
            ? 'Editar tarea'
            : widget.padre == null
            ? 'Nueva tarea'
            : 'Nueva subtarea',
      ),
      alGuardar: _guardar,
      contenido: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 6),
          TextField(
            key: const Key('titulo-tarea'),
            controller: _titulo,
            autofocus: _base == null,
            decoration: InputDecoration(
              labelText: t('Título'),
              errorText: _errorTitulo,
            ),
            onSubmitted: (_) => _guardar(),
          ),
          hueco,
          TextField(
            controller: _descripcion,
            minLines: 2,
            maxLines: 6,
            decoration: InputDecoration(labelText: t('Descripción')),
          ),
          hueco,
          ParejaCampos(
            desplegable(
              key: const Key('campo-estado'),
              rotulo: 'Estado',
              valor: _estado,
              opciones: {
                for (final e in EstadoTarea.values)
                  e: EstiloPlan.nombreEstado(e),
              },
              alCambiar: (v) => setState(() => _estado = v),
            ),
            desplegable(
              key: const Key('campo-prioridad'),
              rotulo: 'Prioridad',
              valor: _prioridad,
              opciones: {
                for (final p in PrioridadTarea.values)
                  p: EstiloPlan.nombrePrioridad(p),
              },
              alCambiar: (v) => setState(() => _prioridad = v),
            ),
          ),
          hueco,
          ParejaCampos(
            CampoFecha(
              key: const Key('campo-inicio'),
              rotulo: 'Inicio',
              valor: _inicio,
              alCambiar: (v) => setState(() => _inicio = v),
            ),
            CampoFecha(
              key: const Key('campo-fin'),
              rotulo: 'Fin',
              valor: _fin,
              error: _errorFecha,
              alCambiar: (v) => setState(() => _fin = v),
            ),
          ),
          if (_nodo != null && !_nodo.hoja && _nodo.periodo != null) ...[
            const SizedBox(height: 6),
            Text(
              t('Con sus subtareas abarca {periodo}.', {
                'periodo': EstiloPlan.periodo(context, _nodo.periodo!),
              }),
              style: TextStyle(
                fontSize: 12,
                color: TemaAplicacion.tenue(context),
              ),
            ),
          ],
          hueco,
          CampoRecordatorio(
            key: const Key('campo-recordatorio'),
            valor: _recordatorio,
            vencimiento: _fin ?? _inicio,
            alCambiar: (v) => setState(() => _recordatorio = v),
          ),
          hueco,
          ParejaCampos(
            _esRaiz
                ? desplegable(
                    key: const Key('campo-proyecto'),
                    rotulo: 'Proyecto',
                    valor: _proyecto,
                    opciones: {
                      '': t('Sin proyecto'),
                      for (final p in c.proyectos)
                        if (!p.archivado || p.id == _proyecto) p.id: p.nombre,
                    },
                    alCambiar: (v) => setState(() => _proyecto = v),
                  )
                : desplegable(
                    key: const Key('campo-repeticion-sub'),
                    rotulo: 'Repetición',
                    valor: _repeticion,
                    opciones: {
                      for (final r in EstiloPlan.nombresRepeticion.entries)
                        r.key: t(r.value),
                    },
                    alCambiar: (v) => setState(() => _repeticion = v),
                  ),
            desplegable(
              key: const Key('campo-hito'),
              rotulo: 'Hito',
              valor: _hito,
              opciones: {
                '': t('Sin hito'),
                for (final h in hitos) h.id: h.titulo,
              },
              alCambiar: (v) => setState(() => _hito = v),
            ),
          ),
          hueco,
          ParejaCampos(
            _campoResponsable(),
            TextField(
              controller: _etiquetas,
              decoration: InputDecoration(
                labelText: t('Etiquetas'),
                hintText: t('Separadas por comas'),
              ),
            ),
          ),
          hueco,
          ParejaCampos(
            TextField(
              controller: _estimacion,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: t('Horas previstas'),
                errorText: _errorEstimacion,
              ),
            ),
            TextField(
              controller: _dedicado,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: t('Horas dedicadas'),
                errorText: _errorDedicado,
              ),
            ),
          ),
          if (_esRaiz) ...[
            hueco,
            desplegable(
              key: const Key('campo-repeticion'),
              rotulo: 'Repetición',
              valor: _repeticion,
              opciones: {
                for (final r in EstiloPlan.nombresRepeticion.entries)
                  r.key: t(r.value),
              },
              alCambiar: (v) => setState(() => _repeticion = v),
            ),
          ],
          if ((_nodo?.hoja ?? true) && _estado != EstadoTarea.completada) ...[
            const SizedBox(height: 18),
            Text(
              '${t('Avance')}: $_avance %',
              style: const TextStyle(fontSize: 13),
            ),
            Slider(
              value: _avance.toDouble(),
              max: 100,
              divisions: 20,
              label: '$_avance %',
              onChanged: (v) => setState(() => _avance = v.round()),
            ),
          ],
          const SizedBox(height: 10),
          _vinculos(
            titulo: 'Depende de',
            icono: Icons.account_tree_outlined,
            elegidos: {
              for (final id in _dependencias)
                if (_plan[id] case final n?) id: n.tarea.titulo,
            },
            opciones: {
              for (final n in _plan.nodos)
                if (n.id != _id && !_dependencias.contains(n.id) && _admite(n))
                  n.id: '${'   ' * n.nivel}${n.tarea.titulo}',
            },
            alAnadir: (id) => setState(() => _dependencias.add(id)),
            alQuitar: (id) => setState(() => _dependencias.remove(id)),
          ),
          const SizedBox(height: 10),
          _vinculos(
            titulo: 'Notas vinculadas',
            icono: Icons.description_outlined,
            elegidos: {
              for (final id in _notas)
                if (c.notaPorId(id) case final n? when !n.eliminada)
                  id: n.titulo,
            },
            opciones: {
              for (final n in c.notasActivas)
                if (!_notas.contains(n.id)) n.id: n.titulo,
            },
            alAnadir: (id) => setState(() => _notas.add(id)),
            alQuitar: (id) => setState(() => _notas.remove(id)),
            alAbrir: widget.alAbrirNota == null
                ? null
                : (id) {
                    Navigator.pop(context);
                    widget.alAbrirNota!(id);
                  },
          ),
          // Una nota vinculada en la papelera no se pierde de vista: se dice
          // dónde está y se puede recuperar desde aquí.
          for (final id in _notas)
            if (c.notaPorId(id) case final n? when n.eliminada)
              Padding(
                key: ValueKey('vinculada-en-papelera-$id'),
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Icon(
                      Icons.delete_outline,
                      size: 18,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        t(
                          '«{titulo}» está en la papelera. Restáurala para volver a abrirla.',
                          {'titulo': n.titulo},
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() => c.restaurarNota(id)),
                      child: Text(t('Restaurar')),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  /// Una tarea nueva todavía no está en el plan: basta con que no dependa de
  /// aquellas que la van a contener.
  bool _admite(NodoPlan otra) {
    if (_nodo != null) return _plan.admiteDependencia(_id, otra.id);
    final padre = widget.padre == null ? null : _plan[widget.padre!];
    return padre == null ||
        padre.hijos.contains(otra) ||
        _plan.admiteDependencia(padre.id, otra.id);
  }

  Widget _campoResponsable() => RawAutocomplete<String>(
    textEditingController: _responsable,
    focusNode: _focoResponsable,
    optionsBuilder: (valor) {
      final buscado = valor.text.trim().toLowerCase();
      return _plan.responsables.where(
        (r) =>
            buscado.isNotEmpty &&
            r.toLowerCase().contains(buscado) &&
            r != valor.text,
      );
    },
    fieldViewBuilder: (context, texto, foco, _) => TextField(
      controller: texto,
      focusNode: foco,
      decoration: InputDecoration(labelText: t('Responsable')),
    ),
    optionsViewBuilder: (context, elegir, opciones) => Align(
      alignment: Alignment.topLeft,
      child: Material(
        elevation: 6,
        color: TemaAplicacion.elevada(context),
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 260, maxHeight: 200),
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: [
              for (final opcion in opciones)
                ListTile(
                  dense: true,
                  title: Text(opcion),
                  onTap: () => elegir(opcion),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _vinculos({
    required String titulo,
    required IconData icono,
    required Map<String, String> elegidos,
    required Map<String, String> opciones,
    required ValueChanged<String> alAnadir,
    required ValueChanged<String> alQuitar,
    ValueChanged<String>? alAbrir,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              t(titulo),
              style: TemaAplicacion.tituloApartado.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          IconButton(
            key: Key('anadir-$titulo'),
            tooltip: t('Añadir'),
            onPressed: opciones.isEmpty
                ? null
                : () async {
                    final elegido = await showDialog<String>(
                      context: context,
                      builder: (_) =>
                          _SelectorVinculo(titulo: titulo, opciones: opciones),
                    );
                    if (elegido != null) alAnadir(elegido);
                  },
            icon: const Icon(Icons.add, size: 18),
          ),
        ],
      ),
      if (elegidos.isNotEmpty)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final elegido in elegidos.entries)
              InputChip(
                avatar: Icon(icono, size: 15),
                label: Text(elegido.value, overflow: TextOverflow.ellipsis),
                deleteButtonTooltipMessage: t('Quitar'),
                onPressed: alAbrir == null ? null : () => alAbrir(elegido.key),
                onDeleted: () => alQuitar(elegido.key),
              ),
          ],
        ),
    ],
  );
}

class _SelectorVinculo extends StatefulWidget {
  const _SelectorVinculo({required this.titulo, required this.opciones});
  final String titulo;
  final Map<String, String> opciones;

  @override
  State<_SelectorVinculo> createState() => _EstadoSelectorVinculo();
}

class _EstadoSelectorVinculo extends State<_SelectorVinculo> {
  String _texto = '';

  @override
  Widget build(BuildContext context) {
    final filas = [
      for (final opcion in widget.opciones.entries)
        if (opcion.value.toLowerCase().contains(_texto.trim().toLowerCase()))
          opcion,
    ];
    return AlertDialog(
      title: Text(t(widget.titulo)),
      content: SizedBox(
        width: 420,
        height: 360,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: InputDecoration(
                hintText: t('Buscar'),
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
              ),
              onChanged: (valor) => setState(() => _texto = valor),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: filas.length,
                itemBuilder: (context, i) => ListTile(
                  dense: true,
                  title: Text(
                    filas[i].value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.pop(context, filas[i].key),
                ),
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

class DialogoProyecto extends StatefulWidget {
  const DialogoProyecto({super.key, this.existente, this.color = 0});
  final Proyecto? existente;
  final int color;

  @override
  State<DialogoProyecto> createState() => _EstadoDialogoProyecto();
}

class _EstadoDialogoProyecto extends State<DialogoProyecto> {
  late final _nombre = TextEditingController(text: widget.existente?.nombre);
  late final _descripcion = TextEditingController(
    text: widget.existente?.descripcion,
  );
  late int _color = widget.existente?.color ?? widget.color;
  late DateTime? _inicio = widget.existente?.inicio;
  late DateTime? _fin = widget.existente?.fin;
  String? _error, _errorFecha;

  @override
  void dispose() {
    _nombre.dispose();
    _descripcion.dispose();
    super.dispose();
  }

  void _guardar() {
    setState(() {
      _error = _nombre.text.trim().isEmpty ? t('Escribe un nombre.') : null;
      _errorFecha = _inicio != null && _fin != null && _fin!.isBefore(_inicio!)
          ? t('El fin no puede ser anterior al inicio.')
          : null;
    });
    if (_error != null || _errorFecha != null) return;
    Navigator.pop(
      context,
      Proyecto(
        id: widget.existente?.id ?? const Uuid().v4(),
        nombre: _nombre.text.trim(),
        descripcion: _descripcion.text.trim(),
        color: _color,
        inicio: _inicio,
        fin: _fin,
        archivado: widget.existente?.archivado ?? false,
        espacio: widget.existente?.espacio ?? '',
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MarcoDialogo(
    ancho: 520,
    titulo: t(widget.existente == null ? 'Nuevo proyecto' : 'Editar proyecto'),
    alGuardar: _guardar,
    contenido: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 6),
        TextField(
          key: const Key('nombre-proyecto'),
          controller: _nombre,
          autofocus: true,
          decoration: InputDecoration(
            labelText: t('Nombre'),
            errorText: _error,
          ),
          onSubmitted: (_) => _guardar(),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _descripcion,
          minLines: 2,
          maxLines: 5,
          decoration: InputDecoration(labelText: t('Descripción')),
        ),
        const SizedBox(height: 14),
        ParejaCampos(
          CampoFecha(
            rotulo: 'Inicio',
            valor: _inicio,
            alCambiar: (v) => setState(() => _inicio = v),
          ),
          CampoFecha(
            rotulo: 'Fin',
            valor: _fin,
            error: _errorFecha,
            alCambiar: (v) => setState(() => _fin = v),
          ),
        ),
        const SizedBox(height: 14),
        Text(t('Color'), style: const TextStyle(fontSize: 13)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var i = 0; i < EstiloPlan.colores; i++)
              Semantics(
                button: true,
                selected: i == _color,
                label: t('Color {numero}', {'numero': i + 1}),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => setState(() => _color = i),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: CircleAvatar(
                      radius: 13,
                      backgroundColor: EstiloPlan.colorProyecto(context, i),
                      child: i == _color
                          ? Icon(
                              Icons.check,
                              size: 16,
                              color: Theme.of(context).colorScheme.surface,
                            )
                          : null,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

class DialogoHito extends StatefulWidget {
  const DialogoHito({
    super.key,
    required this.proyectos,
    required this.hoy,
    this.existente,
    this.proyecto = '',
  });
  final List<Proyecto> proyectos;
  final DateTime hoy;
  final Hito? existente;
  final String proyecto;

  @override
  State<DialogoHito> createState() => _EstadoDialogoHito();
}

class _EstadoDialogoHito extends State<DialogoHito> {
  late final _titulo = TextEditingController(text: widget.existente?.titulo);
  late final _descripcion = TextEditingController(
    text: widget.existente?.descripcion,
  );
  late DateTime _fecha = Dias.solo(widget.existente?.fecha ?? widget.hoy);
  late String _proyecto = () {
    final id = widget.existente?.proyecto ?? widget.proyecto;
    return widget.proyectos.any((p) => p.id == id) ? id : '';
  }();
  late bool _alcanzado = widget.existente?.alcanzado ?? false;
  String? _error;

  @override
  void dispose() {
    _titulo.dispose();
    _descripcion.dispose();
    super.dispose();
  }

  void _guardar() {
    if (_titulo.text.trim().isEmpty) {
      setState(() => _error = t('Escribe un nombre.'));
      return;
    }
    Navigator.pop(
      context,
      Hito(
        id: widget.existente?.id ?? const Uuid().v4(),
        titulo: _titulo.text.trim(),
        descripcion: _descripcion.text.trim(),
        fecha: _fecha,
        proyecto: _proyecto,
        alcanzado: _alcanzado,
        espacio: widget.existente?.espacio ?? '',
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MarcoDialogo(
    ancho: 520,
    titulo: t(widget.existente == null ? 'Nuevo hito' : 'Editar hito'),
    alGuardar: _guardar,
    contenido: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 6),
        TextField(
          key: const Key('titulo-hito'),
          controller: _titulo,
          autofocus: true,
          decoration: InputDecoration(
            labelText: t('Título'),
            errorText: _error,
          ),
          onSubmitted: (_) => _guardar(),
        ),
        const SizedBox(height: 14),
        ParejaCampos(
          CampoFecha(
            rotulo: 'Fecha',
            valor: _fecha,
            obligatoria: true,
            alCambiar: (v) => setState(() => _fecha = v ?? _fecha),
          ),
          desplegable(
            rotulo: 'Proyecto',
            valor: _proyecto,
            opciones: {
              '': t('Sin proyecto'),
              for (final p in widget.proyectos)
                if (!p.archivado || p.id == _proyecto) p.id: p.nombre,
            },
            alCambiar: (v) => setState(() => _proyecto = v),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _descripcion,
          minLines: 2,
          maxLines: 5,
          decoration: InputDecoration(labelText: t('Descripción')),
        ),
        const SizedBox(height: 6),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(t('Alcanzado')),
          value: _alcanzado,
          onChanged: (v) => setState(() => _alcanzado = v ?? false),
        ),
      ],
    ),
  );
}

/// Criterios que no caben en la cabecera.
class DialogoFiltro extends StatefulWidget {
  const DialogoFiltro({super.key, required this.filtro, required this.plan});
  final FiltroPlan filtro;
  final Plan plan;

  @override
  State<DialogoFiltro> createState() => _EstadoDialogoFiltro();
}

class _EstadoDialogoFiltro extends State<DialogoFiltro> {
  late FiltroPlan _f = widget.filtro;

  Widget _titulo(String texto) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 8),
    child: Text(
      t(texto),
      style: TemaAplicacion.tituloApartado.copyWith(
        color: Theme.of(context).colorScheme.onSurface,
      ),
    ),
  );

  Set<T> _alternar<T>(Set<T> conjunto, T valor) => conjunto.contains(valor)
      ? conjunto.difference({valor})
      : {...conjunto, valor};

  @override
  Widget build(BuildContext context) {
    final responsables = widget.plan.responsables.toList()..sort();
    final etiquetas = widget.plan.etiquetas.toList()..sort();
    String? valido(String? valor, Iterable<String> opciones) =>
        opciones.contains(valor) ? valor : null;
    return AlertDialog(
      title: Text(t('Filtrar tareas')),
      scrollable: true,
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              key: const Key('ocultar-completadas'),
              contentPadding: EdgeInsets.zero,
              title: Text(t('Ocultar completadas')),
              value: _f.ocultarCompletadas,
              onChanged: (v) =>
                  setState(() => _f = _f.con(ocultarCompletadas: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t('Solo atrasadas')),
              value: _f.soloAtrasadas,
              onChanged: (v) => setState(() => _f = _f.con(soloAtrasadas: v)),
            ),
            _titulo('Estado'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final e in EstadoTarea.values)
                  FilterChip(
                    label: Text(EstiloPlan.nombreEstado(e)),
                    selected: _f.estados.contains(e),
                    onSelected: (_) => setState(
                      () => _f = _f.con(estados: _alternar(_f.estados, e)),
                    ),
                  ),
              ],
            ),
            _titulo('Prioridad'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in PrioridadTarea.values)
                  FilterChip(
                    label: Text(EstiloPlan.nombrePrioridad(p)),
                    selected: _f.prioridades.contains(p),
                    onSelected: (_) => setState(
                      () => _f = _f.con(
                        prioridades: _alternar(_f.prioridades, p),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            desplegable<String?>(
              rotulo: 'Responsable',
              valor: valido(_f.responsable, responsables),
              opciones: {
                null: t('Cualquiera'),
                for (final r in responsables) r: r,
              },
              alCambiar: (v) =>
                  setState(() => _f = _f.con(responsable: () => v)),
            ),
            const SizedBox(height: 14),
            desplegable<String?>(
              rotulo: 'Etiqueta',
              valor: valido(_f.etiqueta, etiquetas),
              opciones: {
                null: t('Cualquiera'),
                for (final e in etiquetas) e: e,
              },
              alCambiar: (v) => setState(() => _f = _f.con(etiqueta: () => v)),
            ),
            const SizedBox(height: 14),
            desplegable<String?>(
              rotulo: 'Hito',
              valor: valido(_f.hito, widget.plan.hitos.map((h) => h.id)),
              opciones: {
                null: t('Cualquiera'),
                for (final h in widget.plan.hitos) h.id: h.titulo,
              },
              alCambiar: (v) => setState(() => _f = _f.con(hito: () => v)),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(
            context,
            FiltroPlan(
              texto: widget.filtro.texto,
              proyecto: widget.filtro.proyecto,
            ),
          ),
          child: Text(t('Quitar filtros')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('Cancelar')),
        ),
        FilledButton(
          key: const Key('aplicar-filtro'),
          onPressed: () => Navigator.pop(context, _f),
          child: Text(t('Aplicar')),
        ),
      ],
    );
  }
}
