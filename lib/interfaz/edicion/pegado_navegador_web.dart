import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// En el navegador, Ctrl+V lo atiende el propio navegador y no llega como
/// atajo. Su evento de pegado trae las imágenes sin pedir permiso. Solo se
/// intercepta si no hay texto, que el navegador sigue pegando como siempre.
/// Devuelve la función que deja de escuchar.
void Function() escucharImagenesPegadas({
  required bool Function() activo,
  required void Function(List<Uint8List> imagenes) alPegar,
}) {
  void manejar(web.Event evento) {
    if (!activo()) return;
    final datos = (evento as web.ClipboardEvent).clipboardData;
    if (datos == null) return;
    final tipos = [for (final tipo in datos.types.toDart) tipo.toDart];
    if (tipos.contains('text/plain')) return;
    final archivos = datos.files;
    final imagenes = <web.File>[
      for (var i = 0; i < archivos.length; i++)
        if (archivos.item(i) case final archivo?
            when archivo.type.startsWith('image/'))
          archivo,
    ];
    if (imagenes.isEmpty) return;
    evento.preventDefault();
    () async {
      alPegar([
        for (final imagen in imagenes)
          (await imagen.arrayBuffer().toDart).toDart.asUint8List(),
      ]);
    }();
  }

  final oyente = manejar.toJS;
  web.document.addEventListener('paste', oyente, true.toJS);
  return () => web.document.removeEventListener('paste', oyente, true.toJS);
}
