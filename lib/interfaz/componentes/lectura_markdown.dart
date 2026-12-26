// Compatibilidad con el renderizador Markdown hasta su migración a material_ui.
// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;

import '../../dominio/aviso_destacado.dart';
import '../../dominio/casillas.dart';
import '../../dominio/coloreado_codigo.dart';
import '../../dominio/diagramas/diagrama.dart';
import 'bloque_diagrama.dart';
import 'pintor_diagrama.dart';
import '../../dominio/formatos_markdown.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../tema_aplicacion.dart';
import 'aviso_lectura.dart';
import 'elementos_comunes.dart';

/// Pinta el Markdown de una nota, como `MarkdownBody`, pero analizado con
/// [FormatosMarkdown.documento]: el HTML es texto y no se aparta de la lectura.
///
/// El texto no se selecciona por párrafos: quien lo envuelva pone una sola
/// zona de selección para la nota entera.
class CuerpoLectura extends StatefulWidget {
  const CuerpoLectura({
    super.key,
    required this.texto,
    required this.hoja,
    this.constructores = const {},
    this.casilla,
    this.imagen,
    this.alAbrirEnlace,
  });
  final String texto;
  final MarkdownStyleSheet hoja;
  final Map<String, MarkdownElementBuilder> constructores;
  final MarkdownCheckboxBuilder? casilla;
  final MarkdownImageBuilder? imagen;
  final ValueChanged<String?>? alAbrirEnlace;

  @override
  State<CuerpoLectura> createState() => _EstadoCuerpoLectura();
}

class _EstadoCuerpoLectura extends State<CuerpoLectura>
    implements MarkdownBuilderDelegate {
  final _enlaces = <GestureRecognizer>[];

  /// Los enlaces de cada destino, en el orden del texto. Así una nota al pie
  /// encuentra su llamada y la llamada, su nota.
  final _porDestino = <String, List<GestureRecognizer>>{};

  /// Los constructores que crean sus propios enlaces al componer: se sueltan
  /// con los de aquí.
  final _marcados = <TextoMarcado>{};
  List<Widget> _bloques = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _componer();
  }

  @override
  void didUpdateWidget(CuerpoLectura anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.texto != widget.texto || anterior.hoja != widget.hoja) {
      _componer();
    }
  }

  @override
  void dispose() {
    _soltarEnlaces();
    super.dispose();
  }

  void _soltarEnlaces() {
    for (final enlace in _enlaces) {
      enlace.dispose();
    }
    _enlaces.clear();
    _porDestino.clear();
    for (final marcado in _marcados) {
      marcado.soltarEnlaces();
    }
    _marcados.clear();
  }

  void _componer() {
    _soltarEnlaces();
    _marcados.addAll(widget.constructores.values.whereType<TextoMarcado>());
    final hoja = MarkdownStyleSheet.fromTheme(Theme.of(context))
        .copyWith(textScaler: MediaQuery.textScalerOf(context))
        .merge(widget.hoja);
    final constructores = {...widget.constructores};
    List<Widget> pintar(List<md.Node> nodos, MarkdownStyleSheet hoja) =>
        MarkdownBuilder(
          delegate: this,
          selectable: false,
          styleSheet: hoja,
          imageDirectory: null,
          imageBuilder: widget.imagen,
          checkboxBuilder: widget.casilla,
          bulletBuilder: null,
          builders: constructores,
          paddingBuilders: const {},
          listItemCrossAxisAlignment:
              MarkdownListItemCrossAxisAlignment.baseline,
          fitContent: true,
          // Un Intro basta para pasar a la línea siguiente.
          softLineBreak: true,
        ).build(nodos);

    constructores[ConstructorAviso.etiqueta] = ConstructorAviso((aviso) {
      final tinta = TextStyle(
        color: TemaAplicacion.aviso(context, aviso.clase),
      );
      return AvisoLectura(
        clase: aviso.clase,
        plegable: aviso.plegado != null,
        plegado: aviso.plegado == '-',
        titulo: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: pintar([
            aviso.titulo,
          ], hoja.copyWith(strong: hoja.strong?.merge(tinta) ?? tinta)),
        ),
        contenido: pintar(aviso.contenido, hoja),
      );
    });
    _bloques = pintar(
      ConstructorAviso.apartar(
        FormatosMarkdown.analizar(widget.texto, bloques: Casillas.sintaxis),
      ),
      hoja,
    );
  }

  @override
  GestureRecognizer createLink(String text, String? href, String title) {
    final alPie = href != null && NotasAlPie.esEnlace(href);
    final enlace = TapGestureRecognizer()
      ..onTap = alPie
          ? () => _irANotaAlPie(href)
          : () => widget.alAbrirEnlace?.call(href);
    _enlaces.add(enlace);
    if (href != null) (_porDestino[href] ??= []).add(enlace);
    return enlace;
  }

  /// De una llamada `[^1]` a su nota, al final, o de la flecha de la nota a
  /// la llamada. Se busca el párrafo que lleva el enlace de vuelta.
  void _irANotaAlPie(String href) {
    final destino = NotasAlPie.destino(href, _porDestino);
    if (destino == null) return;
    Element? hallado;
    void visitar(Element elemento) {
      if (hallado != null) return;
      final caja = elemento.renderObject;
      if (elemento is RenderObjectElement && caja is RenderParagraph) {
        var lleva = false;
        caja.text.visitChildren((tramo) {
          lleva = tramo is TextSpan && identical(tramo.recognizer, destino);
          return !lleva;
        });
        if (lleva) {
          hallado = elemento;
          return;
        }
      }
      elemento.visitChildElements(visitar);
    }

    context.visitChildElements(visitar);
    final parrafo = hallado;
    if (parrafo == null) return;
    Scrollable.ensureVisible(
      parrafo,
      alignment: .3,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  @override
  TextSpan formatText(MarkdownStyleSheet styleSheet, String code) => TextSpan(
    style: styleSheet.code,
    text: code.replaceAll(RegExp(r'\n$'), ''),
  );

  @override
  Widget build(BuildContext context) => _bloques.length == 1
      ? _bloques.single
      : Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: _bloques,
        );
}

