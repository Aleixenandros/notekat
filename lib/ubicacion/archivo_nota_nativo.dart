import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import '../datos/repositorio_boveda.dart';
import '../datos/repositorio_boveda_nativo.dart';
import '../datos/repositorio_boveda_repartida.dart';
import '../dominio/nota.dart';

bool get puedeMostrarArchivo =>
    Platform.isLinux || Platform.isWindows || Platform.isMacOS;

String? rutaArchivoNota(RepositorioBoveda repositorio, Nota nota) {
  if (!puedeMostrarArchivo) return null;
  final Directory carpeta;
  if (repositorio is RepositorioBovedaRepartida) {
    // Un espacio con carpeta propia guarda allí sus notas.
    carpeta = repositorio.activos.contains(nota.espacio)
        ? repositorio.externos[nota.espacio]!.directorio
        : repositorio.principal.directorio;
  } else if (repositorio is RepositorioBovedaNativo) {
    carpeta = repositorio.directorio;
  } else {
    return null;
  }
  return p.join(carpeta.path, 'notes', '${nota.id}.md');
}

Future<bool> _ejecutar(String programa, List<String> argumentos) async {
  try {
    return (await Process.run(programa, argumentos)).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

Future<bool> mostrarEnCarpeta(String ruta) async {
  if (!await File(ruta).exists()) return false;
  final carpeta = p.dirname(ruta);
  if (Platform.isWindows) {
    // El Explorador devuelve 1 aunque se abra: no sirve para comprobarlo.
    try {
      await Process.run('explorer.exe', ['/select,', ruta]);
      return true;
    } on ProcessException {
      return launchUrl(Uri.directory(carpeta));
    }
  }
  if (Platform.isMacOS) {
    // Con el aislamiento de la tienda, `open` puede no estar permitido.
    if (await _ejecutar('open', ['-R', ruta])) return true;
    return launchUrl(Uri.directory(carpeta));
  }
  // El estándar de freedesktop selecciona el archivo; si el gestor no lo
  // ofrece, se abre la carpeta.
  if (await _ejecutar('dbus-send', [
    '--session',
    '--print-reply',
    '--dest=org.freedesktop.FileManager1',
    '--type=method_call',
    '/org/freedesktop/FileManager1',
    'org.freedesktop.FileManager1.ShowItems',
    'array:string:${Uri.file(ruta)}',
    'string:',
  ])) {
    return true;
  }
  if (await _ejecutar('xdg-open', [carpeta])) return true;
  return launchUrl(Uri.directory(carpeta));
}
