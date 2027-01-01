import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:idb_shim/idb.dart';
import 'package:uuid/uuid.dart';

import '../dominio/adjunto.dart';
import '../dominio/boveda.dart';
import '../dominio/espacio.dart';
import '../dominio/nota.dart';
import '../dominio/version_nota.dart';
import '../idiomas/gestor_idiomas.dart';
import 'control_escritura.dart';
import 'repositorio_boveda.dart';

const _almacenes = ['workspace', 'attachments', 'history', 'notes'];

/// Sube con cada escritura: quien no tiene la última no puede escribir.
const _claveRevision = 'revision';

/// Notas que una pestaña sin permiso no pudo guardar, por identificador de la
/// copia. Se suman al cargar y salen al guardarse dentro de la bóveda.
const _claveApartadas = 'conflicts';

/// Orden de las notas dentro de `vault`: el almacén `notes` las da ordenadas
/// por identificador.
const _claveOrden = 'noteOrder';

Future<Database> abrirBaseDatosBoveda(
  IdbFactory fabrica, {
  String nombre = 'notekat',
}) => fabrica.open(
  nombre,
  // Desde la 4 cada nota va en `notes`. Una versión anterior de Notekat no
  // puede abrir la base (error de versión) en lugar de ver la bóveda vacía.
  version: 4,
  onUpgradeNeeded: (event) {
    if (event.oldVersion < 1) event.database.createObjectStore('workspace');
    if (event.oldVersion < 2) event.database.createObjectStore('attachments');
    if (event.oldVersion < 3) event.database.createObjectStore('history');
    if (event.oldVersion < 4) event.database.createObjectStore('notes');
  },
);