/// `#invert` al final de la dirección de una imagen. El renderizador se queda
/// con lo que va tras el «#», así que se le da escrito de otra manera.
abstract final class ImagenInvertida {
  static const _escrito = '#invert';
  static const _llevado = '%23invert';

  /// La dirección de la imagen y si se invierte con el tema oscuro.
  static (Uri, bool) de(Uri uri) {
    final texto = uri.toString();
    for (final marca in const [_escrito, _llevado]) {
      if (texto.endsWith(marca)) {
        return (
          Uri.parse(texto.substring(0, texto.length - marca.length)),
          true,
        );
      }
    }
    return (uri, false);
  }
}

typedef AvisoAnalizado = ({
  ClaseAviso clase,
  String? plegado,
  md.Node titulo,
  List<md.Node> contenido,
});

/// Los avisos destacados. El renderizador los pintaría como la cita que son:
/// antes de dárselos se cambian por un hueco, y al llegar a él se compone el
/// recuadro con lo que llevan dentro. Así sus casillas se cuentan en el orden
/// del texto.
class ConstructorAviso extends MarkdownElementBuilder {
  ConstructorAviso(this.construir);
  final Widget Function(AvisoAnalizado aviso) construir;

  static const etiqueta = 'aviso';
  static final _avisos = Expando<AvisoAnalizado>();

  /// Cambia en [nodos] cada aviso por su hueco, también los de dentro de
  /// listas, citas y otros avisos.
  static List<md.Node> apartar(List<md.Node> nodos) {
    for (var i = 0; i < nodos.length; i++) {
      final nodo = nodos[i];
      if (nodo is! md.Element) continue;
      if (nodo.attributes['src'] case final origen?
          when origen.endsWith(ImagenInvertida._escrito)) {
        nodo.attributes['src'] = origen.replaceFirst(
          ImagenInvertida._escrito,
          ImagenInvertida._llevado,
          origen.length - ImagenInvertida._escrito.length,
        );
      }
      final hijos = nodo.children;
      if (hijos == null) continue;
      apartar(hijos);
      final clase = ClaseAviso.values
          .asNameMap()[nodo.attributes[CitaOAviso.atributo]];
      if (clase == null) continue;
      final hueco = md.Element(etiqueta, []);
      _avisos[hueco] = (
        clase: clase,
        plegado: nodo.attributes[CitaOAviso.plegado],
        titulo: hijos.first,
        contenido: hijos.sublist(1),
      );
      nodos[i] = hueco;
    }
    return nodos;
  }

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) => switch (_avisos[element]) {
    final aviso? => construir(aviso),
    null => null,
  };
}

