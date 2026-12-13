import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../dominio/adjunto.dart';
import '../dominio/boveda.dart';
import '../dominio/nota.dart';
import 'plan_compartido.dart';
import 'servicio_sincronizacion.dart' show huellaNota;
import 'transporte.dart';

/// La copia compartida como un índice y objetos inmutables (AUD-20). El
/// índice (`notekat-boveda.json`) guarda carpetas, espacios, eliminaciones,
/// plan, los datos de cada adjunto y la huella de cada nota; cada nota y cada
/// adjunto van en su propio objeto, con nombre por su SHA-256. Así una
/// sincronización solo sube y baja lo que ha cambiado.
abstract final class CopiaPorObjetos {
  static const formato = 'objetos';

  /// Notekat 0.9 solo acepta del 1 al 3: rechaza el índice en lugar de
  /// tomarlo por una copia vacía y sobrescribirlo.
  static const version = 4;

  static bool es(Map<String, dynamic> json) => json['formato'] == formato;

  static String nombreNota(String huella) => 'n-$huella';
  static String nombreAdjunto(String id) => 'a-$id';

  static String _huella(List<int> datos) => sha256.convert(datos).toString();

  static Uint8List _datosNota(Nota nota) =>
      Uint8List.fromList(utf8.encode(jsonEncode(nota.aJson())));

  /// Reconstruye la copia remota. Las notas con la misma huella que una de
  /// aquí y los adjuntos que ya están aquí no se descargan; tampoco los de
  /// [omitir] (liberados en este dispositivo), que siguen en el índice. Una
  /// nota que no ha cambiado en la copia desde la última sincronización
  /// ([base]) y sí aquí tampoco: la mezcla se quedaría con la de aquí.
  static Future<CopiaLeida> leer(
    Map<String, dynamic> indice,
    ObjetosSincronizacion objetos, {
    required Iterable<Nota> notasLocales,
    required Iterable<Adjunto> adjuntosLocales,
    Set<String> omitir = const {},
    Map<String, String> base = const {},
  }) async {
    final huellas = <String, String>{
      for (final MapEntry(:key, :value)
          in (indice['notas'] as Map? ?? const {}).entries)
        key as String: value as String,
    };
    final porId = {for (final nota in notasLocales) nota.id: nota};
    final locales = <String, Nota>{
      for (final nota in porId.values) huellaNota(nota): nota,
    };
    final notas = <Map<String, Object?>>[];
    final sinLeer = <String>{};
    var escribir = false;
    for (final MapEntry(key: id, value: huella) in huellas.entries) {
      final local = locales[huella];
      if (local != null && local.id == id) {
        notas.add(local.aJson());
        continue;
      }
      if (porId[id] case final propia? when base[id] == huella) {
        notas.add(propia.aJson());
        sinLeer.add(id);
        escribir = true;
        continue;
      }
      final datos = await objetos.leerObjeto(nombreNota(huella));
      if (datos == null) {
        // Lo ha retirado otro dispositivo que ha escrito después, o se ha
        // perdido. Con la nota de aquí en su lugar la mezcla sigue: si la
        // copia ha cambiado, la escritura choca con la versión nueva y se
        // vuelve a empezar; si no, esta escritura la repara.
        final propia = porId[id];
        if (propia == null) throw CambioRemoto();
        notas.add(propia.aJson());
        escribir = true;
        continue;
      }
      if (_huella(datos) != huella) throw const CopiaRemotaDanada();
      final json = Map<String, dynamic>.from(
        jsonDecode(utf8.decode(datos)) as Map,
      );
      if (json['id'] != id) throw const CopiaRemotaDanada();
      notas.add(json);
    }
    final aqui = {for (final adjunto in adjuntosLocales) adjunto.id: adjunto};
    final referidos = {
      for (final nota in notas)
        ...Nota.desdeJson(Map<String, dynamic>.from(nota)).idsAdjuntos,
    };
    final adjuntos = <Adjunto>[];
    final omitidos = <Map<String, dynamic>>[];
    for (final dato in indice['attachments'] as List? ?? const []) {
      final metadatos = Map<String, dynamic>.from(dato as Map);
      final id = metadatos['id'] as String;
      Adjunto.validarId(id);
      final local = aqui[id];
      if (local != null) {
        adjuntos.add(local);
      } else if (omitir.contains(id) && !referidos.contains(id)) {
        omitidos.add(metadatos);
      } else {
        // El identificador es el SHA-256 del nombre y los datos: si no
        // coinciden, desdeJson lo rechaza.
        adjuntos.add(
          Adjunto.desdeJson(
            metadatos,
            bytes: await _leer(objetos, nombreAdjunto(id)),
          ),
        );
      }
    }
    final boveda = Boveda.desdeJson({
      ...indice,
      'version': 3,
      'notes': notas,
      // Las tareas se comparten aparte, en «plan».
      'tareas': const [],
    }, adjuntosCargados: adjuntos);
    return CopiaLeida(
      boveda,
      escribir: escribir,
      sinLeer: sinLeer,
      omitidos: omitidos,
      objetos: {
        for (final huella in huellas.values) nombreNota(huella),
        for (final dato in indice['attachments'] as List? ?? const [])
          nombreAdjunto((dato as Map)['id'] as String),
      },
      retirados: {
        for (final nombre in indice['retirados'] as List? ?? const [])
          if (nombre is String && nombreObjetoValido(nombre)) nombre,
      },
    );
  }

