import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:yaml/yaml.dart';

import '../dominio/nota.dart';
import '../dominio/boveda.dart';
import '../dominio/adjunto.dart';
import '../dominio/version_nota.dart';
import 'repositorio_boveda.dart';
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

/// Cada nota es un documento Markdown independiente con metadatos YAML.
/// Las notas eliminadas se conservan en la papelera y pueden restaurarse.
class RepositorioBovedaNativo implements RepositorioBoveda {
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

  final Map<String, String> _archivosGuardados = {};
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
    final carpetaNotas = Directory(p.join(directorio.path, 'notes'));
    final notas = <Nota>[];
    final purgadas = (opciones['purged'] as Map? ?? {}).keys.toSet();
    _ignorados.clear();
    if (await carpetaNotas.exists()) {
      await for (final entry in carpetaNotas.list(followLinks: false)) {
        if (entry is! File || p.extension(entry.path) != '.md') continue;
        final String fuente;
        final Nota nota;
        // Un archivo ilegible no impide abrir las demás notas. Se deja como
        // está: guardar solo toca los archivos que ha leído.
        try {
          fuente = await entry.readAsString();
          nota = _leerNota(fuente);
        } catch (_) {
          _ignorados.add(p.join('notes', p.basename(entry.path)));
          continue;
        }
        if (p.basenameWithoutExtension(entry.path) != nota.id) {
          _ignorados.add(p.join('notes', p.basename(entry.path)));
          continue;
        }
        _archivosGuardados[nota.id] = fuente;
        // Quedó a medias el borrado: se completa al guardar.
        if (!purgadas.contains(nota.id)) notas.add(nota);
      }
    }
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
    final carpetaNotas = await Directory(p.join(directorio.path, 'notes'))
        .create(recursive: true);
    for (final nota in boveda.notas) {
      // Los escalares JSON son YAML válido y escapan los títulos del usuario.
      final metadatos = nota
          .aJson(incluirContenido: false)
          .entries
          .map((entry) => '${entry.key}: ${jsonEncode(entry.value)}')
          .join('\n');
      final fuente = '---\n$metadatos\n---\n${nota.contenido}';
      if (_archivosGuardados[nota.id] == fuente) continue;
      if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(nota.id)) {
        throw const FormatException('Identificador de nota no válido.');
      }
      // Una nota que no se pudo leer y vuelve, por ejemplo al sincronizar, no
      // sustituye al archivo: este se aparta para revisarlo.
      final ilegible = p.join('notes', '${nota.id}.md');
      if (_ignorados.remove(ilegible)) {
        final archivo = File(p.join(directorio.path, ilegible));
        if (await archivo.exists()) {
          var apartado = '${archivo.path}.danada';
          for (var i = 2; await File(apartado).exists(); i++) {
            apartado = '${archivo.path}.danada-$i';
          }
          await archivo.rename(apartado);
        }
      }
      await _escribirAtomico(
        File(p.join(carpetaNotas.path, '${nota.id}.md')),
        fuente,
      );
      _archivosGuardados[nota.id] = fuente;
    }
    await _escribirAtomico(
      File(p.join(directorio.path, 'workspace.json')),
      const JsonEncoder.withIndent('  ').convert(
        boveda.aJson(
          incluirNotas: false,
          incluirDatosAdjuntos: false,
          incluirHistorial: false,
        ),
      ),
    );
    nueva = false;
    // Después de anotar la eliminación, para que un corte no las recupere.
    for (final id in boveda.purgadas.keys) {
      if (_archivosGuardados.containsKey(id)) {
        await _borrar(File(p.join(carpetaNotas.path, '$id.md')));
        _archivosGuardados.remove(id);
      }
      if (_historialGuardado.containsKey(id)) {
        await _borrar(File(p.join(directorio.path, 'history', '$id.json')));
        _historialGuardado.remove(id);
      }
    }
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
    for (final id in _archivosGuardados.keys.where(notas.contains).toList()) {
      await _borrar(File(p.join(directorio.path, 'notes', '$id.md')));
      _archivosGuardados.remove(id);
    }
    for (final id in _historialGuardado.keys.where(notas.contains).toList()) {
      await _borrar(File(p.join(directorio.path, 'history', '$id.json')));
      _historialGuardado.remove(id);
    }
    for (final id in _adjuntosGuardados.where(adjuntos.contains).toList()) {
      await _borrar(File(p.join(directorio.path, 'attachments', id)));
      _adjuntosGuardados.remove(id);
    }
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
  Future<void> cerrar() async {}
}
