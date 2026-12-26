import 'package:xml/xml.dart';

import '../../dominio/nota.dart';
import '../../dominio/ruta_carpeta.dart';

/// Versión «mayor.menor.revisión» comparable.
class VersionPlugin implements Comparable<VersionPlugin> {
  const VersionPlugin(this.mayor, this.menor, this.revision);
  final int mayor, menor, revision;

  factory VersionPlugin.leer(String texto) {
    final partes = RegExp(r'^(\d{1,5})\.(\d{1,5})\.(\d{1,5})$')
        .firstMatch(texto);
    if (partes == null) {
      throw const FormatException('La versión debe tener la forma 1.0.0.');
    }
    return VersionPlugin(
      int.parse(partes[1]!),
      int.parse(partes[2]!),
      int.parse(partes[3]!),
    );
  }

  @override
  int compareTo(VersionPlugin otra) => mayor != otra.mayor
      ? mayor.compareTo(otra.mayor)
      : menor != otra.menor
      ? menor.compareTo(otra.menor)
      : revision.compareTo(otra.revision);

  @override
  String toString() => '$mayor.$menor.$revision';
}

enum TipoPlugin {
  /// Incluido en Notekat: su paquete solo lleva la ficha y sus ajustes.
  integrado,

  /// Aporta plantillas, fragmentos, proyectos tipo o módulos. No ejecuta
  /// código.
  contenido,
}

enum TipoAporte { plantilla, fragmento, proyecto }

/// Algo que el plugin añade a la aplicación.
class AportePlugin {
  const AportePlugin({
    required this.tipo,
    required this.titulo,
    required this.archivo,
    this.descripcion = '',
  });
  final TipoAporte tipo;
  final String titulo;
  final String descripcion;

  /// Ruta de su contenido dentro del paquete.
  final String archivo;
}

/// Un módulo que el plugin añade a la barra lateral: reúne las notas de una
/// etiqueta o de una carpeta y crea las nuevas con su plantilla. Es una
/// descripción, no código: lo que hace lo decide Notekat.
class ModuloPlugin {
  const ModuloPlugin({
    required this.id,
    required this.titulo,
    this.titulos = const {},
    this.descripcion = '',
    this.descripciones = const {},
    this.icono = '',
    this.etiqueta = '',
    this.carpeta = '',
    this.plantilla = '',
  });

  static const maximoPorPlugin = 8;

  /// Único dentro de su plugin.
  final String id;
  final String titulo;
  final Map<String, String> titulos;
  final String descripcion;
  final Map<String, String> descripciones;

  /// Clave de un icono de Notekat; si no se conoce, se usa el genérico.
  final String icono;

  /// Sin almohadilla. Vacía si el módulo solo reúne una carpeta.
  final String etiqueta;

  /// Vacía si el módulo solo reúne una etiqueta.
  final String carpeta;

  /// Ruta de la plantilla dentro del paquete; vacía si no tiene.
  final String plantilla;

  String tituloEn(String idioma) => titulos[idioma] ?? titulo;
  String descripcionEn(String idioma) => descripciones[idioma] ?? descripcion;

  static final _etiqueta = RegExp(r'^[\p{L}\p{N}_/-]{1,60}$', unicode: true);

  static bool etiquetaValida(String etiqueta) => _etiqueta.hasMatch(etiqueta);

  static bool carpetaValida(String carpeta) =>
      carpeta.length <= 120 &&
      RutaCarpeta.normalizar(carpeta) == carpeta &&
      !carpeta.contains(RegExp(r'[\x00-\x1f]'));

  /// La nota lleva la etiqueta, o una que cuelga de ella, o está en la
  /// carpeta o en una de sus subcarpetas. No distingue mayúsculas.
  bool reune(Nota nota) {
    if (etiqueta.isNotEmpty) {
      final buscada = etiqueta.toLowerCase();
      for (final suya in nota.etiquetas) {
        final actual = suya.toLowerCase();
        if (actual == buscada || actual.startsWith('$buscada/')) return true;
      }
    }
    if (carpeta.isEmpty) return false;
    return RutaCarpeta.contiene(
      carpeta.toLowerCase(),
      nota.carpeta.toLowerCase(),
    );
  }
}