/// La bóveda en IndexedDB. Varias pestañas comparten la base: cada escritura
/// comprueba, dentro de su transacción, que nadie ha escrito desde que esta
/// pestaña leyó; si no, no toca la bóveda, aparta lo suyo y queda en solo
/// lectura.
class RepositorioBovedaWeb extends ChangeNotifier
    implements RepositorioBoveda, ControlEscritura {
  RepositorioBovedaWeb(this.baseDatos, {CanalPestanas? canal})
    : _canal = canal {
    _suscripcion = canal?.avisos.listen((_) => unawaited(comprobar()));
  }

  final Database baseDatos;
  final CanalPestanas? _canal;
  StreamSubscription<void>? _suscripcion;
  final Set<String> _adjuntosGuardados = {};
  final Map<String, List<VersionNota>> _historialGuardado = {};

  /// Notas tal como se leyeron o guardaron por última vez: lo distinto es lo
  /// que esta pestaña ha cambiado.
  Map<String, Nota> _notasGuardadas = {};

  /// Identificadores que hay en el almacén `notes`. Una bóveda anterior a la
  /// versión 4 lleva sus notas dentro de `vault`: el primer guardado las pasa.
  final Set<String> _notasEnAlmacen = {};

  /// Notas del almacén que no se han podido leer: no se tocan.
  final Set<String> _notasIlegibles = {};

  /// Fichas de los adjuntos que no se han podido leer, tal como estaban: se
  /// vuelven a escribir en `vault` hasta que el adjunto se lea de nuevo.
  final List<Object?> _fichasApartadas = [];

  /// Identificador de la copia de cada nota apartada, para no repetirla.
  final Map<String, String> _idsCopias = {};
  int _revisionCargada = 0;
  bool _soloLectura = false;

  /// Las operaciones van de una en una: una comprobación no debe ver la
  /// revisión que acaba de escribir esta misma pestaña antes de anotarla.
  Future<void> _cola = Future.value();

  @override
  String get location => 'IndexedDB · almacenamiento de este navegador';

  @override
  bool get soloLectura => _soloLectura;

  Future<T> _enCola<T>(Future<T> Function() operacion) {
    final resultado = _cola.then((_) => operacion());
    _cola = resultado.then((_) {}, onError: (_) {});
    return resultado;
  }

  @override
  Future<Boveda?> cargar() => _enCola(_cargar);

  Future<Boveda?> _cargar() async {
    final transaccion = baseDatos.transactionList(_almacenes, idbModeReadOnly);
    final espacio = transaccion.objectStore('workspace');
    final revision = _comoRevision(await espacio.getObject(_claveRevision));
    final fuente = await espacio.getObject('vault');
    final apartadas = _comoMapa(await espacio.getObject(_claveApartadas));
    if (fuente == null && apartadas.isEmpty) {
      await transaccion.completed;
      _alCargar(revision, null);
      return null;
    }
    final json = fuente == null
        ? <String, dynamic>{'version': 1}
        : Map<String, dynamic>.from(jsonDecode(fuente as String) as Map);
    final ignorados = <String>[];
    final almacenNotas = transaccion.objectStore('notes');
    final claves = await almacenNotas.getAllKeys();
    final enAlmacen = claves.whereType<String>().toList();
    _notasIlegibles.clear();
    if (json['notes'] is! List) {
      // El almacén las da por identificador; la bóveda recuerda su orden.
      final orden = {
        for (final (i, id) in (json.remove(_claveOrden) as List? ?? []).indexed)
          id: i,
      };
      final porOrden = [...enAlmacen]
        ..sort(
          (a, b) =>
              (orden[a] ?? orden.length).compareTo(orden[b] ?? orden.length),
        );
      final notas = <Object?>[];
      // Una clave que no es un texto no la ha escrito Notekat.
      final ajenas = claves.where((clave) => clave is! String);
      for (final clave in [...porOrden, ...ajenas]) {
        final leido = _json(await almacenNotas.getObject(clave));
        try {
          notas.add(_notaEntera(leido, clave: clave));
        } catch (_) {
          // Una nota dañada no impide abrir las demás y no se sobrescribe.
          if (clave is String) _notasIlegibles.add(clave);
          ignorados.add(_senalar('notes/$clave', leido, 'title'));
        }
      }
      json['notes'] = notas;
    }
    ignorados.addAll(_sumarApartadas(json, apartadas));
    final adjuntos = <String, Adjunto>{};
    final sinLeer = <Object?>[];
    final almacenAdjuntos = transaccion.objectStore('attachments');
    for (final ficha in json['attachments'] as List? ?? []) {
      try {
        final metadatos = Map<String, dynamic>.from(ficha as Map);
        final id = metadatos['id'] as String;
        Adjunto.validarId(id);
        if (adjuntos.containsKey(id)) continue;
        final bytes = await almacenAdjuntos.getObject(id);
        adjuntos[id] = Adjunto.desdeJson(
          metadatos,
          bytes: Uint8List.fromList(bytes as List<int>),
        );
      } catch (_) {
        // Sin sus datos, o si no son los suyos, la nota lo enseña como no
        // disponible. No impide abrir lo demás y su ficha se conserva.
        sinLeer.add(ficha);
      }
    }
    final fichasApartadas = [
      for (final ficha in sinLeer)
        if (ficha is! Map || !adjuntos.containsKey(ficha['id'])) ficha,
    ];
    ignorados.addAll({
      for (final ficha in fichasApartadas)
        _senalar(
          'attachments/${(ficha is Map ? ficha['id'] : null) ?? '?'}',
          ficha,
          'name',
        ),
    });
    final historial = <String, List<VersionNota>>{};
    for (final valor in json['notes'] as List? ?? []) {
      final id = (valor as Map)['id'] as String;
      final versiones = await transaccion.objectStore('history').getObject(id);
      if (versiones is! String) continue;
      try {
        historial[id] = VersionNota.lista(jsonDecode(versiones) as List);
      } catch (_) {
        continue; // Un historial ilegible no debe impedir abrir las notas.
      }
    }
    await transaccion.completed;
    final boveda = Boveda.desdeJson(
      json,
      adjuntosCargados: adjuntos.values.toList(),
      historialCargado: historial,
      archivosIgnorados: ignorados,
    );
    _historialGuardado
      ..clear()
      ..addAll(historial);
    _notasEnAlmacen
      ..clear()
      ..addAll(enAlmacen);
    _adjuntosGuardados
      ..clear()
      ..addAll(adjuntos.keys);
    _fichasApartadas
      ..clear()
      ..addAll(fichasApartadas);
    _alCargar(revision, boveda);
    return boveda;
  }

  /// El JSON de un registro, o nada si no se puede leer.
  static Object? _json(Object? registro) {
    if (registro is! String) return null;
    try {
      return jsonDecode(registro);
    } catch (_) {
      return null;
    }
  }

  /// La nota de un registro si está entera; si no, lanza. En el almacén cada
  /// una va bajo su identificador: con otra [clave] no es la suya.
  static Map<String, dynamic> _notaEntera(Object? json, {Object? clave}) {
    final campos = Map<String, dynamic>.from(json as Map);
    final nota = Nota.desdeJson(campos);
    Espacio.validarId(nota.espacio);
    if (clave != null && nota.id != clave) {
      throw const FormatException('La nota no es la de su registro.');
    }
    return campos;
  }

  /// La ruta de un registro apartado y, si aún se lee, el título o el nombre
  /// con el que reconocerlo en el aviso.
  static String _senalar(String ruta, Object? json, String campo) {
    final nombre = json is Map ? json[campo] : null;
    return nombre is String && nombre.trim().isNotEmpty
        ? '$ruta · ${nombre.trim()}'
        : ruta;
  }

  /// Lo leído es lo último: esta pestaña vuelve a poder escribir.
  void _alCargar(int revision, Boveda? boveda) {
    _revisionCargada = revision;
    _notasGuardadas = {for (final nota in boveda?.notas ?? []) nota.id: nota};
    if (!_soloLectura) return;
    _soloLectura = false;
    notifyListeners();
  }

  /// Añade a la bóveda leída las notas apartadas que aún no están en ella.
  /// Devuelve las copias que no se pueden leer: siguen apartadas.
  static List<String> _sumarApartadas(
    Map<String, dynamic> json,
    Map<String, dynamic> apartadas,
  ) {
    if (apartadas.isEmpty) return const [];
    final notas = [...json['notes'] as List? ?? []];
    final metadatos = [...json['attachments'] as List? ?? []];
    final ids = {for (final nota in notas) (nota as Map)['id']};
    final idsAdjuntos = {
      for (final adjunto in metadatos)
        if (adjunto is Map) adjunto['id'],
    };
    final danadas = <String>[];
    for (final MapEntry(key: clave, value: entrada) in apartadas.entries) {
      final Map<String, dynamic> nota;
      final List<Map> suyos;
      try {
        nota = _notaEntera((entrada as Map)['note']);
        suyos = (entrada['attachments'] as List? ?? []).cast<Map>().toList();
      } catch (_) {
        danadas.add(
          _senalar(
            'workspace/$_claveApartadas/$clave',
            entrada is Map ? entrada['note'] : null,
            'title',
          ),
        );
        continue;
      }
      if (!ids.add(nota['id'])) continue;
      notas.add(nota);
      for (final adjunto in suyos) {
        if (idsAdjuntos.add(adjunto['id'])) metadatos.add(adjunto);
      }
    }
    json['notes'] = notas;
    if (metadatos.isNotEmpty) json['attachments'] = metadatos;
    return danadas;
  }

  @override
  Future<void> guardar(Boveda boveda) => _enCola(() => _guardar(boveda));

  Future<void> _guardar(Boveda boveda) async {
    final transaccion = baseDatos.transactionList(_almacenes, idbModeReadWrite);
    // Atender también el error de la transacción cuando se agota la cuota.
    final completada = transaccion.completed..ignore();
    final espacio = transaccion.objectStore('workspace');
    // La comprobación va dentro de la transacción: nadie escribe entre medias.
    final vigente = _comoRevision(await espacio.getObject(_claveRevision));
    if (vigente != _revisionCargada) {
      final apartados = await _apartar(transaccion, boveda);
      await completada;
      _adjuntosGuardados.addAll(apartados);
      _perderControl();
      throw const ControlPerdido();
    }
    final apartadas = _comoMapa(await espacio.getObject(_claveApartadas));
    final nuevos = boveda.adjuntos
        .where((a) => !_adjuntosGuardados.contains(a.id))
        .toList();
    final idsAdjuntos = {for (final adjunto in boveda.adjuntos) adjunto.id};
    // Los que ya no están en la bóveda, como los liberados en Almacenamiento,
    // se borran en la misma transacción que deja de mencionarlos. Los de una
    // copia apartada esperan a que la copia entre en la bóveda.
    final sobrantes = _adjuntosGuardados.difference({
      ...idsAdjuntos,
      for (final copia in apartadas.values)
        if (copia case {'attachments': final List suyos})
          for (final adjunto in suyos)
            if (adjunto is Map) adjunto['id'],
    });
    // Un adjunto apartado al leer no se ha liberado: su ficha sigue en la
    // bóveda hasta que vuelva, y sus datos no se tocan.
    final fichasApartadas = [
      for (final ficha in _fichasApartadas)
        if (ficha is! Map || !idsAdjuntos.contains(ficha['id'])) ficha,
    ];
    final escrituras = <Future<dynamic>>[completada];
    for (final adjunto in nuevos) {
      escrituras.add(
        transaccion
            .objectStore('attachments')
            .put(_bytesParaGuardar(adjunto), adjunto.id),
      );
    }
    for (final id in sobrantes) {
      escrituras.add(transaccion.objectStore('attachments').delete(id));
    }
    final historial = boveda.historial.entries
        .where((e) => !identical(_historialGuardado[e.key], e.value))
        .toList();
    for (final entrada in historial) {
      escrituras.add(
        transaccion
            .objectStore('history')
            .put(
              jsonEncode(entrada.value.map((v) => v.aJson()).toList()),
              entrada.key,
            ),
      );
    }
    final purgadas = boveda.purgadas.keys
        .where(_historialGuardado.containsKey)
        .toList();
    for (final id in purgadas) {
      escrituras.add(transaccion.objectStore('history').delete(id));
    }
    // Solo se escriben las notas que han cambiado desde la última vez.
    final almacenNotas = transaccion.objectStore('notes');
    final ids = {for (final nota in boveda.notas) nota.id};
    for (final nota in boveda.notas) {
      if (_notasEnAlmacen.contains(nota.id) &&
          identical(_notasGuardadas[nota.id], nota)) {
        continue;
      }
      escrituras.add(almacenNotas.put(jsonEncode(nota.aJson()), nota.id));
    }
    final retiradas = _notasEnAlmacen
        .difference(ids)
        .difference(_notasIlegibles);
    for (final id in retiradas) {
      escrituras.add(almacenNotas.delete(id));
    }
    final vault = boveda.aJson(
      incluirNotas: false,
      incluirDatosAdjuntos: false,
      incluirHistorial: false,
    );
    if (fichasApartadas.isNotEmpty) {
      vault['attachments'] = [
        ...?vault['attachments'] as List?,
        ...fichasApartadas,
      ];
      // Con adjuntos, el formato es al menos el 2.
      if (vault['version'] == 1) vault['version'] = 2;
    }
    vault[_claveOrden] = [for (final nota in boveda.notas) nota.id];
    escrituras.add(espacio.put(jsonEncode(vault), 'vault'));
    escrituras.add(espacio.put(vigente + 1, _claveRevision));
    // Las apartadas que ya van en la bóveda, o que se han borrado, sobran.
    final cantidad = apartadas.length;
    apartadas.removeWhere(
      (id, _) => ids.contains(id) || boveda.purgadas.containsKey(id),
    );
    if (apartadas.length != cantidad) {
      escrituras.add(
        apartadas.isEmpty
            ? espacio.delete(_claveApartadas)
            : espacio.put(jsonEncode(apartadas), _claveApartadas),
      );
    }
    await Future.wait(escrituras);
    _revisionCargada = vigente + 1;
    _notasGuardadas = {for (final nota in boveda.notas) nota.id: nota};
    _notasEnAlmacen
      ..removeAll(retiradas)
      ..addAll(ids);
    _notasIlegibles.removeAll(ids);
    _adjuntosGuardados
      ..addAll(nuevos.map((a) => a.id))
      ..removeAll(sobrantes);
    _fichasApartadas
      ..clear()
      ..addAll(fichasApartadas);
    _historialGuardado
      ..addEntries(historial)
      ..removeWhere((id, _) => purgadas.contains(id));
    _canal?.avisar();
  }

  /// Guarda aparte las notas que esta pestaña ha cambiado y que no están así
  /// en la bóveda vigente. Una nota que solo existe aquí conserva su
  /// identificador; si otra pestaña también la tiene, va como copia. Devuelve
  /// los adjuntos que ha escrito.
  Future<List<String>> _apartar(Transaction transaccion, Boveda boveda) async {
    final cambiadas = boveda.notas.where((nota) {
      if (nota.eliminada) return false;
      final previa = _notasGuardadas[nota.id];
      return previa == null ||
          previa.titulo != nota.titulo ||
          previa.contenido != nota.contenido;
    }).toList();
    if (cambiadas.isEmpty) return const [];
    final espacio = transaccion.objectStore('workspace');
    final fuente = await espacio.getObject('vault');
    final vigente = fuente is String
        ? Map<String, dynamic>.from(jsonDecode(fuente) as Map)
        : const <String, dynamic>{};
    // Antes de la versión 4 las notas van dentro de `vault`.
    final heredadas = vigente['notes'];
    final vigentes = <Object?, Map?>{
      if (heredadas is List)
        for (final nota in heredadas.cast<Map>()) nota['id']: nota
      else
        for (final nota in cambiadas)
          nota.id: await _leerVigente(transaccion, nota.id),
    };
    final purgadas = vigente['purged'] as Map? ?? const {};
    final apartadas = _comoMapa(await espacio.getObject(_claveApartadas));
    final adjuntos = {for (final a in boveda.adjuntos) a.id: a};
    final escritos = <String>{};
    final escrituras = <Future<dynamic>>[];
    var cambios = false;
    for (final nota in cambiadas) {
      final otra = vigentes[nota.id];
      if (otra != null &&
          otra['title'] == nota.titulo &&
          otra['content'] == nota.contenido) {
        continue;
      }
      final propia = otra == null && !purgadas.containsKey(nota.id);
      final copia = propia
          ? nota
          : Nota(
              id: _idsCopias.putIfAbsent(nota.id, () => const Uuid().v4()),
              titulo: t('{titulo} (copia de otra pestaña)', {
                'titulo': nota.titulo,
              }),
              contenido: nota.contenido,
              creadaEl: nota.creadaEl,
              modificadaEl: nota.modificadaEl,
              carpeta: nota.carpeta,
              favorita: nota.favorita,
              plantilla: nota.plantilla,
              espacio: nota.espacio,
            );
      final suyos = [for (final id in copia.idsAdjuntos) ?adjuntos[id]];
      for (final adjunto in suyos) {
        if (_adjuntosGuardados.contains(adjunto.id) ||
            !escritos.add(adjunto.id)) {
          continue;
        }
        escrituras.add(
          transaccion
              .objectStore('attachments')
              .put(_bytesParaGuardar(adjunto), adjunto.id),
        );
      }
      final entrada = {
        'note': copia.aJson(),
        if (suyos.isNotEmpty)
          'attachments': [
            for (final adjunto in suyos) adjunto.aJson(incluirDatos: false),
          ],
      };
      if (jsonEncode(apartadas[copia.id]) == jsonEncode(entrada)) continue;
      apartadas[copia.id] = entrada;
      cambios = true;
    }
    if (cambios) {
      escrituras.add(espacio.put(jsonEncode(apartadas), _claveApartadas));
    }
    await Future.wait(escrituras);
    return escritos.toList();
  }

  static Future<Map?> _leerVigente(Transaction transaccion, String id) async {
    final valor = await transaccion.objectStore('notes').getObject(id);
    if (valor is! String) return null;
    try {
      return jsonDecode(valor) as Map;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> comprobar() => _enCola(() async {
    if (_soloLectura) return;
    final transaccion = baseDatos.transaction('workspace', idbModeReadOnly);
    final vigente = _comoRevision(
      await transaccion.objectStore('workspace').getObject(_claveRevision),
    );
    await transaccion.completed;
    if (vigente != _revisionCargada) _perderControl();
  });

  @override
  Future<void> tomarControl([Boveda? pendiente]) => _enCola(() async {
    final transaccion = baseDatos.transactionList(_almacenes, idbModeReadWrite);
    final completada = transaccion.completed..ignore();
    final espacio = transaccion.objectStore('workspace');
    final apartados = pendiente == null
        ? const <String>[]
        : await _apartar(transaccion, pendiente);
    final vigente = _comoRevision(await espacio.getObject(_claveRevision));
    await espacio.put(vigente + 1, _claveRevision);
    await completada;
    _adjuntosGuardados.addAll(apartados);
    // Sin cargar de nuevo no se escribe: lo que hay en memoria es anterior.
    _perderControl();
    _canal?.avisar();
  });

  void _perderControl() {
    if (_soloLectura) return;
    _soloLectura = true;
    notifyListeners();
  }

  /// Los bytes de un adjunto tal como los admite IndexedDB. El compilador web
  /// de desarrollo no sabe entregarle una vista de solo lectura, que es como
  /// los guarda el adjunto: allí va una copia.
  static Uint8List _bytesParaGuardar(Adjunto adjunto) =>
      kIsWeb && kDebugMode ? Uint8List.fromList(adjunto.bytes) : adjunto.bytes;

  static int _comoRevision(Object? valor) => valor is int ? valor : 0;

  static Map<String, dynamic> _comoMapa(Object? valor) {
    if (valor is! String) return {};
    try {
      return Map<String, dynamic>.from(jsonDecode(valor) as Map);
    } catch (_) {
      return {}; // Unas copias ilegibles no deben impedir abrir las notas.
    }
  }

  @override
  Future<void> cerrar() async {
    await _suscripcion?.cancel();
    _canal?.cerrar();
    baseDatos.close();
  }
}
