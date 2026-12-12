import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:yaml/yaml.dart';

import '../dominio/nota.dart';
import '../dominio/boveda.dart';
import '../dominio/adjunto.dart';
import '../dominio/espacio.dart';
import '../dominio/version_nota.dart';
import 'bovedas_en_disco.dart';
import 'repositorio_boveda.dart';
import 'rutas_notas.dart';
import 'ubicacion_boveda.dart';
import 'ubicacion_boveda_nativa.dart';

/// La ubicación se entrega antes de abrir la bóveda: permite cambiarla aunque
/// la recordada no esté disponible.
Future<RepositorioBoveda> crearAlmacenamiento(
  void Function(UbicacionBoveda?) alConocerUbicacion,
) async {
  alConocerUbicacion(null);
  final portable = await _portable();
  if (portable != null) return RepositorioBovedaNativo(portable);
  final soporte = await getApplicationSupportDirectory();
  final instalada = directorioBovedaInstalada(soporte);
  if (!Platform.isLinux && !Platform.isWindows) {
    return RepositorioBovedaNativo(instalada);
  }
  final ubicacion = UbicacionBovedaNativa(
    File(p.join((await directorioAjustesEquipo()).path, 'ubicacion.json')),
    instalada.path,
  );
  alConocerUbicacion(ubicacion);
  await ubicacion.cargar();
  return ubicacion.repositorio();
}

Future<Directory?> _portable() => directorioBovedaPortable(
  Directory(p.dirname(Platform.resolvedExecutable)),
  esWindows: Platform.isWindows,
  raizPortable: Platform.environment['NOTEKAT_PORTABLE_DIR'],
);

/// Ajustes de este equipo, que no forman parte de la bóveda.
Future<Directory> directorioAjustesEquipo() async {
  final portable = await _portable();
  if (portable != null) return portable.parent;
  return getApplicationSupportDirectory();
}

Directory directorioBovedaInstalada(Directory soporte) =>
    Directory(p.join(soporte.path, 'vault'));

/// El lanzador portable incluye este marcador y transmite su ubicación original;
/// los instaladores no lo distribuyen. Los datos no van al temporal de extracción.
/// Una carpeta sin permisos de escritura produce el error habitual de guardado,
/// sin cambiar silenciosamente a otra bóveda en el perfil del usuario.
Future<Directory?> directorioBovedaPortable(
  Directory aplicacion, {
  required bool esWindows,
  String? raizPortable,
}) async {
  if (!esWindows) return null;
  if (!await File(p.join(aplicacion.path, 'notekat.portable')).exists()) {
    return null;
  }
  final raiz = raizPortable == null || raizPortable.isEmpty
      ? aplicacion.path
      : raizPortable;
  if (!p.isAbsolute(raiz)) {
    throw const FormatException('La ubicación del portable debe ser absoluta.');
  }
  return Directory(p.join(raiz, 'datos', 'boveda'));
}

/// Cada nota es un documento Markdown independiente con metadatos YAML, en
/// `notes/<espacio>/<carpeta>/<título>.md` (ver [RutasNotas]). La nota se
/// reconoce por el identificador de su cabecera, no por el nombre del archivo.
/// Las notas eliminadas se conservan en la papelera y pueden restaurarse.
class RepositorioBovedaNativo implements RepositorioBoveda, BovedaEnDisco {
  RepositorioBovedaNativo(
    this.directorio, {
    this.exigirExistente = false,
    this.nueva = false,
  });

  final Directory directorio;

  /// En una carpeta elegida (un disco externo, por ejemplo) no se crea otra
  /// bóveda si la que había deja de estar.
  final bool exigirExistente;

  /// Todavía no se ha escrito por primera vez.
  bool nueva;

  Future<void> _comprobarExistente() async {
    if (exigirExistente &&
        !nueva &&
        !await File(p.join(directorio.path, 'workspace.json')).exists()) {
      throw UbicacionNoDisponible(directorio.path);
    }
  }

  /// Formato de `workspace.json` con las notas en carpetas legibles. Notekat
  /// 0.9 solo acepta del 1 al 3: no abre la bóveda en lugar de verla vacía.
  static const formatoCarpetas = 4;

