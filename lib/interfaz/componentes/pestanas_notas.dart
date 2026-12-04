// ignore_for_file: deprecated_member_use
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../dominio/nota.dart';
import '../../dominio/grupo_pestanas.dart';
import '../../idiomas/gestor_idiomas.dart';
import 'controles_ventana.dart';
import 'grupos_pestanas.dart';

/// Lo que ocupa un sitio en la fila: la etiqueta de un grupo o una pestaña.
sealed class _Elemento {
  const _Elemento();
}

class _Etiqueta extends _Elemento {
  const _Etiqueta(this.grupo, this.cantidad);
  final GrupoPestanas grupo;
  final int cantidad;
}

class _Pestana extends _Elemento {
  const _Pestana(this.nota, this.grupo, this.fijada);
  final Nota nota;
  final GrupoPestanas? grupo;
  final bool fijada;
}

class PestanasNotas extends StatefulWidget {
  const PestanasNotas({
    super.key,
    required this.notas,
    required this.seleccionada,
    required this.alSeleccionar,
    required this.alCerrar,
    this.alColocar,
    this.alCerrarOtras,
    this.alCerrarDerecha,
    this.vertical = false,
    this.grupoDe,
    this.fijada,
    this.alFijar,
    this.destinos,
    this.alPlegarGrupo,
    this.accionesGrupo,
  });

  /// Todas las abiertas, en el orden de la fila. Las de un grupo plegado no
  /// se pintan, salvo la seleccionada.
  final List<Nota> notas;
  final String? seleccionada;
  final ValueChanged<String> alSeleccionar;
  final ValueChanged<String> alCerrar;

  /// Al soltar una pestaña arrastrada: la nota que queda delante (ninguna si
  /// queda la primera) y el grupo en que cae. Sin él, no se reordenan.
  final void Function(String nota, String? detrasDe, String? grupo)? alColocar;

  /// Cerrar todas menos una, o las que quedan a su derecha. Sin ellos, el
  /// botón derecho no ofrece esas acciones.
  final ValueChanged<String>? alCerrarOtras;
  final ValueChanged<String>? alCerrarDerecha;
  final bool vertical;
  final GrupoPestanas? Function(String)? grupoDe;
  final bool Function(String)? fijada;
  final void Function(String nota, bool fijada)? alFijar;
  final List<Widget> Function(String)? destinos;
  final ValueChanged<String>? alPlegarGrupo;
  final List<Widget> Function(GrupoPestanas)? accionesGrupo;

  @override
  State<PestanasNotas> createState() => _EstadoPestanasNotas();
}

class _EstadoPestanasNotas extends State<PestanasNotas> {
  final _scroll = ScrollController();
  double _extensionPestana = 208;
  double? _extensionDisponible;
  List<_Elemento> _elementos = const [];
  List<double> _extensiones = const [];

  /// Hay una pestaña en el aire. Al cambiar [_generacion] la lista se rehace
  /// y la pestaña vuelve a su sitio.
  bool _arrastrando = false;
  int _generacion = 0;

  @override
  void initState() {
    super.initState();
    _mostrarSeleccionada();
  }

