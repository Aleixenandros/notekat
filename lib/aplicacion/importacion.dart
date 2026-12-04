import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../dominio/adjunto.dart';
import '../dominio/nota.dart';
import '../dominio/ruta_carpeta.dart';

/// Un archivo de lo que se importa. [ruta] es relativa, separada por «/», y
/// empieza por la carpeta elegida si se importa una carpeta. Se lee solo si
/// hace falta: una imagen que ninguna nota usa no se abre.
typedef ArchivoOrigen = ({
  String ruta,
  int? tamano,
  Future<Uint8List> Function() leer,
});

/// Por qué un archivo no entra en la bóveda.
enum MotivoOmision {
  /// Ni Markdown, ni texto, ni una imagen.
  formato,

  /// Lleva bytes nulos: es un binario con extensión de texto.
  noEsTexto,

  /// Una nota de más de [maximoBytesTexto] o una imagen de más de 100 MB.
  demasiadoGrande,

  /// Una imagen a la que no apunta ninguna nota.
  imagenSinUso,

  /// El sistema no ha dejado leerlo.
  ilegible,
}

typedef ArchivoOmitido = ({String ruta, MotivoOmision motivo});

/// Extensiones que se convierten en notas.
const extensionesTexto = {'md', 'markdown', 'txt'};

/// Imágenes que se guardan como adjuntos cuando una nota las usa.
const extensionesImagen = {
  'png',
  'jpg',
  'jpeg',
  'gif',
  'webp',
  'svg',
  'bmp',
  'avif',
};

/// Una nota mayor no es un apunte: seguramente no es lo que se quería.
const maximoBytesTexto = 10 * 1024 * 1024;

/// Más archivos que estos sugiere que se ha elegido una carpeta equivocada,
/// como la personal entera.
const maximoArchivosCarpeta = 10000;

/// Se lanza al recorrer una carpeta con más de [maximoArchivosCarpeta].
class CarpetaDemasiadoGrande implements Exception {
  const CarpetaDemasiadoGrande();
}

/// Las carpetas y archivos ocultos («.git», «.obsidian», «.DS_Store») y los
/// restos de macOS en los ZIP no son notas: se saltan sin avisar.
bool esOculto(String nombre) => nombre.startsWith('.') || nombre == '__MACOSX';

String _extension(String ruta) {
  final extension = p.posix.extension(ruta);
  return extension.isEmpty ? '' : extension.substring(1).toLowerCase();
}

/// Barras de Windows a «/», sin partes vacías ni «.».
String normalizarRuta(String ruta) => ruta
    .replaceAll('\\', '/')
    .split('/')
    .where((parte) => parte.isNotEmpty && parte != '.')
    .join('/');

/// El texto de un archivo, con la codificación de la que se ha convertido si
/// no era UTF-8, o nulo si no es texto. Sin BOM.
///
/// Lo que no es UTF-8 válido se lee como Windows-1252, que coincide con
/// Latin-1 en todo lo imprimible y añade comillas tipográficas, «€» y «…»: es
/// lo que suelen guardar los editores antiguos de Windows.
({String texto, String? codificacion})? decodificarTexto(List<int> bytes) {
  if (bytes.length >= 2) {
    final (a, b) = (bytes[0], bytes[1]);
    if ((a == 0xFF && b == 0xFE) || (a == 0xFE && b == 0xFF)) {
      return (
        texto: _utf16(bytes.sublist(2), bigEndian: a == 0xFE),
        codificacion: 'UTF-16',
      );
    }
  }
  final sinBom =
      bytes.length >= 3 &&
          bytes[0] == 0xEF &&
          bytes[1] == 0xBB &&
          bytes[2] == 0xBF
      ? bytes.sublist(3)
      : bytes;
  if (sinBom.contains(0)) return null;
  try {
    return (texto: utf8.decode(sinBom), codificacion: null);
  } on FormatException {
    return (texto: _windows1252(sinBom), codificacion: 'Windows-1252');
  }
}

