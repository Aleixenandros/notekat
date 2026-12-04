import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../dominio/boveda.dart';
import '../dominio/espacio.dart';
import 'repositorio_boveda.dart';
import 'repositorio_boveda_nativo.dart';
import 'repositorio_boveda_repartida.dart';
import 'ubicacion_boveda.dart';

class UbicacionBovedaNativa implements UbicacionBoveda {
  UbicacionBovedaNativa(this._archivo, this.predeterminada);

  /// Fuera de la bóveda, en el soporte de la aplicación.
  final File _archivo;
  @override
  final String predeterminada;
  String? _elegida;
  Map<String, String> _espacios = {};
  RepositorioBovedaRepartida? _repositorio;

  static const _contenido = [
    'workspace.json',
    'notes',
    'attachments',
    'history',
  ];

  @override
  String get actual => _elegida ?? predeterminada;
  @override
  bool get personalizada => _elegida != null;

  /// Un ajuste ilegible no se ignora: abriría otra bóveda sin avisar.
  Future<void> cargar() async {
    _elegida = null;
    _espacios = {};
    if (!await _archivo.exists()) return;
    try {
      final datos = jsonDecode(await _archivo.readAsString()) as Map;
      final ruta = datos['ruta'] as String?;
      final espacios = Map<String, String>.from(
        datos['espacios'] as Map? ?? {},
      );
      if ([?ruta, ...espacios.values].any((r) => !p.isAbsolute(r))) {
        throw const FormatException();
      }
      _elegida = ruta;
      _espacios = espacios;
    } catch (_) {
      throw UbicacionNoDisponible(_archivo.path);
    }
  }

  Future<RepositorioBovedaRepartida> repositorio() async {
    if (personalizada && !await _hayBoveda(Directory(actual))) {
      throw UbicacionNoDisponible(actual);
    }
    return _repositorio = RepositorioBovedaRepartida(
      RepositorioBovedaNativo(
        Directory(actual),
        exigirExistente: personalizada,
      ),
      {
        for (final MapEntry(key: id, value: ruta) in _espacios.entries)
          id: RepositorioBovedaNativo(Directory(ruta), exigirExistente: true),
      },
      alRetirarEspacio: _olvidarEspacio,
    );
  }

  @override
  String? carpetaEspacio(String id) => _espacios[id];

  /// Sin esto, la carpeta seguiría ocupada: no podría elegirse para otro.
  Future<void> _olvidarEspacio(String id) async {
    if (!_espacios.containsKey(id)) return;
    await _recordar(_elegida, {
      for (final entrada in _espacios.entries)
        if (entrada.key != id) entrada.key: entrada.value,
    });
  }

  Future<bool> _hayBoveda(Directory carpeta) async {
    final archivo = File(p.join(carpeta.path, 'workspace.json'));
    if (!await archivo.exists()) return false;
    try {
      final datos = jsonDecode(await archivo.readAsString());
      return datos is Map && datos['version'] is int;
    } on FormatException {
      return false;
    }
  }

  Future<bool> _vacia(Directory carpeta) async =>
      !await carpeta.exists() || await carpeta.list().isEmpty;

  /// Ruta real aunque el final todavía no exista.
  Future<String> _real(String ruta) async {
    var base = p.normalize(p.absolute(ruta));
    final resto = <String>[];
    while (!await Directory(base).exists() && p.dirname(base) != base) {
      resto.insert(0, p.basename(base));
      base = p.dirname(base);
    }
    if (await Directory(base).exists()) {
      base = await Directory(base).resolveSymbolicLinks();
    }
    return p.joinAll([base, ...resto]);
  }

  @override
  Future<DestinoBoveda> examinar(String carpeta) async {
    if (!p.isAbsolute(carpeta)) {
      throw const FormatException('No se puede usar esa carpeta.');
    }
    var ruta = p.normalize(carpeta);
    var hayBoveda = await _hayBoveda(Directory(ruta));
    if (!hayBoveda && !await _vacia(Directory(ruta))) {
      // No mezclar la bóveda con otros documentos.
      ruta = p.join(ruta, 'Notekat');
      hayBoveda = await _hayBoveda(Directory(ruta));
      if (!hayBoveda && !await _vacia(Directory(ruta))) {
        throw const FormatException(
          'Esa carpeta ya contiene otros archivos. Elige una vacía.',
        );
      }
    }
    final real = await _real(ruta);
    for (final carpeta in [actual, ..._espacios.values]) {
      final enUso = await _real(carpeta);
      if (p.equals(real, enUso)) {
        throw FormatException(
          carpeta == actual
              ? 'La bóveda ya está en esa carpeta.'
              : 'Un espacio ya está en esa carpeta.',
        );
      }
      if (p.isWithin(enUso, real) || p.isWithin(real, enUso)) {
        throw const FormatException(
          'La nueva carpeta no puede estar dentro de la bóveda ni contenerla.',
        );
      }
    }
    return (ruta: ruta, tieneBoveda: hayBoveda);
  }

