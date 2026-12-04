import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'control_escritura.dart';

/// Las pestañas del mismo origen se avisan con un BroadcastChannel. El aviso
/// no lleva datos: quien lo recibe comprueba la revisión en IndexedDB.
class CanalPestanasWeb implements CanalPestanas {
  CanalPestanasWeb._(this._canal) {
    _canal.onmessage = ((web.MessageEvent _) => _avisos.add(null)).toJS;
  }

  /// Sin BroadcastChannel la revisión se sigue comprobando al guardar y al
  /// volver a la pestaña.
  static CanalPestanasWeb? abrir(String nombre) {
    try {
      return CanalPestanasWeb._(web.BroadcastChannel(nombre));
    } catch (_) {
      return null;
    }
  }

  final web.BroadcastChannel _canal;
  final _avisos = StreamController<void>.broadcast();

  @override
  Stream<void> get avisos => _avisos.stream;

  @override
  void avisar() {
    try {
      _canal.postMessage('revision'.toJS);
    } catch (_) {}
  }

  @override
  void cerrar() {
    _canal.close();
    unawaited(_avisos.close());
  }
}
