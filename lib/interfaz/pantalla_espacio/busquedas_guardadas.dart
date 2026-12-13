part of '../pantalla_espacio.dart';

/// Búsquedas guardadas: ponerles nombre, abrirlas, renombrarlas y eliminarlas.
extension _BusquedasPantalla on _EstadoPantallaEspacio {
  /// Pide el nombre de lo que la columna tiene puesto. Guardada, queda a la
  /// vista en su sección, también si se pidió desde la paleta.
  Future<void> _guardarBusqueda() async {
    final antes = c.busquedasGuardadas.length;
    await _dialogoNombre(
      'Guardar búsqueda',
      '',
      'Nombre de la búsqueda',
      c.guardarBusqueda,
      maximo: BusquedaGuardada.maximoNombre,
    );
    if (mounted && c.busquedasGuardadas.length > antes) _mostrarListaNotas();
  }

  /// Desde la paleta: los resultados están en la lista de notas, que en
  /// estrecho va en el cajón y en ancho puede estar oculta.
  void _abrirBusqueda(String id) {
    if (_modulo != 'notas') _cambiarModulo('notas');
    if (c.abrirBusquedaGuardada(id)) _mostrarListaNotas();
  }

  void _mostrarListaNotas() {
    final estructura = _estructura.currentState;
    if (estructura?.hasDrawer ?? false) {
      estructura!.openDrawer();
    } else {
      if (_concentracionActiva) _alternarConcentracion();
      if (!_bovedaVisible) _alternarBoveda();
    }
  }

  List<Widget> _accionesBusqueda(BusquedaGuardada guardada) => [
    MenuItemButton(
      leadingIcon: const Icon(Icons.edit_outlined, size: 18),
      onPressed: () => _renombrarBusqueda(guardada),
      child: Text(t('Renombrar búsqueda')),
    ),
    MenuItemButton(
      leadingIcon: const Icon(Icons.delete_outline, size: 18),
      onPressed: () => _eliminarBusqueda(guardada),
      child: Text(t('Eliminar búsqueda')),
    ),
  ];

  Future<void> _renombrarBusqueda(BusquedaGuardada guardada) => _dialogoNombre(
    'Renombrar búsqueda',
    guardada.nombre,
    'Nombre de la búsqueda',
    (nombre) => c.renombrarBusquedaGuardada(guardada.id, nombre),
    maximo: BusquedaGuardada.maximoNombre,
  );

  Future<void> _eliminarBusqueda(BusquedaGuardada guardada) async {
    final eliminar = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: Text(t('Eliminar búsqueda')),
        content: Text(
          t(
            'Se eliminará la búsqueda guardada «{nombre}». Las notas no cambian.',
            {'nombre': guardada.nombre},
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
    if (eliminar == true) c.eliminarBusquedaGuardada(guardada.id);
  }

  /// Lo que busca, en una línea: «reunión» · Trabajo › Clientes · #pendiente.
  String _resumenBusqueda(BusquedaGuardada guardada) => [
    if (guardada.consulta.isNotEmpty) '«${guardada.consulta}»',
    if (guardada.carpeta.isNotEmpty) RutaCarpeta.legible(guardada.carpeta),
    if (guardada.etiqueta.isNotEmpty) '#${guardada.etiqueta}',
    if (guardada.favoritas) t('Favoritas'),
  ].join(' · ');

  /// Para la apertura rápida, que las ofrece por su nombre junto a las notas.
  List<ComandoPaleta> _busquedasPaleta() => [
    for (final guardada in c.busquedasGuardadas)
      ComandoPaleta(
        Icons.bookmark_outline_rounded,
        guardada.nombre,
        () => _abrirBusqueda(guardada.id),
        detalle: '${t('Búsqueda guardada')} · ${_resumenBusqueda(guardada)}',
      ),
  ];

  /// Para la paleta de comandos. Renombrar y eliminar son de la que se está
  /// viendo: así no dependen del menú de su fila, al que el teclado no entra.
  List<ComandoPaleta> _comandosBusquedas() => [
    if (c.busquedaGuardable)
      ComandoPaleta(
        Icons.bookmark_add_outlined,
        t('Guardar búsqueda'),
        _guardarBusqueda,
      ),
    if (c.busquedaAbierta case final abierta?) ...[
      ComandoPaleta(
        Icons.edit_outlined,
        t('Renombrar búsqueda'),
        () => _renombrarBusqueda(abierta),
      ),
      ComandoPaleta(
        Icons.delete_outline,
        t('Eliminar búsqueda'),
        () => _eliminarBusqueda(abierta),
      ),
    ],
    for (final guardada in c.busquedasGuardadas)
      ComandoPaleta(
        Icons.bookmark_outline_rounded,
        t('Abrir la búsqueda «{nombre}»', {'nombre': guardada.nombre}),
        () => _abrirBusqueda(guardada.id),
      ),
  ];
}