  Future<_Carpeta> _preparar(String ruta, {required bool sustituir}) async {
    final destino = Directory(ruta);
    final existia = await destino.exists();
    if (!sustituir && !await _vacia(destino)) {
      throw const FormatException(
        'Esa carpeta ya contiene otros archivos. Elige una vacía.',
      );
    }
    await destino.create(recursive: true);
    final carpeta = _Carpeta(destino, creada: !existia);
    if (sustituir) await carpeta.apartar();
    return carpeta;
  }

  @override
  Future<TrasladoBoveda> preparar(
    String ruta, {
    required bool sustituir,
  }) async {
    final externos = _repositorio?.externos ?? const {};
    final carpeta = await _preparar(ruta, sustituir: sustituir);
    return _TrasladoEntero(
      this,
      carpeta,
      RepositorioBovedaRepartida(
        RepositorioBovedaNativo(
          Directory(ruta),
          exigirExistente: !p.equals(ruta, predeterminada),
          nueva: true,
        ),
        externos,
        activos: _repositorio?.activos ?? const {},
        noDisponibles: _repositorio?.noDisponibles ?? const {},
        alRetirarEspacio: _olvidarEspacio,
      ),
    );
  }

  @override
  Future<TrasladoBoveda> prepararEspacio(
    String id,
    String? ruta, {
    bool sustituir = false,
  }) async {
    if (id == Espacio.idPrincipal) {
      throw const FormatException('No se puede usar esa carpeta.');
    }
    final actual = _repositorio!;
    // Sin leer sus notas no hay nada que llevar a otra carpeta.
    if (ruta != null && actual.noDisponibles.contains(id)) {
      throw const FormatException('La carpeta del espacio no está disponible.');
    }
    final carpeta = ruta == null
        ? null
        : await _preparar(ruta, sustituir: sustituir);
    return _TrasladoEspacio(
      this,
      id,
      carpeta,
      RepositorioBovedaRepartida(
        actual.principal,
        {
          for (final entrada in actual.externos.entries)
            if (entrada.key != id) entrada.key: entrada.value,
          if (ruta != null)
            id: RepositorioBovedaNativo(
              Directory(ruta),
              exigirExistente: true,
              nueva: true,
            ),
        },
        activos: {
          ...actual.activos.where((otro) => otro != id),
          if (ruta != null) id,
        },
        noDisponibles: actual.noDisponibles.difference({id}),
        alRetirarEspacio: _olvidarEspacio,
      ),
    );
  }

  @override
  Future<RepositorioBoveda> abrir(String ruta) async {
    final carpeta = Directory(ruta);
    if (!await _hayBoveda(carpeta)) throw UbicacionNoDisponible(ruta);
    await RepositorioBovedaNativo(carpeta).cargar();
    await _recordar(p.equals(ruta, predeterminada) ? null : ruta, _espacios);
    return repositorio();
  }

  @override
  Future<void> olvidar() async {
    // Si el ajuste no se puede leer, se empieza de nuevo.
    await _recordar(null, _espacios);
  }

  Future<void> _recordar(String? ruta, Map<String, String> espacios) async {
    if (ruta == null && espacios.isEmpty) {
      if (await _archivo.exists()) await _archivo.delete();
    } else {
      await _archivo.parent.create(recursive: true);
      final temporal = File('${_archivo.path}.tmp');
      await temporal.writeAsString(
        jsonEncode({
          'ruta': ?ruta,
          if (espacios.isNotEmpty) 'espacios': espacios,
        }),
        flush: true,
      );
      await temporal.rename(_archivo.path);
    }
    _elegida = ruta;
    _espacios = espacios;
  }
}

Future<void> _comprobar(Boveda esperada, Directory carpeta) async {
  final leida = await RepositorioBovedaNativo(carpeta).cargar();
  final notas = leida?.notas.map((n) => n.id).toSet() ?? {};
  final adjuntos = leida?.adjuntos.map((a) => a.id).toSet() ?? {};
  if (leida == null ||
      !esperada.notas.every((n) => notas.contains(n.id)) ||
      !esperada.adjuntos.every((a) => adjuntos.contains(a.id))) {
    throw const FormatException('La copia de la bóveda no está completa.');
  }
}

