import '../../idiomas/gestor_idiomas.dart';
// Compatibilidad con el renderizador Markdown hasta su migración a material_ui.
// ignore_for_file: deprecated_member_use

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/destino_enlace.dart';
import '../../dominio/mencion_enlace.dart';
import '../../dominio/menciones_recordadas.dart';
import '../../dominio/nota.dart';
import '../../dominio/revision_enlaces.dart';
import '../tema_aplicacion.dart';
import 'revision_enlaces.dart';

class InspectorNota extends StatefulWidget {
  const InspectorNota({
    super.key,
    required this.controller,
    required this.nota,
    required this.alEncabezado,
    this.alOcultar,
    this.alMencion,
    this.buscarMenciones = MencionesSinEnlazar.buscar,
    this.leerEnlaces = RevisionEnlaces.enlacesDe,
  });
  final VoidCallback? alOcultar;

  /// Abre la nota de origen en la mención pulsada. Sin él, se abre al
  /// principio.
  final void Function(String nota, int offset)? alMencion;
  final ControladorBoveda controller;
  final Nota nota;
  final ValueChanged<int> alEncabezado;

  /// Dónde nombra un texto a un título sin enlazarlo. Las pruebas lo cambian
  /// para contar los textos que se recorren.
  final List<int> Function(String fuente, String titulo) buscarMenciones;

  /// Los enlaces de un texto, para revisar los del espacio. Las pruebas lo
  /// cambian para contar los textos que se recorren.
  final List<EnlaceEscrito> Function(String fuente) leerEnlaces;

  @override
  State<InspectorNota> createState() => _EstadoInspectorNota();
}

/// Los apartados que se pliegan. De cada uno se guarda su nombre.
enum _Apartado {
  indice('EN ESTA NOTA', Icons.subject_rounded, 'en-esta-nota'),
  entrantes('ENLACES ENTRANTES', Icons.link_rounded, 'enlaces-entrantes'),
  menciones(
    'MENCIONES SIN ENLAZAR',
    Icons.link_off_rounded,
    'menciones-sin-enlazar',
  );

  const _Apartado(this.titulo, this.icono, this.clave);
  final String titulo;
  final IconData icono;
  final String clave;
}

class _EstadoInspectorNota extends State<InspectorNota> {
  /// Notas que enseña un apartado, y las que añade cada «Ver más».
  static const _tandaNotas = 20;

  /// Extractos que enseña cada nota mientras no se pidan todos.
  static const _extractosNota = 3;

  /// Los abiertos mientras no se diga otra cosa. Las menciones empiezan
  /// plegadas: buscarlas recorre todas las notas del espacio.
  static const _abiertosDeFabrica = {'indice', 'entrantes'};

  // Lo leído en cada nota se recuerda: reconstruir los detalles no vuelve a
  // recorrer los textos.
  final _enlaces = MencionesRecordadas(SintaxisEnlaceInterno.menciones);
  late final _sueltas = MencionesRecordadas(widget.buscarMenciones);

  // Lo mismo con los enlaces de todo el espacio: volver a abrir su revisión
  // solo relee las notas que hayan cambiado.
  late final _revision = RevisionEnlaces(leer: widget.leerEnlaces);

  /// Lo pedido con «Ver más» para la nota abierta: cuántas notas enseña cada
  /// apartado y cuáles enseñan todos sus extractos.
  final _notasALaVista = <_Apartado, int>{};
  final _enteras = <(_Apartado, String)>{};

  /// El foco de cada fila, por su sitio: cuando una desaparece, lo conserva
  /// la que ocupa su lugar.
  final _focos = <String, FocusNode>{};

  /// Extractos a la vista de cada nota con menciones sin enlazar.
  var _filasMenciones = const <int>[];
  var _sigueBuscando = false;

  ControladorBoveda get _c => widget.controller;
  Nota get _nota => widget.nota;

