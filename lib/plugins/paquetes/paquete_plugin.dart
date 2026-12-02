import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../planificacion/proyecto_tipo.dart';
import '../plugin_notekat.dart';
import 'manifiesto_plugin.dart';

/// Un plugin importado: su ficha y los textos que aporta.
class PaquetePlugin {
  const PaquetePlugin(this.manifiesto, [this.archivos = const {}]);

  final ManifiestoPlugin manifiesto;
  final Map<String, String> archivos;

  /// Las preferencias se escriben con cada cambio: no pueden crecer sin fin.
  static const maximoComprimido = 512 * 1024;
  static const maximoTexto = 256 * 1024;
  static const maximoArchivos = 100;

  String get nombreArchivo =>
      'notekat-plugin-${manifiesto.id}-${manifiesto.version}.zip';

  /// Aporte con su texto.
  Iterable<(AportePlugin, String)> aportes(TipoAporte tipo) => [
    for (final aporte in manifiesto.aportes)
      if (aporte.tipo == tipo) (aporte, archivos[aporte.archivo] ?? ''),
  ];

  /// Lee un ZIP o un `plugin.xml` suelto, sin escribir nada en el disco.
  factory PaquetePlugin.leer(Uint8List bytes) {
    if (bytes.length > maximoComprimido) {
      throw const FormatException('El plugin es demasiado grande.');
    }
    final esZip = bytes.length > 3 && bytes[0] == 0x50 && bytes[1] == 0x4B;
    if (!esZip) {
      return PaquetePlugin._comprobado(
        ManifiestoPlugin.leer(_texto(bytes)),
        const {},
      );
    }
    final Archive zip;
    try {
      zip = ZipDecoder().decodeBytes(bytes, verify: true);
    } catch (_) {
      throw const FormatException('El archivo ZIP está dañado.');
    }
    final entradas = zip.files.where((f) => f.isFile).toList();
    if (entradas.length > maximoArchivos) {
      throw const FormatException('El plugin es demasiado grande.');
    }
    // Se admite que todo esté dentro de una carpeta, como al comprimirla.
    final ficha =
        entradas
            .where((f) => f.name.split('/').last == ManifiestoPlugin.archivo)
            .toList()
          ..sort((a, b) => a.name.length.compareTo(b.name.length));
    if (ficha.isEmpty) {
      throw const FormatException('El paquete no contiene plugin.xml.');
    }
    final prefijo = ficha.first.name.substring(
      0,
      ficha.first.name.length - ManifiestoPlugin.archivo.length,
    );
    var total = 0;
    String extraer(ArchiveFile entrada) {
      // El tamaño declarado evita descomprimir de más; el real, que mienta.
      if (entrada.size > maximoTexto) {
        throw const FormatException('El plugin es demasiado grande.');
      }
      final contenido = entrada.readBytes() ?? Uint8List(0);
      total += contenido.length;
      if (total > maximoTexto) {
        throw const FormatException('El plugin es demasiado grande.');
      }
      return _texto(contenido);
    }

    final manifiesto = ManifiestoPlugin.leer(extraer(ficha.first));
    final buscados = manifiesto.archivos;
    return PaquetePlugin._comprobado(manifiesto, {
      // Lo que la ficha no menciona no se guarda.
      for (final entrada in entradas)
        if (entrada.name.startsWith(prefijo) &&
            buscados.contains(entrada.name.substring(prefijo.length)))
          entrada.name.substring(prefijo.length): extraer(entrada),
    });
  }

  factory PaquetePlugin._comprobado(
    ManifiestoPlugin manifiesto,
    Map<String, String> archivos,
  ) {
    for (final aporte in manifiesto.aportes) {
      final texto = archivos[aporte.archivo];
      if (texto == null || texto.trim().isEmpty) {
        throw const FormatException('Faltan archivos que plugin.xml menciona.');
      }
      if (aporte.tipo == TipoAporte.proyecto) {
        ProyectoTipo.leer(texto, DateTime(2000), () => '');
      }
    }
    for (final modulo in manifiesto.modulos) {
      if (modulo.plantilla.isNotEmpty &&
          (archivos[modulo.plantilla] ?? '').trim().isEmpty) {
        throw const FormatException('Faltan archivos que plugin.xml menciona.');
      }
    }
    return PaquetePlugin(manifiesto, archivos);
  }

  static String _texto(Uint8List bytes) {
    try {
      final texto = utf8.decode(bytes);
      return texto.startsWith('﻿') ? texto.substring(1) : texto;
    } on FormatException {
      throw const FormatException(
        'El plugin contiene archivos que no son texto.',
      );
    }
  }

  Uint8List aZip() {
    final zip = Archive()
      ..addFile(
        ArchiveFile.string(ManifiestoPlugin.archivo, manifiesto.aXml()),
      );
    for (final archivo in archivos.entries) {
      zip.addFile(ArchiveFile.string(archivo.key, archivo.value));
    }
    return Uint8List.fromList(ZipEncoder().encode(zip));
  }

  Map<String, Object> aJson() => {
    'plugin': manifiesto.aXml(),
    if (archivos.isNotEmpty) 'archivos': archivos,
  };

