import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';

import '../actualizaciones/servicio_actualizaciones.dart'
    show versionAplicacion;
import '../dominio/adjunto.dart';
import '../dominio/boveda.dart';
import '../dominio/espacio.dart';
import '../dominio/evento_calendario.dart';
import '../dominio/proyecto.dart';
import '../dominio/tarea.dart';
import '../dominio/version_nota.dart';
import 'controlador_boveda.dart';

/// Problema al crear, leer o restaurar una copia. [clave] es un texto
/// traducible con t() y [valores] rellena sus marcadores.
class FalloCopiaSeguridad implements Exception {
  const FalloCopiaSeguridad(this.clave, [this.valores = const {}]);
  final String clave;
  final Map<String, Object> valores;

  @override
  String toString() => valores.entries.fold(
    clave,
    (texto, e) => texto.replaceAll('{${e.key}}', '${e.value}'),
  );
}

/// Copia de seguridad completa de la bóveda: un ZIP con `manifiesto.json`,
/// `boveda.json` (notas, papelera, carpetas, espacios, plan, historial y
/// preferencias sin datos de acceso) y cada adjunto en `adjuntos/<id>`. El
/// manifiesto anota la suma SHA-256 y el tamaño de cada entrada, de modo que
/// una copia alterada se rechaza antes de tocar nada.
class CopiaSeguridad {
  const CopiaSeguridad({
    required this.boveda,
    required this.fecha,
    required this.versionNotekat,
  });

  static const formato = 'notekat-copia-seguridad';

  /// Versión del formato del archivo, no de la aplicación.
  static const version = 1;
  static const archivoManifiesto = 'manifiesto.json';
  static const archivoBoveda = 'boveda.json';
  static const carpetaAdjuntos = 'adjuntos/';

  /// Lo que cabe en una bóveda más holgura para el texto: protege de un ZIP
  /// que se descomprime en algo desmesurado.
  static const maximoBytes = Adjunto.maximoBovedaBytes + 256 * 1024 * 1024;

  final Boveda boveda;
  final DateTime fecha;
  final String versionNotekat;

  Map<String, int> get recuentos => recuentosDe(boveda);

  static String nombreArchivo(DateTime fecha) {
    String dos(int n) => n.toString().padLeft(2, '0');
    return 'notekat-copia-${fecha.year}-${dos(fecha.month)}-${dos(fecha.day)}'
        '-${dos(fecha.hour)}${dos(fecha.minute)}.zip';
  }

  /// Preferencias que nunca salen del dispositivo: datos de acceso a las
  /// cuentas (la dirección WebDAV puede llevar usuario y contraseña) y el
  /// estado de la sincronización, que restaurado fuera de su momento haría
  /// creer que lo cambiado después se ha borrado. Las contraseñas y permisos
  /// viven en el almacén seguro del sistema, fuera de la bóveda.
  static bool esPreferenciaPrivada(String clave) =>
      _privadas.contains(clave) ||
      clave.startsWith('sync_token_') ||
      clave.startsWith('base_calendario_') ||
      clave.contains('base_sincronizacion_') ||
      _pareceSecreto.hasMatch(clave);

  static const _privadas = {
    'webdav_url',
    'webdav_usuario',
    'webdav_acceso',
    // Guarda la dirección para la que se aceptó HTTP sin cifrar.
    'webdav_http_permitido',
    'google_drive_correo',
    'google_drive_permiso',
    'cal_google_id',
    'cal_google_nombre',
    'ultima_sincronizacion',
    'ultima_sincronizacion_destino',
    'ultima_sincronizacion_calendario',
  };
  static final _pareceSecreto = RegExp(
    'token|contrasena|contraseña|password|secret|credencial',
    caseSensitive: false,
  );

  static Map<String, dynamic> preferenciasPublicas(
    Map<String, dynamic> preferencias,
  ) => {
    for (final entrada in preferencias.entries)
      if (!esPreferenciaPrivada(entrada.key)) entrada.key: entrada.value,
  };