/// Dos toques seguidos en el mismo sitio. Solo observa: no disputa el gesto
/// con la selección del texto, que sigue funcionando igual, ni exige una pausa
/// entre los toques, así que un doble clic muy rápido también cuenta.
class DobleToque {
  DobleToque(this.alRepetir);
  final VoidCallback alRepetir;

  int? _puntero;
  Offset? _inicio;
  bool _segundo = false;

  /// Dónde se dio el toque anterior, mientras aún puede repetirse.
  Offset? _primero;
  Timer? _plazo;

  void abajo(PointerDownEvent toque) {
    final primero = _primero;
    _segundo =
        primero != null &&
        (toque.position - primero).distance <= kDoubleTapSlop;
    _olvidar();
    _puntero = toque.pointer;
    _inicio = toque.position;
  }

  void arriba(PointerUpEvent toque) {
    if (toque.pointer != _puntero) return;
    final quieto = (toque.position - _inicio!).distance <= kDoubleTapTouchSlop;
    final segundo = _segundo;
    cancelar();
    // Arrastrar para seleccionar o para desplazar no es un toque.
    if (!quieto) return;
    if (segundo) return alRepetir();
    _primero = toque.position;
    _plazo = Timer(kDoubleTapTimeout, _olvidar);
  }

  void cancelar() {
    _puntero = null;
    _inicio = null;
    _segundo = false;
  }

  void _olvidar() {
    _plazo?.cancel();
    _plazo = null;
    _primero = null;
  }

  void liberar() => _olvidar();
}

/// [DobleToque] para un tramo de texto. El texto solo admite los
/// reconocedores que conoce, de modo que se presenta como el doble toque de
/// Flutter (y así lo anuncian los lectores de pantalla), pero cuenta por su
/// cuenta y no entra en la disputa de gestos.
class GestoDobleToque extends DoubleTapGestureRecognizer {
  GestoDobleToque(VoidCallback alRepetir) : _toques = DobleToque(alRepetir) {
    onDoubleTap = alRepetir;
  }
  final DobleToque _toques;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _toques.abajo(event);
    GestureBinding.instance.pointerRouter.addRoute(event.pointer, _seguir);
  }

  void _seguir(PointerEvent evento) {
    if (evento is PointerUpEvent) {
      _toques.arriba(evento);
    } else if (evento is PointerCancelEvent) {
      _toques.cancelar();
    } else {
      return;
    }
    GestureBinding.instance.pointerRouter.removeRoute(evento.pointer, _seguir);
  }

  @override
  void dispose() {
    _toques.liberar();
    super.dispose();
  }
}

/// Código que se copia con un doble clic o un doble toque. Atiende las dos
/// etiquetas: `pre` para los bloques y `code` para el código dentro del texto.
class CodigoCopiable extends MarkdownElementBuilder {
  CodigoCopiable({required this.estiloBloque, required this.alCopiar});
  final TextStyle estiloBloque;
  final ValueChanged<String> alCopiar;

  /// El `code` de un bloque ya lo pinta [visitText].
  bool _enBloque = false;

  /// El lenguaje escrito tras las comillas del bloque que se está pintando.
  String? _lenguaje;

  @override
  void visitElementBefore(md.Element element) {
    if (element.tag == 'pre') {
      _enBloque = true;
      _lenguaje = null;
    } else if (element.tag == 'code' && _enBloque) {
      _lenguaje = ColoreadoCodigo.lenguaje(element.attributes['class']);
    }
  }

  @override
  Widget visitText(md.Text text, TextStyle? preferredStyle) => BloqueCodigo(
    codigo: text.text.endsWith('\n')
        ? text.text.substring(0, text.text.length - 1)
        : text.text,
    lenguaje: _lenguaje,
    estilo: estiloBloque,
    alCopiar: alCopiar,
  );

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    if (element.tag == 'pre') {
      _enBloque = false;
      return null;
    }
    if (_enBloque) return null;
    final codigo = element.textContent;
    // Un texto con su gesto: el renderizador lo une al resto del párrafo.
    return Text.rich(
      TextSpan(
        text: codigo,
        style: parentStyle?.merge(preferredStyle) ?? preferredStyle,
        recognizer: GestoDobleToque(() => alCopiar(codigo)),
      ),
    );
  }
}

