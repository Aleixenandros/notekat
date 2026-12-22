import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// En el navegador, Ctrl+V lo atiende el propio navegador y no llega como
/// atajo. Su evento de pegado trae el HTML y las imágenes sin pedir permiso.
/// Las imágenes solo se atienden si no hay texto, y el texto lo sigue pegando
/// el navegador si [alPegarHtml] no lo ha pegado ya con su formato. Devuelve la
/// función que deja de escuchar.
void Function() escucharPegado({
  required bool Function() activo,
  required void Function(List<Uint8List> imagenes) alPegarImagenes,
  required bool Function(String html, String plano) alPegarHtml,
}) {
  void manejar(web.Event evento) {
    if (!activo()) return;
    final datos = (evento as web.ClipboardEvent).clipboardData;
    if (datos == null) return;
    final tipos = [for (final tipo in datos.types.toDart) tipo.toDart];
    if (tipos.contains('text/plain')) {
      if (tipos.contains('text/html') &&
          alPegarHtml(
            datos.getData('text/html'),
            datos.getData('text/plain'),
          )) {
        evento.preventDefault();
      }
      return;
    }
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
      alPegarImagenes([
        for (final imagen in imagenes)
          (await imagen.arrayBuffer().toDart).toDart.asUint8List(),
      ]);
    }();
  }

  final oyente = manejar.toJS;
  web.document.addEventListener('paste', oyente, true.toJS);
  return () => web.document.removeEventListener('paste', oyente, true.toJS);
}
