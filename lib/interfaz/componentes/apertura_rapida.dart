// ignore_for_file: deprecated_member_use
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../dominio/clave_busqueda.dart';
import '../../dominio/nota.dart';
import '../../dominio/ruta_carpeta.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../edicion/autocompletado.dart';
import '../tema_aplicacion.dart';
import 'elementos_comunes.dart';

/// Algo que la aplicación sabe hacer y se puede pedir por su nombre.
class ComandoPaleta {
  const ComandoPaleta(
    this.icono,
    this.titulo,
    this.accion, {
    this.atajo,
    this.detalle,
  });
  final IconData icono;

  /// En el idioma de la interfaz.
  final String titulo;
  final VoidCallback accion;
  final String? atajo;

  /// Lo que se lee bajo el título cuando se ofrece entre las notas.
  final String? detalle;
}

/// Lo elegido en la paleta: una nota, junto al texto con el que se encontró,
/// o un comando.
typedef ResultadoPaleta = ({
  String? nota,
  String consulta,
  ComandoPaleta? comando,
});

/// Paleta para abrir una nota sin soltar el teclado. Si recibe [comandos],
/// al empezar por «>» los busca a ellos.
class AperturaRapida extends StatefulWidget {
  const AperturaRapida({
    super.key,
    required this.notas,
    this.comandos = const [],
    this.busquedas = const [],
    this.soloComandos = false,
    this.consultaInicial = '',
    this.notaInicial,
  });
  final List<Nota> notas;
  final List<ComandoPaleta> comandos;

  /// Búsquedas guardadas: al escribir parte de su nombre se ofrecen delante
  /// de las notas.
  final List<ComandoPaleta> busquedas;

  /// Se abre ya con «>» escrito.
  final bool soloComandos;

  /// Para volver a unos resultados: lo que se buscó, que aparece ya escrito,
  /// y la nota que se eligió, que queda señalada entre ellos.
  final String consultaInicial;
  final String? notaInicial;

  @override
  State<AperturaRapida> createState() => _EstadoAperturaRapida();
}

class _EstadoAperturaRapida extends State<AperturaRapida> {
  static const _altoFila = 52.0;
  static const _altoComando = 40.0;
  static const _maximo = 60;
  static const _prefijo = '>';
  final _desplazamiento = ScrollController();
  late final _texto = TextEditingController(
    text: widget.soloComandos && widget.comandos.isNotEmpty
        ? _prefijo
        : widget.consultaInicial,
  );
  late String _busqueda = _texto.text;
  int _indice = 0;
  late List<Nota> _coincidencias = _buscar();
  late List<ComandoPaleta> _comandos = _buscarComandos();
  late List<ComandoPaleta> _busquedas = _buscarGuardadas();

  bool get _enComandos =>
      widget.comandos.isNotEmpty && _busqueda.trimLeft().startsWith(_prefijo);
  int get _total => _enComandos
      ? _comandos.length
      : _busquedas.length + _coincidencias.length;

  /// La fila crece con la letra: con el texto del sistema ampliado, lo que
  /// lleva escrito sigue cabiendo en ella.
  double get _alto {
    final escala = MediaQuery.textScalerOf(context).scale(12) / 12;
    final (fila, texto) = _enComandos
        ? (_altoComando, 20.0)
        : (_altoFila, 38.0);
    return fila + (math.max(escala, 1) - 1) * texto;
  }

  /// En una pantalla táctil, volver a unos resultados no abre el teclado: se
  /// viene a elegir uno, no a escribir.
  bool get _sinTeclado =>
      widget.consultaInicial.isNotEmpty &&
      switch (defaultTargetPlatform) {
        TargetPlatform.android || TargetPlatform.iOS => true,
        _ => false,
      };