  static Map<String, int> recuentosDe(Boveda boveda) {
    int tareas(Iterable<Tarea> lista) =>
        lista.fold(0, (total, t) => total + 1 + tareas(t.subtareas));
    return {
      'notas': boveda.notas.where((n) => !n.eliminada).length,
      'papelera': boveda.notas.where((n) => n.eliminada).length,
      'espacios': {
        Espacio.idPrincipal,
        ...boveda.espacios.map((e) => e.id),
      }.length,
      'carpetas': boveda.espacios
          .where((e) => e.id != Espacio.idPrincipal)
          .fold(boveda.carpetas.length, (n, e) => n + e.carpetas.length),
      'tareas': tareas(boveda.tareas),
      'proyectos': boveda.proyectos.length,
      'hitos': boveda.hitos.length,
      'eventos': boveda.eventos.length,
      'versiones': boveda.historial.values.fold(0, (n, l) => n + l.length),
      'adjuntos': boveda.adjuntos.length,
    };
  }

  /// Empaqueta [boveda] (normalmente `controlador.instantanea`).
  static Uint8List crear(Boveda boveda, {DateTime? fecha}) {
    final limpia = Boveda(
      notas: boveda.notas,
      carpetas: boveda.carpetas,
      idSeleccionada: boveda.idSeleccionada,
      modoOscuro: boveda.modoOscuro,
      tareas: boveda.tareas,
      eventos: boveda.eventos,
      proyectos: boveda.proyectos,
      hitos: boveda.hitos,
      planEliminado: boveda.planEliminado,
      // Las pestañas abiertas son de la sesión de este dispositivo.
      preferencias: preferenciasPublicas(boveda.preferencias)
        ..remove('pestanas'),
      adjuntos: boveda.adjuntos,
      historial: boveda.historial,
      espacios: boveda.espacios,
      purgadas: boveda.purgadas,
    );
    final entradas = <String, List<int>>{
      archivoBoveda: utf8.encode(
        jsonEncode(limpia.aJson(incluirDatosAdjuntos: false)),
      ),
      for (final adjunto in limpia.adjuntos)
        '$carpetaAdjuntos${adjunto.id}': adjunto.bytes,
    };
    final manifiesto = {
      'formato': formato,
      'version': version,
      'aplicacion': versionAplicacion,
      'fecha': (fecha ?? DateTime.now()).toUtc().toIso8601String(),
      'recuentos': recuentosDe(limpia),
      'entradas': {
        for (final entrada in entradas.entries)
          entrada.key: {
            'sha256': sha256.convert(entrada.value).toString(),
            'bytes': entrada.value.length,
          },
      },
    };
    final zip = Archive()
      ..addFile(
        ArchiveFile.string(
          archivoManifiesto,
          const JsonEncoder.withIndent('  ').convert(manifiesto),
        ),
      );
    for (final entrada in entradas.entries) {
      zip.addFile(ArchiveFile.bytes(entrada.key, entrada.value));
    }
    return ZipEncoder().encodeBytes(zip);
  }

