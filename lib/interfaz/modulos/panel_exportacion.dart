// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../../plugins/ajustes_exportacion.dart';
import '../../plugins/imagen_marca.dart';
import '../componentes/icono_espacio.dart';
import '../componentes/selector_espacio.dart';
import '../tema_aplicacion.dart';

/// Opciones del plugin de exportación.
class PanelExportacion extends StatefulWidget {
  const PanelExportacion({super.key, required this.controlador});
  final ControladorBoveda controlador;

  @override
  State<PanelExportacion> createState() => _EstadoPanelExportacion();
}

class _EstadoPanelExportacion extends State<PanelExportacion> {
  ControladorBoveda get c => widget.controlador;
  late final _marca = TextEditingController(
    text: AjustesExportacion.desde(c.preferencias).textoMarca,
  );

  String? _errorImagen;
  bool _leyendo = false;

  /// Sin [espacio], la imagen general; con él, la propia de ese espacio.
  Future<void> _elegirImagen({String? espacio}) async {
    setState(() => _leyendo = true);
    String? error;
    try {
      final archivo = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp'],
      );
      if (archivo != null) {
        final png = await ImagenMarca.preparar(await archivo.readAsBytes());
        if (espacio == null) {
          c.configurar('exp_marca_imagen', base64Encode(png));
        } else {
          _imagenEspacio(espacio, base64Encode(png));
        }
      }
    } on FormatException catch (fallo) {
      error = t(fallo.message);
    } catch (fallo) {
      error = '$fallo';
    }
    if (!mounted) return;
    setState(() {
      _leyendo = false;
      _errorImagen = error;
    });
  }

  /// Guarda o, con [imagen] vacía, quita la imagen propia de [espacio]. De
  /// paso olvida las de espacios que ya no existen.
  void _imagenEspacio(String espacio, String imagen) {
    final existentes = {for (final e in c.espacios) e.id};
    c.configurar('exp_marca_imagenes', {
      for (final MapEntry(:key, :value) in AjustesExportacion.imagenesEspacios(
        c.preferencias,
      ).entries)
        if (existentes.contains(key) && key != espacio) key: value,
      if (imagen.isNotEmpty) espacio: imagen,
    });
  }

  Widget _miniatura(BuildContext context, Uint8List bytes, Key clave) =>
      Container(
        width: 56,
        height: 42,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          // El documento se imprime sobre blanco.
          color: Colors.white,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        child: Image.memory(
          bytes,
          key: clave,
          fit: BoxFit.contain,
          gaplessPlayback: true,
        ),
      );

  /// Una fila por espacio: con imagen propia, esa; sin ella, la general.
  Widget _imagenesEspacios(BuildContext context, {required bool general}) {
    final propias = AjustesExportacion.imagenesEspacios(c.preferencias);
    final tenue = TemaAplicacion.tenue(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 14),
        Text(
          t('Imagen de cada espacio'),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(
          t(
            'Las notas de un espacio con imagen propia se exportan con la suya; las demás, con la general.',
          ),
          style: TextStyle(fontSize: 13, height: 1.5, color: tenue),
        ),
        const SizedBox(height: 6),
        for (final espacio in c.espacios)
          Padding(
            key: ValueKey('marca-espacio-${espacio.id}'),
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Icon(iconoEspacio(espacio), size: 18, color: tenue),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nombreEspacio(espacio),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (!propias.containsKey(espacio.id))
                        Text(
                          t(general ? 'Usa la imagen general' : 'Sin imagen'),
                          style: TextStyle(fontSize: 12, color: tenue),
                        ),
                    ],
                  ),
                ),
                if (ImagenMarca.leer(propias[espacio.id] ?? '')
                    case final bytes?) ...[
                  _miniatura(
                    context,
                    bytes,
                    ValueKey('vista-marca-${espacio.id}'),
                  ),
                  IconButton(
                    tooltip: t('Quitar'),
                    onPressed: () => _imagenEspacio(espacio.id, ''),
                    icon: const Icon(Icons.close, size: 18),
                  ),
                ],
                TextButton(
                  key: ValueKey('elegir-marca-${espacio.id}'),
                  onPressed: _leyendo
                      ? null
                      : () => _elegirImagen(espacio: espacio.id),
                  child: Text(
                    t(
                      propias.containsKey(espacio.id)
                          ? 'Cambiar imagen'
                          : 'Elegir imagen',
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _imagen(BuildContext context, AjustesExportacion a) {
    final bytes = a.imagen;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (bytes != null)
              Container(
                width: 120,
                height: 90,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  // El documento se imprime sobre blanco.
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: Image.memory(
                  bytes,
                  key: const Key('vista-marca'),
                  fit: BoxFit.contain,
                  semanticLabel: t('Imagen de la marca'),
                  gaplessPlayback: true,
                ),
              ),
            OutlinedButton.icon(
              key: const Key('elegir-imagen-marca'),
              onPressed: _leyendo ? null : _elegirImagen,
              icon: const Icon(Icons.image_outlined, size: 18),
              label: Text(
                t(bytes == null ? 'Elegir imagen' : 'Cambiar imagen'),
              ),
            ),
            if (bytes != null)
              TextButton(
                onPressed: () => c.configurar('exp_marca_imagen', ''),
                child: Text(t('Quitar')),
              ),
          ],
        ),
        if (_errorImagen != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _errorImagen!,
              style: TextStyle(
                fontSize: 12.5,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        if (c.espacios.length > 1)
          _imagenesEspacios(context, general: bytes != null),
        const SizedBox(height: 12),
        _opciones('exp_marca_tamano', const {
          TamanoMarca.pequena: 'Pequeña',
          TamanoMarca.media: 'Mediana',
          TamanoMarca.grande: 'Grande',
        }, a.tamanoMarca),
        _interruptor(
          'exp_marca_girar',
          'Imagen en diagonal',
          'Con la misma inclinación que la marca de texto.',
          a.girarMarca,
        ),
      ],
    );
  }

  @override
  void dispose() {
    _marca.dispose();
    super.dispose();
  }

  Widget _apartado(String texto) => Padding(
    padding: const EdgeInsets.only(top: 26, bottom: 8),
    child: Text(
      t(texto),
      style: TemaAplicacion.tituloApartado.copyWith(
        color: Theme.of(context).colorScheme.onSurface,
      ),
    ),
  );

  Widget _interruptor(
    String clave,
    String titulo,
    String detalle,
    bool valor,
  ) => SwitchListTile(
    key: ValueKey(clave),
    contentPadding: EdgeInsets.zero,
    title: Text(t(titulo)),
    subtitle: Text(t(detalle)),
    value: valor,
    onChanged: (nuevo) => c.configurar(clave, nuevo),
  );

  Widget _opciones<T extends Enum>(
    String clave,
    Map<T, String> opciones,
    T elegida,
  ) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final entrada in opciones.entries)
        ChoiceChip(
          key: ValueKey('$clave-${entrada.key.name}'),
          label: Text(t(entrada.value)),
          selected: entrada.key == elegida,
          onSelected: (_) => c.configurar(clave, entrada.key.name),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final a = AjustesExportacion.desde(c.preferencias);
    final explicacion = TextStyle(
      fontSize: 13,
      height: 1.6,
      color: TemaAplicacion.tenue(context),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t('Exportación'),
          style: TemaAplicacion.tituloPagina.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        _apartado('Marca de agua'),
        _interruptor(
          'exp_marca',
          'Añadir marca de agua',
          'Un texto o una imagen detrás del contenido, en PDF, HTML y Word.',
          a.marcaAgua,
        ),
        if (a.marcaAgua) ...[
          const SizedBox(height: 10),
          _opciones('exp_marca_tipo', const {
            TipoMarca.texto: 'Texto',
            TipoMarca.imagen: 'Imagen',
          }, a.tipoMarca),
          const SizedBox(height: 14),
          if (a.tipoMarca == TipoMarca.imagen)
            _imagen(context, a)
          else
            TextField(
              key: const Key('texto-marca'),
              controller: _marca,
              maxLength: 60,
              decoration: InputDecoration(
                labelText: t('Texto de la marca'),
                hintText: AjustesExportacion.marcaPredeterminada,
                floatingLabelBehavior: FloatingLabelBehavior.always,
              ),
              onChanged: (texto) => c.configurar('exp_marca_texto', texto),
            ),
          const SizedBox(height: 6),
          _opciones('exp_marca_intensidad', const {
            IntensidadMarca.suave: 'Suave',
            IntensidadMarca.media: 'Media',
            IntensidadMarca.intensa: 'Intensa',
          }, a.intensidad),
        ],
        _apartado('Contenido'),
        _interruptor(
          'exp_titulo',
          'Título de la nota',
          'Al principio del documento, en PDF, HTML y Word.',
          a.titulo,
        ),
        _interruptor(
          'exp_datos',
          'Carpeta, etiquetas y fecha',
          'Una línea con los datos de la nota, en PDF, HTML y Word.',
          a.datos,
        ),
        _apartado('Página del PDF y de Word'),
        _opciones('exp_papel', const {
          PapelExportacion.a4: 'A4',
          PapelExportacion.a5: 'A5',
          PapelExportacion.carta: 'Carta',
        }, a.papel),
        const SizedBox(height: 10),
        _interruptor(
          'exp_horizontal',
          'Orientación horizontal',
          'Útil para tablas anchas.',
          a.horizontal,
        ),
        _interruptor(
          'exp_paginas',
          'Numerar las páginas',
          'En el pie de cada página.',
          a.paginas,
        ),
        const SizedBox(height: 18),
        Text(
          t(
            'Markdown y ODS conservan el contenido de la nota tal cual, sin estos ajustes.',
          ),
          style: explicacion,
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          key: const Key('restablecer-exportacion'),
          onPressed: () {
            _marca.clear();
            AjustesExportacion.predeterminados.forEach(c.configurar);
          },
          icon: const Icon(Icons.restart_alt, size: 18),
          label: Text(t('Restablecer')),
        ),
      ],
    );
  }
}
