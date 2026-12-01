// ignore_for_file: deprecated_member_use
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../dominio/nota.dart';
import '../../dominio/ruta_carpeta.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../tema_aplicacion.dart';
import 'elementos_comunes.dart';

/// Paleta para abrir una nota sin soltar el teclado. Devuelve su identificador.
class AperturaRapida extends StatefulWidget {
  const AperturaRapida({super.key, required this.notas});
  final List<Nota> notas;

  @override
  State<AperturaRapida> createState() => _EstadoAperturaRapida();
}

class _EstadoAperturaRapida extends State<AperturaRapida> {
  static const _altoFila = 52.0;
  static const _maximo = 60;
  final _desplazamiento = ScrollController();
  String _busqueda = '';
  int _indice = 0;
  late List<Nota> _coincidencias = _buscar();

  @override
  void dispose() {
    _desplazamiento.dispose();
    super.dispose();
  }

  /// Las coincidencias en el título preceden a las del contenido.
  List<Nota> _buscar() {
    final consulta = _busqueda.trim().toLowerCase();
    if (consulta.isEmpty) return widget.notas.take(_maximo).toList();
    final porTitulo = <Nota>[];
    final porContenido = <Nota>[];
    for (final nota in widget.notas) {
      if (nota.titulo.toLowerCase().contains(consulta)) {
        porTitulo.add(nota);
      } else if (nota.contenido.toLowerCase().contains(consulta)) {
        porContenido.add(nota);
      }
    }
    return [...porTitulo, ...porContenido].take(_maximo).toList();
  }

  String? _fragmento(Nota nota) {
    final consulta = _busqueda.trim().toLowerCase();
    if (consulta.isEmpty || nota.titulo.toLowerCase().contains(consulta)) {
      return null;
    }
    final texto = nota.contenido.replaceAll(RegExp(r'\s+'), ' ');
    final posicion = texto.toLowerCase().indexOf(consulta);
    if (posicion < 0) return null;
    final inicio = math.max(0, posicion - 28);
    final fin = math.min(texto.length, posicion + consulta.length + 80);
    return '${inicio > 0 ? '…' : ''}${texto.substring(inicio, fin)}';
  }

  void _mover(int paso) {
    if (_coincidencias.isEmpty) return;
    setState(() => _indice = (_indice + paso) % _coincidencias.length);
    if (!_desplazamiento.hasClients) return;
    final posicion = _desplazamiento.position;
    final inicio = _indice * _altoFila;
    final destino = inicio < posicion.pixels
        ? inicio
        : inicio + _altoFila > posicion.pixels + posicion.viewportDimension
        ? inicio + _altoFila - posicion.viewportDimension
        : posicion.pixels;
    _desplazamiento.jumpTo(destino.clamp(0, posicion.maxScrollExtent));
  }

  void _abrir([int? indice]) {
    if (_coincidencias.isEmpty) return;
    Navigator.pop(context, _coincidencias[indice ?? _indice].id);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final tamano = MediaQuery.sizeOf(context);
    final altoLista = math.min(
      _coincidencias.length * _altoFila,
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
                autofocus: true,
                style: const TextStyle(fontSize: 15),
                decoration: InputDecoration(
                  hintText: t('¿Qué idea estás buscando?'),
                  hintStyle: TextStyle(
                    fontSize: 15,
                    color: TemaAplicacion.tenue(context),
                  ),
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 18),
                ),
                onChanged: (valor) => setState(() {
                  _busqueda = valor;
                  _indice = 0;
                  _coincidencias = _buscar();
                }),
                onSubmitted: (_) => _abrir(),
              ),
              const Divider(),
              if (_coincidencias.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 30,
                  ),
                  child: Text(
                    t('No se han encontrado notas.'),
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
                    controller: _desplazamiento,
                    padding: const EdgeInsets.all(6),
                    itemExtent: _altoFila,
                    itemCount: _coincidencias.length,
                    itemBuilder: (context, indice) =>
                        _fila(context, indice, tema),
                  ),
                ),
              if (tamano.width >= 520) ...[
                const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      const Tecla('↑'),
                      const SizedBox(width: 4),
                      const Tecla('↓'),
                      const SizedBox(width: 16),
                      const Tecla('Enter'),
                      const SizedBox(width: 8),
                      _pista(context, t('Abrir nota')),
                      const SizedBox(width: 16),
                      const Tecla('Esc'),
                      const SizedBox(width: 8),
                      _pista(context, t('Cerrar')),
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

  Widget _pista(BuildContext context, String texto) => Text(
    texto,
    style: TextStyle(fontSize: 12, color: TemaAplicacion.tenue(context)),
  );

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
