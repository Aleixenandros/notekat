part of 'controlador_boveda.dart';

/// Una búsqueda de la columna de notas guardada con un nombre: lo que se
/// escribió, la carpeta, la etiqueta, si solo eran favoritas y el orden. No
/// guarda notas: al abrirla se buscan otra vez, como en cualquier búsqueda.
class BusquedaGuardada {
  BusquedaGuardada({
    required this.id,
    required this.nombre,
    this.consulta = '',
    this.carpeta = '',
    this.etiqueta = '',
    this.favoritas = false,
    this.orden = OrdenNotas.modificadas,
  });

  /// Es un rótulo de la columna: no pasa de aquí. Se cuenta en letras, como
  /// las cuenta el campo donde se escribe.
  static const maximoNombre = 60;

  final String id;
  final String nombre;

  /// Lo escrito en el buscador, tal como se escribió.
  final String consulta;

  /// Vacía si no se limita a una carpeta.
  final String carpeta;

  /// Sin almohadilla; vacía si no se limita a una etiqueta.
  final String etiqueta;
  final bool favoritas;
  final OrdenNotas orden;

  /// Sin nada que buscar sería el listado completo con otro nombre.
  bool get tieneCriterios =>
      consulta.isNotEmpty || carpeta.isNotEmpty || etiqueta.isNotEmpty;

  /// La consulta como se compara al buscar: dos que solo difieren en
  /// mayúsculas, tildes o espacios encuentran lo mismo.
  late final String claveConsulta = claveDe(consulta);

  static String claveDe(String consulta) =>
      claveBusqueda(consulta)
          .split(RegExp(r'\s+'))
          .where((palabra) => palabra.isNotEmpty)
          .join(' ');

  /// El nombre como se guarda: en una línea y sin espacios de más.
  static String limpiarNombre(String nombre) =>
      nombre.replaceAll(RegExp(r'\s+'), ' ').trim();

  BusquedaGuardada copiar({
    String? nombre,
    String? carpeta,
    String? etiqueta,
    OrdenNotas? orden,
  }) => BusquedaGuardada(
    id: id,
    nombre: nombre ?? this.nombre,
    consulta: consulta,
    carpeta: carpeta ?? this.carpeta,
    etiqueta: etiqueta ?? this.etiqueta,
    favoritas: favoritas,
    orden: orden ?? this.orden,
  );

  Map<String, dynamic> aJson() => {
    'id': id,
    'nombre': nombre,
    if (consulta.isNotEmpty) 'consulta': consulta,
    if (carpeta.isNotEmpty) 'carpeta': carpeta,
    if (etiqueta.isNotEmpty) 'etiqueta': etiqueta,
    if (favoritas) 'favoritas': true,
    'orden': orden.name,
  };

  /// Nula si la entrada no sirve: sin identificador, sin nombre o sin nada
  /// que buscar. Un orden desconocido se toma por el de fábrica.
  static BusquedaGuardada? desdeJson(Object? json) {
    if (json is! Map) return null;
    String texto(String clave) => switch (json[clave]) {
      final String valor => valor,
      _ => '',
    };
    final guardada = BusquedaGuardada(
      id: texto('id'),
      nombre: limpiarNombre(texto('nombre')),
      consulta: texto('consulta').trim(),
      carpeta: texto('carpeta'),
      etiqueta: texto('etiqueta'),
      favoritas: json['favoritas'] == true,
      orden:
          OrdenNotas.values
              .where((orden) => orden.name == json['orden'])
              .firstOrNull ??
          OrdenNotas.modificadas,
    );
    return guardada.id.isEmpty ||
            guardada.nombre.isEmpty ||
            !guardada.tieneCriterios
        ? null
        : guardada;
  }

  /// Las entradas válidas de lo guardado en las preferencias, sin repetir
  /// identificador. Lo que no se entiende se ignora.
  static List<BusquedaGuardada> leer(Object? json) {
    final ids = <String>{};
    return [
      for (final entrada in json is List ? json : const [])
        if (desdeJson(entrada) case final guardada? when ids.add(guardada.id))
          guardada,
    ];
  }
}

/// Lo leído de cada lista de las preferencias: se consulta en cada listado
/// de notas y la lista solo cambia de objeto cuando se guarda otra.
final _busquedasLeidas = Expando<List<BusquedaGuardada>>('busquedas guardadas');