class _TrasladoEntero implements TrasladoBoveda {
  _TrasladoEntero(this._ubicacion, this._carpeta, this.repositorio);
  final UbicacionBovedaNativa _ubicacion;
  final _Carpeta _carpeta;
  @override
  final RepositorioBovedaRepartida repositorio;

  @override
  Future<void> copiar(Boveda boveda) => repositorio.principal.guardar(
    repositorio.resto(boveda),
    retirarSobrantes: false,
  );

  @override
  Future<void> confirmar(Boveda boveda) async {
    final ruta = _carpeta.destino.path;
    await _comprobar(repositorio.resto(boveda), _carpeta.destino);
    await _ubicacion._recordar(
      p.equals(ruta, _ubicacion.predeterminada) ? null : ruta,
      _ubicacion._espacios,
    );
    _ubicacion._repositorio = repositorio;
  }

  @override
  Future<void> deshacer() => _carpeta.deshacer();
}

class _TrasladoEspacio implements TrasladoBoveda {
  _TrasladoEspacio(this._ubicacion, this._id, this._carpeta, this.repositorio);
  final UbicacionBovedaNativa _ubicacion;
  final String _id;

  /// Nula cuando el espacio vuelve con los demás.
  final _Carpeta? _carpeta;
  @override
  final RepositorioBovedaRepartida repositorio;

  @override
  Future<void> copiar(Boveda boveda) => _carpeta == null
      ? repositorio.principal.guardar(
          repositorio.resto(boveda),
          retirarSobrantes: false,
        )
      : repositorio.externos[_id]!.guardar(
          RepositorioBovedaRepartida.parte(boveda, _id),
          retirarSobrantes: false,
        );

  @override
  Future<void> confirmar(Boveda boveda) async {
    await _comprobar(
      RepositorioBovedaRepartida.parte(boveda, _id),
      _carpeta?.destino ?? repositorio.principal.directorio,
    );
    await _ubicacion._recordar(_ubicacion._elegida, {
      for (final entrada in _ubicacion._espacios.entries)
        if (entrada.key != _id) entrada.key: entrada.value,
      if (_carpeta != null) _id: _carpeta.destino.path,
    });
    _ubicacion._repositorio = repositorio;
  }

  // Lo copiado a la principal lo retira el siguiente guardado.
  @override
  Future<void> deshacer() async => _carpeta?.deshacer();
}

/// Carpeta de destino, con lo necesario para dejarla como estaba.
class _Carpeta {
  _Carpeta(this.destino, {required this.creada});
  final Directory destino;
  final bool creada;
  Directory? _apartada;

  Future<void> _mover(Directory origen, Directory destino) async {
    for (final nombre in UbicacionBovedaNativa._contenido) {
      final ruta = p.join(origen.path, nombre);
      final nueva = p.join(destino.path, nombre);
      if (await Directory(ruta).exists()) {
        await Directory(ruta).rename(nueva);
      } else if (await File(ruta).exists()) {
        await File(ruta).rename(nueva);
      }
    }
  }

  Future<void> apartar() async {
    final fecha = DateTime.now()
        .toIso8601String()
        .split('.')
        .first
        .replaceAll(':', '')
        .replaceAll('T', '-');
    var carpeta = Directory(p.join(destino.path, 'anterior-$fecha'));
    for (var i = 2; await carpeta.exists(); i++) {
      carpeta = Directory(p.join(destino.path, 'anterior-$fecha-$i'));
    }
    await carpeta.create();
    _apartada = carpeta;
    try {
      await _mover(destino, carpeta);
    } catch (_) {
      // Lo que no llegó a moverse sigue en su sitio.
      await _mover(carpeta, destino);
      await carpeta.delete();
      rethrow;
    }
  }

  Future<void> deshacer() async {
    for (final nombre in UbicacionBovedaNativa._contenido) {
      final ruta = p.join(destino.path, nombre);
      if (await Directory(ruta).exists()) {
        await Directory(ruta).delete(recursive: true);
      } else if (await File(ruta).exists()) {
        await File(ruta).delete();
      }
    }
    final temporal = File(p.join(destino.path, 'workspace.json.tmp'));
    if (await temporal.exists()) await temporal.delete();
    final apartada = _apartada;
    if (apartada != null) {
      await _mover(apartada, destino);
      await apartada.delete();
    }
    if (creada && await destino.list().isEmpty) await destino.delete();
  }
}
