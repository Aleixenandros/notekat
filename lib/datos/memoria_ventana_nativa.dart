import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'repositorio_boveda_nativo.dart';

/// El tamaño de la ventana es de cada equipo: se guarda fuera de la bóveda,
/// y con el portable, junto a él. Que falle nunca impide abrir ni cerrar.
Future<Map<String, dynamic>?> leerVentana() async {
  try {
    final archivo = await _archivo();
    if (!await archivo.exists()) return null;
    return Map<String, dynamic>.from(
      jsonDecode(await archivo.readAsString()) as Map,
    );
  } catch (_) {
    return null;
  }
}

Future<void> guardarVentana(Map<String, dynamic> datos) async {
  try {
    final archivo = await _archivo();
    await archivo.parent.create(recursive: true);
    final temporal = File('${archivo.path}.tmp');
    await temporal.writeAsString(jsonEncode(datos), flush: true);
    await temporal.rename(archivo.path);
  } catch (_) {}
}

Future<File> _archivo() async =>
    File(p.join((await directorioAjustesEquipo()).path, 'ventana.json'));