  /// Comprueba el archivo entero antes de devolver nada: formato, versión,
  /// sumas de cada entrada y que el contenido coincida con los recuentos.
  /// Lanza [FalloCopiaSeguridad] con el problema concreto.
  static CopiaSeguridad leer(Uint8List bytes) {
    const ajeno = 'El archivo no es una copia de seguridad de Notekat.';
    if (bytes.length < 4 || bytes[0] != 0x50 || bytes[1] != 0x4B) {
      throw const FalloCopiaSeguridad(ajeno);
    }
    final Archive zip;
    try {
      zip = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const FalloCopiaSeguridad(
        'El archivo ZIP está dañado y no se puede abrir.',
      );
    }
    final archivos = {
      for (final archivo in zip.files)
        if (archivo.isFile) archivo.name: archivo,
    };
    final declarado = archivos.values.fold<int>(0, (n, a) => n + a.size);
    if (declarado > maximoBytes) {
      throw const FalloCopiaSeguridad(
        'La copia ocupa más de lo que admite una bóveda.',
      );
    }
    Uint8List extraer(String nombre) {
      final archivo = archivos[nombre];
      if (archivo == null) {
        throw FalloCopiaSeguridad('Falta {archivo} en la copia.', {
          'archivo': nombre,
        });
      }
      try {
        final datos = archivo.readBytes() ?? Uint8List(0);
        final crc = archivo.crc32;
        if (crc != null && getCrc32(datos) != crc) {
          throw const FormatException();
        }
        return datos;
      } catch (_) {
        throw FalloCopiaSeguridad(
          'La entrada {archivo} de la copia está dañada.',
          {'archivo': nombre},
        );
      }
    }

    if (!archivos.containsKey(archivoManifiesto)) {
      throw const FalloCopiaSeguridad(
        'Falta el manifiesto: el archivo no es una copia de seguridad de Notekat.',
      );
    }
    final Map<String, dynamic> manifiesto;
    try {
      manifiesto = Map<String, dynamic>.from(
        jsonDecode(utf8.decode(extraer(archivoManifiesto))) as Map,
      );
    } on FalloCopiaSeguridad {
      rethrow;
    } catch (_) {
      throw const FalloCopiaSeguridad('El manifiesto de la copia está dañado.');
    }
    if (manifiesto['formato'] != formato) {
      throw const FalloCopiaSeguridad(ajeno);
    }
    final versionArchivo = manifiesto['version'];
    if (versionArchivo is! int || versionArchivo < 1) {
      throw const FalloCopiaSeguridad('El manifiesto de la copia está dañado.');
    }
    if (versionArchivo > version) {
      throw FalloCopiaSeguridad(
        'La copia usa un formato más reciente ({version}). Actualiza Notekat para restaurarla.',
        {'version': versionArchivo},
      );
    }
    final DateTime fecha;
    final Map<String, dynamic> entradas;
    final Map<String, dynamic> recuentos;
    try {
      fecha = DateTime.parse(manifiesto['fecha'] as String);
      entradas = Map<String, dynamic>.from(manifiesto['entradas'] as Map);
      recuentos = Map<String, dynamic>.from(manifiesto['recuentos'] as Map);
    } catch (_) {
      throw const FalloCopiaSeguridad('El manifiesto de la copia está dañado.');
    }
    for (final nombre in archivos.keys) {
      if (nombre != archivoManifiesto && !entradas.containsKey(nombre)) {
        throw FalloCopiaSeguridad(
          'La copia contiene {archivo}, que no figura en el manifiesto.',
          {'archivo': nombre},
        );
      }
    }
    final contenido = <String, Uint8List>{};
    for (final MapEntry(key: nombre, value: ficha) in entradas.entries) {
      final datos = extraer(nombre);
      if (ficha is! Map ||
          ficha['bytes'] != datos.length ||
          ficha['sha256'] != sha256.convert(datos).toString()) {
        throw FalloCopiaSeguridad(
          'La suma de comprobación de {archivo} no coincide: la copia está dañada.',
          {'archivo': nombre},
        );
      }
      contenido[nombre] = datos;
    }
    final datosBoveda = contenido[archivoBoveda];
    if (datosBoveda == null) {
      throw FalloCopiaSeguridad('Falta {archivo} en la copia.', {
        'archivo': archivoBoveda,
      });
    }
    final Boveda boveda;
    try {
      final json = Map<String, dynamic>.from(
        jsonDecode(utf8.decode(datosBoveda)) as Map,
      );
      final adjuntos = <Adjunto>[];
      for (final dato in json['attachments'] as List? ?? const []) {
        final ficha = Map<String, dynamic>.from(dato as Map);
        final id = ficha['id'] as String;
        Adjunto.validarId(id);
        final bytes = contenido['$carpetaAdjuntos$id'];
        if (bytes == null) {
          throw FalloCopiaSeguridad('Falta {archivo} en la copia.', {
            'archivo': '$carpetaAdjuntos$id',
          });
        }
        adjuntos.add(Adjunto.desdeJson(ficha, bytes: bytes));
      }
      boveda = Boveda.desdeJson(json, adjuntosCargados: adjuntos);
    } on FalloCopiaSeguridad {
      rethrow;
    } catch (error) {
      throw FalloCopiaSeguridad(
        'El contenido de la copia no es válido: {detalle}',
        {'detalle': error is FormatException ? error.message : '$error'},
      );
    }
    final reales = recuentosDe(boveda);
    if (reales.entries.any((e) => recuentos[e.key] != e.value)) {
      throw const FalloCopiaSeguridad(
        'El contenido de la copia no coincide con su manifiesto.',
      );
    }
    return CopiaSeguridad(
      boveda: boveda,
      fecha: fecha,
      versionNotekat: manifiesto['aplicacion'] as String? ?? '',
    );
  }

  /// Igual que [leer], pero devuelve el fallo en vez de lanzarlo, para poder
  /// leer en otro hilo sin depender de cómo viajan las excepciones.
  static (CopiaSeguridad?, FalloCopiaSeguridad?) leerSinLanzar(
    Uint8List bytes,
  ) {
    try {
      return (leer(bytes), null);
    } on FalloCopiaSeguridad catch (fallo) {
      return (null, fallo);
    }
  }
}