/// Bloque de código que pasa a la línea siguiente en lugar de recortarse. Se
/// copia entero con un doble clic o con su botón.
class BloqueCodigo extends StatefulWidget {
  const BloqueCodigo({
    super.key,
    required this.codigo,
    required this.estilo,
    required this.alCopiar,
    this.lenguaje,
  });
  final String codigo;

  /// Con un lenguaje que Notekat conoce, el código se lee en colores.
  final String? lenguaje;
  final TextStyle estilo;
  final ValueChanged<String> alCopiar;

  @override
  State<BloqueCodigo> createState() => _EstadoBloqueCodigo();
}

class _EstadoBloqueCodigo extends State<BloqueCodigo> {
  late final _toques = DobleToque(() => widget.alCopiar(widget.codigo));

  @override
  void dispose() {
    _toques.liberar();
    super.dispose();
  }

  /// Las fichas solo se recalculan si cambia el código o su lenguaje.
  List<Ficha>? _fichas;
  (String, String?)? _de;

  /// Lo que dibuja un bloque `mermaid`; nulo si es otro lenguaje o si pide
  /// algo que Notekat no dibuja, y entonces se lee el código.
  DibujoDiagrama? _dibujo;

  void _leer() {
    final clave = (widget.codigo, widget.lenguaje);
    if (_de == clave) return;
    _de = clave;
    _dibujo = widget.lenguaje == Diagrama.lenguaje
        ? PinturaDiagrama.leer(widget.codigo)
        : null;
    _fichas = ColoreadoCodigo.fichas(widget.codigo, widget.lenguaje);
  }

