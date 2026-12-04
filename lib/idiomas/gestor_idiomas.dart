import 'package:flutter/services.dart';
import 'package:xml/xml.dart';

/// Catálogos XML sin ejecución de código. Las ediciones locales se guardan en
/// las preferencias; también pueden importarse y exportarse desde Opciones.
class GestorIdiomas {
  static final instancia = GestorIdiomas();
  static const disponibles = {
    'es': 'Español',
    'en': 'English',
    'fr': 'Français',
    'de': 'Deutsch',
    'pt': 'Português',
  };
  final Map<String, Map<String, String>> _catalogos = {};
  final Map<String, String> _originales = {};
  String actual = 'es';

  Future<void> cargar() async {
    for (final codigo in disponibles.keys) {
      final fuente = await rootBundle.loadString(
        'recursos/idiomas/$codigo.xml',
      );
      _originales[codigo] = fuente;
      _catalogos[codigo] = validar(fuente, codigo);
    }
  }

  static final _marcador = RegExp(r'\{\w+\}');

  static Set<String> _marcadores(String texto) =>
      _marcador.allMatches(texto).map((m) => m[0]!).toSet();

  /// Comprueba un catálogo y devuelve sus textos. Los marcadores `{…}` de cada
  /// traducción han de ser los de su clave: si falta alguno, el dato no se
  /// mostraría; si sobra, quedaría a la vista tal cual. Con [descartarSobrantes]
  /// los textos con marcadores de más se omiten en lugar de rechazar el catálogo.
  Map<String, String> validar(
    String fuente,
    String codigo, {
    bool exigirTodasLasClaves = true,
    bool descartarSobrantes = false,
  }) {
    final mayusculas = fuente.toUpperCase();
    if (mayusculas.contains('<!DOCTYPE') || mayusculas.contains('<!ENTITY')) {
      throw const FormatException('No se permiten entidades XML.');
    }
    final documento = XmlDocument.parse(fuente);
    final raiz = documento.rootElement;
    if (raiz.name.local != 'idioma' || raiz.getAttribute('codigo') != codigo) {
      throw const FormatException('El código de idioma del XML no coincide.');
    }
    final resultado = <String, String>{};
    for (final elemento in raiz.childElements) {
      final clave = elemento.getAttribute('clave');
      if (elemento.name.local != 'texto' ||
          clave == null ||
          resultado.containsKey(clave) ||
          elemento.innerText.trim().isEmpty) {
        throw const FormatException(
          'El catálogo contiene claves duplicadas o textos vacíos.',
        );
      }
      final esperados = _marcadores(clave);
      final presentes = _marcadores(elemento.innerText);
      if (esperados.difference(presentes).isNotEmpty) {
        throw FormatException('Faltan marcadores de sustitución en: $clave');
      }
      final sobrantes = presentes.difference(esperados);
      if (sobrantes.isNotEmpty) {
        if (descartarSobrantes) continue;
        throw FormatException(
          'Sobran marcadores de sustitución (${sobrantes.join(', ')}) en: '
          '$clave',
        );
      }
      resultado[clave] = elemento.innerText;
    }
    final base = _catalogos['es'];
    if (exigirTodasLasClaves &&
        base != null &&
        (base.keys.toSet().difference(resultado.keys.toSet()).isNotEmpty ||
            resultado.keys.toSet().difference(base.keys.toSet()).isNotEmpty)) {
      throw const FormatException(
        'El XML debe conservar todas las claves del catálogo base.',
      );
    }
    return resultado;
  }

  void aplicar(String codigo, String fuente) {
    _catalogos[codigo] = validar(fuente, codigo);
  }

  /// Conserva las traducciones personales al añadir claves en una actualización.
  /// La edición y la importación siguen exigiendo un catálogo completo. Un
  /// texto guardado con marcadores de más vuelve al original: así un catálogo
  /// antiguo no impide abrir la aplicación.
  String completarCatalogo(String codigo, String fuente) {
    final personalizadas = validar(
      fuente,
      codigo,
      exigirTodasLasClaves: false,
      descartarSobrantes: true,
    );
    final documento = XmlDocument.parse(original(codigo));
    for (final elemento in documento.rootElement.childElements) {
      final valor = personalizadas[elemento.getAttribute('clave')];
      if (valor != null) elemento.innerText = valor;
    }
    return documento.toXmlString(pretty: true, indent: '  ');
  }

  String original(String codigo) => _originales[codigo]!;

  /// Aplica las traducciones guardadas en las preferencias de una bóveda. Los
  /// idiomas sin traducción propia vuelven al original: las de la bóveda
  /// anterior no pasan a la que se abre.
  void usarPersonales(Map<String, Object?> preferencias) {
    for (final codigo in disponibles.keys) {
      final fuente = preferencias['idioma_xml_$codigo'];
      aplicar(
        codigo,
        fuente is String ? completarCatalogo(codigo, fuente) : original(codigo),
      );
    }
  }

  String traducir(String clave, [Map<String, Object> valores = const {}]) {
    var texto = _catalogos[actual]?[clave] ?? _catalogos['es']?[clave] ?? clave;
    for (final entrada in valores.entries) {
      texto = texto.replaceAll('{${entrada.key}}', '${entrada.value}');
    }
    return texto;
  }
}

String t(String clave, [Map<String, Object> valores = const {}]) =>
    GestorIdiomas.instancia.traducir(clave, valores);