  final Map<String, String> _archivosGuardados = {};

  /// Ruta de cada nota, relativa a la bóveda y con `/`.
  final Map<String, String> _rutas = {};

  /// Copias idénticas de una nota que dejó un traslado interrumpido.
  final Set<String> _sobrantes = {};

  /// Carpetas de `notes/` que esta bóveda ha usado: solo esas se retiran al
  /// quedarse vacías.
  final Set<String> _carpetasConocidas = {};

  /// La nota con la que se escribió cada archivo: si es la misma, ni se
  /// vuelve a componer su texto.
  final Map<String, Nota> _notasEscritas = {};

  /// Lo último escrito en workspace.json, para no reescribirlo igual.
  String? _opcionesGuardadas;
  final Set<String> _adjuntosGuardados = {};
  final Map<String, List<VersionNota>> _historialGuardado = {};

  @override
  String get location => directorio.path;

  /// Binarios de adjuntos que hay en esta carpeta.
  Set<String> get adjuntosGuardados => {..._adjuntosGuardados};

  @override
  Future<Boveda?> cargar() async {
    await _comprobarExistente();
    if (!await directorio.exists()) return null;
    final archivoOpciones = File(p.join(directorio.path, 'workspace.json'));
    final opciones = await archivoOpciones.exists()
        ? Map<String, dynamic>.from(
            jsonDecode(await archivoOpciones.readAsString()) as Map,
          )
        : <String, dynamic>{'version': 1};
    if (opciones['version'] == formatoCarpetas) opciones['version'] = 3;
    final carpetaNotas = Directory(p.join(directorio.path, RutasNotas.raiz));
    final purgadas = (opciones['purged'] as Map? ?? {}).keys.toSet();
    _ignorados.clear();
    _marcas.clear();
    _rutas.clear();
    _sobrantes.clear();
    _carpetasConocidas.clear();
    final leidas = <String, Nota>{};
    final candidatas =
        <String, List<({String ruta, String fuente, Nota nota})>>{};
    if (await carpetaNotas.exists()) {
      await for (final entry in carpetaNotas.list(
        recursive: true,
        followLinks: false,
      )) {
        final ruta = p
            .relative(entry.path, from: directorio.path)
            .replaceAll(r'\', '/');
        if (entry is Directory) {
          _carpetasConocidas.add(ruta);
          continue;
        }
        if (entry is! File || p.extension(entry.path) != '.md') continue;
        final String fuente;
        final Nota nota;
        // Un archivo ilegible no impide abrir las demás notas. Se deja como
        // está y su ruta no se usa para otra nota.
        try {
          _marcas[ruta] = _marca(await entry.stat());
          fuente = await entry.readAsString();
          nota = _leerNota(fuente);
        } catch (_) {
          _ignorados.add(ruta);
          continue;
        }
        (candidatas[nota.id] ??= []).add((
          ruta: ruta,
          fuente: fuente,
          nota: nota,
        ));
      }
    }
    // Un traslado interrumpido deja la nota en dos sitios: vale la más
    // reciente y, si empatan, la que tiene una copia idéntica (la del
    // traslado) antes que una retocada; después, la ruta. Así no depende del
    // orden en que el sistema lista los archivos. Una copia distinta (hecha a
    // mano, por ejemplo) se avisa y no se toca.
    for (final MapEntry(key: id, value: lista) in candidatas.entries) {
      int copias(({String ruta, String fuente, Nota nota}) candidata) =>
          lista.where((otra) => otra.fuente == candidata.fuente).length;
      lista.sort((a, b) {
        final fecha = b.nota.modificadaEl.compareTo(a.nota.modificadaEl);
        if (fecha != 0) return fecha;
        final iguales = copias(b).compareTo(copias(a));
        return iguales != 0 ? iguales : a.ruta.compareTo(b.ruta);
      });
      final elegida = lista.first;
      leidas[id] = elegida.nota;
      _rutas[id] = elegida.ruta;
      _archivosGuardados[id] = elegida.fuente;
      for (final otra in lista.skip(1)) {
        if (otra.fuente == elegida.fuente ||
            _soloCambiaLaFecha(otra.fuente, elegida.nota)) {
          _sobrantes.add(otra.ruta);
        } else {
          _ignorados.add(otra.ruta);
        }
      }
    }
    // Quedó a medias el borrado: se completa al guardar.
    final notas = [
      for (final nota in leidas.values)
        if (!purgadas.contains(nota.id)) nota,
    ];
    if (notas.isEmpty && !await archivoOpciones.exists()) {
      // Sin nada legible no hay bóveda que abrir, pero tampoco una vacía.
      if (_ignorados.isNotEmpty) {
        throw FormatException(
          'Metadatos de nota no válidos: ${p.basename(_ignorados.first)}',
        );
      }
      return null;
    }
    final adjuntos = <Adjunto>[];
    for (final valor in opciones['attachments'] as List? ?? []) {
      final metadatos = Map<String, dynamic>.from(valor as Map);
      final id = metadatos['id'] as String;
      Adjunto.validarId(id);
      final archivo = File(p.join(directorio.path, 'attachments', id));
      // Sin su archivo, la nota lo enseña como no disponible.
      try {
        if (await archivo.length() > Adjunto.maximoBytes) {
          throw const FormatException('El archivo supera el límite de 100 MB.');
        }
        adjuntos.add(
          Adjunto.desdeJson(metadatos, bytes: await archivo.readAsBytes()),
        );
      } catch (_) {
        _ignorados.add(p.join('attachments', id));
        continue;
      }
      _adjuntosGuardados.add(id);
    }
    return Boveda.desdeJson(
      {...opciones, 'notes': notas.map((n) => n.aJson()).toList()},
      adjuntosCargados: adjuntos,
      historialCargado: await _cargarHistorial(),
      archivosIgnorados: [
        for (final ruta in _ignorados) p.join(directorio.path, ruta),
      ],
    );
  }

  /// Archivos de la última carga que no se pudieron leer, relativos a la
  /// carpeta de la bóveda.
  final Set<String> _ignorados = {};

  /// Las dos copias son la misma nota salvo la fecha de modificación.
  static bool _soloCambiaLaFecha(String fuente, Nota nota) {
    try {
      final otra = _leerNota(fuente);
      return otra.titulo == nota.titulo &&
          otra.contenido == nota.contenido &&
          otra.carpeta == nota.carpeta &&
          otra.espacio == nota.espacio;
    } catch (_) {
      return false;
    }
  }

  /// Ruta del archivo de una nota en esta carpeta, si está en ella.
  String? rutaNota(String id) => switch (_rutas[id]) {
    null => null,
    final ruta => p.joinAll([directorio.path, ...ruta.split('/')]),
  };

  File _archivo(String ruta) =>
      File(p.joinAll([directorio.path, ...ruta.split('/')]));

  static Nota _leerNota(String fuente) {
    final normalizado = fuente.replaceAll('\r\n', '\n');
    final header = RegExp(r'^---\n([\s\S]*?)\n---\n').firstMatch(normalizado);
    if (header == null) {
      throw const FormatException('Metadatos de nota no válidos.');
    }
    final metadatos = loadYaml(header[1]!);
    return Nota.desdeJson({
      ...Map<String, dynamic>.from(metadatos as Map),
      'content': normalizado.substring(header.end),
    });
  }

  /// Un historial ilegible no debe impedir abrir las notas.
  Future<Map<String, List<VersionNota>>> _cargarHistorial() async {
    final carpeta = Directory(p.join(directorio.path, 'history'));
    if (!await carpeta.exists()) return {};
    final historial = <String, List<VersionNota>>{};
    await for (final archivo in carpeta.list(followLinks: false)) {
      if (archivo is! File || p.extension(archivo.path) != '.json') continue;
      final id = p.basenameWithoutExtension(archivo.path);
      try {
        historial[id] = VersionNota.lista(
          jsonDecode(await archivo.readAsString()) as List,
        );
        _historialGuardado[id] = historial[id]!;
      } catch (_) {
        continue;
      }
    }
    return historial;
  }

  /// Con [retirarSobrantes] se borran los binarios de los adjuntos que ya no
  /// están en la bóveda, como los liberados en Almacenamiento. Una bóveda
  /// repartida los retira ella misma cuando todas sus carpetas están escritas.
  @override
  Future<void> guardar(Boveda boveda, {bool retirarSobrantes = true}) async {
    await _comprobarExistente();
    await directorio.create(recursive: true);
    // Publicar los binarios antes que las referencias de las notas.
    if (boveda.adjuntos.isNotEmpty) {
      final carpeta = await Directory(p.join(directorio.path, 'attachments'))
          .create(recursive: true);
      for (final adjunto in boveda.adjuntos) {
        if (_adjuntosGuardados.contains(adjunto.id)) continue;
        final archivo = File(p.join(carpeta.path, adjunto.id));
        final temporal = File('${archivo.path}.tmp');
        await temporal.writeAsBytes(adjunto.bytes, flush: true);
        await temporal.rename(archivo.path);
        _adjuntosGuardados.add(adjunto.id);
      }
    }
    // Las versiones anteriores se aseguran antes de sustituir las notas.
    if (boveda.historial.isNotEmpty) {
      final carpeta = await Directory(p.join(directorio.path, 'history'))
          .create(recursive: true);
      for (final entrada in boveda.historial.entries) {
        if (identical(_historialGuardado[entrada.key], entrada.value)) continue;
        if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(entrada.key)) {
          throw const FormatException('Identificador de nota no válido.');
        }
        await _escribirAtomico(
          File(p.join(carpeta.path, '${entrada.key}.json')),
          jsonEncode(entrada.value.map((v) => v.aJson()).toList()),
        );
        _historialGuardado[entrada.key] = entrada.value;
      }
    }
    // Primero la marca de formato y las eliminaciones: una versión anterior
    // ya no abre la bóveda mientras se ordenan sus archivos.
    final opciones = const JsonEncoder.withIndent('  ').convert({
      ...boveda.aJson(
        incluirNotas: false,
        incluirDatosAdjuntos: false,
        incluirHistorial: false,
      ),
      'version': formatoCarpetas,
    });
    if (opciones != _opcionesGuardadas) {
      await _escribirAtomico(
        File(p.join(directorio.path, 'workspace.json')),
        opciones,
      );
      _opcionesGuardadas = opciones;
    }
    nueva = false;
    // Después de anotar la eliminación, para que un corte no las recupere.
    for (final id in boveda.purgadas.keys) {
      final ruta = _rutas.remove(id);
      if (ruta != null) await _borrar(_archivo(ruta));
      _archivosGuardados.remove(id);
      _notasEscritas.remove(id);
      if (_historialGuardado.containsKey(id)) {
        await _borrar(File(p.join(directorio.path, 'history', '$id.json')));
        _historialGuardado.remove(id);
      }
    }
    for (final ruta in _sobrantes) {
      await _borrar(_archivo(ruta));
    }
    _sobrantes.clear();
    await _colocarNotas(boveda);
    // Ya no figuran en workspace.json: nada volverá a cargarlos.
    if (retirarSobrantes) {
      final vigentes = {for (final adjunto in boveda.adjuntos) adjunto.id};
      await retirar(
        notas: const {},
        adjuntos: _adjuntosGuardados.difference(vigentes),
      );
    }
  }