  @override
  void didUpdateWidget(covariant InspectorNota anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.nota.id != widget.nota.id) {
      _notasALaVista.clear();
      _enteras.clear();
    }
  }

  @override
  void dispose() {
    for (final foco in _focos.values) {
      foco.dispose();
    }
    super.dispose();
  }

  FocusNode _foco(String fila) => _focos[fila] ??= FocusNode(debugLabel: fila);

  bool _tactil(BuildContext context) => const {
    TargetPlatform.android,
    TargetPlatform.iOS,
  }.contains(Theme.of(context).platform);

  /// Cada espacio recuerda sus apartados abiertos, como sus carpetas plegadas.
  String get _claveAbiertos => _nota.espacio.isEmpty
      ? 'detalles_abiertos'
      : 'detalles_abiertos_${_nota.espacio}';

  Set<String> get _abiertos {
    final guardados = _c.preferencias[_claveAbiertos];
    return guardados is List
        ? {...guardados.whereType<String>()}
        : {..._abiertosDeFabrica};
  }

  void _alternar(_Apartado apartado) {
    final abiertos = _abiertos;
    if (!abiertos.remove(apartado.name)) abiertos.add(apartado.name);
    _c.configurar(_claveAbiertos, [
      for (final uno in _Apartado.values)
        if (abiertos.contains(uno.name)) uno.name,
    ]);
    // En la hoja del móvil nadie más reconstruye los detalles.
    setState(() {});
  }

  /// Las notas del espacio que nombran a esta sin enlazarla. Los textos se
  /// leen por tandas: si quedan, se sigue en el fotograma siguiente.
  ({List<NotaConMenciones> notas, bool completo}) _buscarSueltas() {
    final halladas = _sueltas.entre(
      _c.todasLasNotas.where(
        (otra) =>
            !otra.eliminada &&
            otra.id != _nota.id &&
            otra.espacio == _nota.espacio,
      ),
      _nota.titulo,
    );
    if (!halladas.completo && !_sigueBuscando) {
      _sigueBuscando = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _sigueBuscando = false;
        if (mounted) setState(() {});
      });
    }
    return halladas;
  }

  int _extractosALaVista(
    _Apartado apartado,
    Nota origen,
    List<int> posiciones,
  ) => _enteras.contains((apartado, origen.id))
      ? posiciones.length
      : math.min(posiciones.length, _extractosNota);

  /// Si la fila [desde] tiene el foco, lo lleva a la que diga [hasta] una vez
  /// reconstruidos los detalles: quien usa el teclado no lo pierde cuando
  /// desaparece la fila que ha pulsado.
  void _seguirEn(String desde, String Function() hasta) {
    if (!(_focos[desde]?.hasFocus ?? false)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final foco = _focos[hasta()];
      final contexto = foco?.context;
      if (foco == null || contexto == null) return;
      foco.requestFocus();
      for (final politica in const [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        Scrollable.ensureVisible(contexto, alignmentPolicy: politica);
      }
    });
  }

  void _verMasNotas(_Apartado apartado, int aLaVista) {
    // La primera de las que aparecen.
    _seguirEn(
      '${apartado.name}/mas',
      () => '${apartado.name}/$aLaVista/titulo',
    );
    setState(() => _notasALaVista[apartado] = aLaVista + _tandaNotas);
  }

  void _verExtractos(
    _Apartado apartado,
    int tarjeta,
    Nota origen,
    int aLaVista,
  ) {
    final sitio = '${apartado.name}/$tarjeta';
    _seguirEn('$sitio/mas', () => '$sitio/$aLaVista');
    setState(() => _enteras.add((apartado, origen.id)));
  }

  void _enlazar(Nota origen, int offset, int tarjeta, int fila) {
    final sitio = _Apartado.menciones.name;
    _seguirEn('$sitio/$tarjeta/$fila/enlazar', () {
      // La mención que ocupa su sitio; si era la última, la anterior.
      final filas = _filasMenciones;
      if (filas.isEmpty) return '$sitio/cabecera';
      final enTarjeta = math.min(tarjeta, filas.length - 1);
      final enFila = enTarjeta == tarjeta
          ? math.min(fila, filas[enTarjeta] - 1)
          : filas[enTarjeta] - 1;
      return '$sitio/$enTarjeta/$enFila/enlazar';
    });
    _c.enlazarMencion(origen.id, offset, _nota);
    // También si no se ha podido: la nota ya no dice eso ahí.
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    final abiertos = _abiertos;
    bool abierto(_Apartado apartado) => abiertos.contains(apartado.name);
    int aLaVista(_Apartado apartado, int total) =>
        math.min(total, _notasALaVista[apartado] ?? _tandaNotas);

    final encabezados = _nota.encabezados;
    final entrantes = _c.enlacesEntrantes(_nota);
    final entrantesALaVista = aLaVista(_Apartado.entrantes, entrantes.length);
    final sueltas = abierto(_Apartado.menciones) ? _buscarSueltas() : null;
    final conMenciones = sueltas?.notas ?? const <NotaConMenciones>[];
    final sueltasALaVista = aLaVista(_Apartado.menciones, conMenciones.length);
    _filasMenciones = [
      for (final (:nota, :posiciones) in conMenciones.take(sueltasALaVista))
        _extractosALaVista(_Apartado.menciones, nota, posiciones),
    ];
    // Sobre un lienzo propio se ven el foco y el paso del ratón por las filas.
    return Material(
      color: TemaAplicacion.sidebar(context),
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, 14, 20, 22),
        children: [
          Row(
            children: [
              Expanded(
                child: _cabecera(
                  context,
                  _Apartado.indice,
                  abierto: abierto(_Apartado.indice),
                  recuento: '${encabezados.length}',
                  recuentoLeido: t('Encabezados: {cantidad}', {
                    'cantidad': encabezados.length,
                  }),
                ),
              ),
              if (widget.alOcultar != null)
                IconButton(
                  tooltip: t('Cerrar panel de detalles'),
                  onPressed: widget.alOcultar,
                  icon: const Icon(Icons.close, size: 16),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          SizedBox(height: 10),
          if (abierto(_Apartado.indice)) ...[
            if (encabezados.isEmpty)
              _ayudaTexto(
                context,
                'Los encabezados de tu nota aparecerán aquí.',
              ),
            for (final encabezado in encabezados)
              Padding(
                padding: EdgeInsets.only(left: (encabezado.level - 1) * 12.0),
                child: InkWell(
                  onTap: _nota.eliminada
                      ? null
                      : () => widget.alEncabezado(encabezado.offset),
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                    child: Text(
                      encabezado.text,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        fontWeight: encabezado.level == 1
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: encabezado.level == 1
                            ? color.onSurface
                            : color.onSurfaceVariant,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
          ],
          SizedBox(height: 22),
          Divider(),
          SizedBox(height: 14),
          _cabecera(
            context,
            _Apartado.entrantes,
            abierto: abierto(_Apartado.entrantes),
            recuento: '${entrantes.length}',
            recuentoLeido: t('Notas: {cantidad}', {
              'cantidad': entrantes.length,
            }),
          ),
          SizedBox(height: 6),
          if (abierto(_Apartado.entrantes)) ...[
            if (entrantes.isEmpty)
              _ayudaTexto(
                context,
                'Cuando otra nota enlace a esta, la encontrarás aquí.',
              ),
            // Cada nota se pinta al asomar: sus extractos no se preparan antes.
            for (var i = 0; i < entrantesALaVista; i++)
              Builder(
                builder: (context) => _notaEntrante(context, i, entrantes[i]),
              ),
            if (entrantes.length > entrantesALaVista)
              _verMasNotasBoton(
                context,
                _Apartado.entrantes,
                aLaVista: entrantesALaVista,
                total: entrantes.length,
              ),
          ],
          SizedBox(height: 6),
          _cabecera(
            context,
            _Apartado.menciones,
            abierto: sueltas != null,
            // Plegado no se busca, así que no hay nada que contar.
            recuento: sueltas == null
                ? null
                : '${conMenciones.length}${sueltas.completo ? '' : '+'}',
            recuentoLeido: sueltas == null
                ? null
                : t(
                    sueltas.completo
                        ? 'Notas: {cantidad}'
                        : 'Notas encontradas por ahora: {cantidad}',
                    {'cantidad': conMenciones.length},
                  ),
          ),
          if (sueltas != null) ...[
            for (var i = 0; i < sueltasALaVista; i++)
              Builder(
                builder: (context) =>
                    _notaConMenciones(context, i, conMenciones[i]),
              ),
            if (conMenciones.length > sueltasALaVista)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: _verMasNotasBoton(
                  context,
                  _Apartado.menciones,
                  aLaVista: sueltasALaVista,
                  total: conMenciones.length,
                ),
              ),
            if (!sueltas.completo)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
                child: _ayudaTexto(
                  context,
                  'Buscando en el resto de las notas…',
                ),
              )
            else if (conMenciones.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
                child: _ayudaTexto(
                  context,
                  'Ninguna otra nota nombra a esta sin enlazarla.',
                ),
              ),
          ],
          SizedBox(height: 6),
          _accesoRevision(context),
          SizedBox(height: 14),
          Divider(),
          SizedBox(height: 22),
          _encabezado(context, 'ETIQUETAS', Icons.tag_rounded),
          SizedBox(height: 14),
          if (_nota.etiquetas.isEmpty)
            _ayudaTexto(context, 'Añade #etiquetas para organizar tus ideas.'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _nota.etiquetas
                .map(
                  (tag) => ActionChip(
                    onPressed: () =>
                        _c.cambiarFiltro(FiltroNotas.todas, conEtiqueta: tag),
                    label: Text(
                      '#$tag',
                      style: TextStyle(fontSize: 11.5, color: color.primary),
                    ),
                    visualDensity: VisualDensity.compact,
                    side: BorderSide.none,
                    backgroundColor: color.primary.withValues(alpha: .09),
                  ),
                )
                .toList(),
          ),
          SizedBox(height: 32),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.lightbulb_outline_rounded,
                  size: 16,
                  color: color.primary,
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: _ayudaTexto(
                  context,
                  'Las ideas crecen cuando se conectan. Usa [[nombre de nota]] para crear un enlace.',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// El título de un apartado: lo pliega o lo despliega y dice cuánto tiene.
  Widget _cabecera(
    BuildContext context,
    _Apartado apartado, {
    required bool abierto,
    String? recuento,
    String? recuentoLeido,
  }) {
    final tenue = TemaAplicacion.tenue(context);
    return Semantics(
      button: true,
      expanded: abierto,
      child: InkWell(
        key: Key(apartado.clave),
        focusNode: _foco('${apartado.name}/cabecera'),
        onTap: () => _alternar(apartado),
        borderRadius: BorderRadius.circular(4),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: _tactil(context) ? 48 : 0),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Icon(apartado.icono, size: 15, color: tenue),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t(apartado.titulo),
                    style: TemaAplicacion.etiquetaSeccion(context),
                  ),
                ),
                if (recuento != null)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 8, end: 4),
                    child: Text(
                      recuento,
                      semanticsLabel: recuentoLeido,
                      style: TextStyle(
                        fontSize: 11,
                        fontFeatures: TemaAplicacion.cifrasTabulares,
                        color: tenue,
                      ),
                    ),
                  ),
                Icon(
                  abierto
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 18,
                  color: tenue,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Abre la revisión de los enlaces de todo el espacio, no solo los de esta
  /// nota. No dice cuántos hay: saberlo pide leer todas las notas, y eso se
  /// hace al abrirla.
  Widget _accesoRevision(BuildContext context) {
    final tenue = TemaAplicacion.tenue(context);
    return Semantics(
      button: true,
      child: InkWell(
        key: const Key('revisar-enlaces'),
        focusNode: _foco('revision/acceso'),
        onTap: () => mostrarRevisionEnlaces(
          context,
          _c,
          espacio: _nota.espacio,
          revision: _revision,
          alOrigen: widget.alMencion,
        ),
        borderRadius: BorderRadius.circular(4),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: _tactil(context) ? 48 : 0),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Icon(Icons.rule_rounded, size: 15, color: tenue),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t('REVISAR ENLACES DEL ESPACIO'),
                    style: TemaAplicacion.etiquetaSeccion(context),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 18, color: tenue),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// El recuadro de una nota. Lleva su lienzo: sin él, el fondo taparía el
  /// foco y el paso del ratón de lo que tiene dentro.
  Widget _recuadro(BuildContext context, Widget contenido) => DecoratedBox(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      border: Border.all(color: Theme.of(context).dividerColor),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Padding(
      // El grosor del borde.
      padding: const EdgeInsets.all(1),
      child: Material(type: MaterialType.transparency, child: contenido),
    ),
  );

  Widget _notaEntrante(BuildContext context, int tarjeta, Nota origen) {
    final color = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: 8),
      child: _recuadro(
        context,
        InkWell(
          focusNode: _foco('${_Apartado.entrantes.name}/$tarjeta/titulo'),
          onTap: () => _c.seleccionarNota(origen.id),
          borderRadius: BorderRadius.circular(7),
          child: Padding(
            padding: EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.description_outlined,
                      size: 13,
                      color: color.primary,
                    ),
                    SizedBox(width: 7),
                    Expanded(child: _titulo(context, origen)),
                  ],
                ),
                ..._extractos(
                  context,
                  _Apartado.entrantes,
                  tarjeta,
                  origen,
                  _enlaces.de(origen, _nota.titulo),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _notaConMenciones(
    BuildContext context,
    int tarjeta,
    NotaConMenciones hallada,
  ) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: _recuadro(
      context,
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              focusNode: _foco('${_Apartado.menciones.name}/$tarjeta/titulo'),
              onTap: () => _c.seleccionarNota(hallada.nota.id),
              borderRadius: BorderRadius.circular(4),
              child: _titulo(context, hallada.nota),
            ),
            ..._extractos(
              context,
              _Apartado.menciones,
              tarjeta,
              hallada.nota,
              hallada.posiciones,
            ),
          ],
        ),
      ),
    ),
  );

  Widget _titulo(BuildContext context, Nota origen) => Text(
    origen.titulo,
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      color: Theme.of(context).colorScheme.primary,
      fontSize: 12.5,
      fontWeight: FontWeight.w500,
      height: 1.4,
    ),
  );

  /// Las frases de [origen] que nombran a esta nota, las que estén a la
  /// vista, y el botón que enseña las demás.
  List<Widget> _extractos(
    BuildContext context,
    _Apartado apartado,
    int tarjeta,
    Nota origen,
    List<int> posiciones,
  ) {
    final sitio = '${apartado.name}/$tarjeta';
    final aLaVista = _extractosALaVista(apartado, origen, posiciones);
    final resto = posiciones.length - aLaVista;
    final sinEnlazar = apartado == _Apartado.menciones;
    return [
      for (var fila = 0; fila < aLaVista; fila++)
        _mencion(
          context,
          origen,
          MencionEnlace.extraer(
            origen.contenido,
            posiciones[fila],
            longitud: sinEnlazar ? _nota.titulo.trim().length : null,
          ),
          foco: _foco('$sitio/$fila'),
          accion: sinEnlazar
              ? TextButton(
                  focusNode: _foco('$sitio/$fila/enlazar'),
                  onPressed: () =>
                      _enlazar(origen, posiciones[fila], tarjeta, fila),
                  style: _estiloBoton(context),
                  child: Text(
                    t('Enlazar'),
                    semanticsLabel: t('Enlazar la mención de {titulo}', {
                      'titulo': origen.titulo,
                    }),
                  ),
                )
              : null,
        ),
      if (resto > 0)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            focusNode: _foco('$sitio/mas'),
            onPressed: () => _verExtractos(apartado, tarjeta, origen, aLaVista),
            style: _estiloBoton(context),
            child: Text(
              t('Ver {cantidad} más', {'cantidad': resto}),
              semanticsLabel: t('Ver {cantidad} más de {titulo}', {
                'cantidad': resto,
                'titulo': origen.titulo,
              }),
            ),
          ),
        ),
    ];
  }

  Widget _verMasNotasBoton(
    BuildContext context,
    _Apartado apartado, {
    required int aLaVista,
    required int total,
  }) {
    final cantidad = math.min(_tandaNotas, total - aLaVista);
    return TextButton(
      focusNode: _foco('${apartado.name}/mas'),
      onPressed: () => _verMasNotas(apartado, aLaVista),
      style: _estiloBoton(context),
      child: Text(
        t('Ver {cantidad} más', {'cantidad': cantidad}),
        semanticsLabel: t('Ver {cantidad} más en {apartado}', {
          'cantidad': cantidad,
          'apartado': t(apartado.titulo),
        }),
      ),
    );
  }

  /// Compacto con ratón; en pantallas táctiles, con su altura entera. El
  /// estilo de un botón sustituye al del tema en vez de completarlo, así que
  /// parte de él para no perder la tipografía de la aplicación.
  ButtonStyle _estiloBoton(BuildContext context) => TextButton.styleFrom(
    visualDensity: _tactil(context)
        ? VisualDensity.standard
        : VisualDensity.compact,
    textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 12),
  );

  Widget _mencion(
    BuildContext context,
    Nota origen,
    MencionEnlace mencion, {
    required FocusNode foco,
    Widget? accion,
  }) {
    final tenue = TemaAplicacion.tenue(context);
    final estilo = TextStyle(fontSize: 11.5, height: 1.5, color: tenue);
    final extracto = Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Semantics(
        button: true,
        hint: t('Abrir {titulo} en esta mención', {'titulo': origen.titulo}),
        child: InkWell(
          focusNode: foco,
          onTap: widget.alMencion == null
              ? () => _c.seleccionarNota(origen.id)
              : () => widget.alMencion!(origen.id, mencion.offset),
          borderRadius: BorderRadius.circular(4),
          child: Text.rich(
            TextSpan(
              style: estilo,
              children: [
                TextSpan(text: mencion.texto.substring(0, mencion.inicio)),
                TextSpan(
                  text: mencion.texto.substring(mencion.inicio, mencion.fin),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                TextSpan(text: mencion.texto.substring(mencion.fin)),
              ],
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
    if (accion == null) return extracto;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        extracto,
        Align(alignment: AlignmentDirectional.centerEnd, child: accion),
      ],
    );
  }

  Widget _encabezado(BuildContext context, String title, IconData icon) => Row(
    children: [
      Icon(icon, size: 15, color: TemaAplicacion.tenue(context)),
      SizedBox(width: 8),
      Expanded(
        child: Text(t(title), style: TemaAplicacion.etiquetaSeccion(context)),
      ),
    ],
  );

  Widget _ayudaTexto(BuildContext context, String text) => Text(
    t(text),
    style: TextStyle(
      fontSize: 12,
      height: 1.6,
      color: TemaAplicacion.tenue(context),
    ),
  );
}