/// Las búsquedas guardadas de cada espacio. Viven en las preferencias, como
/// las carpetas plegadas: son de este dispositivo y no se sincronizan.
extension BusquedasGuardadas on ControladorBoveda {
  String _claveBusquedas(String espacio) =>
      espacio.isEmpty ? 'busquedas_guardadas' : 'busquedas_guardadas_$espacio';

  /// Las del espacio abierto, por nombre.
  List<BusquedaGuardada> get busquedasGuardadas {
    final guardadas = _preferencias[_claveBusquedas(_espacioActivo)];
    if (guardadas is! List || guardadas.isEmpty) return const [];
    return _busquedasLeidas[guardadas] ??= List.unmodifiable(
      BusquedaGuardada.leer(guardadas)..sort((a, b) {
        final orden = _claveTitulo(a.nombre).compareTo(_claveTitulo(b.nombre));
        return orden != 0 ? orden : a.id.compareTo(b.id);
      }),
    );
  }

  /// La que se está viendo: aquella cuyos criterios son los que la columna
  /// tiene puestos, se haya llegado a ellos abriéndola o a mano. Mientras se
  /// ve, la lista lleva su orden.
  BusquedaGuardada? get busquedaAbierta {
    final guardadas = busquedasGuardadas;
    if (guardadas.isEmpty || filtro == FiltroNotas.papelera) return null;
    final consulta = BusquedaGuardada.claveDe(busqueda);
    for (final guardada in guardadas) {
      if (guardada.favoritas == (filtro == FiltroNotas.favoritas) &&
          guardada.carpeta == (carpeta ?? '') &&
          guardada.etiqueta == (tag ?? '') &&
          guardada.claveConsulta == consulta) {
        return guardada;
      }
    }
    return null;
  }

  /// La columna tiene puesta una búsqueda, una carpeta o una etiqueta que
  /// aún no están guardadas. En la papelera no se guarda nada.
  bool get busquedaGuardable =>
      filtro != FiltroNotas.papelera &&
      (busqueda.trim().isNotEmpty || carpeta != null || tag != null) &&
      busquedaAbierta == null;

  /// La carpeta de [guardada] ya no está en el espacio: no encuentra nada
  /// hasta que vuelva a haber una con esa ruta.
  bool sinCarpeta(BusquedaGuardada guardada) =>
      guardada.carpeta.isNotEmpty && !carpetas.contains(guardada.carpeta);

  /// El nombre limpio o, si no vale, el motivo. Dentro de un espacio no se
  /// repiten, sin distinguir mayúsculas: se abren por su nombre.
  (String, String?) _nombreBusqueda(String nombre, {String? salvo}) {
    final limpio = BusquedaGuardada.limpiarNombre(nombre);
    final error = limpio.isEmpty
        ? 'Escribe un nombre para la búsqueda.'
        : limpio.characters.length > BusquedaGuardada.maximoNombre
        ? 'Ese nombre es demasiado largo.'
        : busquedasGuardadas.any(
            (otra) =>
                otra.id != salvo &&
                otra.nombre.toLowerCase() == limpio.toLowerCase(),
          )
        ? 'Ya hay una búsqueda guardada con ese nombre.'
        : null;
    return (limpio, error);
  }

  void _escribirBusquedas(List<BusquedaGuardada> guardadas) {
    final clave = _claveBusquedas(_espacioActivo);
    if (guardadas.isEmpty) {
      _preferencias.remove(clave);
    } else {
      _preferencias[clave] = [
        for (final guardada in guardadas) guardada.aJson(),
      ];
    }
  }

  /// Guarda con [nombre] lo que la columna tiene puesto, con el orden
  /// vigente. Queda abierta: la lista no cambia. Devuelve el motivo si no se
  /// puede.
  String? guardarBusqueda(String nombre) {
    if (busquedaAbierta != null) return 'Esta búsqueda ya está guardada.';
    if (!busquedaGuardable) return 'No hay ninguna búsqueda que guardar.';
    final (limpio, error) = _nombreBusqueda(nombre);
    if (error != null) return error;
    _escribirBusquedas([
      ...busquedasGuardadas,
      BusquedaGuardada(
        id: const Uuid().v4(),
        nombre: limpio,
        consulta: busqueda.trim(),
        carpeta: carpeta ?? '',
        etiqueta: tag ?? '',
        favoritas: filtro == FiltroNotas.favoritas,
        orden: ordenNotas,
      ),
    ]);
    _cambio();
    return null;
  }