  TextSpan _coloreado(BuildContext context) {
    final estilos = TemaAplicacion.estilosCodigo(context);
    return TextSpan(
      children: [
        for (final ficha in _fichas!)
          TextSpan(text: ficha.texto, style: estilos[ficha.tipo]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => RevelarAlPasar(
    construir: (context, visible) {
      final codigo = widget.codigo;
      _leer();
      final dibujo = _dibujo;
      // Con ratón el botón aparece al pasar; sin él se le reserva su sitio.
      final fijo = !RendererBinding.instance.mouseTracker.mouseIsConnected;
      // El botón queda fuera: pulsarlo dos veces no cuenta como doble clic.
      return Stack(
        children: [
          if (dibujo != null)
            Padding(
              // Deja libre el sitio del botón de copiar.
              padding: const EdgeInsets.fromLTRB(8, 40, 8, 12),
              child: BloqueDiagrama(dibujo: dibujo),
            )
          else
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (toque) {
                if (toque.buttons == kPrimaryButton) _toques.abajo(toque);
              },
              onPointerUp: _toques.arriba,
              onPointerCancel: (_) => _toques.cancelar(),
              child: Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  16,
                  16,
                  fijo ? 44 : 16,
                  16,
                ),
                child: SizedBox(
                  width: double.infinity,
                  // Se selecciona con el resto de la nota.
                  child: Text.rich(_coloreado(context), style: widget.estilo),
                ),
              ),
            ),
          PositionedDirectional(
            top: 6,
            end: 6,
            child: Visibility(
              visible: visible,
              maintainState: true,
              maintainAnimation: true,
              maintainSize: true,
              // Oculto a la vista, pero el lector de pantalla lo encuentra.
              maintainSemantics: true,
              maintainInteractivity: true,
              child: IconButton(
                key: const Key('copiar-codigo'),
                tooltip: t('Copiar código'),
                icon: const Icon(Icons.copy_outlined, size: 15),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 30,
                  height: 30,
                ),
                style: IconButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.surface,
                  side: BorderSide(color: Theme.of(context).dividerColor),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(7),
                  ),
                ),
                onPressed: () => widget.alCopiar(codigo),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// Texto resaltado o subrayado. El renderizador no conoce estas etiquetas: se
/// le entrega un texto con formato que él une al resto del párrafo.
class TextoMarcado extends MarkdownElementBuilder {
  TextoMarcado(this.estilos, this.alAbrir);

  /// Estilo de cada etiqueta que puede haber dentro.
  final Map<String, TextStyle?> estilos;
  final ValueChanged<String?> alAbrir;
  final _enlaces = <GestureRecognizer>[];

  /// Quien compone con él los suelta cuando deja de usar lo compuesto.
  void soltarEnlaces() {
    for (final enlace in _enlaces) {
      enlace.dispose();
    }
    _enlaces.clear();
  }

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) => Text.rich(TextSpan(children: _fragmentos(element, parentStyle, null)));

  /// En una sola lista: así se une al texto que lo rodea.
  List<InlineSpan> _fragmentos(
    md.Node nodo,
    TextStyle? estilo,
    GestureRecognizer? gesto,
  ) {
    if (nodo is! md.Element) {
      return [
        TextSpan(text: nodo.textContent, style: estilo, recognizer: gesto),
      ];
    }
    if (nodo.tag == 'br') return [TextSpan(text: '\n', style: estilo)];
    if (nodo.tag == 'img') {
      return [TextSpan(text: nodo.attributes['alt'] ?? '', style: estilo)];
    }
    // Un resaltado de color busca antes el estilo del suyo.
    final suyo =
        estilos['${nodo.tag}:${nodo.attributes['class']}'] ?? estilos[nodo.tag];
    final propio = estilo?.merge(suyo) ?? suyo;
    if (nodo.tag == 'a') {
      gesto = TapGestureRecognizer()
        ..onTap = () => alAbrir(nodo.attributes['href']);
      _enlaces.add(gesto);
    }
    return [
      for (final hijo in nodo.children ?? const <md.Node>[])
        ..._fragmentos(hijo, propio, gesto),
    ];
  }
}

/// Reparte el ancho como una tabla HTML: según el contenido de cada columna y
/// sin partir palabras. Si ni así cabe, la tabla se desplaza en horizontal.
class AnchoColumna extends IntrinsicColumnWidth {
  const AnchoColumna(this.disponible);
  final double disponible;

  /// Una palabra más larga que esto sí se parte.
  static const _palabraMaxima = 220.0;

  /// El texto seleccionable reserva sitio para el cursor al componer líneas.
  static const _cursor = 4.0;

  double _ancho(Iterable<RenderBox> celdas) {
    final tabla = celdas.firstOrNull?.parent;
    if (tabla is! RenderTable || !disponible.isFinite) {
      return super.maxIntrinsicWidth(celdas, double.infinity);
    }
    // Dentro de citas y listas el espacio es menor que el de la nota.
    var espacio = disponible;
    for (RenderObject? r = tabla.parent; r != null; r = r.parent) {
      if (r is RenderBox && r.constraints.hasBoundedWidth) {
        espacio = math.min(espacio, r.constraints.maxWidth - 1);
        break;
      }
    }
    (double, double) medir(Iterable<RenderBox> columna) {
      var minimo = 0.0, maximo = 0.0;
      for (final celda in columna) {
        minimo = math.max(minimo, celda.getMinIntrinsicWidth(double.infinity));
        maximo = math.max(maximo, celda.getMaxIntrinsicWidth(double.infinity));
      }
      minimo = math.min(minimo + _cursor, _palabraMaxima);
      return (minimo, math.max(minimo, maximo + _cursor));
    }

    var minimos = 0.0, maximos = 0.0;
    for (var i = 0; i < tabla.columns; i++) {
      final (minimo, maximo) = medir(tabla.column(i));
      minimos += minimo;
      maximos += maximo;
    }
    final (minimo, maximo) = medir(celdas);
    if (maximos <= 0) return 0;
    if (maximos <= espacio) return maximo * espacio / maximos;
    if (minimos >= espacio) return minimo;
    return minimo +
        (maximo - minimo) * (espacio - minimos) / (maximos - minimos);
  }

  @override
  double minIntrinsicWidth(Iterable<RenderBox> cells, double containerWidth) =>
      _ancho(cells);

  @override
  double maxIntrinsicWidth(Iterable<RenderBox> cells, double containerWidth) =>
      _ancho(cells);

  @override
  bool operator ==(Object other) =>
      other is AnchoColumna && other.disponible == disponible;

  @override
  int get hashCode => disponible.hashCode;
}
