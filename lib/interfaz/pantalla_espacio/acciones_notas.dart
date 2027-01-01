part of '../pantalla_espacio.dart';

/// Acciones sobre notas y carpetas: crear, renombrar, mover (también a otro espacio), compartir, papelera, historial, exportar y sus menús.
extension _AccionesNotasPantalla on _EstadoPantallaEspacio {
  Future<void> _crearCarpeta({String dentroDe = ''}) => _dialogoNombre(
    'Nueva carpeta',
    '',
    'Nombre de la carpeta',
    (nombre) => c.anadirCarpeta(nombre, dentroDe: dentroDe),
  );

  void _moverCarpeta(String carpeta, String destino) {
    final error = c.moverCarpeta(carpeta, destino);
    if (error != null) _mensaje(t(error));
  }

  /// Ruta elegida, vacía para la raíz, o nula si se cancela.
  Future<String?> _elegirCarpeta(
    String titulo, {
    required String raiz,
    bool Function(String carpeta)? admite,
    List<String>? carpetas,
    Map<String, Object> valores = const {},
  }) => showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(t(titulo, valores)),
      children: [
        for (final carpeta in ['', ...(carpetas ?? c.carpetas)])
          if (admite == null || admite(carpeta))
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, carpeta),
              child: Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  carpeta.isEmpty
                      ? 0
                      : 18.0 * RutaCarpeta.nivel(carpeta).clamp(0, 6),
                  8,
                  0,
                  8,
                ),
                child: Row(
                  children: [
                    Icon(
                      carpeta.isEmpty
                          ? Icons.home_outlined
                          : Icons.folder_outlined,
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        carpeta.isEmpty ? t(raiz) : RutaCarpeta.nombre(carpeta),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ],
    ),
  );

  Future<void> _elegirDestinoCarpeta(String carpeta) async {
    final destino = await _elegirCarpeta(
      'Mover carpeta',
      raiz: 'Raíz',
      admite: (otra) =>
          !RutaCarpeta.contiene(carpeta, otra) &&
          otra != RutaCarpeta.padre(carpeta) &&
          RutaCarpeta.esRuta(otra),
    );
    if (destino != null) _moverCarpeta(carpeta, destino);
  }

  Future<void> _renombrarNota(Nota nota) async {
    await _dialogoNombre(
      'Renombrar nota',
      nota.titulo,
      'Título de la nota',
      (value) => c.renombrarNota(nota.id, value),
    );
  }

  List<Widget> _accionesEtiqueta(String etiqueta) => [
    MenuItemButton(
      key: const Key('renombrar-etiqueta'),
      leadingIcon: const Icon(Icons.edit_outlined, size: 18),
      onPressed: () => _dialogoNombre(
        'Renombrar etiqueta',
        etiqueta,
        'Nombre de la etiqueta',
        (nombre) => c.renombrarEtiqueta(etiqueta, nombre),
      ),
      child: Text(t('Renombrar etiqueta')),
    ),
  ];

  /// Pregunta con qué título se quedan las notas al unirlas en una.
  Future<void> _fusionarNotas(List<Nota> notas) async {
    final destino = await showDialog<Nota>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(t('Fusionar {cantidad} notas', {'cantidad': notas.length})),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
            child: SizedBox(
              width: 380,
              child: Text(
                t(
                  'Elige la nota que se queda. Las demás se añaden al final, cada una bajo su título, y van a la papelera.',
                ),
              ),
            ),
          ),
          for (final nota in notas)
            SimpleDialogOption(
              key: ValueKey('fusionar-${nota.id}'),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              onPressed: () => Navigator.pop(context, nota),
              child: Text(nota.titulo),
            ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(t('Cancelar')),
              ),
            ),
          ),
        ],
      ),
    );
    if (destino == null || !mounted) return;
    c.fusionarNotas(notas.map((nota) => nota.id), destino.id);
    _mensaje(t('Notas fusionadas en «{titulo}».', {'titulo': destino.titulo}));
  }

  Future<void> _dialogoNombre(
    String title,
    String initial,
    String label,
    String? Function(String) save, {
    int? maximo,
  }) async {
    final text = TextEditingController(text: initial);
    text.selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        String? error;
        return StatefulBuilder(
          builder: (context, update) {
            void submit() {
              final message = save(text.text);
              if (message == null) {
                Navigator.pop(dialogContext);
              } else {
                update(() => error = message);
              }
            }

            return AlertDialog(
              title: Text(t(title)),
              content: SizedBox(
                width: 350,
                child: TextField(
                  controller: text,
                  autofocus: true,
                  maxLength: maximo,
                  decoration: InputDecoration(
                    labelText: t(label),
                    errorText: error == null ? null : t(error!),
                    suffixIcon: BotonEmoticono(texto: text),
                  ),
                  onSubmitted: (_) => submit(),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text(t('Cancelar')),
                ),
                FilledButton(onPressed: submit, child: Text(t('Guardar'))),
              ],
            );
          },
        );
      },
    );
    // La transición de la ruta puede seguir utilizando el controlador.
    await Future<void>.delayed(Duration(milliseconds: 300));
    text.dispose();
  }

  Future<void> _moverNotas(List<Nota> notas) async {
    final destino = await _elegirCarpeta(
      'Mover a carpeta',
      raiz: 'Sin carpeta',
    );
    if (destino == null) return;
    c.moverNotas(notas.map((nota) => nota.id), destino);
    // Que no desaparezcan dentro de una carpeta plegada.
    if (destino.isNotEmpty) c.desplegarCarpeta(destino);
  }

  Future<void> _eliminarDefinitivamente(List<String> ids) async {
    if (ids.isEmpty) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: Text(t('Eliminar definitivamente')),
        content: Text(
          ids.length == 1
              ? t(
                  'Se eliminará «{titulo}» y su historial. No se puede deshacer y, si sincronizas, también desaparecerá de tus otros dispositivos.',
                  {'titulo': c.notaPorId(ids.single)?.titulo ?? ''},
                )
              : t(
                  'Se eliminarán {cantidad} notas y su historial. No se puede deshacer y, si sincronizas, también desaparecerán de tus otros dispositivos.',
                  {'cantidad': ids.length},
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(contexto, false),
            child: Text(t('Cancelar')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(contexto).colorScheme.error,
              foregroundColor: Theme.of(contexto).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(contexto, true),
            child: Text(t('Eliminar')),
          ),
        ],
      ),
    );
    if (confirmar == true) c.eliminarDefinitivamente(ids);
  }

  void _vaciarPapelera() => _eliminarDefinitivamente([
    for (final nota in c.notas)
      if (nota.eliminada) nota.id,
  ]);

  /// Los espacios a los que se puede llevar algo desde este.
  List<Espacio> get _otrosEspacios => [
    for (final espacio in c.espacios)
      if (espacio.id != c.espacioActivo && c.espacioDisponible(espacio.id))
        espacio,
  ];

  Widget _menuOtroEspacio(ValueChanged<Espacio> alElegir) => SubmenuButton(
    leadingIcon: const Icon(Icons.workspaces_outlined, size: 18),
    menuChildren: [
      for (final espacio in _otrosEspacios)
        MenuItemButton(
          leadingIcon: Icon(
            iconoEspacio(espacio),
            size: 18,
            color: tintaColor(context, espacio.color),
          ),
          onPressed: () => alElegir(espacio),
          child: Text(nombreEspacio(espacio)),
        ),
    ],
    child: Text(t('Mover a otro espacio')),
  );

  /// Carpeta de otro espacio, vacía para su raíz, o nula si se cancela. Si
  /// allí no hay carpetas, no hace falta preguntar.
  Future<String?> _carpetaEnEspacio(Espacio destino, {required String raiz}) {
    final carpetas = c.carpetasDe(destino.id);
    if (carpetas.isEmpty) return Future.value('');
    return _elegirCarpeta(
      'Mover a «{espacio}»',
      raiz: raiz,
      carpetas: carpetas,
      valores: {'espacio': nombreEspacio(destino)},
    );
  }

  Future<void> _moverAEspacio(List<String> ids, Espacio destino) async {
    final carpeta = await _carpetaEnEspacio(destino, raiz: 'Sin carpeta');
    if (carpeta == null || !mounted) return;
    c.moverNotasAEspacio(ids, destino.id, carpeta: carpeta);
    mostrarAviso(
      context,
      t('Movido a «{espacio}».', {'espacio': nombreEspacio(destino)}),
      accion: SnackBarAction(
        label: t('Abrir'),
        onPressed: () => c.seleccionarNota(ids.first),
      ),
    );
  }

  Future<void> _moverCarpetaAEspacio(String carpeta, Espacio destino) async {
    final dentroDe = await _carpetaEnEspacio(destino, raiz: 'Raíz');
    if (dentroDe == null || !mounted) return;
    final error = c.moverCarpetaAEspacio(
      carpeta,
      destino.id,
      dentroDe: dentroDe,
    );
    if (error != null) return _mensaje(t(error));
    mostrarAviso(
      context,
      t('Movido a «{espacio}».', {'espacio': nombreEspacio(destino)}),
      accion: SnackBarAction(
        label: t('Abrir'),
        onPressed: () => c.cambiarEspacio(destino.id),
      ),
    );
  }

  /// Enseña el archivo Markdown de la nota en el gestor de archivos. Antes
  /// se guarda, para que exista y tenga lo último.
  Future<void> _abrirUbicacion(Nota nota) async {
    final ruta = rutaArchivoNota(c.repositorio, nota);
    if (ruta == null) return;
    await c.guardarPendientes();
    final abierta = await mostrarEnCarpeta(ruta);
    if (!abierta && mounted) {
      _mensaje(
        '${t('No se ha podido abrir la carpeta. El archivo está en:')}\n$ruta',
      );
    }
  }

  void _alternarPlantilla(Nota nota) {
    final plantilla = !nota.plantilla;
    c.marcarPlantilla(nota.id, plantilla);
    _mensaje(
      plantilla
          ? t(
              '«{titulo}» ya es una plantilla. La tienes en Nueva nota con plantilla.',
              {'titulo': nota.titulo},
            )
          : t('«{titulo}» ya no es una plantilla.', {'titulo': nota.titulo}),
    );
  }

  /// `[[Título]]` es lo que enlaza una nota desde otra: el aviso lo enseña,
  /// porque fuera de Notekat ese texto no dice nada.
  void _copiarEnlace(Nota nota) {
    final enlace = '[[${nota.titulo}]]';
    Clipboard.setData(ClipboardData(text: enlace));
    _estructura.currentState?.closeDrawer();
    _mensaje(
      t('Copiado {enlace}. Pégalo en otra nota para enlazarla con esta.', {
        'enlace': enlace,
      }),
    );
  }

  /// Maneras de sacar una nota de Notekat. Donde hay hoja de compartir, la del
  /// sistema, con el texto o con un archivo exportado; donde no (Linux y
  /// algunos navegadores), el portapapeles y el correo.
  List<FormaCompartir> _formasCompartir(Nota nota) {
    final id = nota.id;
    final compartidor = Compartidor.instancia;
    if (!compartidor.conHoja) {
      return [
        FormaCompartir(
          'copiar',
          Icons.copy_all_outlined,
          t('Copiar el texto'),
          t('Copiar el texto de la nota'),
          () => _copiarTexto(id),
        ),
        FormaCompartir(
          'correo',
          Icons.mail_outline,
          t('Enviar por correo'),
          t('Enviar la nota por correo'),
          () => _enviarPorCorreo(id),
        ),
      ];
    }
    return [
      FormaCompartir(
        'texto',
        Icons.notes,
        t('Texto'),
        t('Compartir el texto de la nota'),
        () => _compartirTexto(id),
      ),
      if (compartidor.conArchivos && c.exportacionHabilitada)
        for (final formato in FormatoExportacion.values)
          FormaCompartir(
            formato.name,
            Icons.insert_drive_file_outlined,
            // Si saldrá un ZIP (por los adjuntos), lo dice antes.
            t('Archivo {formato}', {
              'formato': RegistroPlugins.exportacion.etiquetaFormato(formato, [
                nota,
              ], adjuntos: c.adjuntos),
            }),
            t('Compartir la nota como archivo {formato}', {
              'formato': RegistroPlugins.exportacion.etiquetaFormato(formato, [
                nota,
              ], adjuntos: c.adjuntos),
            }),
            () => _compartirArchivo(id, formato),
          ),
    ];
  }

  /// En iPad y en Mac la hoja sale del botón de compartir; si no está a la
  /// vista, del centro de la ventana.
  Rect _origenCompartir() {
    final boton = _botonCompartir.currentContext?.findRenderObject();
    if (boton is RenderBox && boton.attached && boton.hasSize) {
      return boton.localToGlobal(Offset.zero) & boton.size;
    }
    return Rect.fromCenter(
      center: MediaQuery.sizeOf(context).center(Offset.zero),
      width: 1,
      height: 1,
    );
  }

  /// Resolver por identificador recoge lo último escrito en el editor.
  String? _textoCompartible(String id) {
    final nota = c.notaPorId(id);
    return nota == null ? null : textoCompartible(nota, c.adjuntosDe(nota));
  }

  Future<void> _compartirTexto(String id) async {
    final nota = c.notaPorId(id);
    final texto = _textoCompartible(id);
    if (nota == null || texto == null) return;
    _estructura.currentState?.closeDrawer();
    try {
      await Compartidor.instancia.texto(
        texto,
        titulo: nota.titulo,
        origen: _origenCompartir(),
      );
    } catch (error) {
      _mensaje('${t('No se ha podido compartir.')} $error');
    }
  }

  Future<void> _compartirArchivo(String id, FormatoExportacion formato) async {
    final nota = c.notaPorId(id);
    if (nota == null || _operacionArchivo) return;
    _estructura.currentState?.closeDrawer();
    final origen = _origenCompartir();
    _actualizar(() => _operacionArchivo = true);
    try {
      final archivo = await RegistroPlugins.exportacion.exportar(
        [nota],
        formato,
        adjuntos: c.adjuntos,
        ajustes: AjustesExportacion.desde(
          c.preferencias,
          espacio: nota.espacio,
        ),
      );
      await Compartidor.instancia.archivo(
        archivo.nombre,
        archivo.tipoMime,
        archivo.bytes,
        titulo: nota.titulo,
        origen: origen,
      );
    } catch (error) {
      _mensaje('${t('No se ha podido compartir.')} $error');
    } finally {
      if (mounted) _actualizar(() => _operacionArchivo = false);
    }
  }

  void _copiarTexto(String id) {
    final texto = _textoCompartible(id);
    if (texto == null) return;
    Clipboard.setData(ClipboardData(text: texto));
    _estructura.currentState?.closeDrawer();
    _mensaje(t('Texto de la nota copiado.'));
  }

  /// El texto viaja en el propio enlace `mailto:`. Si no cabe, se copia y el
  /// mensaje se abre vacío: un programa de correo lo cortaría sin avisar.
  Future<void> _enviarPorCorreo(String id) async {
    final nota = c.notaPorId(id);
    final texto = _textoCompartible(id);
    if (nota == null || texto == null) return;
    _estructura.currentState?.closeDrawer();
    final largo =
        enlaceCorreo(nota.titulo, texto).toString().length > maximoCorreo;
    if (largo) await Clipboard.setData(ClipboardData(text: texto));
    var abierto = false;
    try {
      abierto = await Compartidor.instancia.correo(
        nota.titulo,
        largo ? '' : texto,
      );
    } catch (_) {
      // Sin programa de correo: se dice abajo.
    }
    if (!abierto) {
      _mensaje(t('No se ha podido abrir el programa de correo.'));
    } else if (largo) {
      _mensaje(
        t(
          'La nota es larga para abrirla en el correo: su texto está copiado, pégalo en el mensaje.',
        ),
      );
    }
  }

  void _enviarPapelera(List<Nota> notas) {
    _estructura.currentState?.closeDrawer();
    final ids = notas.map((nota) => nota.id).toList();
    c.enviarNotasPapelera(ids);
    mostrarAviso(
      context,
      notas.length == 1
          ? t('«{titulo}» está en la papelera.', {
              'titulo': notas.single.titulo,
            })
          : t('{cantidad} notas enviadas a la papelera.', {
              'cantidad': notas.length,
            }),
      accion: SnackBarAction(
        label: t('Deshacer'),
        onPressed: () => c.restaurarNotas(ids),
      ),
    );
  }

  Future<void> _abrirHistorial(String id) async {
    final nota = c.notaPorId(id);
    if (nota == null) return;
    final restaurada = await showDialog<bool>(
      context: context,
      builder: (context) => DialogoHistorial(controlador: c, nota: nota),
    );
    if (restaurada == true && mounted) {
      mostrarAviso(
        context,
        t('Versión restaurada. La anterior sigue en el historial.'),
      );
    }
  }

  List<Widget> _accionesNotas(List<Nota> notas) {
    if (notas.isEmpty) return [];
    final ids = notas.map((nota) => nota.id).toList();
    final enPapelera = notas.every((nota) => nota.eliminada);
    final todasFavoritas = notas.every((nota) => nota.favorita);
    return [
      if (notas.length > 1)
        MenuItemButton(
          child: Text(
            t('{cantidad} notas seleccionadas', {'cantidad': notas.length}),
          ),
        ),
      if (notas.length == 1) ...[
        MenuItemButton(
          leadingIcon: const Icon(Icons.open_in_new, size: 18),
          onPressed: () {
            c.limpiarSeleccion();
            c.seleccionarNota(notas.single.id);
            _cambiarModulo('notas');
          },
          child: Text(t('Abrir nota')),
        ),
        // Lo que en una pantalla estrecha no cabe junto al título.
        if (notas.single.id == c.notaSeleccionada?.id &&
            _modulo == 'notas') ...[
          MenuItemButton(
            key: const Key('buscar-en-nota-menu'),
            leadingIcon: const Icon(Icons.search, size: 18),
            onPressed: () => _editor.currentState?.abrirBusqueda(),
            child: Text(t('Buscar en esta nota')),
          ),
          if (MediaQuery.sizeOf(context).width < 900)
            MenuItemButton(
              key: const Key('detalles-menu'),
              leadingIcon: const Icon(Icons.subject_rounded, size: 18),
              onPressed: _mostrarDetalles,
              child: Text(t('Detalles de la nota')),
            ),
          // En el teléfono hay una sola cabecera y esto no cabe en ella.
          if (_esTelefono) ...[
            if (!enPapelera)
              MenuItemButton(
                key: const Key('adjuntos-menu'),
                leadingIcon: const Icon(Icons.attach_file, size: 18),
                onPressed: () => _editor.currentState?.abrirAdjuntos(),
                child: Text(switch (notas.single.idsAdjuntos.length) {
                  0 => t('Adjuntos'),
                  final cantidad => '${t('Adjuntos')} ($cantidad)',
                }),
              ),
            MenuItemButton(
              key: const Key('concentracion-menu'),
              leadingIcon: const Icon(Icons.center_focus_strong, size: 18),
              onPressed: _alternarConcentracion,
              child: Text(t('Modo sin distracciones')),
            ),
          ],
        ],
        if (!enPapelera)
          MenuItemButton(
            leadingIcon: const Icon(Icons.edit_outlined, size: 18),
            onPressed: () => _renombrarNota(notas.single),
            child: Text(t('Renombrar')),
          ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.history, size: 18),
          onPressed: () => _abrirHistorial(notas.single.id),
          child: Text(t('Historial')),
        ),
      ],
      if (!enPapelera) ...[
        MenuItemButton(
          leadingIcon: const Icon(Icons.copy_outlined, size: 18),
          onPressed: () {
            final copias = c.duplicarNotas(ids);
            if (copias.length == 1) _estructura.currentState?.closeDrawer();
            _mensaje(
              t('{cantidad} notas duplicadas.', {'cantidad': copias.length}),
            );
          },
          child: Text(t('Duplicar')),
        ),
        if (notas.length > 1)
          MenuItemButton(
            key: const Key('fusionar-notas'),
            leadingIcon: const Icon(Icons.merge_type, size: 18),
            onPressed: () => _fusionarNotas(notas),
            child: Text(t('Fusionar en una nota')),
          ),
        if (notas.length == 1)
          MenuItemButton(
            key: const Key('copiar-enlace'),
            leadingIcon: const Icon(Icons.link, size: 18),
            onPressed: () => _copiarEnlace(notas.single),
            child: Text(t('Copiar enlace interno')),
          ),
        if (notas.length == 1 && !notas.single.eliminada)
          MenuItemButton(
            key: const Key('mapa-alrededor'),
            leadingIcon: const Icon(Icons.hub_outlined, size: 18),
            onPressed: () => _verAlrededor(notas.single),
            child: Text(t('Ver alrededor en el mapa')),
          ),
        if (notas.length == 1 && puedeMostrarArchivo)
          MenuItemButton(
            key: const Key('abrir-ubicacion'),
            leadingIcon: const Icon(Icons.folder_open_outlined, size: 18),
            onPressed: () => _abrirUbicacion(notas.single),
            child: Text(t('Abrir ubicación del archivo')),
          ),
        if (notas.length == 1 && c.planificacionHabilitada)
          MenuItemButton(
            leadingIcon: const Icon(Icons.add_task, size: 18),
            onPressed: () => _crearTareaDeNota(notas.single),
            child: Text(t('Crear tarea vinculada')),
          ),
        if (notas.length == 1)
          MenuItemButton(
            key: const Key('usar-plantilla'),
            leadingIcon: const Icon(iconoPlantilla, size: 18),
            onPressed: () => _alternarPlantilla(notas.single),
            child: Text(
              t(
                notas.single.plantilla
                    ? 'Dejar de usar como plantilla'
                    : 'Usar como plantilla',
              ),
            ),
          ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.drive_file_move_outline, size: 18),
          onPressed: () => _moverNotas(notas),
          child: Text(t('Mover a carpeta')),
        ),
        if (_otrosEspacios.isNotEmpty)
          _menuOtroEspacio((espacio) => _moverAEspacio(ids, espacio)),
        MenuItemButton(
          leadingIcon: Icon(
            todasFavoritas ? Icons.star : Icons.star_border,
            size: 18,
          ),
          onPressed: () => c.marcarFavoritas(ids, !todasFavoritas),
          child: Text(
            t(todasFavoritas ? 'Quitar de favoritas' : 'Añadir a favoritas'),
          ),
        ),
      ],
      if (notas.length == 1) menuCompartir(_formasCompartir(notas.single)),
      if (c.exportacionHabilitada) _menuExportar(ids),
      const Divider(),
      MenuItemButton(
        leadingIcon: Icon(
          enPapelera ? Icons.restore_from_trash : Icons.delete_outline,
          size: 18,
        ),
        onPressed: () =>
            enPapelera ? c.restaurarNotas(ids) : _enviarPapelera(notas),
        child: Text(t(enPapelera ? 'Restaurar' : 'Mover a la papelera')),
      ),
      if (enPapelera)
        MenuItemButton(
          leadingIcon: const Icon(Icons.delete_forever_outlined, size: 18),
          onPressed: () => _eliminarDefinitivamente(ids),
          child: Text(t('Eliminar definitivamente')),
        ),
    ];
  }

  Widget _menuExportar(List<String> ids) => SubmenuButton(
    leadingIcon: const Icon(Icons.file_download_outlined, size: 18),
    menuChildren: [
      for (final formato in FormatoExportacion.values)
        MenuItemButton(
          onPressed: _operacionArchivo
              ? null
              : () => _exportarNotas(ids, formato),
          child: Text(
            RegistroPlugins.exportacion.etiquetaFormato(
              formato,
              ids.map(c.notaPorId).whereType<Nota>().toList(),
              adjuntos: c.adjuntos,
            ),
          ),
        ),
    ],
    child: Text(t('Exportar a…')),
  );

  List<Widget> _accionesCarpeta(String carpeta) => [
    MenuItemButton(
      leadingIcon: const Icon(Icons.note_add_outlined, size: 18),
      onPressed: () => _crearNota(enCarpeta: carpeta),
      child: Text(t('Nueva nota')),
    ),
    ..._accionesPlantilla(enCarpeta: carpeta),
    ..._accionesCrear(dentroDe: carpeta),
    const Divider(),
    if (c.exportacionHabilitada)
      if (c.notasDeCarpeta(carpeta) case final notas when notas.isNotEmpty)
        _menuExportar(notas.map((nota) => nota.id).toList()),
    if (RutaCarpeta.esRuta(carpeta))
      MenuItemButton(
        leadingIcon: const Icon(Icons.drive_file_move_outline, size: 18),
        onPressed: () => _elegirDestinoCarpeta(carpeta),
        child: Text(t('Mover carpeta')),
      ),
    if (RutaCarpeta.padre(carpeta).isNotEmpty)
      MenuItemButton(
        leadingIcon: const Icon(Icons.home_outlined, size: 18),
        onPressed: () => _moverCarpeta(carpeta, ''),
        child: Text(t('Mover a la raíz')),
      ),
    if (_otrosEspacios.isNotEmpty)
      _menuOtroEspacio((espacio) => _moverCarpetaAEspacio(carpeta, espacio)),
    menuColor(
      context,
      titulo: 'Color de la carpeta',
      actual: c.colorCarpeta(carpeta),
      alElegir: (color) => c.cambiarColorCarpeta(carpeta, color),
    ),
    MenuItemButton(
      leadingIcon: const Icon(Icons.edit_outlined, size: 18),
      onPressed: () => _dialogoNombre(
        'Renombrar carpeta',
        RutaCarpeta.nombre(carpeta),
        'Nombre de la carpeta',
        (nombre) => c.renombrarCarpeta(carpeta, nombre),
      ),
      child: Text(t('Renombrar carpeta')),
    ),
    MenuItemButton(
      leadingIcon: const Icon(Icons.delete_outline, size: 18),
      onPressed: () => _eliminarCarpeta(carpeta),
      child: Text(t('Eliminar carpeta')),
    ),
  ];

  Future<void> _eliminarCarpeta(String carpeta) async {
    final eliminar = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: Text(t('Eliminar carpeta')),
        content: Text(
          RutaCarpeta.padre(carpeta).isEmpty
              ? t(
                  'Se eliminará la carpeta «{carpeta}». Sus notas y subcarpetas se conservarán, fuera de ella.',
                  {'carpeta': RutaCarpeta.nombre(carpeta)},
                )
              : t(
                  'Se eliminará la carpeta «{carpeta}». Sus notas y subcarpetas pasarán a «{destino}».',
                  {
                    'carpeta': RutaCarpeta.nombre(carpeta),
                    'destino': RutaCarpeta.legible(RutaCarpeta.padre(carpeta)),
                  },
                ),
        ),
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
    );
    if (eliminar == true) c.eliminarCarpeta(carpeta);
  }

  Future<void> _exportarNotas(
    List<String> ids,
    FormatoExportacion formato,
  ) async {
    if (_operacionArchivo || !c.exportacionHabilitada) return;
    // Resolver por identificador recoge el contenido más reciente del editor.
    final notas = ids.map(c.notaPorId).whereType<Nota>().toList();
    // Se pregunta antes de empezar: mientras se decide no hay nada en marcha.
    final incrustadas = await elegirIncrustadas(context, c, notas, formato);
    if (incrustadas == null || !mounted || _operacionArchivo) return;
    _actualizar(() => _operacionArchivo = true);
    try {
      final archivo = await RegistroPlugins.exportacion.exportar(
        notas,
        formato,
        adjuntos: c.adjuntos,
        incrustadas: incrustadas.plan,
        ajustes: AjustesExportacion.desde(
          c.preferencias,
          espacio: notas.firstOrNull?.espacio ?? c.espacioActivo,
        ),
      );
      final destino = await FilePicker.saveFile(
        fileName: archivo.nombre,
        bytes: archivo.bytes,
        mimeType: archivo.tipoMime,
      );
      if (destino != null) _mensaje(t('Exportación completada.'));
    } catch (error) {
      _mensaje('${t('No se ha podido exportar.')} $error');
    } finally {
      if (mounted) _actualizar(() => _operacionArchivo = false);
    }
  }
}
