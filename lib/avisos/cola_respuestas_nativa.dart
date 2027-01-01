import 'dart:io';
import 'dart:isolate';
import 'dart:ui';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Un archivo por respuesta: quien las escribe y quien las lee pueden
/// coincidir, y así ninguno pisa al otro.
abstract final class ColaRespuestas {
  static const _puerto = 'notekat/avisos';

  static Future<Directory> _carpeta() async => Directory(
    p.join((await getApplicationSupportDirectory()).path, 'avisos'),
  );

  /// Apunta una respuesta y, si Notekat está abierta, se lo dice.
  static Future<void> anotar(String respuesta) async {
    final carpeta = await _carpeta();
    await carpeta.create(recursive: true);
    final nombre = DateTime.now().microsecondsSinceEpoch.toString();
    final provisional = File(p.join(carpeta.path, '$nombre.parte'));
    await provisional.writeAsString(respuesta, flush: true);
    await provisional.rename(p.join(carpeta.path, '$nombre.json'));
    IsolateNameServer.lookupPortByName(_puerto)?.send(null);
  }

  static Future<void> _turno = Future.value();

  /// Las apuntadas, de la primera a la última. Dejan de estarlo.
  static Future<List<String>> recoger() {
    // De una en una: dos a la vez aplicarían dos veces la misma respuesta.
    final respuestas = _turno.then((_) => _recoger());
    _turno = respuestas.then((_) {}, onError: (_) {});
    return respuestas;
  }

  static Future<List<String>> _recoger() async {
    final carpeta = await _carpeta();
    if (!await carpeta.exists()) return const [];
    final archivos = [
      await for (final archivo in carpeta.list())
        if (archivo is File && archivo.path.endsWith('.json')) archivo,
    ]..sort((a, b) => a.path.compareTo(b.path));
    final respuestas = <String>[];
    for (final archivo in archivos) {
      respuestas.add(await archivo.readAsString());
      await archivo.delete();
    }
    return respuestas;
  }

  /// Avisa de cada respuesta nueva hasta que se llame a lo que devuelve.
  static void Function() escuchar(void Function() alLlegar) {
    final puerto = ReceivePort()..listen((_) => alLlegar());
    IsolateNameServer.removePortNameMapping(_puerto);
    IsolateNameServer.registerPortWithName(puerto.sendPort, _puerto);
    return () {
      // Otra bóveda puede haberlo registrado ya para ella.
      if (IsolateNameServer.lookupPortByName(_puerto) == puerto.sendPort) {
        IsolateNameServer.removePortNameMapping(_puerto);
      }
      puerto.close();
    };
  }
}
