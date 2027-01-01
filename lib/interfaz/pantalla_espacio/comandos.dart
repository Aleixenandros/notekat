part of '../pantalla_espacio.dart';

/// Apertura rápida, paleta de comandos, sincronizar, pestañas por teclado, detalles y ayuda.
extension _ComandosPantalla on _EstadoPantallaEspacio {
  /// Con [consultaInicial] se vuelve a los resultados de una búsqueda
  /// anterior, con [notaInicial] señalada entre ellos.
  Future<void> _aperturaRapida({
    bool comandos = false,
    String consultaInicial = '',
    String? notaInicial,
  }) async {
    final elegido = await showDialog<ResultadoPaleta>(
      context: context,
      builder: (_) => AperturaRapida(
        notas: c.notasActivas,
        comandos: _comandos(),
        busquedas: _busquedasPaleta(),
        soloComandos: comandos,
        consultaInicial: consultaInicial,
        notaInicial: notaInicial,
      ),
    );
    if (elegido == null || !mounted) return;
    if (elegido.comando case final comando?) {
      comando.accion();
      return;
    }
    final nota = c.notaPorId(elegido.nota);
    if (nota == null) return;
    _cambiarModulo('notas');
    c.seleccionarNota(nota.id);
    // Hallada por su contenido, se abre en el pasaje que coincide. Como en
    // la paleta, sin distinguir mayúsculas ni tildes.
    final consulta = elegido.consulta;
    final buscada = claveBusqueda(consulta);
    if (consulta.isEmpty ||
        claveBusqueda(nota.titulo).contains(patronClave(buscada)) ||
        !claveBusqueda(nota.contenido).contains(patronClave(buscada))) {
      return;
    }
    // Quien está leyendo sigue leyendo, con lo buscado señalado.
    final leyendo = _busquedaLectura.abrir(
      nota: nota.id,
      consulta: consulta,
      terminos: [buscada],
      alVolver: () => unawaited(
        _aperturaRapida(consultaInicial: consulta, notaInicial: nota.id),
      ),
    );
    if (leyendo) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && c.notaSeleccionada?.id == nota.id) {
        _editor.currentState?.buscarTexto(consulta);
      }
    });
  }

  Future<void> _sincronizarAhora() async {
    if (!_sincronizacion.configurada || _sincronizacion.faltaContrasena) {
      _abrirOpciones('sincronizacion');
      return;
    }
    await _sincronizacion.sincronizar();
    if (mounted) avisarSincronizacion(context, _sincronizacion);
  }

  void _cerrarPestana() {
    final nota = c.notaSeleccionada;
    if (nota != null) c.cerrarPestana(nota.id);
  }

  void _reabrirPestana() => c.reabrirPestana();

  /// Lo que se puede pedir desde la paleta, según lo que hay a la vista.
  List<ComandoPaleta> _comandos() {
    ComandoPaleta comando(
      IconData icono,
      String titulo,
      VoidCallback accion, {
      String? atajo,
    }) => ComandoPaleta(icono, t(titulo), accion, atajo: atajo);
    final amplio = MediaQuery.sizeOf(context).width >= 900;
    final enNotas = _modulo == 'notas' && !c.mapaVisible;
    final nota = enNotas ? c.notaSeleccionada : null;
    final editable = nota != null && !nota.eliminada;
    final mayus = t('Mayús');
    return [
      comando(
        Icons.note_add_outlined,
        'Nueva nota',
        _crearNota,
        atajo: 'Ctrl/Cmd+N',
      ),
      for (final plantilla in c.plantillas)
        ComandoPaleta(
          iconoPlantilla,
          t('Nueva nota con «{plantilla}»', {'plantilla': plantilla.titulo}),
          () => _crearNota(plantilla: plantilla.id),
        ),
      comando(
        Icons.today_outlined,
        'Nota de hoy',
        _abrirNotaDiaria,
        atajo: 'Ctrl/Cmd+D',
      ),
      comando(Icons.create_new_folder_outlined, 'Nueva carpeta', _crearCarpeta),
      comando(Icons.add_task, 'Nueva tarea', _crearTarea),
      comando(
        Icons.workspaces_outlined,
        'Nuevo espacio',
        () => crearEspacio(context, c),
      ),
      comando(
        Icons.file_upload_outlined,
        'Importar Markdown',
        _importarMarkdown,
      ),
      comando(
        Icons.drive_folder_upload_outlined,
        puedeImportarCarpeta ? 'Importar carpeta' : 'Importar carpeta (ZIP)',
        _importarCarpeta,
      ),
      if (editable) ...[
        for (final (icono, titulo, modo) in const [
          (Icons.edit_outlined, 'Editar', ModoEditor.editar),
          (Icons.vertical_split_outlined, 'Dividir', ModoEditor.dividir),
          (Icons.chrome_reader_mode_outlined, 'Leer', ModoEditor.leer),
        ])
          if (c.modoEditor != modo && (amplio || modo != ModoEditor.dividir))
            comando(icono, titulo, () => c.cambiarModoEditor(modo)),
        comando(
          Icons.edit_note_outlined,
          'Renombrar nota',
          () => _renombrarNota(nota),
        ),
        comando(
          nota.favorita ? Icons.star : Icons.star_border,
          nota.favorita ? 'Quitar de favoritas' : 'Añadir a favoritas',
          () => c.alternarFavorita(nota.id),
        ),
        comando(
          iconoPlantilla,
          nota.plantilla
              ? 'Dejar de usar como plantilla'
              : 'Usar como plantilla',
          () => _alternarPlantilla(nota),
        ),
        comando(
          Icons.drive_file_move_outline,
          'Mover a carpeta',
          () => _moverNotas([nota]),
        ),
        for (final espacio in _otrosEspacios)
          ComandoPaleta(
            Icons.workspaces_outlined,
            t('Mover la nota al espacio «{espacio}»', {
              'espacio': nombreEspacio(espacio),
            }),
            () => _moverAEspacio([nota.id], espacio),
          ),
        comando(Icons.link, 'Copiar enlace interno', () => _copiarEnlace(nota)),
        comando(
          Icons.hub_outlined,
          'Ver alrededor en el mapa',
          () => _verAlrededor(nota),
        ),
        if (puedeMostrarArchivo)
          comando(
            Icons.folder_open_outlined,
            'Abrir ubicación del archivo',
            () => _abrirUbicacion(nota),
          ),
        comando(
          Icons.attach_file,
          'Adjuntos',
          () => _editor.currentState?.abrirAdjuntos(),
        ),
        comando(
          Icons.delete_outline,
          'Mover a la papelera',
          () => _enviarPapelera([nota]),
        ),
      ],
      if (nota != null) ...[
        comando(
          Icons.search,
          'Buscar en esta nota',
          () => _editor.currentState?.abrirBusqueda(),
          atajo: 'Ctrl/Cmd+F',
        ),
        comando(Icons.history, 'Historial', () => _abrirHistorial(nota.id)),
        comando(
          Icons.center_focus_strong,
          'Modo sin distracciones',
          _alternarConcentracion,
          atajo: 'Ctrl/Cmd+$mayus+F',
        ),
        for (final forma in _formasCompartir(nota))
          ComandoPaleta(forma.icono, forma.comando, forma.accion),
        if (c.exportacionHabilitada)
          for (final formato in FormatoExportacion.values)
            ComandoPaleta(
              Icons.file_download_outlined,
              t('Exportar a {formato}', {
                'formato': RegistroPlugins.exportacion.etiquetaFormato(
                  formato,
                  [nota],
                  adjuntos: c.adjuntos,
                ),
              }),
              () => _exportarNotas([nota.id], formato),
            ),
      ],
      // En la web, estos atajos son del navegador.
      if (c.pestanasAvanzadas)
        comando(
          Icons.tab_outlined,
          'Organizar pestañas',
          () => _cambiarModulo('pestanas'),
        ),
      if (nota != null)
        comando(
          Icons.tab_unselected_outlined,
          'Cerrar pestaña',
          _cerrarPestana,
          atajo: kIsWeb ? null : 'Ctrl/Cmd+W',
        ),
      if (c.hayPestanaCerrada)
        comando(Icons.restore_page_outlined, 'Reabrir pestaña cerrada', () {
          _cambiarModulo('notas');
          _reabrirPestana();
        }, atajo: kIsWeb ? null : 'Ctrl/Cmd+$mayus+T'),
      comando(Icons.description_outlined, 'Notas', () {
        _cambiarModulo('notas');
        c.mostrarMapa(false);
      }),
      comando(Icons.hub_outlined, 'Mapa de ideas', () {
        _cambiarModulo('notas');
        c.mostrarMapa(true);
      }),
      ..._comandosBusquedas(),
      comando(
        Icons.checklist_rounded,
        'Tareas',
        () => _cambiarModulo('tareas'),
      ),
      if (c.casillasHabilitadas)
        comando(
          Icons.fact_check_outlined,
          'Casillas',
          () => _cambiarModulo('casillas'),
        ),
      if (c.calendarioHabilitado)
        comando(
          Icons.calendar_month_outlined,
          'Calendario',
          () => _cambiarModulo('calendario'),
        ),
      for (final instalado in c.modulosImportados)
        ComandoPaleta(
          iconoModulo(instalado.modulo),
          _tituloModulo(instalado),
          () => _cambiarModulo(instalado.clave),
        ),
      comando(
        Icons.settings_outlined,
        'Opciones',
        () => _cambiarModulo('opciones'),
      ),
      comando(
        Icons.extension_outlined,
        'Plugins',
        () => _abrirOpciones('plugins'),
      ),
      comando(Icons.help_outline_rounded, 'Ayuda y atajos', _ayuda),
      comando(
        _oscuroAhora ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
        _oscuroAhora
            ? 'Cambiar a apariencia clara'
            : 'Cambiar a apariencia oscura',
        _alternarTema,
      ),
      if (c.tamanoTexto < ControladorBoveda.tamanosTexto.last)
        comando(
          Icons.text_increase,
          'Texto más grande',
          () => c.cambiarTamanoTexto(1),
        ),
      if (c.tamanoTexto > ControladorBoveda.tamanosTexto.first)
        comando(
          Icons.text_decrease,
          'Texto más pequeño',
          () => c.cambiarTamanoTexto(-1),
        ),
      if (c.tamanoTexto != 100)
        comando(
          Icons.format_size,
          'Tamaño de texto normal',
          () => c.configurar('texto_tamano', 100),
        ),
      if (amplio && _modulo == 'notas')
        comando(
          Icons.vertical_split_outlined,
          _bovedaVisible ? 'Ocultar bóveda' : 'Mostrar bóveda',
          _alternarBoveda,
        ),
      if (amplio && nota != null)
        comando(
          Icons.view_sidebar_outlined,
          _inspector ? 'Ocultar detalles' : 'Mostrar detalles',
          _alternarInspector,
        ),
      if (c.sincronizacionHabilitada)
        comando(Icons.sync_rounded, 'Sincronizar ahora', _sincronizarAhora),
      if (c.notas.any((n) => n.eliminada))
        comando(
          Icons.delete_forever_outlined,
          'Vaciar papelera',
          _vaciarPapelera,
        ),
      for (final espacio in c.espacios)
        if (espacio.id != c.espacioActivo && c.espacioDisponible(espacio.id))
          ComandoPaleta(
            iconoEspacio(espacio),
            t('Cambiar al espacio «{espacio}»', {
              'espacio': nombreEspacio(espacio),
            }),
            () {
              _cambiarModulo('notas');
              c.cambiarEspacio(espacio.id);
            },
          ),
    ];
  }

  void _mostrarDetalles() {
    final nota = c.notaSeleccionada;
    if (nota == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * .75,
        child: InspectorNota(
          alOcultar: () => Navigator.pop(context),
          controller: c,
          nota: nota,
          alEncabezado: (offset) {
            Navigator.pop(context);
            // Desde la hoja, sin abrir el teclado.
            _editor.currentState?.irAEncabezado(offset, enfocar: false);
          },
          alMencion: (origen, offset) {
            Navigator.pop(context);
            _abrirEnPosicion(origen, offset);
          },
        ),
      ),
    );
  }

  void _ayuda() => showDialog<void>(
    context: context,
    builder: (context) => const DialogoAyuda(),
  );

  void _mensaje(String text) {
    if (mounted) mostrarAviso(context, text);
  }
}
