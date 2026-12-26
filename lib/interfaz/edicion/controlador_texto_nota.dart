// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import 'resaltado_markdown.dart';
import '../../dominio/color_resaltado.dart';
import '../../dominio/clave_busqueda.dart';
import '../tema_aplicacion.dart';

/// Búsqueda literal y colores sin modificar el Markdown ni su composición IME.
class ControladorTextoNota extends TextEditingController {
  ControladorTextoNota({super.text});
  String esquema = EsquemaEditor.predeterminado;

  /// Vista viva: el texto se ve como al leer y las marcas solo asoman en las
  /// líneas del cursor. El Markdown no cambia: lo oculto sigue ahí.
  bool vistaViva = false;

  /// Sin foco, ninguna línea enseña sus marcas.
  FocusNode? foco;

  /// Ancho del texto: lo que ocupan una línea divisoria o una imagen.
  double ancho = 600;

  /// Dibuja la imagen de `![texto](destino)`; nulo si no la encuentra.
  Widget? Function(String destino, String? alternativa)? imagen;

  /// Marca o desmarca la casilla cuyo espacio o equis está en la posición.
  /// Sin él, las casillas se ven pero no se pulsan.
  void Function(int posicion)? alAlternarCasilla;
  String? _textoVivo;
  AnalisisVivo? _analisisVivo;
  String? _textoResaltado;
  List<TramoMarkdown> _tramos = const [];
  List<TramoCodigo> _codigo = const [];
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
  static List<TextRange> _sinTildes(String consulta, String texto) => [
    for (final m in patronClave(
      claveBusqueda(consulta),
    ).allMatches(claveBusqueda(texto)))
      TextRange(start: m.start, end: m.end),
  ];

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
    if (vistaViva) return _vivo(context, style, withComposing);
    final estilos = EsquemaEditor.estilos(context, esquema);
    if (estilos.isNotEmpty && _textoResaltado != text) {
      _textoResaltado = text;
      final analisis = ResaltadoMarkdown.analizarConCodigo(text);
      _tramos = analisis.tramos;
      _codigo = analisis.codigo;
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
              (
                inicio: tramo.inicio,
                fin: tramo.fin,
                estilo: tramo.parte == ParteMarkdown.resaltado
                    ? propio.copyWith(
                        backgroundColor: TemaAplicacion.resaltado(
                          context,
                          ColorResaltado.en(text, tramo.inicio + 2),
                        ),
                      )
                    : propio,
              ),
        // El esquema sobrio apaga los colores, también los del código.
        if (estilos.isNotEmpty && esquema != 'sobrio')
          ...ResaltadoMarkdown.estilosCodigo(context, _codigo),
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

  /// La línea, o líneas, en que está el cursor: ahí se ven las marcas.
  TextRange _lineasActivas() {
    final seleccion = selection;
    if (!(foco?.hasFocus ?? true) || !seleccion.isValid) return TextRange.empty;
    final inicio = seleccion.start.clamp(0, text.length);
    final fin = seleccion.end.clamp(0, text.length);
    final hasta = text.indexOf('\n', fin);
    return TextRange(
      start: inicio == 0 ? 0 : text.lastIndexOf('\n', inicio - 1) + 1,
      end: hasta < 0 ? text.length : hasta,
    );
  }

  static const _oculto = TextStyle(
    fontSize: .01,
    letterSpacing: 0,
    wordSpacing: 0,
    color: Color(0x00000000),
    backgroundColor: Color(0x00000000),
    decoration: TextDecoration.none,
  );

  static const _tamanosEncabezado = [1.5, 1.3, 1.15, 1.05, 1.0, .92];

  TextSpan _vivo(BuildContext context, TextStyle? style, bool withComposing) {
    if (_textoVivo != text) {
      _textoVivo = text;
      _analisisVivo = ResaltadoMarkdown.analizarVivo(text);
    }
    final analisis = _analisisVivo!;
    final tema = Theme.of(context);
    final color = tema.colorScheme;
    final tenue = TemaAplicacion.tenue(context);
    final base = style?.fontSize ?? 15;
    final activas = _lineasActivas();
    bool activa(int inicio, int fin) =>
        activas.isValid && inicio >= activas.start && fin <= activas.end;
    bool enBloque(int posicion) =>
        analisis.bloques.any((b) => posicion >= b.inicio && posicion <= b.fin);
    // Del mismo tamaño que el texto: así todas sus líneas miden lo mismo.
    final codigoBloque = TextStyle(
      fontFamily: 'JetBrainsMono',
      letterSpacing: 0,
      color: color.onSurfaceVariant,
    );
    TextStyle? estiloDe(TramoMarkdown tramo) => switch (tramo.parte) {
      ParteMarkdown.encabezado => () {
        final linea = text.substring(tramo.inicio, tramo.fin).trimLeft();
        final nivel =
            linea.length - linea.replaceFirst(RegExp('^#+'), '').length;
        return TextStyle(
          fontSize: base * _tamanosEncabezado[(nivel - 1).clamp(0, 5)],
          fontWeight: nivel <= 1 ? FontWeight.w700 : FontWeight.w600,
          height: 1.45,
          color: nivel >= 5 ? color.onSurfaceVariant : color.onSurface,
        );
      }(),
      ParteMarkdown.marca => TextStyle(color: color.primary),
      ParteMarkdown.negrita => const TextStyle(fontWeight: FontWeight.w700),
      ParteMarkdown.cursiva => const TextStyle(fontStyle: FontStyle.italic),
      ParteMarkdown.tachado => TextStyle(
        color: tenue,
        decoration: TextDecoration.lineThrough,
      ),
      ParteMarkdown.resaltado => TextStyle(
        backgroundColor: TemaAplicacion.resaltado(
          context,
          ColorResaltado.en(text, tramo.inicio + 2),
        ),
        color: color.onSurface,
      ),
      ParteMarkdown.subrayado => const TextStyle(
        decoration: TextDecoration.underline,
      ),
      ParteMarkdown.codigo =>
        enBloque(tramo.inicio)
            ? codigoBloque
            : TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: base * .9,
                letterSpacing: 0,
                color: color.primary,
                backgroundColor: color.primary.withValues(alpha: .09),
              ),
      ParteMarkdown.enlace => TextStyle(
        color: color.primary,
        decoration: TextDecoration.underline,
        decorationColor: color.primary.withValues(alpha: .45),
      ),
      ParteMarkdown.etiqueta => TextStyle(color: color.tertiary),
      ParteMarkdown.cita => TextStyle(
        color: color.onSurfaceVariant,
        fontStyle: FontStyle.italic,
      ),
      ParteMarkdown.separador => TextStyle(color: tenue),
    };

    final piezas = <int, PiezaTexto>{};
    final tramos = <({int inicio, int fin, TextStyle estilo})>[
      for (final tramo in analisis.tramos)
        if (estiloDe(tramo) case final estilo?)
          (inicio: tramo.inicio, fin: tramo.fin, estilo: estilo),
      ...ResaltadoMarkdown.estilosCodigo(context, analisis.codigo),
    ];
    for (final pieza in analisis.piezas) {
      if (activa(pieza.posicion, pieza.posicion + 1)) continue;
      piezas[pieza.posicion] = pieza;
      // Un tramo propio garantiza un fragmento de un solo carácter.
      tramos.add((
        inicio: pieza.posicion,
        fin: pieza.posicion + 1,
        estilo: const TextStyle(),
      ));
      if (pieza.pieza == PiezaViva.casilla && text[pieza.posicion] != ' ') {
        // Lo hecho se aparta, como al leer.
        final fin = text.indexOf('\n', pieza.posicion);
        var inicio = pieza.posicion + 2;
        while (inicio < text.length &&
            (text[inicio] == ' ' || text[inicio] == '\t')) {
          inicio++;
        }
        tramos.add((
          inicio: inicio,
          fin: fin < 0 ? text.length : fin,
          estilo: TextStyle(
            color: tenue,
            decoration: TextDecoration.lineThrough,
          ),
        ));
      }
    }
    final resaltado = TextStyle(
      backgroundColor: color.primary.withValues(alpha: .25),
    );
    for (final coincidencia in coincidencias) {
      tramos.add((
        inicio: coincidencia.start,
        fin: coincidencia.end,
        estilo: resaltado,
      ));
    }
    if (withComposing &&
        value.isComposingRangeValid &&
        !value.composing.isCollapsed) {
      tramos.add((
        inicio: value.composing.start,
        fin: value.composing.end,
        estilo: const TextStyle(decoration: TextDecoration.underline),
      ));
    }
    // Lo último: ni la negrita ni el resaltado devuelven el tamaño a lo oculto.
    final marcaVisible = TextStyle(
      color: tenue,
      fontWeight: FontWeight.w400,
      fontStyle: FontStyle.normal,
      decoration: TextDecoration.none,
      backgroundColor: const Color(0x00000000),
    );
    for (final marca in analisis.marcas) {
      tramos.add((
        inicio: marca.inicio,
        fin: marca.fin,
        estilo: activa(marca.inicio, marca.fin) ? marcaVisible : _oculto,
      ));
    }

    var posicion = 0;
    return TextSpan(
      style: style,
      children: [
        for (final fragmento in ResaltadoMarkdown.fragmentos(text, tramos))
          () {
            final desde = posicion;
            posicion += fragmento.text!.length;
            final pieza = piezas[desde];
            if (pieza == null || fragmento.text!.length != 1) return fragmento;
            return _pieza(
              context,
              pieza,
              (style ?? const TextStyle()).merge(fragmento.style),
            );
          }(),
      ],
    );
  }

