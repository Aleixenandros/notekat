import 'dart:typed_data';

/// Fuera del navegador, Ctrl+V llega al editor como cualquier atajo: no hay
/// nada que escuchar aparte.
void Function() escucharImagenesPegadas({
  required bool Function() activo,
  required void Function(List<Uint8List> imagenes) alPegar,
}) => () {};