  /// Retira del disco lo que ha pasado a guardarse en otra carpeta.
  Future<void> retirar({
    required Set<String> notas,
    required Set<String> adjuntos,
  }) async {
    for (final id in _rutas.keys.where(notas.contains).toList()) {
      await _borrar(_archivo(_rutas.remove(id)!));
      _archivosGuardados.remove(id);
      _notasEscritas.remove(id);
    }
    if (notas.isNotEmpty) await _retirarCarpetasVacias(const {});
    for (final id in _historialGuardado.keys.where(notas.contains).toList()) {
      await _borrar(File(p.join(directorio.path, 'history', '$id.json')));
      _historialGuardado.remove(id);
    }
    for (final id in _adjuntosGuardados.where(adjuntos.contains).toList()) {
      await _borrar(File(p.join(directorio.path, 'attachments', id)));
      _adjuntosGuardados.remove(id);
    }
  }

  /// Escribe las notas que han cambiado y lleva cada archivo a su ruta. Un
  /// archivo nunca se borra antes de que su sustituto esté escrito.
  Future<void> _colocarNotas(Boveda boveda) async {
    final enBoveda = {for (final nota in boveda.notas) nota.id};
    final destinos = RutasNotas.asignar(
      boveda.notas,
      boveda.espacios,
      actuales: _rutas,
      ocupadas: {
        ..._ignorados.where((r) => r.startsWith('${RutasNotas.raiz}/')),
        // Las que esta carpeta aún tiene pero ya van en otra.
        for (final MapEntry(:key, :value) in _rutas.entries)
          if (!enBoveda.contains(key)) value,
      },
    );
    final ocupantes = {
      for (final MapEntry(:key, :value) in _rutas.entries)
        RutasNotas.clave(value): key,
    };
    for (final nota in boveda.notas) {
      final destino = destinos[nota.id]!;
      final actual = _rutas[nota.id];
      if (actual == destino &&
          identical(_notasEscritas[nota.id], nota) &&
          _archivosGuardados.containsKey(nota.id)) {
        continue;
      }
      if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(nota.id)) {
        throw const FormatException('Identificador de nota no válido.');
      }
      // Los escalares JSON son YAML válido y escapan los títulos del usuario.
      final metadatos = nota
          .aJson(incluirContenido: false)
          .entries
          .map((entry) => '${entry.key}: ${jsonEncode(entry.value)}')
          .join('\n');
      final fuente = '---\n$metadatos\n---\n${nota.contenido}';
      if (actual == destino && _archivosGuardados[nota.id] == fuente) {
        _notasEscritas[nota.id] = nota;
        continue;
      }
      // El sitio lo tiene otra nota que también se va: se aparta antes a un
      // nombre que se sigue leyendo si algo se interrumpe.
      final otra = ocupantes[RutasNotas.clave(destino)];
      if (otra != null && otra != nota.id) {
        final apartada = '${RutasNotas.raiz}/.moviendo-$otra.md';
        await _renombrar(_rutas[otra]!, apartada);
        ocupantes
          ..remove(RutasNotas.clave(_rutas[otra]!))
          ..[RutasNotas.clave(apartada)] = otra;
        _rutas[otra] = apartada;
      }
      var pendienteDeBorrar = actual;
      if (actual != null && actual != destino) {
        // Solo cambian mayúsculas, o se mueve sin cambiar: basta renombrar.
        if (RutasNotas.clave(actual) == RutasNotas.clave(destino) ||
            _archivosGuardados[nota.id] == fuente) {
          await _renombrar(actual, destino);
          pendienteDeBorrar = null;
        }
      }
      if (pendienteDeBorrar == destino) pendienteDeBorrar = null;
      if (_archivosGuardados[nota.id] != fuente ||
          !await _archivo(destino).exists()) {
        await _archivo(destino).parent.create(recursive: true);
        await _escribirAtomico(_archivo(destino), fuente);
      }
      await _marcar(destino);
      if (actual != null && actual != destino) _marcas.remove(actual);
      if (pendienteDeBorrar != null) await _borrar(_archivo(pendienteDeBorrar));
      if (actual != null) ocupantes.remove(RutasNotas.clave(actual));
      ocupantes[RutasNotas.clave(destino)] = nota.id;
      _rutas[nota.id] = destino;
      _archivosGuardados[nota.id] = fuente;
      _notasEscritas[nota.id] = nota;
    }
    await _crearCarpetas(boveda);
  }

  /// El árbol de carpetas de cada espacio con notas aquí, aunque estén vacías.
  Future<void> _crearCarpetas(Boveda boveda) async {
    final espacios = {
      Espacio.idPrincipal,
      for (final nota in boveda.notas) nota.espacio,
    };
    final nombres = RutasNotas.carpetasEspacios(boveda.espacios);
    final carpetas = <String>{
      for (final id in espacios)
        if (nombres[id] case final nombre?)
          for (final carpeta in [
            '',
            ...id == Espacio.idPrincipal
                ? boveda.carpetas
                : boveda.espacios
                          .where((e) => e.id == id)
                          .firstOrNull
                          ?.carpetas ??
                      const <String>[],
          ])
            RutasNotas.carpeta(nombre, carpeta),
      for (final ruta in _rutas.values) p.posix.dirname(ruta),
    };
    // Con sus antecesoras: también se conservan.
    final queridas = <String>{RutasNotas.raiz};
    for (final carpeta in carpetas) {
      for (
        var actual = carpeta;
        actual != RutasNotas.raiz && actual != '.';
        actual = p.posix.dirname(actual)
      ) {
        queridas.add(actual);
      }
    }
    for (final carpeta in carpetas) {
      await Directory(p.joinAll([directorio.path, ...carpeta.split('/')]))
          .create(recursive: true);
    }
    await _retirarCarpetasVacias(queridas);
    _carpetasConocidas.addAll(queridas.difference({RutasNotas.raiz}));
  }

  /// Retira las carpetas de `notes/` que usó esta bóveda y han quedado vacías.
  /// Una carpeta con cualquier otro archivo se queda.
  Future<void> _retirarCarpetasVacias(Set<String> queridas) async {
    final candidatas =
        _carpetasConocidas.where((c) => !queridas.contains(c)).toList()
          // Las más profundas primero.
          ..sort((a, b) => b.length.compareTo(a.length));
    for (final carpeta in candidatas) {
      final directorioVacio = Directory(
        p.joinAll([directorio.path, ...carpeta.split('/')]),
      );
      try {
        if (await directorioVacio.exists() &&
            await directorioVacio.list().isEmpty) {
          await directorioVacio.delete();
        }
        if (!await directorioVacio.exists()) {
          _carpetasConocidas.remove(carpeta);
        }
      } on FileSystemException {
        continue; // Otra aplicación la está usando: se intentará otra vez.
      }
    }
  }

  Future<void> _renombrar(String origen, String destino) async {
    await _archivo(destino).parent.create(recursive: true);
    await _archivo(origen).rename(_archivo(destino).path);
  }

  Future<void> _borrar(File archivo) async {
    if (await archivo.exists()) await archivo.delete();
  }

  Future<void> _escribirAtomico(File destino, String content) async {
    final temporal = File('${destino.path}.tmp');
    await temporal.writeAsString(content, flush: true);
    await temporal.rename(destino.path);
  }

  @override
  Future<void> cerrar() async => _dejarDeVigilar();

  // ---------------------------------------------------------------------
  // Cambios hechos fuera de Notekat.

  /// Fecha y tamaño de cada archivo de nota tal como se leyó o se escribió:
  /// si no cambian, no hace falta volver a leerlo.
  final Map<String, ({DateTime fecha, int tamano})> _marcas = {};

  static ({DateTime fecha, int tamano}) _marca(FileStat estado) =>
      (fecha: estado.modified, tamano: estado.size);

  Future<void> _marcar(String ruta) async {
    try {
      _marcas[ruta] = _marca(await _archivo(ruta).stat());
    } on FileSystemException {
      _marcas.remove(ruta);
    }
  }

  /// Archivos de los que el sistema ha avisado desde la última lectura.
  final Set<String> _tocadas = {};

  /// Ha desaparecido o llegado una carpeta entera: hay que repasarlo todo.
  bool _repasarTodo = false;
  final Map<String, StreamSubscription<FileSystemEvent>> _vigilancias = {};
  StreamController<void>? _avisos;
  Timer? _agrupar;

  /// Espera tras el último aviso: un editor que guarda escribe varias veces.
  static const esperaAvisos = Duration(milliseconds: 400);

  @override
  Stream<void> get avisosDisco => (_avisos ??= StreamController.broadcast(
    onListen: () => unawaited(_vigilar()),
    onCancel: _dejarDeVigilar,
  )).stream;

  String _relativa(String ruta) =>
      p.relative(ruta, from: directorio.path).replaceAll(r'\', '/');

  bool _enNotas(String relativa) =>
      relativa == RutasNotas.raiz || relativa.startsWith('${RutasNotas.raiz}/');

  /// Solo los Markdown de las notas: ni los temporales ni los apartados
  /// durante un traslado, que empiezan por punto.
  static bool _esNota(String relativa) {
    final nombre = p.posix.basename(relativa);
    return nombre.endsWith('.md') && !nombre.startsWith('.');
  }

  /// La vigilancia recursiva no avisa en Linux de lo que pasa en las
  /// subcarpetas: se vigila cada carpeta por separado.
  Future<void> _vigilar() async {
    if (!FileSystemEntity.isWatchSupported) return;
    // La raíz, para ver nacer `notes/` en una bóveda nueva.
    _vigilarCarpeta(directorio.path);
    await _vigilarArbol(p.join(directorio.path, RutasNotas.raiz));
  }

  Future<void> _vigilarArbol(String ruta) async {
    if (_avisos == null || !await Directory(ruta).exists()) return;
    _vigilarCarpeta(ruta);
    try {
      await for (final entrada in Directory(
        ruta,
      ).list(recursive: true, followLinks: false)) {
        if (entrada is Directory) {
          _vigilarCarpeta(entrada.path);
        } else if (entrada is File) {
          // Lo que ya traía una carpeta llegada de golpe.
          final relativa = _relativa(entrada.path);
          if (_esNota(relativa) && !_conocida(relativa)) {
            _tocadas.add(relativa);
            _anunciar();
          }
        }
      }
    } on FileSystemException {
      _repasarTodo = true;
      _anunciar();
    }
  }

  bool _conocida(String relativa) => _rutas.containsValue(relativa);

  void _vigilarCarpeta(String ruta) {
    if (_vigilancias.containsKey(ruta)) return;
    try {
      _vigilancias[ruta] = Directory(ruta).watch().listen(
        _alCambiarDisco,
        onError: (_) => _vigilancias.remove(ruta)?.cancel(),
        onDone: () => _vigilancias.remove(ruta),
      );
    } on FileSystemException {
      // Demasiadas carpetas vigiladas: lo demás se ve al volver a la ventana.
    }
  }

  void _alCambiarDisco(FileSystemEvent evento) {
    final rutas = [
      evento.path,
      if (evento is FileSystemMoveEvent && evento.destination != null)
        evento.destination!,
    ];
    for (final (indice, ruta) in rutas.indexed) {
      final relativa = _relativa(ruta);
      if (!_enNotas(relativa)) continue;
      if (evento.isDirectory) {
        final llega =
            evento is FileSystemCreateEvent ||
            (evento is FileSystemMoveEvent && indice == 1);
        if (llega) {
          unawaited(_vigilarArbol(ruta));
        } else if (evento is FileSystemDeleteEvent ||
            evento is FileSystemMoveEvent) {
          _vigilancias.remove(ruta)?.cancel();
          _repasarTodo = true;
        }
        continue;
      }
      if (_esNota(relativa)) _tocadas.add(relativa);
    }
    _anunciar();
  }

  void _anunciar() {
    if (_tocadas.isEmpty && !_repasarTodo) return;
    _agrupar?.cancel();
    _agrupar = Timer(esperaAvisos, () => _avisos?.add(null));
  }

  void _dejarDeVigilar() {
    _agrupar?.cancel();
    for (final vigilancia in _vigilancias.values) {
      unawaited(vigilancia.cancel());
    }
    _vigilancias.clear();
  }

  /// Compara cada archivo con lo que Notekat leyó o escribió en él: lo que
  /// guarda la propia aplicación no cuenta como cambio.
  @override
  Future<CambiosExternos> leerCambiosExternos({bool completo = false}) async {
    final todo = completo || _repasarTodo;
    final tocadas = {..._tocadas};
    _tocadas.clear();
    _repasarTodo = false;
    if (!todo && tocadas.isEmpty) return const CambiosExternos();
    // Un disco desconectado no ha borrado nada: se mira al volver.
    if (!await File(p.join(directorio.path, 'workspace.json')).exists()) {
      _tocadas.addAll(tocadas);
      return const CambiosExternos();
    }
    final porRuta = {
      for (final MapEntry(:key, :value) in _rutas.entries) value: key,
    };
    final Set<String> presentes;
    final Iterable<String> revisar;
    if (todo) {
      presentes = await _archivosNotas();
      revisar = presentes;
    } else {
      presentes = {
        for (final ruta in {...tocadas, ..._rutas.values})
          if (await _archivo(ruta).exists()) ruta,
      };
      revisar = tocadas.where(presentes.contains);
    }
    final perdidas = {
      for (final MapEntry(:key, :value) in _rutas.entries)
        if (!presentes.contains(value) && (todo || tocadas.contains(value)))
          key,
    };
    final modificadas = <String, Nota>{};
    for (final ruta in revisar.toList()..sort()) {
      final FileStat estado;
      final String fuente;
      try {
        estado = await _archivo(ruta).stat();
        if (estado.type != FileSystemEntityType.file) continue;
        final marca = _marcas[ruta];
        if (marca != null &&
            marca.fecha == estado.modified &&
            marca.tamano == estado.size &&
            porRuta.containsKey(ruta)) {
          continue;
        }
        fuente = await _archivo(ruta).readAsString();
      } on FileSystemException {
        continue;
      } on FormatException {
        // No es texto: se deja como está.
        _ignorados.add(ruta);
        continue;
      }
      _marcas[ruta] = _marca(estado);
      final idRuta = porRuta[ruta];
      if (idRuta != null && fuente == _archivosGuardados[idRuta]) continue;
      Nota nota;
      try {
        nota = _leerNota(fuente);
      } catch (_) {
        // Otro editor ha quitado o estropeado la cabecera: el texto entero
        // es la nota, y la cabecera vuelve al guardarla.
        final anterior = idRuta == null ? null : _archivosGuardados[idRuta];
        Nota? conocida;
        try {
          conocida = anterior == null ? null : _leerNota(anterior);
        } catch (_) {
          conocida = null;
        }
        if (conocida == null) {
          _ignorados.add(ruta);
          continue;
        }
        nota = conocida.copiar(contenido: fuente.replaceAll('\r\n', '\n'));
      }
      _ignorados.remove(ruta);
      final suya = _rutas[nota.id];
      // Una copia del archivo de una nota que sigue en su sitio: no se toca.
      if (suya != null && suya != ruta && presentes.contains(suya)) {
        if (fuente != _archivosGuardados[nota.id]) _ignorados.add(ruta);
        continue;
      }
      perdidas.remove(nota.id);
      final escrita = _archivosGuardados[nota.id];
      _rutas[nota.id] = ruta;
      porRuta[ruta] = nota.id;
      _archivosGuardados[nota.id] = fuente;
      // Movido sin cambiar nada más.
      if (escrita == fuente) continue;
      modificadas[nota.id] = nota.copiar(modificadaEl: estado.modified);
    }
    if (perdidas.isNotEmpty && !todo) {
      // Quizá se ha movido adonde no se vigilaba: se mira todo.
      final resto = await leerCambiosExternos(completo: true);
      return CambiosExternos(
        modificadas: [...modificadas.values, ...resto.modificadas],
        desaparecidas: resto.desaparecidas,
      );
    }
    // Si faltan todas a la vez, lo más probable es que la carpeta no esté
    // disponible (otro programa la está sincronizando, por ejemplo).
    if (perdidas.length > 1 && perdidas.length == _rutas.length) {
      perdidas.clear();
    }
    for (final id in perdidas) {
      _marcas.remove(_rutas.remove(id));
      _archivosGuardados.remove(id);
      _notasEscritas.remove(id);
    }
    return CambiosExternos(
      modificadas: modificadas.values.toList(),
      desaparecidas: perdidas,
    );
  }

  /// Los Markdown de las notas que hay ahora en la carpeta.
  Future<Set<String>> _archivosNotas() async {
    final carpeta = Directory(p.join(directorio.path, RutasNotas.raiz));
    final archivos = <String>{};
    if (!await carpeta.exists()) return archivos;
    await for (final entrada in carpeta.list(
      recursive: true,
      followLinks: false,
    )) {
      final relativa = _relativa(entrada.path);
      if (entrada is File && _esNota(relativa)) archivos.add(relativa);
    }
    return archivos;
  }
}