/// Contenido de `plugin.xml`: quién es el plugin y qué aporta.
class ManifiestoPlugin {
  const ManifiestoPlugin({
    required this.id,
    required this.version,
    required this.nombre,
    required this.autor,
    this.tipo = TipoPlugin.contenido,
    this.nombres = const {},
    this.descripcion = '',
    this.descripciones = const {},
    this.web = '',
    this.licencia = '',
    this.novedades = '',
    this.minima,
    this.aportes = const [],
    this.modulos = const [],
    this.ajustes = const {},
  });

  static const archivo = 'plugin.xml';
  static const formato = 1;

  final String id;
  final VersionPlugin version;
  final TipoPlugin tipo;
  final String nombre;

  /// Nombres y descripciones en otros idiomas, por código.
  final Map<String, String> nombres;
  final String descripcion;
  final Map<String, String> descripciones;
  final String autor;
  final String web;
  final String licencia;
  final String novedades;

  /// Versión de Notekat a partir de la cual funciona.
  final VersionPlugin? minima;
  final List<AportePlugin> aportes;
  final List<ModuloPlugin> modulos;

  /// Los archivos del paquete que la ficha menciona.
  Set<String> get archivos => {
    for (final aporte in aportes) aporte.archivo,
    for (final modulo in modulos)
      if (modulo.plantilla.isNotEmpty) modulo.plantilla,
  };

  /// Preferencias que acompañan al paquete de un plugin integrado.
  final Map<String, Object> ajustes;

  String nombreEn(String idioma) => nombres[idioma] ?? nombre;
  String descripcionEn(String idioma) => descripciones[idioma] ?? descripcion;

  static final _id = RegExp(r'^[a-z0-9][a-z0-9-]{1,49}$');

  static bool idValido(String id) => _id.hasMatch(id);

  static Never _fallo(String motivo) => throw FormatException(motivo);

