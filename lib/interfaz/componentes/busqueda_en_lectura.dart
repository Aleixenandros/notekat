// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/coincidencias_busqueda.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../tema_aplicacion.dart';
import 'nota_incrustada.dart';

/// Lo buscado con lo que se ha llegado a una nota que se está leyendo: la
/// lectura lo señala y se pasa de una coincidencia a otra sin cambiar a
/// Editar. Hay una por bóveda y dura mientras se siga leyendo esa nota; al
/// abrir otra o al dejar de leer se cierra sola.
class BusquedaLectura extends ChangeNotifier {
  BusquedaLectura._(this._boveda);

  /// La de [boveda]. La pantalla que la abre y la lectura que la pinta
  /// llegan así a la misma.
  factory BusquedaLectura.de(ControladorBoveda boveda) =>
      _porBoveda[boveda] ??= BusquedaLectura._(boveda);

  static final _porBoveda = Expando<BusquedaLectura>();

  final ControladorBoveda _boveda;
  String? _nota;
  String _consulta = '';
  List<String> _terminos = const [];
  VoidCallback? _alVolver;
  int _serie = 0;
  int _movimientos = 0;
  int _actual = 0;
  int? _total;

  /// Si está señalando lo buscado en la lectura de [nota].
  bool activaEn(String nota) => _nota == nota;

  /// Lo que se escribió para buscar.
  String get consulta => _consulta;

  /// Lo que se señala, ya sin mayúsculas ni tildes.
  List<String> get terminos => _terminos;

  /// Cambia cada vez que se abre: la lectura busca de nuevo.
  int get serie => _serie;

  /// Cambia cada vez que se pide otra coincidencia, aunque sea la misma: la
  /// lectura vuelve a llevar hasta ella.
  int get movimientos => _movimientos;

  /// Cuál es la coincidencia actual, contando desde cero.
  int get actual => _actual;

  /// Cuántas hay en la lectura, o `null` mientras no se han contado.
  int? get total => _total;

  /// Si se sabe adónde volver: los resultados de los que se viene.
  bool get puedeVolver => _alVolver != null;

  /// Abierta y en modo Leer. Lo que está en la papelera solo se lee.
  bool _seLee(String id) {
    final nota = _boveda.notaPorId(id);
    return nota != null &&
        _boveda.notaSeleccionada?.id == id &&
        (nota.eliminada || _boveda.modoEditor == ModoEditor.leer);
  }

  /// Empieza a señalar [terminos], ya pasados por `claveBusqueda`, en la
  /// lectura de [nota], desde la primera coincidencia. [consulta] es lo que
  /// se escribió y [alVolver], cómo se regresa a los resultados. Si esa nota
  /// no se está leyendo no hace nada y devuelve `false`.
  bool abrir({
    required String nota,
    required String consulta,
    required List<String> terminos,
    VoidCallback? alVolver,
  }) {
    if (!_seLee(nota)) return false;
    if (_nota == null) _boveda.addListener(_revisar);
    _nota = nota;
    _consulta = consulta.trim();
    _terminos = List.unmodifiable(terminos);
    _alVolver = alVolver;
    _serie++;
    _actual = 0;
    _total = null;
    notifyListeners();
    return true;
  }

  void _revisar() {
    final nota = _nota;
    if (nota != null && !_seLee(nota)) cerrar();
  }

  void siguiente() => _mover(1);

  void anterior() => _mover(-1);

  /// Tras la última se vuelve a la primera, y al revés.
  void _mover(int paso) {
    final total = _total ?? 0;
    if (_nota == null || total == 0) return;
    _actual = (_actual + paso) % total;
    _movimientos++;
    notifyListeners();
  }

  /// La lectura dice cuántas coincidencias ha encontrado.
  void contar(int total) {
    if (_nota == null || _total == total) return;
    _total = total;
    _actual = total == 0 ? 0 : _actual.clamp(0, total - 1);
    notifyListeners();
  }

  /// Regresa a los resultados; la búsqueda sigue abierta en la nota.
  void volver() => _alVolver?.call();