String _utf16(List<int> bytes, {required bool bigEndian}) {
  final unidades = <int>[
    for (var i = 0; i + 1 < bytes.length; i += 2)
      bigEndian ? bytes[i] << 8 | bytes[i + 1] : bytes[i + 1] << 8 | bytes[i],
  ];
  return String.fromCharCodes(unidades);
}

/// De 0x80 a 0x9F; los cinco huecos de la tabla se quedan como en Latin-1.
const _windows1252Altos = [
  0x20AC, 0x81, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, //
  0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0x8D, 0x017D, 0x8F, //
  0x90, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, //
  0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x9D, 0x017E, 0x0178, //
];

String _windows1252(List<int> bytes) => String.fromCharCodes([
  for (final byte in bytes)
    byte >= 0x80 && byte <= 0x9F ? _windows1252Altos[byte - 0x80] : byte,
]);

/// Una nota leída de un archivo, todavía con sus enlaces originales.
class TextoImportado {
  const TextoImportado(this.ruta, this.texto, {this.codificacion});

  final String ruta;
  final String texto;

  /// De qué se ha convertido; nula si ya era UTF-8.
  final String? codificacion;

  /// El nombre del archivo, sin extensión.
  String get titulo => p.posix.basenameWithoutExtension(ruta);
}

/// Todo lo leído, antes de decidir títulos y carpetas en la bóveda.
class LoteImportacion {
  const LoteImportacion({
    required this.textos,
    this.imagenes = const {},
    this.omitidos = const [],
  });

  final List<TextoImportado> textos;

  /// Las imágenes que usa alguna nota, por su ruta.
  final Map<String, Adjunto> imagenes;
  final List<ArchivoOmitido> omitidos;

  List<TextoImportado> get convertidos =>
      textos.where((texto) => texto.codificacion != null).toList();
}

/// Más superficiales primero: si dos notas se llaman igual, conserva el
/// nombre la que está más arriba.
int _compararRutas(String a, String b) {
  final nivel = '/'.allMatches(a).length.compareTo('/'.allMatches(b).length);
  if (nivel != 0) return nivel;
  final sinMayusculas = a.toLowerCase().compareTo(b.toLowerCase());
  return sinMayusculas != 0 ? sinMayusculas : a.compareTo(b);
}