  InlineSpan _pieza(BuildContext context, PiezaTexto pieza, TextStyle estilo) {
    final color = Theme.of(context).colorScheme;
    final tamano = estilo.fontSize ?? 15;
    switch (pieza.pieza) {
      case PiezaViva.vineta:
        return WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          style: estilo,
          child: Text(
            '•',
            style: estilo.copyWith(
              color: color.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        );
      case PiezaViva.casilla:
        final marcada = text[pieza.posicion] != ' ';
        final alternar = alAlternarCasilla;
        final icono = Icon(
          marcada ? Icons.check_box : Icons.check_box_outline_blank,
          size: tamano * 1.3,
          color: color.primary,
        );
        return WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          style: estilo,
          child: Semantics(
            checked: marcada,
            enabled: alternar != null,
            child: alternar == null
                ? icono
                : MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      key: ValueKey('casilla-viva-${pieza.posicion}'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => alternar(pieza.posicion),
                      child: icono,
                    ),
                  ),
          ),
        );
      case PiezaViva.separador:
        return WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          style: estilo,
          child: SizedBox(
            width: (ancho - 2).clamp(8, double.infinity),
            height: tamano,
            child: Center(
              child: Divider(height: 1, color: Theme.of(context).dividerColor),
            ),
          ),
        );
      case PiezaViva.cita:
        return WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          style: estilo,
          child: Container(
            width: 3,
            height: tamano * 1.6,
            margin: const EdgeInsetsDirectional.only(end: 6),
            decoration: BoxDecoration(
              color: color.outline,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        );
      case PiezaViva.imagen:
        final destino = pieza.destino ?? '';
        final dibujo = imagen?.call(destino, pieza.alternativa);
        return WidgetSpan(
          alignment: PlaceholderAlignment.bottom,
          style: estilo,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: (ancho - 2).clamp(8, double.infinity),
              maxHeight: 360,
            ),
            child:
                dibujo ??
                Text(
                  pieza.alternativa?.isNotEmpty == true
                      ? pieza.alternativa!
                      : destino,
                  style: estilo.copyWith(color: color.primary),
                ),
          ),
        );
    }
  }
}