  static PaquetePlugin? desdeJson(Object? datos) {
    if (datos is! Map || datos['plugin'] is! String) return null;
    final archivos = datos['archivos'];
    try {
      return PaquetePlugin._comprobado(
        ManifiestoPlugin.leer(datos['plugin'] as String),
        {
          if (archivos is Map)
            for (final e in archivos.entries)
              if (e.key is String && e.value is String)
                e.key as String: e.value as String,
        },
      );
    } on FormatException {
      return null;
    }
  }
}

/// Un módulo importado, con el paquete del que sale su plantilla.
class ModuloInstalado {
  const ModuloInstalado(this.paquete, this.modulo);
  final PaquetePlugin paquete;
  final ModuloPlugin modulo;

  /// Identifica el módulo entre los de la aplicación.
  String get clave => '$prefijo${paquete.manifiesto.id}/${modulo.id}';
  static const prefijo = 'plugin:';

  /// Texto con el que empiezan sus notas; vacío si no tiene plantilla.
  String get plantilla => paquete.archivos[modulo.plantilla] ?? '';
}

/// Plugins importados. Viven en las preferencias de este dispositivo.
abstract final class PluginsInstalados {
  static const clave = 'plugins_importados';
  static Object? _leidos;
  static List<PaquetePlugin> _paquetes = const [];

  static String claveActivo(String id) => 'plugin_importado_$id';

  static List<PaquetePlugin> desde(Map<String, dynamic> preferencias) {
    final guardados = preferencias[clave];
    if (guardados is! List) return const [];
    // Los menús lo consultan en cada dibujo: solo se lee si ha cambiado.
    if (identical(guardados, _leidos)) return _paquetes;
    final resultado = <String, PaquetePlugin>{};
    for (final dato in guardados) {
      final paquete = PaquetePlugin.desdeJson(dato);
      if (paquete != null && paquete.manifiesto.tipo == TipoPlugin.contenido) {
        resultado[paquete.manifiesto.id] = paquete;
      }
    }
    _leidos = guardados;
    return _paquetes = List.unmodifiable(resultado.values);
  }

  static bool activo(String id, Map<String, dynamic> preferencias) =>
      preferencias[claveActivo(id)] != false;

  static List<(AportePlugin, String)> aportes(
    Map<String, dynamic> preferencias,
    TipoAporte tipo,
  ) => [
    for (final paquete in desde(preferencias))
      if (activo(paquete.manifiesto.id, preferencias)) ...paquete.aportes(tipo),
  ];

  /// Los módulos de los plugins activos, en el orden en que se importaron.
  static List<ModuloInstalado> modulos(Map<String, dynamic> preferencias) => [
    for (final paquete in desde(preferencias))
      if (activo(paquete.manifiesto.id, preferencias))
        for (final modulo in paquete.manifiesto.modulos)
          ModuloInstalado(paquete, modulo),
  ];

  static List<Map<String, Object>> con(
    Map<String, dynamic> preferencias,
    PaquetePlugin nuevo,
  ) => [
    for (final paquete in desde(preferencias))
      if (paquete.manifiesto.id != nuevo.manifiesto.id) paquete.aJson(),
    nuevo.aJson(),
  ];

  static List<Map<String, Object>> sin(
    Map<String, dynamic> preferencias,
    String id,
  ) => [
    for (final paquete in desde(preferencias))
      if (paquete.manifiesto.id != id) paquete.aJson(),
  ];
}

/// Paquete de un plugin integrado con sus ajustes actuales.
PaquetePlugin paqueteIntegrado(
  PluginNotekat plugin,
  ManifiestoPlugin ficha,
  Map<String, dynamic> preferencias,
) => PaquetePlugin(
  ficha.con(
    ajustes: {
      for (final ajuste in plugin.ajustesExportables.entries)
        ajuste.key: _valor(preferencias[ajuste.key], ajuste.value),
    },
  ),
);

Object _valor(Object? guardado, Object predeterminado) =>
    switch (predeterminado) {
      bool _ when guardado is bool => guardado,
      num _ when guardado is num => guardado,
      String _ when guardado is String => guardado,
      _ => predeterminado,
    };

/// Ajustes del paquete que este plugin admite, con el tipo que espera.
Map<String, Object> ajustesAdmitidos(
  PluginNotekat plugin,
  ManifiestoPlugin ficha,
) => {
  for (final ajuste in ficha.ajustes.entries)
    if (plugin.ajustesExportables[ajuste.key] case final previsto?
        when (previsto is bool && ajuste.value is bool) ||
            (previsto is num && ajuste.value is num) ||
            (previsto is String && ajuste.value is String))
      ajuste.key: ajuste.value,
};

/// Plantillas y fragmentos pueden llevar la fecha y la hora de uso.
String rellenar(String texto, DateTime ahora, {String titulo = ''}) {
  String dos(int n) => n.toString().padLeft(2, '0');
  return texto
      .replaceAll(
        '{{fecha}}',
        '${ahora.year}-${dos(ahora.month)}-${dos(ahora.day)}',
      )
      .replaceAll('{{hora}}', '${dos(ahora.hour)}:${dos(ahora.minute)}')
      .replaceAll('{{titulo}}', titulo);
}
