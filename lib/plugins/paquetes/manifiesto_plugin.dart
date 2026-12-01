import 'package:xml/xml.dart';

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

  /// Aporta plantillas, fragmentos o proyectos tipo. No ejecuta código.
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

    Map<String, String> traducciones(String elemento) => {
      for (final e in raiz.findElements(elemento))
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
      if (aportes.isEmpty) _fallo('El plugin no aporta ningún contenido.');
    } else if (aportes.isNotEmpty) {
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
        ajustes: ajustes ?? this.ajustes,
      );

  String aXml() {
    final b = XmlBuilder();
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
        if (aportes.isEmpty && ajustes.isEmpty) return;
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