/// Lee lo necesario de [archivos]: las notas, siempre, y las imágenes solo si
/// alguna nota las usa. Un archivo que falla se omite sin parar el resto.
Future<LoteImportacion> leerLote(Iterable<ArchivoOrigen> archivos) async {
  final textos = <TextoImportado>[];
  final omitidos = <ArchivoOmitido>[];
  final imagenes = <String, ArchivoOrigen>{};
  final ordenados = [
    for (final archivo in archivos)
      if (normalizarRuta(archivo.ruta) case final ruta
          when ruta.isNotEmpty && !ruta.split('/').any(esOculto))
        (ruta: ruta, tamano: archivo.tamano, leer: archivo.leer),
  ]..sort((a, b) => _compararRutas(a.ruta, b.ruta));
  for (final archivo in ordenados) {
    final extension = _extension(archivo.ruta);
    if (extensionesImagen.contains(extension)) {
      imagenes[archivo.ruta] = archivo;
      continue;
    }
    if (!extensionesTexto.contains(extension)) {
      omitidos.add((ruta: archivo.ruta, motivo: MotivoOmision.formato));
      continue;
    }
    if ((archivo.tamano ?? 0) > maximoBytesTexto) {
      omitidos.add((ruta: archivo.ruta, motivo: MotivoOmision.demasiadoGrande));
      continue;
    }
    final Uint8List bytes;
    try {
      bytes = await archivo.leer();
    } catch (_) {
      omitidos.add((ruta: archivo.ruta, motivo: MotivoOmision.ilegible));
      continue;
    }
    if (bytes.length > maximoBytesTexto) {
      omitidos.add((ruta: archivo.ruta, motivo: MotivoOmision.demasiadoGrande));
      continue;
    }
    final leido = decodificarTexto(bytes);
    if (leido == null) {
      omitidos.add((ruta: archivo.ruta, motivo: MotivoOmision.noEsTexto));
      continue;
    }
    textos.add(
      TextoImportado(
        archivo.ruta,
        leido.texto,
        codificacion: leido.codificacion,
      ),
    );
  }
  final indice = _Indice(imagenes.keys);
  final usadas = <String>{
    for (final texto in textos)
      for (final (:destino, :incrustada) in _destinosImagen(texto))
        ?(indice.buscar(texto.ruta, destino) ??
            (incrustada ? indice.porNombre(destino) : null)),
  };
  final adjuntos = <String, Adjunto>{};
  for (final MapEntry(key: ruta, value: archivo) in imagenes.entries) {
    if (!usadas.contains(ruta)) {
      omitidos.add((ruta: ruta, motivo: MotivoOmision.imagenSinUso));
      continue;
    }
    if ((archivo.tamano ?? 0) > Adjunto.maximoBytes) {
      omitidos.add((ruta: ruta, motivo: MotivoOmision.demasiadoGrande));
      continue;
    }
    try {
      final bytes = await archivo.leer();
      if (bytes.length > Adjunto.maximoBytes) {
        omitidos.add((ruta: ruta, motivo: MotivoOmision.demasiadoGrande));
        continue;
      }
      adjuntos[ruta] = Adjunto.crear(p.posix.basename(ruta), bytes);
    } catch (_) {
      omitidos.add((ruta: ruta, motivo: MotivoOmision.ilegible));
    }
  }
  omitidos.sort((a, b) => _compararRutas(a.ruta, b.ruta));
  return LoteImportacion(
    textos: textos,
    imagenes: adjuntos,
    omitidos: omitidos,
  );
}

/// Las entradas de un ZIP como si fuera una carpeta. Si todo cuelga de una
/// sola carpeta, esa es la importada; si no, se reúne en una con el nombre
/// del archivo.
List<ArchivoOrigen> archivosDeZip(Uint8List bytes, String nombre) {
  final zip = ZipDecoder().decodeBytes(bytes);
  final entradas = [
    for (final archivo in zip.files)
      if (archivo.isFile)
        if (normalizarRuta(archivo.name) case final ruta
            when ruta.isNotEmpty && !ruta.split('/').any(esOculto))
          archivo,
  ];
  if (entradas.length > maximoArchivosCarpeta) {
    throw const CarpetaDemasiadoGrande();
  }
  final primeras = {
    for (final archivo in entradas) normalizarRuta(archivo.name).split('/'),
  };
  final unaCarpeta =
      primeras.isNotEmpty &&
      primeras.every((partes) => partes.length > 1) &&
      primeras.map((partes) => partes.first).toSet().length == 1;
  final raiz = p.basenameWithoutExtension(nombre).trim();
  return [
    for (final archivo in entradas)
      (
        ruta: unaCarpeta || raiz.isEmpty
            ? normalizarRuta(archivo.name)
            : '$raiz/${normalizarRuta(archivo.name)}',
        tamano: archivo.size,
        leer: () async => archivo.readBytes() ?? Uint8List(0),
      ),
  ];
}

/// Busca un archivo del lote a partir de un destino escrito en una nota,
/// relativo a ella. Sin distinguir mayúsculas si no hay uno exacto, como en
/// Windows y macOS.
class _Indice {
  _Indice(Iterable<String> rutas) {
    for (final ruta in rutas) {
      _exactas.add(ruta);
      _minusculas.putIfAbsent(ruta.toLowerCase(), () => ruta);
      _nombres.putIfAbsent(p.posix.basename(ruta).toLowerCase(), () => ruta);
    }
  }

