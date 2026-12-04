// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import 'resaltado_markdown.dart';
import '../../dominio/clave_busqueda.dart';

/// Búsqueda literal y colores sin modificar el Markdown ni su composición IME.
class ControladorTextoNota extends TextEditingController {
  ControladorTextoNota({super.text});
  String esquema = EsquemaEditor.predeterminado;
  String? _textoResaltado;
  List<TramoMarkdown> _tramos = const [];
  String _consulta = '';
  bool _distinguirMayusculas = false;
  String? _textoAnalizado;
  List<TextRange> _coincidencias = [];

  void buscar(String consulta, {required bool distinguirMayusculas}) {
    _consulta = consulta;
    _distinguirMayusculas = distinguirMayusculas;
    _textoAnalizado = null;
    notifyListeners();
  }

  /// Sin distinguir mayúsculas tampoco se distinguen tildes, como en la
  /// búsqueda de notas: «guia» marca «Guía».
  static List<TextRange> _sinTildes(String consulta, String texto) {
    final buscada = claveBusqueda(consulta);
    final clave = claveBusqueda(texto);
    final resultado = <TextRange>[];
    for (
      var inicio = clave.indexOf(buscada);
      inicio >= 0;
      inicio = clave.indexOf(buscada, inicio + buscada.length)
    ) {
      resultado.add(TextRange(start: inicio, end: inicio + buscada.length));
    }
    return resultado;
  }

  List<TextRange> get coincidencias {
    if (_textoAnalizado != text) {
      _textoAnalizado = text;
      _coincidencias = _consulta.isEmpty
          ? []
          : _distinguirMayusculas
          ? RegExp(RegExp.escape(_consulta), unicode: true)
                .allMatches(text)
                .map((m) => TextRange(start: m.start, end: m.end))
                .toList()
          : _sinTildes(_consulta, text);
    }
    return List.unmodifiable(_coincidencias);
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final estilos = EsquemaEditor.estilos(context, esquema);
    if (estilos.isNotEmpty && _textoResaltado != text) {
      _textoResaltado = text;
      _tramos = ResaltadoMarkdown.analizar(text);
    }
    final resaltado = TextStyle(
      backgroundColor: Theme.of(context).colorScheme.primary
          .withValues(alpha: .25),
    );
    final composicion =
        withComposing &&
            value.isComposingRangeValid &&
            !value.composing.isCollapsed
        ? value.composing
        : null;
    return TextSpan(
      style: style,
      children: ResaltadoMarkdown.fragmentos(text, [
        if (estilos.isNotEmpty)
          for (final tramo in _tramos)
            if (estilos[tramo.parte] case final propio?)
              (inicio: tramo.inicio, fin: tramo.fin, estilo: propio),
        for (final coincidencia in coincidencias)
          (
            inicio: coincidencia.start,
            fin: coincidencia.end,
            estilo: resaltado,
          ),
        if (composicion != null)
          (
            inicio: composicion.start,
            fin: composicion.end,
            estilo: const TextStyle(decoration: TextDecoration.underline),
          ),
      ]),
    );
  }
}