/// Añade [copia] a [actual] sin borrar nada de lo que hay ahora:
///
/// * Lo que solo está en la bóveda actual se queda como está.
/// * Lo que solo está en la copia se añade, también lo eliminado después de
///   hacerla: deja de constar como borrado y se fecha ahora para que la
///   sincronización no vuelva a retirarlo.
/// * Si algo está en las dos, se recupera la versión de la copia. El texto
///   actual de una nota pasa a su historial, así que también se puede volver.
/// * Preferencias, tema y nota abierta siguen siendo los de este dispositivo;
///   de la copia solo se toman las preferencias que aquí no existen.
Boveda fusionarCopia(Boveda actual, Boveda copia, {required DateTime ahora}) {
  final purgadas = {...copia.purgadas, ...actual.purgadas};
  final eliminado = {...copia.planEliminado, ...actual.planEliminado};

  // Notas, con su historial.
  final notas = {for (final nota in actual.notas) nota.id: nota};
  final historial = <String, List<VersionNota>>{};
  void anotar(String id, Iterable<VersionNota> versiones) => historial.update(
    id,
    (lista) => [...lista, ...versiones],
    ifAbsent: () => [...versiones],
  );
  actual.historial.forEach(anotar);
  copia.historial.forEach(anotar);
  for (final nota in copia.notas) {
    final previa = notas[nota.id];
    var restaurada = nota;
    if (purgadas.remove(nota.id) != null) {
      restaurada = nota.copiar(modificadaEl: ahora);
    }
    if (previa != null &&
        previa.contenido != nota.contenido &&
        previa.contenido.trim().isNotEmpty) {
      anotar(nota.id, [
        VersionNota(
          fecha: previa.modificadaEl,
          titulo: previa.titulo,
          contenido: previa.contenido,
        ),
      ]);
    }
    notas[nota.id] = restaurada;
  }
  final historialFinal = <String, List<VersionNota>>{};
  historial.forEach((id, versiones) {
    if (!notas.containsKey(id)) return;
    final vistas = <String>{};
    final unicas = [
      for (final v in versiones)
        if (vistas.add(
          '${v.fecha.toUtc().toIso8601String()}\u0000${v.contenido}',
        ))
          v,
    ]..sort((a, b) => b.fecha.compareTo(a.fecha));
    historialFinal[id] = unicas.take(VersionNota.maximo).toList();
  });

  // Adjuntos.
  final adjuntos = {
    for (final adjunto in actual.adjuntos) adjunto.id: adjunto,
    for (final adjunto in copia.adjuntos) adjunto.id: adjunto,
  };
  ControladorBoveda.validarTamanoAdjuntos(adjuntos.values);

  // Espacios y carpetas: se conserva el nombre y el icono de los que ya hay.
  List<String> unir(List<String> a, List<String> b) => [
    ...{...a, ...b},
  ];
  final espacios = {for (final e in actual.espacios) e.id: e};
  for (final espacio in copia.espacios) {
    final previo = espacios[espacio.id];
    espacios[espacio.id] = previo == null
        ? espacio
        : Espacio(
            id: previo.id,
            nombre: previo.nombre,
            icono: previo.icono,
            color: previo.color.isNotEmpty ? previo.color : espacio.color,
            coloresCarpetas: {
              ...espacio.coloresCarpetas,
              ...previo.coloresCarpetas,
            },
            carpetas: unir(previo.carpetas, espacio.carpetas),
          );
  }

  // Tareas: una tarea con sus subtareas va entera. Si alguna de ellas cuelga
  // ahora de otra tarea, se deja la estructura actual para no duplicarla.
  Iterable<String> idsDe(Tarea tarea) sync* {
    yield tarea.id;
    for (final sub in tarea.subtareas) {
      yield* idsDe(sub);
    }
  }

  Tarea revivir(Tarea tarea) {
    final borrada = eliminado.remove('t:${tarea.id}') != null;
    return tarea.copiar(
      subtareas: tarea.subtareas.map(revivir).toList(),
      modificadaEl: borrada ? ahora : null,
    );
  }

  final tareas = List.of(actual.tareas);
  final raiz = {
    for (final tarea in tareas)
      for (final id in idsDe(tarea)) id: tarea.id,
  };
  for (final tarea in copia.tareas) {
    final propios = idsDe(tarea).toList();
    if (propios.any((id) => raiz[id] != null && raiz[id] != tarea.id)) {
      continue;
    }
    final indice = tareas.indexWhere((t) => t.id == tarea.id);
    if (indice >= 0) {
      for (final id in idsDe(tareas[indice])) {
        raiz.remove(id);
      }
    }
    final restaurada = revivir(tarea);
    if (indice >= 0) {
      tareas[indice] = restaurada;
    } else {
      tareas.add(restaurada);
    }
    for (final id in propios) {
      raiz[id] = tarea.id;
    }
  }

  List<T> unirPorId<T>(
    List<T> actuales,
    List<T> copiados,
    String Function(T) id,
    T Function(T) restaurar,
  ) {
    final todos = {for (final e in actuales) id(e): e};
    for (final e in copiados) {
      todos[id(e)] = restaurar(e);
    }
    return todos.values.toList();
  }

  final proyectos = unirPorId<Proyecto>(
    actual.proyectos,
    copia.proyectos,
    (p) => p.id,
    (p) => eliminado.remove('p:${p.id}') != null
        ? p.copiar(modificadoEl: ahora)
        : p,
  );
  final hitos = unirPorId<Hito>(
    actual.hitos,
    copia.hitos,
    (h) => h.id,
    (h) => eliminado.remove('h:${h.id}') != null
        ? h.copiar(modificadoEl: ahora)
        : h,
  );
  final eventos = unirPorId<EventoCalendario>(
    actual.eventos,
    copia.eventos,
    (e) => e.id,
    (e) => e,
  );

  // Lo que existe no puede constar a la vez como borrado.
  final presentes = {
    for (final tarea in tareas) ...idsDe(tarea).map((id) => 't:$id'),
    ...proyectos.map((p) => 'p:${p.id}'),
    ...hitos.map((h) => 'h:${h.id}'),
  };
  eliminado.removeWhere((clave, _) => presentes.contains(clave));

  return Boveda(
    notas: notas.values.toList(),
    carpetas: unir(actual.carpetas, copia.carpetas),
    espacios: espacios.values.toList(),
    purgadas: purgadas..removeWhere((id, _) => notas.containsKey(id)),
    historial: historialFinal,
    adjuntos: adjuntos.values.toList(),
    tareas: tareas,
    proyectos: proyectos,
    hitos: hitos,
    eventos: eventos,
    planEliminado: eliminado,
    preferencias: {
      ...CopiaSeguridad.preferenciasPublicas(copia.preferencias)
        ..remove('pestanas')
        ..remove('espacio_activo'),
      ...actual.preferencias,
    },
    idSeleccionada: actual.idSeleccionada,
    modoOscuro: actual.modoOscuro,
  );
}