  final _exactas = <String>{};
  final _minusculas = <String, String>{};
  final _nombres = <String, String>{};

  String? buscar(String rutaNota, String destino) {
    final ruta = resolverRuta(rutaNota, destino);
    if (ruta == null) return null;
    return _exactas.contains(ruta) ? ruta : _minusculas[ruta.toLowerCase()];
  }

  /// Las incrustaciones `![[foto.png]]` solo dan el nombre.
  String? porNombre(String nombre) => _nombres[nombre.trim().toLowerCase()];
}

/// La ruta, dentro del lote, a la que apunta [destino] desde [rutaNota]. Nula
/// si es una dirección web, absoluta, un ancla o sale de lo importado.
String? resolverRuta(String rutaNota, String destino) {
  var ruta = destino.trim();
  if (ruta.startsWith('<') && ruta.endsWith('>')) {
    ruta = ruta.substring(1, ruta.length - 1).trim();
  }
  // Un esquema («https:», «mailto:», «adjunto:», «C:») no es una ruta relativa.
  if (ruta.isEmpty ||
      ruta.startsWith('#') ||
      ruta.startsWith('/') ||
      ruta.startsWith('\\') ||
      RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:').hasMatch(ruta)) {
    return null;
  }
  ruta = ruta.split('#').first.split('?').first;
  try {
    ruta = Uri.decodeComponent(ruta);
  } on ArgumentError {
    // Un «%» suelto: se usa tal cual.
  }
  final unida = p.posix.normalize(
    p.posix.join(p.posix.dirname(rutaNota), ruta.replaceAll('\\', '/')),
  );
  if (unida == '..' || unida.startsWith('../') || unida == '.') return null;
  return unida;
}

/// `[texto](destino "título")` y su forma de imagen, con `!` delante.
final _enlaceMarkdown = RegExp(
  r'''(!?)\[((?:\\.|[^\[\]\\\n])*)\]\(\s*(<[^<>\n]*>|(?:[^\s()\\]|\\.|\([^\s()]*\))+)(?:\s+(?:"[^"\n]*"|'[^'\n]*'|\([^()\n]*\)))?\s*\)''',
);

/// `![[foto.png]]` y `![[foto.png|300]]`, como las escribe Obsidian.
final _incrustacion = RegExp(r'!\[\[([^\[\]\n|#]+)(?:[#|][^\[\]\n]*)?\]\]');

/// Las imágenes que usa una nota. Las incrustadas solo dan el nombre: se
/// buscan en su carpeta y, si no están, en todo el lote.
Iterable<({String destino, bool incrustada})> _destinosImagen(
  TextoImportado nota,
) sync* {
  final buscable = _sinCodigo(nota.texto);
  for (final enlace in _enlaceMarkdown.allMatches(nota.texto)) {
    if (enlace[1]!.isEmpty || _enCodigo(buscable, enlace)) continue;
    yield (destino: enlace[3]!, incrustada: false);
  }
  for (final incrustada in _incrustacion.allMatches(nota.texto)) {
    if (_enCodigo(buscable, incrustada)) continue;
    yield (destino: incrustada[1]!, incrustada: true);
  }
}

/// El mismo criterio que usa la nota para sus enlaces: el código se deja
/// como está.
String _sinCodigo(String valor) {
  String vaciar(Match match) => match[0]!.replaceAll(RegExp(r'[^\n]'), ' ');
  return valor
      .replaceAllMapped(
        RegExp(
          r'^ {0,3}(`{3,}|~{3,})[^\n]*\n[\s\S]*?^ {0,3}\1[^\n]*(?:\n|$)',
          multiLine: true,
        ),
        vaciar,
      )
      .replaceAllMapped(
        RegExp(
          r'(`+)(?:[^`\n]|\n(?![ \t]*(?:\n|$|#{1,6} |>|[-+*] |\d+[.)] )))*?\1',
        ),
        vaciar,
      );
}