  factory ManifiestoPlugin.leer(String xml) {
    if (xml.contains('<!DOCTYPE') || xml.contains('<!ENTITY')) {
      _fallo('No se permiten entidades XML.');
    }
    final XmlElement raiz;
    try {
      raiz = XmlDocument.parse(xml).rootElement;
    } on XmlException {
      _fallo('El archivo plugin.xml no es un XML válido.');
    }
    if (raiz.name.local != 'plugin') {
      _fallo('El archivo plugin.xml no describe un plugin.');
    }
    if (raiz.getAttribute('formato') != '$formato') {
      _fallo('Este plugin necesita una versión más reciente de Notekat.');
    }
    final id = raiz.getAttribute('id') ?? '';
    if (!idValido(id)) {
      _fallo(
        'El identificador del plugin solo admite minúsculas, números y guiones.',
      );
    }
    final tipo = TipoPlugin.values
        .where((t) => t.name == (raiz.getAttribute('tipo') ?? 'contenido'))
        .firstOrNull;
    if (tipo == null) {
      _fallo('Este plugin necesita una versión más reciente de Notekat.');
    }

    String texto(String elemento, {int maximo = 200, XmlElement? en}) {
      final hallado = (en ?? raiz)
          .findElements(elemento)
          .where((e) => e.getAttribute('idioma') == null)
          .firstOrNull
          ?.innerText
          .trim();
      if (hallado != null && hallado.length > maximo) {
        _fallo('El archivo plugin.xml tiene textos demasiado largos.');
      }
      return hallado ?? '';
    }

    Map<String, String> traducciones(String elemento, {XmlElement? en}) => {
      for (final e in (en ?? raiz).findElements(elemento))
        if (e.getAttribute('idioma') case final idioma?
            when RegExp(r'^[a-z]{2}$').hasMatch(idioma) &&
                e.innerText.trim().isNotEmpty &&
                e.innerText.length <= 1000)
          idioma: e.innerText.trim(),
    };

    final nombre = texto('nombre', maximo: 80);
    final autor = texto('autor', maximo: 120);
    if (nombre.isEmpty) _fallo('El plugin no indica su nombre.');
    if (autor.isEmpty) _fallo('El plugin no indica su autor.');
    final web = texto('web', maximo: 300);
    if (web.isNotEmpty && !web.startsWith('https://')) {
      _fallo('La web del plugin debe empezar por https://.');
    }
    final minima = raiz.getElement('notekat')?.getAttribute('minima');

    final aportes = <AportePlugin>[];
    final modulos = <ModuloPlugin>[];
    final ajustes = <String, Object>{};
    for (final e
        in raiz.getElement('contenido')?.childElements ??
            const <XmlElement>[]) {
      if (e.name.local == 'ajuste') {
        final clave = e.getAttribute('clave') ?? '';
        final valor = e.getAttribute('valor') ?? '';
        ajustes[clave] = switch (e.getAttribute('tipo')) {
          'logico' => valor == 'true',
          'numero' =>
            num.tryParse(valor) ??
                _fallo('El plugin tiene ajustes no válidos.'),
          'texto' => valor,
          _ => _fallo('El plugin tiene ajustes no válidos.'),
        };
        continue;
      }
      if (e.name.local == 'modulo') {
        final modulo = ModuloPlugin(
          id: e.getAttribute('id') ?? '',
          titulo: texto('titulo', maximo: 40, en: e),
          titulos: traducciones('titulo', en: e),
          descripcion: texto('descripcion', maximo: 400, en: e),
          descripciones: traducciones('descripcion', en: e),
          icono: e.getAttribute('icono') ?? '',
          etiqueta: (e.getAttribute('etiqueta') ?? '').replaceFirst('#', ''),
          carpeta: e.getAttribute('carpeta') ?? '',
          plantilla: e.getAttribute('plantilla') ?? '',
        );
        if (!idValido(modulo.id) ||
            modulo.titulo.isEmpty ||
            modulo.icono.length > 30 ||
            modulos.any((otro) => otro.id == modulo.id) ||
            (modulo.plantilla.isNotEmpty && !rutaValida(modulo.plantilla))) {
          _fallo('El plugin describe mal su contenido.');
        }
        if (modulo.etiqueta.isEmpty && modulo.carpeta.isEmpty) {
          _fallo('Un módulo necesita una etiqueta o una carpeta.');
        }
        if ((modulo.etiqueta.isNotEmpty &&
                !ModuloPlugin.etiquetaValida(modulo.etiqueta)) ||
            !ModuloPlugin.carpetaValida(modulo.carpeta)) {
          _fallo('La etiqueta o la carpeta de un módulo no es válida.');
        }
        if (modulos.length == ModuloPlugin.maximoPorPlugin) {
          _fallo('El plugin tiene demasiados módulos.');
        }
        modulos.add(modulo);
        continue;
      }
      final clase = TipoAporte.values
          .where((t) => t.name == e.name.local)
          .firstOrNull;
      if (clase == null) {
        _fallo('Este plugin necesita una versión más reciente de Notekat.');
      }
      final titulo = texto('titulo', maximo: 120, en: e);
      final ruta = e.getAttribute('archivo') ?? '';
      if (titulo.isEmpty || !rutaValida(ruta)) {
        _fallo('El plugin describe mal su contenido.');
      }
      aportes.add(
        AportePlugin(
          tipo: clase,
          titulo: titulo,
          archivo: ruta,
          descripcion: texto('descripcion', maximo: 400, en: e),
        ),
      );
    }
    if (tipo == TipoPlugin.contenido) {
      if (ajustes.isNotEmpty) {
        _fallo('Un plugin importado no puede cambiar los ajustes de Notekat.');
      }
      if (aportes.isEmpty && modulos.isEmpty) {
        _fallo('El plugin no aporta ningún contenido.');
      }
    } else if (aportes.isNotEmpty || modulos.isNotEmpty) {
      _fallo('El plugin describe mal su contenido.');
    }
    return ManifiestoPlugin(
      id: id,
      version: VersionPlugin.leer(raiz.getAttribute('version') ?? ''),
      tipo: tipo,
      nombre: nombre,
      nombres: traducciones('nombre'),
      descripcion: texto('descripcion', maximo: 1000),
      descripciones: traducciones('descripcion'),
      autor: autor,
      web: web,
      licencia: texto('licencia', maximo: 80),
      novedades: texto('novedades', maximo: 4000),
      minima: minima == null ? null : VersionPlugin.leer(minima),
      aportes: aportes,
      modulos: modulos,
      ajustes: ajustes,
    );
  }

