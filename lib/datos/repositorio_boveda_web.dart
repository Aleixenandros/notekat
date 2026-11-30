import 'dart:convert';
import 'dart:typed_data';

import 'package:idb_shim/idb_browser.dart';

import '../dominio/boveda.dart';
import '../dominio/adjunto.dart';
import '../dominio/version_nota.dart';
import 'repositorio_boveda.dart';
import 'ubicacion_boveda.dart';

Future<RepositorioBoveda> crearAlmacenamiento(
  void Function(UbicacionBoveda?) alConocerUbicacion,
) async {
  alConocerUbicacion(null);
  // Mantener el nombre histórico permite reabrir las notas de Glosala.
  // Nunca sustituir silenciosamente el almacenamiento persistente por memoria.
  final baseDatos = await idbFactoryWeb.open(
    'glosala',
    version: 3,
    onUpgradeNeeded: (event) {
      if (event.oldVersion < 1) event.database.createObjectStore('workspace');
      if (event.oldVersion < 2) event.database.createObjectStore('attachments');
      if (event.oldVersion < 3) event.database.createObjectStore('history');
    },
  );
  return RepositorioBovedaWeb(baseDatos);
}

class RepositorioBovedaWeb implements RepositorioBoveda {
  RepositorioBovedaWeb(this.baseDatos);
  final Database baseDatos;
  final Set<String> _adjuntosGuardados = {};
  final Map<String, List<VersionNota>> _historialGuardado = {};

  @override
  String get location => 'IndexedDB · almacenamiento de este navegador';

  @override
  Future<Boveda?> cargar() async {
    final transaccion = baseDatos.transactionList([
      'workspace',
      'attachments',
      'history',
    ], idbModeReadOnly);
    final fuente = await transaccion
        .objectStore('workspace')
        .getObject('vault');
    if (fuente == null) {
      await transaccion.completed;
      return null;
    }
    final json = Map<String, dynamic>.from(jsonDecode(fuente as String) as Map);
    final adjuntos = <Adjunto>[];
    for (final valor in json['attachments'] as List? ?? []) {
      final metadatos = Map<String, dynamic>.from(valor as Map);
      final bytes = await transaccion
          .objectStore('attachments')
          .getObject(metadatos['id']);
      if (bytes is! List<int>) {
        throw const FormatException('Faltan los datos de un adjunto.');
      }
      adjuntos.add(
        Adjunto.desdeJson(metadatos, bytes: Uint8List.fromList(bytes)),
      );
    }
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
      adjuntosCargados: adjuntos,
      historialCargado: historial,
    );
    _historialGuardado.addAll(historial);
    _adjuntosGuardados.addAll(adjuntos.map((a) => a.id));
    return boveda;
  }

  @override
  Future<void> guardar(Boveda boveda) async {
    final transaccion = baseDatos.transactionList([
      'workspace',
      'attachments',
      'history',
    ], idbModeReadWrite);
    final nuevos = boveda.adjuntos
        .where((a) => !_adjuntosGuardados.contains(a.id))
        .toList();
    // Atender también el error de la transacción cuando se agota la cuota.
    final escrituras = <Future<dynamic>>[transaccion.completed];
    for (final adjunto in nuevos) {
      escrituras.add(
        transaccion.objectStore('attachments').put(adjunto.bytes, adjunto.id),
      );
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
    escrituras.add(
      transaccion
          .objectStore('workspace')
          .put(
            jsonEncode(
              boveda.aJson(
                incluirDatosAdjuntos: false,
                incluirHistorial: false,
              ),
            ),
            'vault',
          ),
    );
    await Future.wait(escrituras);
    _adjuntosGuardados.addAll(nuevos.map((a) => a.id));
    _historialGuardado
      ..addEntries(historial)
      ..removeWhere((id, _) => purgadas.contains(id));
  }

  @override
  Future<void> cerrar() async => baseDatos.close();
}