  /// Un adjunto que falta lo ha retirado otro dispositivo que ha escrito
  /// después: se vuelve a sincronizar sin aplicar nada.
  static Future<Uint8List> _leer(
    ObjetosSincronizacion objetos,
    String nombre,
  ) async => await objetos.leerObjeto(nombre) ?? (throw CambioRemoto());

  /// Sube lo que falta y escribe el índice con la versión leída (si otro se
  /// ha adelantado, falla como siempre). Lo que deja de mencionarse no se
  /// borra todavía: queda en «retirados» y lo borra la escritura siguiente,
  /// para que quien aún lea el índice anterior lo encuentre.
  static Future<String?> escribir(
    TransporteSincronizacion transporte,
    ObjetosSincronizacion objetos, {
    required Boveda compartida,
    required PlanCompartido plan,
    required String? versionAnterior,
    CopiaLeida? anterior,
  }) async {
    final remotos = anterior?.objetos ?? const <String>{};
    final huellas = <String, String>{};
    for (final nota in compartida.notas) {
      // La huella es el SHA-256 de estos mismos datos.
      final huella = huellaNota(nota);
      huellas[nota.id] = huella;
      final nombre = nombreNota(huella);
      if (!remotos.contains(nombre)) {
        await objetos.escribirObjeto(nombre, _datosNota(nota));
      }
    }
    for (final adjunto in compartida.adjuntos) {
      final nombre = nombreAdjunto(adjunto.id);
      if (!remotos.contains(nombre)) {
        await objetos.escribirObjeto(nombre, adjunto.bytes);
      }
    }
    final omitidos = [
      for (final metadatos in anterior?.omitidos ?? const <Map>[])
        if (!compartida.adjuntos.any((a) => a.id == metadatos['id'])) metadatos,
    ];
    final indice = {
      ...compartida.aJson(
        incluirNotas: false,
        incluirDatosAdjuntos: false,
        incluirHistorial: false,
      ),
      'attachments': [
        for (final adjunto in compartida.adjuntos)
          adjunto.aJson(incluirDatos: false),
        ...omitidos,
      ],
    };
    final vigentes = {
      for (final huella in huellas.values) nombreNota(huella),
      for (final adjunto in indice['attachments'] as List)
        nombreAdjunto((adjunto as Map)['id'] as String),
    };
    final retirados = remotos.difference(vigentes);
    final escrita = await transporte.escribir(
      jsonEncode({
        ...indice,
        'version': version,
        'formato': formato,
        'notas': huellas,
        if (retirados.isNotEmpty) 'retirados': retirados.toList()..sort(),
        if (!plan.vacio) 'plan': plan.aJson(),
      }),
      versionAnterior,
    );
    final borrar = (anterior?.retirados ?? const <String>{}).difference(
      vigentes,
    );
    for (final nombre in borrar) {
      try {
        await objetos.borrarObjeto(nombre);
      } catch (_) {
        // Se queda: no estorba y otra sincronización puede retirarlo.
      }
    }
    return escrita;
  }
}

/// Sube los objetos que la copia menciona y le faltan, si este dispositivo los
/// tiene: las notas de [compartida] (cuyo nombre es su huella) y los adjuntos
/// con sus datos. Una nota que nadie tiene en otra versión no se lee nunca
/// al sincronizar, así que su objeto perdido solo se nota en un dispositivo
/// nuevo; esta comprobación lo repone antes. Devuelve cuántos ha subido, o
/// `null` si el destino no sabe listar sus objetos.
Future<int?> repararObjetos(
  ObjetosSincronizacion objetos,
  Boveda compartida,
) async {
  final hay = await objetos.listarObjetos();
  if (hay == null) return null;
  var subidos = 0;
  for (final nota in compartida.notas) {
    final nombre = CopiaPorObjetos.nombreNota(huellaNota(nota));
    if (hay.contains(nombre)) continue;
    await objetos.escribirObjeto(nombre, CopiaPorObjetos._datosNota(nota));
    subidos++;
  }
  for (final adjunto in compartida.adjuntos) {
    final nombre = CopiaPorObjetos.nombreAdjunto(adjunto.id);
    if (hay.contains(nombre)) continue;
    await objetos.escribirObjeto(nombre, adjunto.bytes);
    subidos++;
  }
  return subidos;
}

class CopiaLeida {
  const CopiaLeida(
    this.boveda, {
    this.omitidos = const [],
    this.objetos = const {},
    this.retirados = const {},
    this.escribir = false,
    this.sinLeer = const {},
  });
  final Boveda boveda;

  /// Alguna nota de la copia se ha tomado de aquí sin descargarla (no había
  /// cambiado o faltaba su objeto): hay que escribir aunque parezca igual.
  final bool escribir;

  /// Notas que no han cambiado en la copia desde la última sincronización y
  /// sí aquí: no se han descargado y en [boveda] está la de aquí.
  final Set<String> sinLeer;

  /// Adjuntos del índice que no se han descargado. Siguen en la copia.
  final List<Map<String, dynamic>> omitidos;

  /// Objetos que menciona el índice leído.
  final Set<String> objetos;

  /// Objetos que el índice leído ya no menciona y aún no se han borrado.
  final Set<String> retirados;
}

/// Un objeto no corresponde a lo que dice el índice.
class CopiaRemotaDanada implements Exception {
  const CopiaRemotaDanada();
  @override
  String toString() =>
      'La copia remota está dañada: una nota no coincide con su huella.';
}
