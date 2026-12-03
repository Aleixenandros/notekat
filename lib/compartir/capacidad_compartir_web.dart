import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

/// Solo algunos navegadores tienen hoja de compartir, y menos aún aceptan
/// archivos: se pregunta al propio navegador.
bool navegadorComparteTexto() => _admite(web.ShareData(text: 'a', title: 'a'));

bool navegadorComparteArchivos() => _admite(
  web.ShareData(
    files: [
      web.File(
        ['a'.toJS].toJS,
        'a.pdf',
        web.FilePropertyBag(type: 'application/pdf'),
      ),
    ].toJS,
  ),
);

bool _admite(web.ShareData datos) {
  final navegador = web.window.navigator;
  if (!navegador.has('share') || !navegador.has('canShare')) return false;
  try {
    return navegador.canShare(datos);
  } catch (_) {
    return false;
  }
}
