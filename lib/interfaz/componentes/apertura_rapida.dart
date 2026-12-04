// ignore_for_file: deprecated_member_use
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../dominio/nota.dart';
import '../../dominio/ruta_carpeta.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../edicion/autocompletado.dart';
import '../tema_aplicacion.dart';
import 'elementos_comunes.dart';

/// Algo que la aplicación sabe hacer y se puede pedir por su nombre.
class ComandoPaleta {
  const ComandoPaleta(this.icono, this.titulo, this.accion, {this.atajo});
  final IconData icono;

  /// En el idioma de la interfaz.
  final String titulo;
  final VoidCallback accion;
  final String? atajo;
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
    this.soloComandos = false,
  });
  final List<Nota> notas;
  final List<ComandoPaleta> comandos;

  /// Se abre ya con «>» escrito.
  final bool soloComandos;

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
    text: widget.soloComandos && widget.comandos.isNotEmpty ? _prefijo : '',
  );
  late String _busqueda = _texto.text;
  int _indice = 0;
  late List<Nota> _coincidencias = _buscar();
  late List<ComandoPaleta> _comandos = _buscarComandos();

  bool get _enComandos =>
      widget.comandos.isNotEmpty && _busqueda.trimLeft().startsWith(_prefijo);
  int get _total => _enComandos ? _comandos.length : _coincidencias.length;
  double get _alto => _enComandos ? _altoComando : _altoFila;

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

  /// Las coincidencias en el título preceden a las del contenido.
  /// Con o sin tildes: «guia» encuentra «Guía».
  List<Nota> _buscar() {
    final consulta = Autocompletado.clave(_busqueda.trim());
    if (consulta.isEmpty) return widget.notas.take(_maximo).toList();
    final porTitulo = <Nota>[];
    final porContenido = <Nota>[];
    for (final nota in widget.notas) {
      if (Autocompletado.clave(nota.titulo).contains(consulta)) {
        porTitulo.add(nota);
      } else if (Autocompletado.clave(nota.contenido).contains(consulta)) {
        porContenido.add(nota);
      }
    }
    return [...porTitulo, ...porContenido].take(_maximo).toList();
  }

  String? _fragmento(Nota nota) {
    final consulta = Autocompletado.clave(_busqueda.trim());
    if (consulta.isEmpty ||
        Autocompletado.clave(nota.titulo).contains(consulta)) {
      return null;
    }
    final texto = nota.contenido.replaceAll(RegExp(r'\s+'), ' ');
    // La clave tiene la misma longitud: el fragmento sale del original.
    final posicion = Autocompletado.clave(texto).indexOf(consulta);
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
        : (
            nota: _coincidencias[elegido].id,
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
                autofocus: true,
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
                SizedBox(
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
    final nota = _coincidencias[indice];
    final activa = indice == _indice;
    final fragmento = _fragmento(nota);
    final carpeta = nota.carpeta.isEmpty
        ? t('Sin carpeta')
        : RutaCarpeta.legible(nota.carpeta);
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
                  Icons.description_outlined,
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
                        nota.titulo,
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
                        fragmento ?? carpeta,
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
                if (fragmento != null) ...[
                  const SizedBox(width: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 140),
                    child: Text(
                      carpeta,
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
