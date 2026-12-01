// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../idiomas/gestor_idiomas.dart';

/// Pide el texto y la dirección de un enlace.
class DialogoEnlace extends StatefulWidget {
  const DialogoEnlace({super.key, this.texto = '', this.direccion = ''});
  final String texto;
  final String direccion;

  /// Dirección que la aplicación puede abrir, o `null`.
  static String? normalizar(String valor) {
    var direccion = valor.trim();
    if (direccion.isEmpty || direccion.contains(RegExp(r'[\s<>]'))) return null;
    if (RegExp(r'^[^\s@/:]+@[^\s@/:]+\.[^\s@/:]+$').hasMatch(direccion)) {
      direccion = 'mailto:$direccion';
    } else if (!RegExp(
      r'^(https?://|mailto:)',
      caseSensitive: false,
    ).hasMatch(direccion)) {
      // Otros protocolos no se abren desde una nota.
      if (RegExp(
        r'^[a-z][a-z0-9+.-]*:(?!\d)',
        caseSensitive: false,
      ).hasMatch(direccion)) {
        return null;
      }
      direccion = 'https://$direccion';
    }
    final uri = Uri.tryParse(direccion);
    if (uri == null || (uri.scheme != 'mailto' && uri.host.isEmpty)) {
      return null;
    }
    return direccion;
  }

  @override
  State<DialogoEnlace> createState() => _EstadoDialogoEnlace();
}

class _EstadoDialogoEnlace extends State<DialogoEnlace> {
  late final _texto = TextEditingController(text: widget.texto);
  late final _direccion = TextEditingController(text: widget.direccion);
  String? _error;

  @override
  void dispose() {
    _texto.dispose();
    _direccion.dispose();
    super.dispose();
  }

  void _insertar() {
    final direccion = DialogoEnlace.normalizar(_direccion.text);
    if (direccion == null) {
      setState(() => _error = t('Escribe una dirección válida.'));
      return;
    }
    final texto = _texto.text.trim();
    Navigator.pop(context, (
      texto: texto.isEmpty ? _direccion.text.trim() : texto,
      direccion: direccion,
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(t('Enlace web')),
    content: SizedBox(
      width: 400,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 6),
            TextField(
              key: const Key('enlace-direccion'),
              controller: _direccion,
              autofocus: true,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: t('Dirección'),
                hintText: 'https://',
                errorText: _error,
              ),
              onSubmitted: (_) => _insertar(),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('enlace-texto'),
              controller: _texto,
              decoration: InputDecoration(labelText: t('Texto del enlace')),
              onSubmitted: (_) => _insertar(),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(t('Cancelar')),
      ),
      FilledButton(onPressed: _insertar, child: Text(t('Insertar'))),
    ],
  );
}

/// Elige el tamaño de una tabla.
class DialogoTabla extends StatefulWidget {
  const DialogoTabla({super.key});

  @override
  State<DialogoTabla> createState() => _EstadoDialogoTabla();
}

class _EstadoDialogoTabla extends State<DialogoTabla> {
  int _columnas = 3;
  int _filas = 2;

  Widget _cantidad(
    String etiqueta,
    int valor,
    int maximo,
    ValueChanged<int> alCambiar,
  ) => Row(
    children: [
      Expanded(child: Text(t(etiqueta))),
      IconButton(
        tooltip: '${t(etiqueta)} −1',
        icon: const Icon(Icons.remove, size: 18),
        onPressed: valor > 1 ? () => alCambiar(valor - 1) : null,
      ),
      SizedBox(width: 32, child: Text('$valor', textAlign: TextAlign.center)),
      IconButton(
        tooltip: '${t(etiqueta)} +1',
        icon: const Icon(Icons.add, size: 18),
        onPressed: valor < maximo ? () => alCambiar(valor + 1) : null,
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(t('Tabla')),
    content: SizedBox(
      width: 280,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _cantidad(
            'Columnas',
            _columnas,
            10,
            (valor) => setState(() => _columnas = valor),
          ),
          _cantidad(
            'Filas',
            _filas,
            50,
            (valor) => setState(() => _filas = valor),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(t('Cancelar')),
      ),
      FilledButton(
        onPressed: () =>
            Navigator.pop(context, (columnas: _columnas, filas: _filas)),
        child: Text(t('Insertar')),
      ),
    ],
  );
}
