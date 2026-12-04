import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../dominio/adjunto.dart';
import '../dominio/nota.dart';
import 'capacidad_compartir_nativa.dart'
    if (dart.library.js_interop) 'capacidad_compartir_web.dart'
    as navegador;

/// La nota como texto para otra aplicación: con su título, que en Notekat se
/// guarda aparte, y con el nombre de cada adjunto en lugar de su identificador.
String textoCompartible(Nota nota, Iterable<Adjunto> adjuntos) {
  var texto = nota.contenido.trim();
  for (final adjunto in adjuntos) {
    final nombre = Uri(path: adjunto.nombre)
        .toString()
        .replaceAll('(', '%28')
        .replaceAll(')', '%29');
    texto = texto.replaceAll('(${adjunto.enlace})', '($nombre)');
  }
  final titulo = nota.titulo.trim();
  final primera = texto
      .split('\n')
      .first
      .replaceFirst(RegExp(r'^#{1,6}\s+'), '')
      .trim();
  // Muchas notas ya empiezan por su título: no se repite.
  if (primera.toLowerCase() == titulo.toLowerCase()) return texto;
  return texto.isEmpty ? '# $titulo' : '# $titulo\n\n$texto';
}

/// Lo que separa una nota de la siguiente al compartir varias: una regla
/// horizontal de Markdown, con líneas en blanco para que no se lea como el
/// subrayado de un título.
const separadorNotas = '\n\n---\n\n';

/// Varias notas como un solo texto, en el orden dado, cada una con su
/// título ([textoCompartible]) y separadas por [separadorNotas].
String textoCompartibleNotas(Iterable<(Nota, Iterable<Adjunto>)> notas) =>
    [for (final (nota, adjuntos) in notas) textoCompartible(nota, adjuntos)]
        .join(separadorNotas);

/// Lo más largo que cabe con garantías en un enlace `mailto:`. Los programas
/// de correo de Windows cortan mucho antes que los demás, y en el navegador
/// no se sabe cuál lo abrirá.
int get maximoCorreo => kIsWeb ? 1800 : 30000;

Uri enlaceCorreo(String asunto, [String cuerpo = '']) => Uri(
  scheme: 'mailto',
  // `Uri` codificaría los espacios como «+», que el correo no entiende.
  query: [
    'subject=${Uri.encodeComponent(asunto)}',
    if (cuerpo.isNotEmpty) 'body=${Uri.encodeComponent(cuerpo)}',
  ].join('&'),
);

/// Salida de una nota hacia otras aplicaciones. Las pruebas ponen la suya.
class Compartidor {
  const Compartidor();
  static Compartidor instancia = const Compartidor();

  /// Si el sistema tiene hoja de compartir. Linux no la tiene, y en la web
  /// depende del navegador.
  bool get conHoja => kIsWeb
      ? navegador.navegadorComparteTexto()
      : defaultTargetPlatform != TargetPlatform.linux;

  /// Si la hoja acepta archivos además de texto.
  bool get conArchivos =>
      kIsWeb ? navegador.navegadorComparteArchivos() : conHoja;

  /// [origen] es el botón pulsado: en iPad y en Mac la hoja sale de él.
  Future<void> texto(
    String texto, {
    required String titulo,
    Rect? origen,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        text: texto,
        title: titulo,
        subject: titulo,
        sharePositionOrigin: origen,
        // Si el navegador se niega, se dice: abrir el correo por sorpresa
        // confunde.
        mailToFallbackEnabled: false,
      ),
    );
  }

  Future<void> archivo(
    String nombre,
    String tipoMime,
    Uint8List bytes, {
    required String titulo,
    Rect? origen,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: tipoMime, name: nombre)],
        fileNameOverrides: [nombre],
        title: titulo,
        subject: titulo,
        sharePositionOrigin: origen,
      ),
    );
  }

  /// Abre un mensaje nuevo en el programa de correo. Falso si no hay ninguno.
  Future<bool> correo(String asunto, [String cuerpo = '']) =>
      launchUrl(enlaceCorreo(asunto, cuerpo));
}