  @override
  void didUpdateWidget(PestanasNotas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.seleccionada != widget.seleccionada ||
        oldWidget.notas.length != widget.notas.length ||
        oldWidget.notas.indexWhere((n) => n.id == widget.seleccionada) !=
            widget.notas.indexWhere((n) => n.id == widget.seleccionada)) {
      _mostrarSeleccionada();
    }
  }

  void _mostrarSeleccionada() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final indice = _elementos.indexWhere(
        (e) => e is _Pestana && e.nota.id == widget.seleccionada,
      );
      if (indice < 0 || indice >= _extensiones.length) return;
      final inicio = _extensiones.take(indice).fold(0.0, (a, b) => a + b);
      final tramoVisible = _scroll.position.viewportDimension;
      final fin = inicio + _extensiones[indice];
      final destino = inicio < _scroll.offset
          ? inicio
          : fin > _scroll.offset + tramoVisible
          ? fin - tramoVisible
          : _scroll.offset;
      _scroll.jumpTo(destino.clamp(0, _scroll.position.maxScrollExtent));
    });
  }

  void _alLevantar(int _) {
    if (_arrastrando) return;
    _arrastrando = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_vigilarArrastre);
  }

  void _alSoltar([int? _]) {
    if (!_arrastrando) return;
    _arrastrando = false;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_vigilarArrastre);
  }

  /// Con el botón pulsado solo llegan movimientos. Si el ratón vuelve a
  /// moverse suelto, el arrastre se quedó sin final (en la web ocurre cuando
  /// el navegador pierde el puntero) y la pestaña seguiría flotando sobre la
  /// ventana: se devuelve a su sitio.
  void _vigilarArrastre(PointerEvent evento) {
    if (evento is! PointerHoverEvent) return;
    _alSoltar();
    if (!mounted) return;
    setState(() => _generacion++);
    _mostrarSeleccionada();
  }

  @override
  void dispose() {
    _alSoltar();
    _scroll.dispose();
    super.dispose();
  }

  /// La fila tal como se ve: delante de cada grupo, su etiqueta.
  List<_Elemento> _componer() {
    final cantidades = <String, int>{};
    for (final nota in widget.notas) {
      if (widget.grupoDe?.call(nota.id) case final grupo?) {
        cantidades.update(grupo.id, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    final elementos = <_Elemento>[];
    String? anterior;
    for (final nota in widget.notas) {
      final fijada = widget.fijada?.call(nota.id) ?? false;
      final grupo = fijada ? null : widget.grupoDe?.call(nota.id);
      if (grupo != null && grupo.id != anterior) {
        elementos.add(_Etiqueta(grupo, cantidades[grupo.id]!));
      }
      anterior = grupo?.id;
      if (grupo != null && grupo.plegado && nota.id != widget.seleccionada) {
        continue;
      }
      elementos.add(_Pestana(nota, grupo, fijada));
    }
    return elementos;
  }

  double _medir(_Elemento elemento, TextStyle estilo) {
    final vertical = widget.vertical;
    switch (elemento) {
      case _Pestana(:final fijada):
        if (vertical) return 44;
        return fijada && _extensionPestana >= 120 ? 44 : _extensionPestana;
      case _Etiqueta(:final grupo, :final cantidad):
        if (vertical) return 34;
        final texto = TextPainter(
          text: TextSpan(text: grupo.nombre, style: estilo),
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final cuenta = grupo.plegado ? 10.0 + '$cantidad'.length * 8 : 0.0;
        return (texto.width + cuenta + 26).clamp(36.0, 160.0);
    }
  }

  /// Simula soltar [desde] en [hasta] para saber qué queda delante y en qué
  /// grupo cae.
  void _colocar(int desde, int hasta) {
    final colocar = widget.alColocar;
    if (colocar == null || desde < 0 || desde >= _elementos.length) return;
    final movido = _elementos[desde];
    if (movido is! _Pestana) return;
    final fila = [..._elementos]..removeAt(desde);
    final lugar = hasta.clamp(0, fila.length);
    fila.insert(lugar, movido);
    final previo = lugar > 0 ? fila[lugar - 1] : null;
    final detrasDe = fila.take(lugar).whereType<_Pestana>().lastOrNull?.nota.id;
    final grupo = switch (previo) {
      _Etiqueta(:final grupo) => grupo.id,
      _Pestana(:final grupo) => grupo?.id,
      null => null,
    };
    colocar(movido.nota.id, detrasDe, grupo);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limites) {
      final disponible = widget.vertical ? limites.maxHeight : limites.maxWidth;
      if (_extensionDisponible != disponible) {
        _extensionDisponible = disponible;
        // En móvil, evitar que asome solo el cierre de la pestaña anterior.
        _extensionPestana = widget.vertical
            ? 44
            : limites.maxWidth < 380
            ? limites.maxWidth.clamp(80.0, 380.0)
            : 208;
        _mostrarSeleccionada();
      }
      final tema = Theme.of(context);
      final estiloEtiqueta = tema.textTheme.labelMedium!.copyWith(
        fontWeight: FontWeight.w600,
      );
      _elementos = _componer();
      _extensiones = [for (final e in _elementos) _medir(e, estiloEtiqueta)];
      // Con el dedo, arrastrar desplaza la fila: la pestaña se levanta tras
      // una pulsación larga. Con el ratón, en cuanto se mueve.
      final tactil = const {
        TargetPlatform.android,
        TargetPlatform.iOS,
        TargetPlatform.fuchsia,
      }.contains(defaultTargetPlatform);
      final movibles =
          widget.alColocar != null &&
          _elementos.whereType<_Pestana>().length > 1;
      final elementos = _elementos;
      final extensiones = _extensiones;
      final lista = ReorderableListView.builder(
        key: ValueKey(_generacion),
        scrollController: _scroll,
        scrollDirection: widget.vertical ? Axis.vertical : Axis.horizontal,
        itemExtentBuilder: (indice, _) =>
            indice < extensiones.length ? extensiones[indice] : null,
        itemCount: elementos.length,
        buildDefaultDragHandles: false,
        onReorderItem: _colocar,
        // Con el dedo no hay puntero suelto que vigilar.
        onReorderStart: tactil ? null : _alLevantar,
        onReorderEnd: tactil ? null : _alSoltar,
        // En el aire, la pestaña no enseña la etiqueta de su título: taparía
        // el sitio donde se va a soltar.
        proxyDecorator: (pestana, _, _) => TooltipVisibility(
          visible: false,
          child: Material(
            elevation: 3,
            color: tema.colorScheme.surface,
            child: pestana,
          ),
        ),
        itemBuilder: (context, indice) => switch (elementos[indice]) {
          final _Etiqueta etiqueta => KeyedSubtree(
            key: ValueKey('orden-grupo-${etiqueta.grupo.id}'),
            child: _EtiquetaGrupo(
              grupo: etiqueta.grupo,
              cantidad: etiqueta.cantidad,
              vertical: widget.vertical,
              estilo: estiloEtiqueta,
              alPulsar: widget.alPlegarGrupo == null
                  ? null
                  : () => widget.alPlegarGrupo!(etiqueta.grupo.id),
              acciones: widget.accionesGrupo == null
                  ? null
                  : () => widget.accionesGrupo!(etiqueta.grupo),
            ),
          ),
          final _Pestana pestana => _envolver(
            context,
            indice,
            pestana,
            tactil: tactil,
            movibles: movibles,
          ),
        },
      );
      if (widget.vertical) return lista;
      final anchoLista = extensiones
          .fold(0.0, (a, b) => a + b)
          .clamp(0.0, limites.maxWidth);
      return Row(
        children: [
          SizedBox(width: anchoLista, child: lista),
          if (anchoLista < limites.maxWidth)
            const Expanded(
              child: ZonaArrastreVentana(
                child: SizedBox.expand(key: Key('espacio-libre-pestanas')),
              ),
            ),
        ],
      );
    },
  );

  Widget _envolver(
    BuildContext context,
    int indice,
    _Pestana elemento, {
    required bool tactil,
    required bool movibles,
  }) {
    final nota = elemento.nota;
    final ultima = !_elementos.skip(indice + 1).any((e) => e is _Pestana);
    final conMenu = _MenuPestana(
      vertical: widget.vertical,
      fijada: elemento.fijada,
      alFijar: widget.alFijar == null
          ? null
          : () => widget.alFijar!(nota.id, !elemento.fijada),
      destinos: widget.destinos == null || elemento.fijada
          ? null
          : () => widget.destinos!(nota.id),
      alCerrar: () => widget.alCerrar(nota.id),
      alCerrarOtras: widget.alCerrarOtras == null || widget.notas.length < 2
          ? null
          : () => widget.alCerrarOtras!(nota.id),
      alCerrarDerecha: widget.alCerrarDerecha == null || ultima
          ? null
          : () => widget.alCerrarDerecha!(nota.id),
      child: _PestanaNota(
        nota: nota,
        grupo: elemento.grupo,
        fijada: elemento.fijada,
        compacta: elemento.fijada && !widget.vertical,
        vertical: widget.vertical,
        seleccionada: widget.seleccionada == nota.id,
        // Con el dedo, la pulsación larga es para mover la pestaña: la
        // etiqueta se la quitaría.
        etiquetaManual: tactil && movibles,
        alSeleccionar: () => widget.alSeleccionar(nota.id),
        alCerrar: () => widget.alCerrar(nota.id),
      ),
    );
    final clave = ValueKey('orden-${nota.id}');
    if (!movibles) return KeyedSubtree(key: clave, child: conMenu);
    return tactil
        ? ReorderableDelayedDragStartListener(
            key: clave,
            index: indice,
            child: conMenu,
          )
        : ReorderableDragStartListener(
            key: clave,
            index: indice,
            child: conMenu,
          );
  }
}

class _PestanaNota extends StatelessWidget {
  const _PestanaNota({
    required this.nota,
    required this.grupo,
    required this.fijada,
    required this.compacta,
    required this.vertical,
    required this.seleccionada,
    required this.etiquetaManual,
    required this.alSeleccionar,
    required this.alCerrar,
  });
  final Nota nota;
  final GrupoPestanas? grupo;
  final bool fijada;
  final bool compacta;
  final bool vertical;
  final bool seleccionada;
  final bool etiquetaManual;
  final VoidCallback alSeleccionar;
  final VoidCallback alCerrar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final tinta = grupo == null ? null : tintaGrupo(context, grupo!.color);
    final marca = seleccionada ? tema.colorScheme.primary : Colors.transparent;
    final icono = Icon(
      fijada ? Icons.push_pin_outlined : Icons.description_outlined,
      size: 14,
      color: tinta ?? (seleccionada ? tema.colorScheme.primary : null),
    );
    final titulo = Text(
      nota.titulo,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: seleccionada ? FontWeight.w500 : FontWeight.w400,
        color: seleccionada
            ? tema.colorScheme.onSurface
            : tema.colorScheme.onSurfaceVariant,
      ),
    );
    return Semantics(
      selected: seleccionada,
      label: compacta ? nota.titulo : null,
      child: Container(
        key: ValueKey('pestana-${nota.id}'),
        decoration: BoxDecoration(
          color: seleccionada
              ? tema.colorScheme.primary.withValues(alpha: .08)
              : null,
          border: vertical
              ? Border(
                  left: BorderSide(
                    color: tinta ?? marca,
                    width: tinta == null ? 2 : 3,
                  ),
                  bottom: BorderSide(color: tema.dividerColor, width: .5),
                )
              : Border(
                  // El color del grupo arriba; la marca de la vista, abajo.
                  top: BorderSide(color: tinta ?? Colors.transparent, width: 2),
                  right: BorderSide(color: tema.dividerColor),
                  bottom: BorderSide(color: marca, width: 2),
                ),
        ),
        child: InkWell(
          onTap: alSeleccionar,
          child: Tooltip(
            message: nota.titulo,
            triggerMode: etiquetaManual ? TooltipTriggerMode.manual : null,
            child: compacta
                ? Center(child: icono)
                : Padding(
                    padding: EdgeInsets.only(
                      left: vertical && seleccionada ? 10 : 12,
                      right: 4,
                    ),
                    child: Row(
                      children: [
                        icono,
                        const SizedBox(width: 8),
                        Expanded(child: titulo),
                        // Una fijada no se cierra sin querer: solo desde su
                        // menú, el atajo o el botón central.
                        if (!fijada)
                          IconButton(
                            tooltip: t('Cerrar {titulo}', {
                              'titulo': nota.titulo,
                            }),
                            onPressed: alCerrar,
                            icon: const Icon(Icons.close, size: 14),
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints.tightFor(
                              width: 28,
                              height: 28,
                            ),
                          )
                        else
                          const SizedBox(width: 8),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// La etiqueta de color que abre cada grupo. Pulsarla lo pliega o despliega;
/// el botón derecho o la pulsación larga abren sus acciones.
class _EtiquetaGrupo extends StatefulWidget {
  const _EtiquetaGrupo({
    required this.grupo,
    required this.cantidad,
    required this.vertical,
    required this.estilo,
    required this.alPulsar,
    required this.acciones,
  });
  final GrupoPestanas grupo;
  final int cantidad;
  final bool vertical;
  final TextStyle estilo;
  final VoidCallback? alPulsar;
  final List<Widget> Function()? acciones;

  @override
  State<_EtiquetaGrupo> createState() => _EstadoEtiquetaGrupo();
}

class _EstadoEtiquetaGrupo extends State<_EtiquetaGrupo> {
  final _menu = MenuController();

  void _abrir([Offset? posicion]) {
    if (widget.acciones == null) return;
    _menu.open(position: posicion);
  }

  @override
  Widget build(BuildContext context) {
    final grupo = widget.grupo;
    final tinta = tintaGrupo(context, grupo.color);
    final nombre = Text(
      grupo.nombre,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: widget.estilo.copyWith(
        color: widget.vertical ? tinta : Theme.of(context).colorScheme.surface,
      ),
    );
    final cuenta = Text(
      '${widget.cantidad}',
      style: widget.estilo.copyWith(
        fontWeight: FontWeight.w400,
        color: widget.vertical
            ? Theme.of(context).colorScheme.onSurfaceVariant
            : Theme.of(context).colorScheme.surface,
      ),
    );
    final contenido = widget.vertical
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Icon(Icons.circle, size: 10, color: tinta),
                const SizedBox(width: 8),
                Expanded(child: nombre),
                cuenta,
                Icon(
                  grupo.plegado ? Icons.expand_more : Icons.expand_less,
                  size: 18,
                ),
              ],
            ),
          )
        : Center(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: tinta,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(child: nombre),
                  if (grupo.plegado) ...[const SizedBox(width: 6), cuenta],
                ],
              ),
            ),
          );
    return MenuAnchor(
      controller: _menu,
      consumeOutsideTap: true,
      useRootOverlay: true,
      menuChildren: widget.acciones?.call() ?? const [],
      child: Semantics(
        button: true,
        expanded: !grupo.plegado,
        label: t('{grupo}: {cantidad} pestañas', {
          'grupo': grupo.nombre,
          'cantidad': '${widget.cantidad}',
        }),
        excludeSemantics: true,
        child: Tooltip(
          message: t(grupo.plegado ? 'Desplegar grupo' : 'Plegar grupo'),
          child: InkWell(
            key: ValueKey('grupo-${grupo.id}'),
            onTap: widget.alPulsar,
            onLongPress: widget.acciones == null ? null : _abrir,
            onSecondaryTapUp: widget.acciones == null
                ? null
                : (detalles) => _abrir(detalles.localPosition),
            child: contenido,
          ),
        ),
      ),
    );
  }
}

/// Lo que se hace con una pestaña sin acertar en su aspa: el botón central la
/// cierra, como en un navegador, y el derecho abre el menú.
class _MenuPestana extends StatefulWidget {
  const _MenuPestana({
    required this.alCerrar,
    required this.alCerrarOtras,
    required this.alCerrarDerecha,
    required this.vertical,
    required this.fijada,
    required this.alFijar,
    required this.destinos,
    required this.child,
  });
  final VoidCallback alCerrar;
  final VoidCallback? alCerrarOtras;
  final VoidCallback? alCerrarDerecha;
  final bool vertical;
  final bool fijada;
  final VoidCallback? alFijar;
  final List<Widget> Function()? destinos;
  final Widget child;

  @override
  State<_MenuPestana> createState() => _EstadoMenuPestana();
}

class _EstadoMenuPestana extends State<_MenuPestana> {
  final _menu = MenuController();

  @override
  Widget build(BuildContext context) => MenuAnchor(
    controller: _menu,
    consumeOutsideTap: true,
    useRootOverlay: true,
    menuChildren: [
      if (widget.alFijar case final fijar?)
        MenuItemButton(
          leadingIcon: Icon(
            widget.fijada ? Icons.push_pin : Icons.push_pin_outlined,
            size: 18,
          ),
          onPressed: fijar,
          child: Text(t(widget.fijada ? 'Desfijar pestaña' : 'Fijar pestaña')),
        ),
      if (widget.destinos case final destinos?)
        SubmenuButton(
          leadingIcon: const Icon(Icons.drive_file_move_outline, size: 18),
          menuChildren: destinos(),
          child: Text(t('Mover a grupo')),
        ),
      MenuItemButton(
        leadingIcon: const Icon(Icons.close, size: 18),
        onPressed: widget.alCerrar,
        child: Text(t('Cerrar')),
      ),
      MenuItemButton(
        leadingIcon: const Icon(Icons.tab_unselected_outlined, size: 18),
        onPressed: widget.alCerrarOtras,
        child: Text(t('Cerrar las demás')),
      ),
      MenuItemButton(
        leadingIcon: const Icon(Icons.keyboard_tab, size: 18),
        onPressed: widget.alCerrarDerecha,
        child: Text(
          t(
            widget.vertical
                ? 'Cerrar las de abajo'
                : 'Cerrar las de la derecha',
          ),
        ),
      ),
    ],
    child: Listener(
      onPointerDown: (evento) {
        if (evento.kind == PointerDeviceKind.mouse &&
            evento.buttons == kMiddleMouseButton) {
          widget.alCerrar();
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onSecondaryTapUp: (detalles) =>
            _menu.open(position: detalles.localPosition),
        child: widget.child,
      ),
    ),
  );
}
