import 'package:flutter/services.dart';

import '../registro_plugins.dart';
import 'manifiesto_plugin.dart';

/// Fichas XML de los plugins incluidos en Notekat.
abstract final class FichasIntegradas {
  static Future<Map<String, ManifiestoPlugin>>? _carga;

  static Future<Map<String, ManifiestoPlugin>> cargar() => _carga ??= _leer();

  static Future<Map<String, ManifiestoPlugin>> _leer() async => {
    for (final plugin in RegistroPlugins.integrados)
      plugin.identificador: ManifiestoPlugin.leer(
        await rootBundle.loadString(
          'recursos/plugins/${plugin.identificador}.xml',
        ),
      ),
  };
}
