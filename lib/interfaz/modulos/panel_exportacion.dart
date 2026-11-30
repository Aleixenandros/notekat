// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../../plugins/ajustes_exportacion.dart';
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
          'En diagonal y detrás del texto, en PDF y HTML.',
          a.marcaAgua,
        ),
        if (a.marcaAgua) ...[
          const SizedBox(height: 10),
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
          'Al principio del documento, en PDF y HTML.',
          a.titulo,
        ),
        _interruptor(
          'exp_datos',
          'Carpeta, etiquetas y fecha',
          'Una línea con los datos de la nota, en PDF y HTML.',
          a.datos,
        ),
        _apartado('Página del PDF'),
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