  @override
  void initState() {
    super.initState();
    if (_texto.text.isEmpty || _enComandos) return;
    // Lo ya escrito queda seleccionado: teclear lo sustituye.
    _texto.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _texto.text.length,
    );
    final elegida = _coincidencias.indexWhere(
      (nota) => nota.id == widget.notaInicial,
    );
    if (elegida < 0) return;
    // Las búsquedas guardadas van delante de las notas.
    _indice = _busquedas.length + elegida;
    if (_indice == 0) return;
    // Con la lista ya medida, la elegida queda a la vista.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _mover(0);
    });
  }

  @override
  void dispose() {
    _desplazamiento.dispose();
    _texto.dispose();
    super.dispose();
  }

  void _alEscribir(String valor) => setState(() {
    _busqueda = valor;
    _indice = 0;
    _coincidencias = _buscar();
    _comandos = _buscarComandos();
    _busquedas = _buscarGuardadas();
    if (_desplazamiento.hasClients) _desplazamiento.jumpTo(0);
  });

  void _alternarComandos() {
    final texto = _enComandos ? '' : _prefijo;
    _texto.value = TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: texto.length),
    );
    _alEscribir(texto);
  }

  /// Los que empiezan por lo escrito preceden a los que solo lo contienen.
  List<ComandoPaleta> _buscarComandos() {
    if (!_enComandos) return const [];
    final consulta = Autocompletado.clave(
      _busqueda.trimLeft().substring(_prefijo.length).trim(),
    );
    if (consulta.isEmpty) return widget.comandos;
    final palabras = consulta.split(RegExp(r'\s+'));
    final alPrincipio = <ComandoPaleta>[];
    final dentro = <ComandoPaleta>[];
    for (final comando in widget.comandos) {
      final titulo = Autocompletado.clave(comando.titulo);
      if (titulo.startsWith(consulta)) {
        alPrincipio.add(comando);
      } else if (palabras.every(titulo.contains)) {
        dentro.add(comando);
      }
    }
    return [...alPrincipio, ...dentro];
  }

  /// Las búsquedas guardadas cuyo nombre lleva lo escrito. Sin nada escrito
  /// no se ofrecen: la lista es de notas.
  List<ComandoPaleta> _buscarGuardadas() {
    final consulta = Autocompletado.clave(_busqueda.trim());
    if (_enComandos || consulta.isEmpty) return const [];
    return [
      for (final guardada in widget.busquedas)
        if (Autocompletado.clave(guardada.titulo)
            .contains(patronClave(consulta)))
          guardada,
    ];
  }

  /// Las coincidencias en el título preceden a las del contenido.
  /// Con o sin tildes: «guia» encuentra «Guía».
  List<Nota> _buscar() {
    final consulta = Autocompletado.clave(_busqueda.trim());
    if (consulta.isEmpty) return widget.notas.take(_maximo).toList();
    final porTitulo = <Nota>[];
    final porContenido = <Nota>[];
    for (final nota in widget.notas) {
      if (Autocompletado.clave(nota.titulo).contains(patronClave(consulta))) {
        porTitulo.add(nota);
      } else if (Autocompletado.clave(nota.contenido)
          .contains(patronClave(consulta))) {
        porContenido.add(nota);
      }
    }
    return [...porTitulo, ...porContenido].take(_maximo).toList();
  }

  String? _fragmento(Nota nota) {
    final consulta = Autocompletado.clave(_busqueda.trim());
    if (consulta.isEmpty ||
        Autocompletado.clave(nota.titulo).contains(patronClave(consulta))) {
      return null;
    }
    final texto = nota.contenido.replaceAll(RegExp(r'\s+'), ' ');
    // La clave tiene la misma longitud: el fragmento sale del original.
    final posicion = Autocompletado.clave(texto).indexOf(patronClave(consulta));
    if (posicion < 0) return null;
    final inicio = math.max(0, posicion - 28);
    final fin = math.min(texto.length, posicion + consulta.length + 80);
    return '${inicio > 0 ? '…' : ''}${texto.substring(inicio, fin)}';
  }

  void _mover(int paso) {
    if (_total == 0) return;
    setState(() => _indice = (_indice + paso) % _total);
    if (!_desplazamiento.hasClients) return;
    final posicion = _desplazamiento.position;
    final inicio = _indice * _alto;
    final destino = inicio < posicion.pixels
        ? inicio
        : inicio + _alto > posicion.pixels + posicion.viewportDimension
        ? inicio + _alto - posicion.viewportDimension
        : posicion.pixels;
    _desplazamiento.jumpTo(destino.clamp(0, posicion.maxScrollExtent));
  }

  void _abrir([int? indice]) {
    if (_total == 0) return;
    final elegido = indice ?? _indice;
    final ResultadoPaleta resultado = _enComandos
        ? (nota: null, consulta: '', comando: _comandos[elegido])
        : elegido < _busquedas.length
        ? (nota: null, consulta: '', comando: _busquedas[elegido])
        : (
            nota: _coincidencias[elegido - _busquedas.length].id,
            consulta: _busqueda.trim(),
            comando: null,
          );
    Navigator.pop(context, resultado);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final tamano = MediaQuery.sizeOf(context);
    final altoLista = math.min(
      _total * _alto,
      math.max(_altoFila * 2, tamano.height * .5),
    );
    return Dialog(
      alignment: Alignment.topCenter,
      insetPadding: EdgeInsets.fromLTRB(
        16,
        (tamano.height * .12).clamp(16, 120),
        16,
        16,
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580),
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                _mover(1),
            const SingleActivator(LogicalKeyboardKey.arrowUp): () => _mover(-1),
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('apertura-rapida'),
                controller: _texto,
                autofocus: !_sinTeclado,
                style: const TextStyle(fontSize: 15),
                decoration: InputDecoration(
                  hintText: t(
                    _enComandos
                        ? '¿Qué quieres hacer?'
                        : '¿Qué idea estás buscando?',
                  ),
                  hintStyle: TextStyle(
                    fontSize: 15,
                    color: TemaAplicacion.tenue(context),
                  ),
                  prefixIcon: Icon(
                    _enComandos ? Icons.bolt_outlined : Icons.search_rounded,
                    size: 20,
                  ),
                  // Sin teclado físico, «>» queda lejos: un botón lo escribe.
                  suffixIcon: widget.comandos.isEmpty
                      ? null
                      : IconButton(
                          key: const Key('alternar-comandos'),
                          tooltip: t(_enComandos ? 'Buscar nota' : 'Comandos'),
                          isSelected: _enComandos,
                          icon: const Icon(Icons.bolt_outlined, size: 18),
                          selectedIcon: Icon(
                            Icons.bolt,
                            size: 18,
                            color: tema.colorScheme.primary,
                          ),
                          onPressed: _alternarComandos,
                        ),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 18),
                ),
                onChanged: _alEscribir,
                onSubmitted: (_) => _abrir(),
              ),
              const Divider(),
              if (_total == 0)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 30,
                  ),
                  child: Text(
                    t(
                      _enComandos
                          ? 'No hay ningún comando con ese nombre.'
                          : 'No se han encontrado notas.',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: TemaAplicacion.tenue(context),
                    ),
                  ),
                )
              else
                // Con el teclado en pantalla la lista se queda con el alto
                // que haya y se desplaza: no se sale de la paleta.
                Flexible(
                  child: SizedBox(
                    height: altoLista + 12,
                    child: ListView.builder(
                      // Cada lista empieza arriba y con su propia altura de fila.
                      key: ValueKey(_enComandos),
                      controller: _desplazamiento,
                      padding: const EdgeInsets.all(6),
                      itemExtent: _alto,
                      itemCount: _total,
                      itemBuilder: (context, indice) => _enComandos
                          ? _filaComando(context, indice, tema)
                          : _fila(context, indice, tema),
                    ),
                  ),
                ),
              if (tamano.width >= 520) ...[
                const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  // En los idiomas de palabras largas pasa a otra línea.
                  child: Wrap(
                    spacing: 16,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [Tecla('↑'), SizedBox(width: 4), Tecla('↓')],
                      ),
                      _pista(
                        context,
                        'Enter',
                        t(_enComandos ? 'Ejecutar' : 'Abrir nota'),
                      ),
                      if (widget.comandos.isNotEmpty && !_enComandos)
                        _pista(context, _prefijo, t('Comandos')),
                      _pista(context, 'Esc', t('Cerrar')),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _pista(BuildContext context, String tecla, String texto) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Tecla(tecla),
      const SizedBox(width: 8),
      Text(
        texto,
        style: TextStyle(fontSize: 12, color: TemaAplicacion.tenue(context)),
      ),
    ],
  );

  Widget _filaComando(BuildContext context, int indice, ThemeData tema) {
    final comando = _comandos[indice];
    final activa = indice == _indice;
    return Semantics(
      selected: activa,
      child: Material(
        color: activa
            ? tema.colorScheme.primary.withValues(alpha: .12)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => _abrir(indice),
          onHover: (encima) {
            if (encima && _indice != indice) setState(() => _indice = indice);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Icon(
                  comando.icono,
                  size: 17,
                  color: activa ? tema.colorScheme.primary : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    comando.titulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: tema.colorScheme.onSurface,
                    ),
                  ),
                ),
                if (comando.atajo != null) ...[
                  const SizedBox(width: 12),
                  Tecla(comando.atajo!),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _fila(BuildContext context, int indice, ThemeData tema) {
    if (indice < _busquedas.length) {
      final guardada = _busquedas[indice];
      return _filaResultado(
        context,
        indice,
        tema,
        icono: guardada.icono,
        titulo: guardada.titulo,
        detalle: guardada.detalle ?? t('Búsqueda guardada'),
      );
    }
    final nota = _coincidencias[indice - _busquedas.length];
    final fragmento = _fragmento(nota);
    final carpeta = nota.carpeta.isEmpty
        ? t('Sin carpeta')
        : RutaCarpeta.legible(nota.carpeta);
    return _filaResultado(
      context,
      indice,
      tema,
      icono: Icons.description_outlined,
      titulo: nota.titulo,
      detalle: fragmento ?? carpeta,
      alLado: fragmento == null ? null : carpeta,
    );
  }

  /// Fila de dos líneas: una nota o una búsqueda guardada.
  Widget _filaResultado(
    BuildContext context,
    int indice,
    ThemeData tema, {
    required IconData icono,
    required String titulo,
    required String detalle,
    String? alLado,
  }) {
    final activa = indice == _indice;
    return Semantics(
      selected: activa,
      child: Material(
        color: activa
            ? tema.colorScheme.primary.withValues(alpha: .12)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => _abrir(indice),
          onHover: (encima) {
            if (encima && _indice != indice) setState(() => _indice = indice);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Icon(
                  icono,
                  size: 17,
                  color: activa ? tema.colorScheme.primary : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: tema.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        detalle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: TemaAplicacion.tenue(context),
                        ),
                      ),
                    ],
                  ),
                ),
                if (alLado != null) ...[
                  const SizedBox(width: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 140),
                    child: Text(
                      alLado,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: TemaAplicacion.tenue(context),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