  /// Pone en la columna los criterios de la búsqueda guardada: desde ahí la
  /// lista se calcula como siempre, así que sigue a las notas mientras
  /// cambian. Falso si no es de este espacio.
  bool abrirBusquedaGuardada(String id) {
    final guardada = busquedasGuardadas.where((g) => g.id == id).firstOrNull;
    if (guardada == null) return false;
    busqueda = guardada.consulta;
    cambiarFiltro(
      guardada.favoritas ? FiltroNotas.favoritas : FiltroNotas.todas,
      enCarpeta: guardada.carpeta.isEmpty ? null : guardada.carpeta,
      conEtiqueta: guardada.etiqueta.isEmpty ? null : guardada.etiqueta,
    );
    return true;
  }

  String? renombrarBusquedaGuardada(String id, String nombre) {
    final guardadas = busquedasGuardadas;
    if (!guardadas.any((guardada) => guardada.id == id)) {
      return 'No se ha encontrado la búsqueda guardada.';
    }
    final (limpio, error) = _nombreBusqueda(nombre, salvo: id);
    if (error != null) return error;
    _escribirBusquedas([
      for (final guardada in guardadas)
        guardada.id == id ? guardada.copiar(nombre: limpio) : guardada,
    ]);
    _cambio();
    return null;
  }

  /// Solo se olvida la búsqueda; las notas no se tocan. Si era la que se
  /// estaba viendo, la columna vuelve a todas las notas, sin nada escrito.
  void eliminarBusquedaGuardada(String id) {
    final guardadas = busquedasGuardadas;
    if (!guardadas.any((guardada) => guardada.id == id)) return;
    final abierta = busquedaAbierta?.id == id;
    _escribirBusquedas(guardadas.where((g) => g.id != id).toList());
    if (abierta) {
      busqueda = '';
      filtro = FiltroNotas.todas;
      carpeta = null;
      tag = null;
      _idsMarcadas.clear();
      _idAnclaSeleccion = null;
    }
    _cambio();
  }

  /// Si se está viendo una búsqueda guardada, el orden elegido es el suyo y
  /// el del resto de los listados no cambia.
  bool _ordenarBusquedaAbierta(OrdenNotas orden) {
    final abierta = busquedaAbierta;
    if (abierta == null) return false;
    if (abierta.orden != orden) {
      _escribirBusquedas([
        for (final guardada in busquedasGuardadas)
          guardada.id == abierta.id ? guardada.copiar(orden: orden) : guardada,
      ]);
    }
    _cambio();
    return true;
  }

  /// Las búsquedas guardadas siguen a su etiqueta cuando cambia de nombre.
  void _seguirEtiqueta(String vieja, String nueva) {
    if (!busquedasGuardadas.any(
      (guardada) => EtiquetasNota.contiene(vieja, guardada.etiqueta),
    )) {
      return;
    }
    _escribirBusquedas([
      for (final guardada in busquedasGuardadas)
        guardada.copiar(
          etiqueta: EtiquetasNota.mover(guardada.etiqueta, vieja, nueva),
        ),
    ]);
  }

  /// Las búsquedas guardadas siguen a su carpeta cuando cambia de nombre o
  /// de sitio. La de una carpeta eliminada no pasa a buscar en la que la
  /// contenía, que sería otra búsqueda: se queda como estaba y avisa.
  void _recolocarBusquedas(
    String origen,
    String destino,
    String Function(String ruta) mover,
  ) {
    final eliminada = destino == RutaCarpeta.padre(origen);
    final guardadas = busquedasGuardadas;
    final nuevas = [
      for (final guardada in guardadas)
        guardada.carpeta.isEmpty || (eliminada && guardada.carpeta == origen)
            ? guardada
            : guardada.copiar(carpeta: mover(guardada.carpeta)),
    ];
    for (var i = 0; i < nuevas.length; i++) {
      if (nuevas[i].carpeta != guardadas[i].carpeta) {
        _escribirBusquedas(nuevas);
        return;
      }
    }
  }
}