bool _enCodigo(String buscable, Match coincidencia) =>
    buscable.substring(coincidencia.start, coincidencia.end).trim().isEmpty;

/// Las imágenes del lote pasan a ser adjuntos y los enlaces a otras notas del
/// lote, enlaces internos. [titulos] va de la ruta de cada nota a su título
/// en la bóveda; [renombradas], del nombre de archivo al título, para los
/// `[[enlaces]]` que ya venían escritos.
String reescribirContenido(
  TextoImportado nota, {
  required Map<String, String> titulos,
  required Map<String, Adjunto> imagenes,
  Map<String, String> renombradas = const {},
}) {
  // Primero los que ya eran internos: los que se crean después ya llevan el
  // título definitivo y no deben volver a cambiar.
  var texto = SintaxisEnlaceInterno.renombrarDestinos(nota.texto, renombradas);
  final notas = _Indice(titulos.keys);
  final indiceImagenes = _Indice(imagenes.keys);
  var buscable = _sinCodigo(texto);
  texto = texto.replaceAllMapped(_enlaceMarkdown, (enlace) {
    if (_enCodigo(buscable, enlace)) return enlace[0]!;
    final etiqueta = enlace[2]!;
    if (enlace[1]!.isNotEmpty) {
      final ruta = indiceImagenes.buscar(nota.ruta, enlace[3]!);
      final adjunto = imagenes[ruta];
      if (adjunto == null) return enlace[0]!;
      return etiqueta.trim().isEmpty
          ? adjunto.markdown
          : '![$etiqueta](${adjunto.enlace})';
    }
    final ruta = notas.buscar(nota.ruta, enlace[3]!);
    final titulo = titulos[ruta];
    if (titulo == null) return enlace[0]!;
    final limpia = etiqueta.trim();
    final sinAlias =
        limpia.isEmpty ||
        limpia.contains(RegExp(r'[\[\]|\n]')) ||
        limpia.toLowerCase() == titulo.toLowerCase() ||
        limpia.toLowerCase() ==
            p.posix.basenameWithoutExtension(ruta!).toLowerCase();
    return sinAlias ? '[[$titulo]]' : '[[$titulo|$limpia]]';
  });
  buscable = _sinCodigo(texto);
  texto = texto.replaceAllMapped(_incrustacion, (incrustada) {
    if (_enCodigo(buscable, incrustada)) return incrustada[0]!;
    final nombre = incrustada[1]!;
    final ruta =
        indiceImagenes.buscar(nota.ruta, nombre) ??
        indiceImagenes.porNombre(nombre);
    return imagenes[ruta]?.markdown ?? incrustada[0]!;
  });
  return texto;
}

/// Lo que se hará con una nota del lote.
class NotaPlaneada {
  const NotaPlaneada({
    required this.origen,
    required this.tituloOriginal,
    required this.titulo,
    required this.carpeta,
    required this.contenido,
    this.existente,
  });

  /// Su ruta en lo importado.
  final String origen;

  /// El nombre del archivo, sin extensión.
  final String tituloOriginal;
  final String titulo;
  final String carpeta;
  final String contenido;

  /// La nota de la bóveda que ya tiene esto mismo: no se vuelve a crear.
  final Nota? existente;

  bool get repetida => existente != null;

  /// Su título no es el nombre del archivo: chocaba con otro o llevaba
  /// caracteres que rompen los enlaces.
  bool get renombrada => !repetida && titulo != tituloOriginal;
}

/// La vista previa de una importación: qué notas se crean y dónde, qué ya
/// estaba y qué se queda fuera.
class PlanImportacion {
  const PlanImportacion({
    required this.destino,
    required this.notas,
    required this.adjuntos,
    required this.omitidos,
    required this.convertidos,
  });

