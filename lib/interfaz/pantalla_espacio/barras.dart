part of '../pantalla_espacio.dart';

/// Barras, columnas y estados de la pantalla: lateral, superior, de concentración, pestañas, navegación móvil, primeros pasos y estado vacío.
extension _BarrasPantalla on _EstadoPantallaEspacio {
  Widget _barraLateral(BuildContext context) => Container(
    width: 50,
    color: TemaAplicacion.rail(context),
    padding: EdgeInsets.symmetric(vertical: 10),
    child: Column(
      children: [
        // Los módulos importados pueden ser muchos: si no caben, se desplazan
        // sin llevarse la ayuda ni las opciones.
        Expanded(
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context)
                .copyWith(scrollbars: false),
            child: SingleChildScrollView(
              child: Column(
                children: [
                  _botonLateral(
                    Icons.description_outlined,
                    t('Notas'),
                    _modulo == 'notas' && !c.mapaVisible,
                    () {
                      _cambiarModulo('notas');
                      c.mostrarMapa(false);
                    },
                  ),
                  SizedBox(height: 12),
                  _botonLateral(
                    Icons.search_rounded,
                    t('Abrir nota (Ctrl/Cmd+P)'),
                    false,
                    _aperturaRapida,
                  ),
                  if (c.pestanasAvanzadas) ...[
                    SizedBox(height: 12),
                    _botonLateral(
                      Icons.tab_outlined,
                      t('Pestañas'),
                      _modulo == 'pestanas',
                      () => _cambiarModulo('pestanas'),
                    ),
                  ],
                  SizedBox(height: 12),
                  _botonLateral(
                    Icons.hub_outlined,
                    t('Mapa de ideas'),
                    _modulo == 'notas' && c.mapaVisible,
                    () {
                      _cambiarModulo('notas');
                      c.mostrarMapa(true);
                    },
                  ),
                  SizedBox(height: 12),
                  _botonLateral(
                    Icons.checklist_rounded,
                    t('Tareas'),
                    _modulo == 'tareas',
                    () => _cambiarModulo('tareas'),
                  ),
                  if (c.casillasHabilitadas) ...[
                    SizedBox(height: 12),
                    _botonLateral(
                      Icons.fact_check_outlined,
                      t('Casillas'),
                      _modulo == 'casillas',
                      () => _cambiarModulo('casillas'),
                    ),
                  ],
                  if (c.calendarioHabilitado) ...[
                    SizedBox(height: 12),
                    _botonLateral(
                      Icons.calendar_month_outlined,
                      t('Calendario'),
                      _modulo == 'calendario',
                      () => _cambiarModulo('calendario'),
                    ),
                  ],
                  for (final instalado in c.modulosImportados) ...[
                    SizedBox(height: 12),
                    _botonLateral(
                      iconoModulo(instalado.modulo),
                      _tituloModulo(instalado),
                      _modulo == instalado.clave,
                      () => _cambiarModulo(instalado.clave),
                      clave: ValueKey('modulo-${instalado.clave}'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        SizedBox(height: 12),
        _botonLateral(
          _oscuroAhora ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          _oscuroAhora
              ? 'Cambiar a apariencia clara'
              : 'Cambiar a apariencia oscura',
          false,
          _alternarTema,
          clave: const Key('alternar-tema'),
        ),
        SizedBox(height: 12),
        _botonLateral(
          Icons.help_outline_rounded,
          t('Ayuda y atajos'),
          false,
          _ayuda,
        ),
        SizedBox(height: 12),
        _botonLateral(
          Icons.settings_outlined,
          t('Opciones'),
          _modulo == 'opciones',
          () => _cambiarModulo('opciones'),
        ),
      ],
    ),
  );

  /// Lo que se ve ahora, sea por elección o porque lo dicta el sistema.
  bool get _oscuroAhora => Theme.of(context).brightness == Brightness.dark;

  /// Valor del menú de módulos que, en vez de abrir uno, cambia la apariencia.
  static const _valorTema = '__apariencia';

  void _alternarTema() => c.alternarTema(oscuroAhora: _oscuroAhora);

  Widget _botonLateral(
    IconData icon,
    String tooltip,
    bool selected,
    VoidCallback onPressed, {
    Key? clave,
  }) => Container(
    key: clave,
    width: 38,
    height: 38,
    decoration: BoxDecoration(
      color: selected
          ? Theme.of(context).colorScheme.primary.withValues(alpha: .15)
          : null,
      borderRadius: BorderRadius.circular(10),
    ),
    child: IconButton(
      tooltip: t(tooltip),
      onPressed: onPressed,
      style: IconButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      icon: Icon(
        icon,
        size: 20,
        color: selected ? Theme.of(context).colorScheme.primary : null,
      ),
      padding: EdgeInsets.zero,
    ),
  );

  /// El guardado correcto es discreto; un fallo se nombra junto al icono.
  /// Escucha solo el estado del guardado, que cambia en cada pulsación.
  Widget _indicadorGuardado() => ValueListenableBuilder(
    valueListenable: c.avisosGuardado,
    builder: (context, _, _) => _iconoGuardado(context),
  );

  Widget _iconoGuardado(BuildContext context) {
    final estado = t(switch (c.estadoGuardado) {
      EstadoGuardado.guardado => 'Guardado en este dispositivo',
      EstadoGuardado.guardando => 'Guardando…',
      EstadoGuardado.error => 'Sin guardar',
    });
    final error = c.estadoGuardado == EstadoGuardado.error;
    final color = error
        ? Theme.of(context).colorScheme.error
        : c.estadoGuardado == EstadoGuardado.guardando
        ? TemaAplicacion.tenue(context)
        : TemaAplicacion.exito(context);
    return Tooltip(
      message: estado,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              error
                  ? Icons.error_outline
                  : c.estadoGuardado == EstadoGuardado.guardando
                  ? Icons.more_horiz
                  : Icons.check_circle_outline,
              semanticLabel: estado,
              size: 15,
              color: color,
            ),
            if (error) ...[
              const SizedBox(width: 6),
              Text(
                estado,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _alternarConcentracion() {
    if (_modulo != 'notas' || c.mapaVisible || c.notaSeleccionada == null) {
      return;
    }
    _estructura.currentState?.closeDrawer();
    _actualizar(() => _sinDistracciones = !_sinDistracciones);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _editor.currentState?.enfocarContenido();
    });
  }

  Widget _barraConcentracion(BuildContext context) => SizedBox(
    key: const Key('cabecera-concentracion'),
    height: TemaAplicacion.altoCabecera,
    child: Row(
      children: [
        Expanded(
          child: ZonaArrastreVentana(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  c.notaSeleccionada!.titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: TemaAplicacion.tenue(context),
                  ),
                ),
              ),
            ),
          ),
        ),
        _indicadorGuardado(),
        if (!c.notaSeleccionada!.eliminada)
          IconButton(
            tooltip: t(c.modoEditor == ModoEditor.leer ? 'Editar' : 'Leer'),
            onPressed: () {
              c.cambiarModoEditor(
                c.modoEditor == ModoEditor.leer
                    ? ModoEditor.editar
                    : ModoEditor.leer,
              );
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _editor.currentState?.enfocarContenido();
              });
            },
            icon: Icon(
              c.modoEditor == ModoEditor.leer
                  ? Icons.edit_outlined
                  : Icons.chrome_reader_mode_outlined,
              size: 18,
            ),
          ),
        Tooltip(
          message: t('Salir del modo sin distracciones (Esc)'),
          child: TextButton.icon(
            key: const Key('salir-concentracion'),
            onPressed: _alternarConcentracion,
            icon: const Icon(Icons.center_focus_weak, size: 18),
            label: Text(t('Salir')),
          ),
        ),
        if (VentanaEscritorio.instancia.activa) const ControlesVentana(),
      ],
    ),
  );

  void _alternarBoveda() {
    _actualizar(() => _bovedaVisible = !_bovedaVisible);
    c.configurar('mostrar_boveda', _bovedaVisible);
  }

  void _alternarInspector() {
    _actualizar(() => _inspector = !_inspector);
    c.configurar('mostrar_detalles', _inspector);
  }

  Widget _listaPestanas({
    bool vertical = false,
    ValueChanged<String>? alSeleccionar,
  }) {
    // Fijar, agrupar y plegar son del plugin de pestañas avanzadas.
    final avanzadas = c.pestanasAvanzadas;
    return PestanasNotas(
      notas: c.notasAbiertas,
      seleccionada: c.notaSeleccionada?.id,
      alSeleccionar: alSeleccionar ?? c.seleccionarNota,
      alCerrar: c.cerrarPestana,
      alColocar: (nota, detrasDe, grupo) =>
          c.colocarPestana(nota, detrasDe: detrasDe, grupo: grupo),
      alCerrarOtras: c.cerrarOtrasPestanas,
      alCerrarDerecha: c.cerrarPestanasALaDerecha,
      vertical: vertical,
      grupoDe: avanzadas ? c.grupoDePestana : null,
      fijada: avanzadas ? c.pestanaFijada : null,
      alFijar: avanzadas
          ? (nota, fijada) => c.fijarPestana(nota, fijada: fijada)
          : null,
      destinos: avanzadas ? (nota) => destinosGrupo(context, c, nota) : null,
      alPlegarGrupo: avanzadas ? (grupo) => c.plegarGrupoPestanas(grupo) : null,
      accionesGrupo: avanzadas
          ? (grupo) => accionesGrupo(context, c, grupo, vertical: vertical)
          : null,
    );
  }

  Widget _columnaPestanas() => DecoratedBox(
    decoration: BoxDecoration(
      color: TemaAplicacion.sidebar(context),
      border: Border(right: BorderSide(color: Theme.of(context).dividerColor)),
    ),
    child: Column(
      children: [
        ListTile(
          dense: true,
          title: Text(t('Pestañas')),
          trailing: IconButton(
            tooltip: t('Organizar pestañas'),
            icon: const Icon(Icons.tune, size: 18),
            onPressed: () => _cambiarModulo('pestanas'),
          ),
        ),
        Expanded(child: _listaPestanas(vertical: true)),
      ],
    ),
  );

  Future<void> _mostrarPestanasVerticales() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (hoja) => FractionallySizedBox(
      heightFactor: .68,
      child: SafeArea(
        child: ListenableBuilder(
          listenable: c,
          builder: (_, _) => Column(
            children: [
              ListTile(
                title: Text(t('Pestañas')),
                trailing: IconButton(
                  tooltip: t('Organizar pestañas'),
                  icon: const Icon(Icons.tune),
                  onPressed: () {
                    Navigator.pop(hoja);
                    _cambiarModulo('pestanas');
                  },
                ),
              ),
              Expanded(
                child: _listaPestanas(
                  vertical: true,
                  alSeleccionar: (id) {
                    c.seleccionarNota(id);
                    Navigator.pop(hoja);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _barraSuperior(
    BuildContext context,
    bool amplio, {
    double anchoBoveda = 256,
    bool mostrarBoveda = false,
    bool mostrarInspector = false,
    bool inspectorAcoplable = false,
  }) {
    final conPestanas =
        _modulo == 'notas' && !c.mapaVisible && c.notasAbiertas.isNotEmpty;
    final escritorio = VentanaEscritorio.instancia.activa;
    if (_concentracionActiva) return _barraConcentracion(context);
    return SizedBox(
      key: const Key('cabecera-espacio'),
      height: amplio ? TemaAplicacion.altoCabecera : 44,
      child: Row(
        children: [
          if (amplio && _modulo == 'notas')
            SizedBox(
              width: 50,
              child: IconButton(
                tooltip: t(
                  _bovedaVisible ? 'Ocultar bóveda' : 'Mostrar bóveda',
                ),
                isSelected: mostrarBoveda,
                icon: const Icon(Icons.vertical_split_outlined, size: 18),
                selectedIcon: Icon(
                  Icons.vertical_split,
                  size: 18,
                  color: Theme.of(context).colorScheme.primary,
                ),
                onPressed: _alternarBoveda,
              ),
            ),
          if (!amplio)
            IconButton(
              tooltip: t('Abrir bóveda'),
              icon: const Icon(Icons.menu_rounded),
              onPressed: () => _estructura.currentState?.openDrawer(),
            ),
          if (mostrarBoveda)
            SizedBox(
              width: anchoBoveda + 6,
              child: CabeceraBoveda(
                compacta: true,
                alCrear: _crearNota,
                alAbrirDiaria: _abrirNotaDiaria,
              ),
            ),
          Expanded(
            child: conPestanas && !c.pestanasVerticales
                ? _listaPestanas()
                : conPestanas && !amplio
                ? Tooltip(
                    message: t('Ver pestañas'),
                    child: InkWell(
                      onTap: _mostrarPestanasVerticales,
                      child: Row(
                        children: [
                          const Icon(Icons.expand_more, size: 18),
                          Expanded(
                            child: Text(
                              c.notaSeleccionada?.titulo ?? t('Pestañas'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ZonaArrastreVentana(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          conPestanas && c.pestanasVerticales
                              ? c.notaSeleccionada?.titulo ?? t('Pestañas')
                              : t(
                                  _modulo == 'notas'
                                      ? c.mapaVisible
                                            ? 'Mapa de ideas'
                                            : 'Notas'
                                      : _modulosDisponibles[_modulo] ?? 'Notas',
                                ),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
          if (conPestanas && !mostrarBoveda)
            IconButton(
              tooltip: t('Nueva nota'),
              onPressed: _crearNota,
              icon: const Icon(Icons.add, size: 18),
            ),
          if (conPestanas && escritorio)
            const ZonaArrastreVentana(
              child: SizedBox(
                key: Key('arrastre-cabecera'),
                width: 64,
                height: double.infinity,
              ),
            ),
          AccesoCambiosPorRevisar(
            controlador: c,
            alVerPapelera: _verPapelera,
            conTexto: amplio,
          ),
          _indicadorGuardado(),
          if (_modulo == 'notas' &&
              !c.mapaVisible &&
              c.notaSeleccionada != null)
            IconButton(
              tooltip: t(
                mostrarInspector ? 'Ocultar detalles' : 'Mostrar detalles',
              ),
              isSelected: mostrarInspector,
              onPressed: inspectorAcoplable
                  ? _alternarInspector
                  : _mostrarDetalles,
              icon: const Icon(Icons.view_sidebar_outlined, size: 18),
              selectedIcon: Icon(
                Icons.view_sidebar,
                size: 18,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          if (_modulo == 'notas' &&
              !c.mapaVisible &&
              c.notaSeleccionada != null)
            IconButton(
              key: const Key('activar-concentracion'),
              tooltip: t('Modo sin distracciones (Ctrl/Cmd+Mayús+F)'),
              onPressed: _alternarConcentracion,
              icon: const Icon(Icons.center_focus_strong, size: 18),
            ),
          if (escritorio) const ControlesVentana(),
        ],
      ),
    );
  }

  Widget _botonRotulado({
    required Key clave,
    required IconData icono,
    required String texto,
    required String descripcion,
    required VoidCallback alPulsar,
  }) => Tooltip(
    message: descripcion,
    // Para el lector de pantalla es un botón, como los otros dos de la barra.
    child: Semantics(
      button: true,
      child: InkWell(
        key: clave,
        onTap: alPulsar,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icono, size: 22),
                const SizedBox(height: 2),
                Text(
                  texto,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  /// En el teléfono, con el teclado en pantalla sobre una nota que se está
  /// editando: el editor baja su barra de formato hasta el teclado.
  bool _escribiendoConTeclado(BuildContext context) {
    final nota = c.notaSeleccionada;
    return MediaQuery.viewInsetsOf(context).bottom > 0 &&
        MediaQuery.sizeOf(context).width < EditorNota.anchoCompacto &&
        _modulo == 'notas' &&
        !c.mapaVisible &&
        nota != null &&
        !nota.eliminada &&
        c.modoEditor != ModoEditor.leer;
  }

  Widget _navegacionMovil(BuildContext context) {
    // Mientras se escribe, su sitio es para el texto: vuelve al guardar el
    // teclado o al pasar a leer.
    if (_escribiendoConTeclado(context)) return const SizedBox.shrink();
    final primario = Theme.of(context).colorScheme.primary;
    final enMapa = _modulo == 'notas' && c.mapaVisible;
    return ColoredBox(
      color: TemaAplicacion.sidebar(context),
      // El tabulador recorre la barra de un tirón: sin el grupo, el texto de
      // la nota, que llega hasta su altura, se colaba entre dos botones.
      child: FocusTraversalGroup(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Divider(),
            // La altura la marca el rótulo: con el texto del sistema ampliado
            // la barra crece lo necesario en vez de recortarlo.
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Row(
                // Cuatro huecos iguales: en 320 px y en alemán los nombres se
                // recortan en vez de desbordar la barra.
                children: [
                  // Las dos acciones de siempre, con su nombre: buscar aquí es
                  // buscar entre las notas, no dentro de la abierta.
                  Expanded(
                    child: Center(
                      child: _botonRotulado(
                        clave: const Key('movil-nueva'),
                        icono: Icons.note_add_outlined,
                        texto: t('Nueva'),
                        descripcion: t('Nueva nota'),
                        alPulsar: _crearNota,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: _botonRotulado(
                        clave: const Key('movil-buscar'),
                        icono: Icons.search_rounded,
                        texto: t('Buscar notas'),
                        descripcion: t('Buscar notas'),
                        alPulsar: _aperturaRapida,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: IconButton(
                        key: const Key('movil-mapa'),
                        tooltip: t('Mapa de ideas'),
                        isSelected: enMapa,
                        onPressed: () {
                          _cambiarModulo('notas');
                          c.mostrarMapa(!c.mapaVisible);
                        },
                        icon: Icon(Icons.hub_outlined, size: 22),
                        selectedIcon: Icon(
                          Icons.hub,
                          size: 22,
                          color: primario,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: PopupMenuButton<String>(
                        key: const Key('movil-modulos'),
                        tooltip: t('Módulos'),
                        icon: Icon(Icons.apps_rounded, size: 22),
                        initialValue: _modulosDisponibles.containsKey(_modulo)
                            ? _modulo
                            : 'notas',
                        onSelected: (valor) => valor == _valorTema
                            ? _alternarTema()
                            : _cambiarModulo(valor),
                        itemBuilder: (_) => [
                          for (final entrada in _modulosDisponibles.entries)
                            PopupMenuItem(
                              value: entrada.key,
                              child: Text(t(entrada.value)),
                            ),
                          // Sin barra lateral, el cambio de apariencia
                          // espera aquí, a un toque.
                          const PopupMenuDivider(),
                          PopupMenuItem(
                            key: const Key('movil-tema'),
                            value: _valorTema,
                            child: Row(
                              children: [
                                Icon(
                                  _oscuroAhora
                                      ? Icons.light_mode_outlined
                                      : Icons.dark_mode_outlined,
                                  size: 20,
                                ),
                                const SizedBox(width: 12),
                                Flexible(
                                  child: Text(
                                    t(
                                      _oscuroAhora
                                          ? 'Cambiar a apariencia clara'
                                          : 'Cambiar a apariencia oscura',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static final _idsEjemplo = {
    for (final nota in bovedaBienvenida().notas) nota.id,
  };

  /// La bóveda recién estrenada: solo están las notas de ejemplo.
  bool get _soloEjemplos =>
      c.notaSeleccionada?.id == 'welcome' &&
      c.todasLasNotas.every((nota) => _idsEjemplo.contains(nota.id));

  /// Lo primero que se ve en una bóveda nueva, antes del texto de
  /// bienvenida: empezar a escribir o curiosear los ejemplos.
  Widget _primerosPasos(BuildContext context) {
    final tema = Theme.of(context);
    return Container(
      key: const Key('primeros-pasos'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      decoration: BoxDecoration(
        color: tema.colorScheme.primary.withValues(alpha: .06),
        border: Border(bottom: BorderSide(color: tema.dividerColor)),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilledButton.icon(
            onPressed: _crearNota,
            icon: const Icon(Icons.edit_note, size: 20),
            label: Text(t('Crear mi primera nota')),
          ),
          OutlinedButton.icon(
            onPressed: () {
              c.cambiarFiltro(
                FiltroNotas.todas,
                enCarpeta: c.notaSeleccionada?.carpeta,
              );
              if (MediaQuery.sizeOf(context).width < 900) {
                _estructura.currentState?.openDrawer();
              }
            },
            icon: const Icon(Icons.auto_stories_outlined, size: 20),
            label: Text(t('Ver ejemplos')),
          ),
        ],
      ),
    );
  }

  Widget _estadoVacio(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const LogotipoNotekat(tamano: 56),
          SizedBox(height: 24),
          Text(
            t('Espacio para tu próxima idea.'),
            textAlign: TextAlign.center,
            style: TemaAplicacion.tituloPagina.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          SizedBox(height: 10),
          Text(
            t('Abre una nota o empieza una nueva historia.'),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: TemaAplicacion.tenue(context),
              fontSize: 14,
            ),
          ),
          SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _crearNota,
            icon: Icon(Icons.add, size: 18),
            label: Text(t('Crear una nota')),
          ),
          SizedBox(height: 16),
          Text(
            t('Ctrl / Cmd + P para abrir una nota'),
            style: TextStyle(
              fontSize: 12,
              color: TemaAplicacion.tenue(context),
            ),
          ),
        ],
      ),
    ),
  );
}