/// Restaura [copia] en la bóveda de [controlador] fusionándola con lo que
/// hay (ver [fusionarCopia]) con [ControladorBoveda.sustituirBoveda]: primero
/// se guarda lo pendiente; si la escritura falla se vuelve a guardar la
/// bóveda anterior. Después se relee del disco y se comprueba que están todas
/// las notas de la copia.
Future<void> restaurarCopia(
  ControladorBoveda controlador,
  CopiaSeguridad copia, {
  DateTime Function() reloj = DateTime.now,
}) async {
  if (controlador.hayEspaciosNoDisponibles) {
    throw const FalloCopiaSeguridad(
      'Hay espacios cuya carpeta no está disponible. Conéctala antes de crear o restaurar una copia.',
    );
  }
  try {
    // Con el turno de guardado tomado: ningún guardado automático puede
    // escribir la bóveda anterior encima de la restaurada.
    await controlador.sustituirBoveda(
      (anterior) => fusionarCopia(anterior, copia.boveda, ahora: reloj()),
    );
  } on StateError {
    throw const FalloCopiaSeguridad(
      'No se han podido guardar los cambios pendientes. No se ha restaurado nada.',
    );
  }
  if (!controlador.cargada ||
      controlador.errorLectura != null ||
      copia.boveda.notas.any((n) => controlador.notaPorId(n.id) == null)) {
    throw const FalloCopiaSeguridad(
      'La restauración no se ha completado. Vuelve a intentarlo.',
    );
  }
}