  /// Carpeta de la bóveda donde se importa; vacía si es la raíz.
  final String destino;
  final List<NotaPlaneada> notas;

  /// Las imágenes que usan las notas nuevas.
  final List<Adjunto> adjuntos;
  final List<ArchivoOmitido> omitidos;
  final List<TextoImportado> convertidos;

  List<NotaPlaneada> get nuevas => [
    for (final nota in notas)
      if (!nota.repetida) nota,
  ];

  List<NotaPlaneada> get repetidas => [
    for (final nota in notas)
      if (nota.repetida) nota,
  ];

  List<NotaPlaneada> get renombradas => [
    for (final nota in notas)
      if (nota.renombrada) nota,
  ];

  /// Las carpetas en las que quedan las notas nuevas, con las que las
  /// contienen dentro del destino.
  List<String> get carpetas {
    final todas = <String>{};
    for (final nota in nuevas) {
      for (final carpeta in [
        ...RutaCarpeta.antecesoras(nota.carpeta),
        nota.carpeta,
      ]) {
        if (carpeta.isNotEmpty && !RutaCarpeta.contiene(carpeta, destino)) {
          todas.add(carpeta);
        }
      }
    }
    return todas.toList()..sort();
  }
}

/// Quita el « (2)» que se añade a un título repetido.
String _sinSufijo(String titulo) =>
    titulo.replaceFirst(RegExp(r' \(\d+\)$'), '').toLowerCase();