  void cerrar() {
    if (_nota == null) return;
    _boveda.removeListener(_revisar);
    _nota = null;
    _terminos = const [];
    _alVolver = null;
    _total = null;
    notifyListeners();
  }
}

/// Barra discreta sobre la lectura cuando se llega desde unos resultados:
/// cuántas coincidencias hay, en cuál se está, pasar a la anterior o a la
/// siguiente y volver a los resultados. No tiene campos de texto, así que
/// en el móvil no abre el teclado.
class BarraBusquedaLectura extends StatelessWidget {
  const BarraBusquedaLectura({
    super.key,
    required this.busqueda,
    required this.nota,
  });
  final BusquedaLectura busqueda;

  /// La nota que se está leyendo debajo.
  final String nota;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: busqueda,
    builder: (context, _) => !busqueda.activaEn(nota)
        ? const SizedBox.shrink()
        : LayoutBuilder(
            builder: (context, limites) =>
                _barra(context, limites.maxWidth < 580),
          ),
  );

  Widget _barra(BuildContext context, bool compacta) {
    final tema = Theme.of(context);
    final total = busqueda.total;
    final hay = total != null && total > 0;
    final posicion = {'actual': busqueda.actual + 1, 'total': total ?? 0};
    final cuenta = total == null
        ? ''
        : hay
        ? t('{actual} de {total}', posicion)
        : t('Sin coincidencias en la lectura');
    final tenue = TemaAplicacion.tenue(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): busqueda.cerrar,
      },
      child: ColoredBox(
        key: const Key('busqueda-lectura'),
        color: tema.colorScheme.primary.withValues(alpha: .06),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: compacta ? 6 : 14),
          // Un grupo: el tabulador recorre sus controles seguidos, sin
          // saltar al texto de debajo, que al desplazarse queda a su altura.
          child: FocusTraversalGroup(
            child: Row(
              children: [
                // En estrecho, la flecha de volver de cualquier búsqueda.
                if (busqueda.puedeVolver && compacta)
                  IconButton(
                    key: const Key('lectura-volver'),
                    tooltip: t('Volver a resultados'),
                    icon: const Icon(Icons.arrow_back, size: 20),
                    onPressed: busqueda.volver,
                  )
                else if (busqueda.puedeVolver)
                  TextButton.icon(
                    key: const Key('lectura-volver'),
                    onPressed: busqueda.volver,
                    icon: const Icon(Icons.arrow_back, size: 18),
                    label: Text(t('Volver a resultados')),
                  ),
                const SizedBox(width: 8),
                Expanded(
                  // Al cambiar de coincidencia, el lector de pantalla lo dice.
                  child: Semantics(
                    container: true,
                    liveRegion: true,
                    label: hay
                        ? t('Coincidencia {actual} de {total}', posicion)
                        : cuenta,
                    child: ExcludeSemantics(
                      child: Text.rich(
                        TextSpan(
                          text: cuenta,
                          children: [
                            // La cuenta va delante: si falta sitio, se recorta
                            // lo buscado, que ya se ve señalado en el texto.
                            if (!compacta && busqueda.consulta.isNotEmpty)
                              TextSpan(
                                text: '  ·  ${busqueda.consulta}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w400,
                                  color: tenue,
                                ),
                              ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          fontFeatures: TemaAplicacion.cifrasTabulares,
                          color: hay ? tema.colorScheme.onSurface : tenue,
                        ),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('lectura-anterior'),
                  tooltip: t('Coincidencia anterior'),
                  icon: const Icon(Icons.keyboard_arrow_up),
                  onPressed: hay ? busqueda.anterior : null,
                ),
                IconButton(
                  key: const Key('lectura-siguiente'),
                  tooltip: t('Coincidencia siguiente'),
                  icon: const Icon(Icons.keyboard_arrow_down),
                  onPressed: hay ? busqueda.siguiente : null,
                ),
                IconButton(
                  key: const Key('lectura-cerrar'),
                  tooltip: t('Cerrar búsqueda'),
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: busqueda.cerrar,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Señala en la lectura de una nota lo que busca [busqueda] y lleva hasta la
/// coincidencia actual. Se busca en lo que se lee, no en el Markdown: vale
/// sin encabezados y dentro de tablas y de bloques de código. Lo de una nota
/// incrustada no es de esta y no cuenta.
class ResaltadoLectura extends StatefulWidget {
  const ResaltadoLectura({
    super.key,
    required this.busqueda,
    required this.nota,
    required this.texto,
    required this.child,
  });
  final BusquedaLectura busqueda;

  /// La nota que se lee dentro.
  final String nota;

  /// Su texto: si cambia, las coincidencias se buscan de nuevo.
  final String texto;
  final Widget child;

  @override
  State<ResaltadoLectura> createState() => _EstadoResaltadoLectura();
}

/// Una coincidencia en la lectura: el párrafo pintado y el tramo de su texto.
typedef _Marca = ({RenderParagraph parrafo, int inicio, int fin});

class _EstadoResaltadoLectura extends State<ResaltadoLectura> {
  List<_Marca> _marcas = const [];

  /// Lo último que se atendió de la búsqueda.
  int _serie = -1;
  int _movimientos = 0;
  bool _pendiente = false;

  /// Vuelve a pintar sin reconstruir: lo que se mueve dentro, como una tabla
  /// ancha, puede no repintar esta capa.
  final _repintar = ValueNotifier(0);

  bool get _activa => widget.busqueda.activaEn(widget.nota);

  @override
  void initState() {
    super.initState();
    widget.busqueda.addListener(_alCambiarBusqueda);
    if (_activa) _programar();
  }

  @override
  void didUpdateWidget(ResaltadoLectura anterior) {
    super.didUpdateWidget(anterior);
    final otra = anterior.busqueda != widget.busqueda;
    if (otra) {
      anterior.busqueda.removeListener(_alCambiarBusqueda);
      widget.busqueda.addListener(_alCambiarBusqueda);
    }
    if (otra ||
        anterior.nota != widget.nota ||
        anterior.texto != widget.texto) {
      // Los párrafos van a ser otros: lo señalado en ellos ya no vale.
      _marcas = const [];
      if (_activa) _programar();
    }
  }

  @override
  void dispose() {
    widget.busqueda.removeListener(_alCambiarBusqueda);
    _repintar.dispose();
    super.dispose();
  }

  void _alCambiarBusqueda() {
    final busqueda = widget.busqueda;
    if (!_activa) {
      _serie = -1;
      if (_marcas.isNotEmpty) setState(() => _marcas = const []);
    } else if (busqueda.serie != _serie) {
      _programar();
    } else if (busqueda.movimientos != _movimientos) {
      _movimientos = busqueda.movimientos;
      setState(() {});
      _revelar();
    }
  }

  /// Las coincidencias se buscan con la pantalla ya compuesta: cada párrafo
  /// está entonces en su sitio.
  void _programar() {
    if (_pendiente) return;
    _pendiente = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _pendiente = false;
        if (mounted) _localizar();
      })
      ..ensureVisualUpdate();
  }

  void _localizar() {
    final busqueda = widget.busqueda;
    if (!_activa) return;
    final marcas = <_Marca>[];
    void visitar(Element elemento) {
      // Lo de una nota incrustada no es de esta.
      if (elemento.widget is MarcoIncrustada) return;
      final caja = elemento.renderObject;
      if (elemento is RenderObjectElement && caja is RenderParagraph) {
        final texto = caja.text.toPlainText(includeSemanticsLabels: false);
        for (final tramo in coincidenciasEn(texto, busqueda.terminos)) {
          marcas.add((parrafo: caja, inicio: tramo.inicio, fin: tramo.fin));
        }
      }
      elemento.visitChildElements(visitar);
    }

    context.visitChildElements(visitar);
    final nueva = busqueda.serie != _serie;
    _serie = busqueda.serie;
    _movimientos = busqueda.movimientos;
    setState(() => _marcas = marcas);
    busqueda.contar(marcas.length);
    if (nueva) _revelar();
  }

  /// Desplaza la lectura hasta la coincidencia actual, dejando a la vista
  /// algo de lo que la rodea: más por debajo, que es por donde se sigue.
  void _revelar() {
    final actual = widget.busqueda.actual;
    if (actual >= _marcas.length) return;
    final marca = _marcas[actual];
    if (!marca.parrafo.attached) return;
    final cajas = marca.parrafo.getBoxesForSelection(
      TextSelection(baseOffset: marca.inicio, extentOffset: marca.fin),
    );
    if (cajas.isEmpty) return;
    final caja = cajas.first.toRect();
    final alto =
        Scrollable.maybeOf(
          context,
          axis: Axis.vertical,
        )?.position.viewportDimension ??
        0;
    marca.parrafo.showOnScreen(
      rect: Rect.fromLTRB(
        caja.left,
        caja.top - alto * .15,
        caja.right,
        caja.bottom + alto * .45,
      ),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: (_) {
          if (_marcas.isNotEmpty) _repintar.value++;
          return false;
        },
        child: CustomPaint(
          key: const Key('resaltado-lectura'),
          foregroundPainter: _marcas.isEmpty
              ? null
              : _PintorCoincidencias(
                  marcas: _marcas,
                  actual: widget.busqueda.actual,
                  color: Theme.of(context).colorScheme.primary,
                  ancla: context.findRenderObject,
                  repintar: _repintar,
                ),
          child: widget.child,
        ),
      );
}

/// Pinta un fondo sobre cada coincidencia y, en la actual, además un
/// contorno, para distinguirla sin depender del color. Las posiciones se
/// calculan al pintar: siguen al texto si cambia el ancho o su tamaño.
class _PintorCoincidencias extends CustomPainter {
  _PintorCoincidencias({
    required this.marcas,
    required this.actual,
    required this.color,
    required this.ancla,
    required Listenable repintar,
  }) : super(repaint: repintar);

  final List<_Marca> marcas;
  final int actual;
  final Color color;

  /// La caja sobre la que se pinta, que contiene todos los párrafos.
  final RenderObject? Function() ancla;

  @override
  void paint(Canvas canvas, Size size) {
    final ancla = this.ancla();
    if (ancla is! RenderBox || !ancla.attached) return;
    final vista = _zonaVisible(ancla);
    final fondo = Paint()..color = color.withValues(alpha: .25);
    final fondoActual = Paint()..color = color.withValues(alpha: .4);
    final contorno = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final actuales = <RRect>[];
    RenderParagraph? parrafo;
    Matrix4? hasta;
    for (final (indice, marca) in marcas.indexed) {
      if (!identical(marca.parrafo, parrafo)) {
        parrafo = marca.parrafo;
        hasta = null;
        if (parrafo.attached && parrafo.hasSize) {
          final transformacion = parrafo.getTransformTo(ancla);
          final limites = MatrixUtils.transformRect(
            transformacion,
            Offset.zero & parrafo.size,
          );
          // Lo que queda fuera de la ventana no hace falta medirlo.
          if (vista == null || limites.overlaps(vista)) hasta = transformacion;
        }
      }
      if (hasta == null) continue;
      for (final caja in parrafo!.getBoxesForSelection(
        TextSelection(baseOffset: marca.inicio, extentOffset: marca.fin),
      )) {
        final forma = RRect.fromRectAndRadius(
          MatrixUtils.transformRect(hasta, caja.toRect()).inflate(1),
          const Radius.circular(3),
        );
        canvas.drawRRect(forma, indice == actual ? fondoActual : fondo);
        if (indice == actual) actuales.add(forma);
      }
    }
    for (final forma in actuales) {
      canvas.drawRRect(forma, contorno);
    }
  }

  /// La parte de la lectura que cabe en su ventana de desplazamiento, en las
  /// coordenadas de [ancla].
  static Rect? _zonaVisible(RenderBox ancla) {
    final Object? ventana = RenderAbstractViewport.maybeOf(ancla);
    if (ventana is! RenderBox || !ventana.hasSize) return null;
    final inversa = Matrix4.tryInvert(ancla.getTransformTo(ventana));
    return inversa == null
        ? null
        : MatrixUtils.transformRect(inversa, Offset.zero & ventana.size);
  }

  @override
  bool shouldRepaint(_PintorCoincidencias anterior) =>
      !identical(anterior.marcas, marcas) ||
      anterior.actual != actual ||
      anterior.color != color;
}