  /// Rutas relativas y sencillas: nada fuera del paquete.
  static bool rutaValida(String ruta) =>
      ruta.length <= 120 &&
      ruta != archivo &&
      RegExp(
        r'^[A-Za-z0-9_-][A-Za-z0-9_.-]*(/[A-Za-z0-9_-][A-Za-z0-9_.-]*)*\.(md|txt|xml)$',
      ).hasMatch(ruta);

  ManifiestoPlugin con({Map<String, Object>? ajustes, VersionPlugin? minima}) =>
      ManifiestoPlugin(
        id: id,
        version: version,
        tipo: tipo,
        nombre: nombre,
        nombres: nombres,
        descripcion: descripcion,
        descripciones: descripciones,
        autor: autor,
        web: web,
        licencia: licencia,
        novedades: novedades,
        minima: minima ?? this.minima,
        aportes: aportes,
        modulos: modulos,
        ajustes: ajustes ?? this.ajustes,
      );

  String aXml() {
    final b = XmlNodeBuilder();
    b.processing('xml', 'version="1.0" encoding="UTF-8"');
    void texto(String elemento, String valor) {
      if (valor.isNotEmpty) b.element(elemento, nest: valor);
    }

    void traducido(String elemento, String valor, Map<String, String> otros) {
      texto(elemento, valor);
      for (final otro in otros.entries) {
        b.element(elemento, attributes: {'idioma': otro.key}, nest: otro.value);
      }
    }

    b.element(
      'plugin',
      attributes: {
        'formato': '$formato',
        'id': id,
        'version': '$version',
        'tipo': tipo.name,
      },
      nest: () {
        traducido('nombre', nombre, nombres);
        traducido('descripcion', descripcion, descripciones);
        texto('autor', autor);
        texto('web', web);
        texto('licencia', licencia);
        texto('novedades', novedades);
        if (minima != null) {
          b.element('notekat', attributes: {'minima': '$minima'});
        }
        if (aportes.isEmpty && modulos.isEmpty && ajustes.isEmpty) return;
        b.element(
          'contenido',
          nest: () {
            for (final aporte in aportes) {
              b.element(
                aporte.tipo.name,
                attributes: {'archivo': aporte.archivo},
                nest: () {
                  texto('titulo', aporte.titulo);
                  texto('descripcion', aporte.descripcion);
                },
              );
            }
            for (final modulo in modulos) {
              b.element(
                'modulo',
                attributes: {
                  'id': modulo.id,
                  if (modulo.icono.isNotEmpty) 'icono': modulo.icono,
                  if (modulo.etiqueta.isNotEmpty) 'etiqueta': modulo.etiqueta,
                  if (modulo.carpeta.isNotEmpty) 'carpeta': modulo.carpeta,
                  if (modulo.plantilla.isNotEmpty)
                    'plantilla': modulo.plantilla,
                },
                nest: () {
                  traducido('titulo', modulo.titulo, modulo.titulos);
                  traducido(
                    'descripcion',
                    modulo.descripcion,
                    modulo.descripciones,
                  );
                },
              );
            }
            for (final ajuste in ajustes.entries) {
              b.element(
                'ajuste',
                attributes: {
                  'clave': ajuste.key,
                  'tipo': switch (ajuste.value) {
                    bool _ => 'logico',
                    num _ => 'numero',
                    _ => 'texto',
                  },
                  'valor': '${ajuste.value}',
                },
              );
            }
          },
        );
      },
    );
    return b.buildDocument().toXmlString(pretty: true, indent: '  ');
  }
}