/// Decide título, carpeta y contenido de cada nota sin tocar la bóveda.
///
/// Una nota ya importada no se repite: es la que, en la misma carpeta de
/// destino, tiene el mismo título (con o sin « (2)») y exactamente el
/// contenido que tendría ahora. Así no hace falta guardar de dónde vino cada
/// nota, funciona igual en otro dispositivo sincronizado y, si el archivo
/// original o la nota han cambiado, se importa la versión nueva sin pisar
/// nada.
PlanImportacion planificarImportacion(
  LoteImportacion lote, {
  required String destino,
  required List<Nota> notasActuales,
  required List<String> carpetasActuales,
  required String Function(String candidato) sanear,
  required String Function(String candidato, Set<String> ocupados) tituloUnico,
  bool omitirRepetidas = true,
}) {
  final textos = [...lote.textos]
    ..sort((a, b) => _compararRutas(a.ruta, b.ruta));
  // Las carpetas que ya existen se reutilizan aunque cambien las mayúsculas.
  final carpetas = {
    for (final carpeta in carpetasActuales) carpeta.toLowerCase(): carpeta,
  };
  String carpetaDe(String ruta) {
    var carpeta = destino;
    final directorio = p.posix.dirname(ruta);
    if (directorio == '.') return carpeta;
    for (final parte in RutaCarpeta.normalizar(directorio).split('/')) {
      final pedida = RutaCarpeta.unir(carpeta, parte);
      carpeta = carpetas.putIfAbsent(pedida.toLowerCase(), () => pedida);
    }
    return carpeta;
  }

  final destinos = {
    for (final texto in textos) texto.ruta: carpetaDe(texto.ruta),
  };
  final candidatas = <String, List<Nota>>{};
  if (omitirRepetidas) {
    for (final texto in textos) {
      final carpeta = destinos[texto.ruta]!.toLowerCase();
      final base = _sinSufijo(sanear(texto.titulo));
      final posibles = [
        for (final nota in notasActuales)
          if (!nota.eliminada &&
              nota.carpeta.toLowerCase() == carpeta &&
              _sinSufijo(nota.titulo) == base)
            nota,
      ]..sort((a, b) => a.titulo.length.compareTo(b.titulo.length));
      if (posibles.isNotEmpty) candidatas[texto.ruta] = posibles;
    }
  }

  // Las que ya estaban conservan su título; las nuevas, uno que no choque
  // con nada.
  Map<String, String> asignar(Map<String, Nota> parejas) {
    final ocupados = <String>{};
    final titulos = <String, String>{};
    for (final texto in textos) {
      final titulo =
          parejas[texto.ruta]?.titulo ?? tituloUnico(texto.titulo, ocupados);
      ocupados.add(titulo.toLowerCase());
      titulos[texto.ruta] = titulo;
    }
    return titulos;
  }

  Map<String, String> reescribir(
    Map<String, String> titulos,
    Iterable<TextoImportado> cuales,
  ) {
    // Un `[[enlace]]` con un nombre de archivo va a la primera nota con él.
    final porNombre = <String, String>{};
    for (final texto in textos) {
      porNombre.putIfAbsent(texto.titulo, () => titulos[texto.ruta]!);
    }
    final renombradas = {
      for (final MapEntry(:key, :value) in porNombre.entries)
        if (key != value) key: value,
    };
    return {
      for (final texto in cuales)
        texto.ruta: reescribirContenido(
          texto,
          titulos: titulos,
          imagenes: lote.imagenes,
          renombradas: renombradas,
        ),
    };
  }

  // Para saber si una nota ya estaba, sus enlaces se escriben con los títulos
  // de la importación anterior: los de las notas que ya hay con esos nombres
  // en esas carpetas. Así, si cambia un archivo, las que enlazan con él no
  // cuentan como cambiadas. Con varias candidatas se prueba hasta que la
  // elección deja de cambiar, con un número de vueltas acotado.
  final conCandidatas = [
    for (final texto in textos)
      if (candidatas.containsKey(texto.ruta)) texto,
  ];
  var parejas = <String, Nota>{};
  for (var vuelta = 0; vuelta <= textos.length; vuelta++) {
    final titulos = asignar(parejas);
    final comparables = reescribir({
      for (final texto in textos)
        texto.ruta:
            parejas[texto.ruta]?.titulo ??
            candidatas[texto.ruta]?.first.titulo ??
            titulos[texto.ruta]!,
    }, conCandidatas);
    final usadas = <String>{};
    final nuevas = <String, Nota>{};
    for (final texto in conCandidatas) {
      final igual = candidatas[texto.ruta]!
          .where(
            (nota) =>
                !usadas.contains(nota.id) &&
                nota.contenido == comparables[texto.ruta],
          )
          .firstOrNull;
      if (igual == null) continue;
      usadas.add(igual.id);
      nuevas[texto.ruta] = igual;
    }
    final estable =
        nuevas.length == parejas.length &&
        nuevas.entries.every((e) => parejas[e.key]?.id == e.value.id);
    parejas = nuevas;
    if (estable) break;
  }
  final titulos = asignar(parejas);
  final contenidos = reescribir(titulos, [
    for (final texto in textos)
      if (!parejas.containsKey(texto.ruta)) texto,
  ]);

  final notas = [
    for (final texto in textos)
      NotaPlaneada(
        origen: texto.ruta,
        tituloOriginal: texto.titulo,
        titulo: titulos[texto.ruta]!,
        carpeta: parejas[texto.ruta]?.carpeta ?? destinos[texto.ruta]!,
        contenido: parejas[texto.ruta]?.contenido ?? contenidos[texto.ruta]!,
        existente: parejas[texto.ruta],
      ),
  ];
  final usados = {
    for (final nota in notas)
      if (!nota.repetida)
        for (final enlace in RegExp(
          r'adjunto:([a-f0-9]{64})',
        ).allMatches(nota.contenido))
          enlace[1]!,
  };
  return PlanImportacion(
    destino: destino,
    notas: notas,
    adjuntos: {
      for (final adjunto in lote.imagenes.values)
        if (usados.contains(adjunto.id)) adjunto.id: adjunto,
    }.values.toList(),
    omitidos: lote.omitidos,
    convertidos: lote.convertidos,
  );
}
