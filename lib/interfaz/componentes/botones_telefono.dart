// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../idiomas/gestor_idiomas.dart';

/// Los botones que se eligen para el teléfono: los de la cápsula de abajo y
/// los de la barra de formato. Las preferencias guardan sus nombres en orden.
abstract final class BotonesTelefono {
  static const claveCapsula = 'botones_telefono';
  static const claveFormato = 'botones_formato';

  /// Además de «Módulos», que está siempre: es el camino a las opciones.
  static const maximoCapsula = 3;
  static const capsula = {
    'buscar': (Icons.search_rounded, 'Buscar notas'),
    'pestanas': (Icons.filter_none_rounded, 'Ver pestañas'),
    'mapa': (Icons.hub_outlined, 'Mapa de ideas'),
    'hoy': (Icons.today_outlined, 'Nota de hoy'),
    'en-nota': (Icons.find_in_page_outlined, 'Buscar en esta nota'),
    'tareas': (Icons.task_alt_outlined, 'Tareas'),
    'tema': (Icons.contrast_rounded, 'Cambiar la apariencia'),
  };
  static const capsulaDeFabrica = ['buscar', 'pestanas', 'mapa'];

  static const formato = {
    'Negrita': (Icons.format_bold, 'Negrita'),
    'Cursiva': (Icons.format_italic, 'Cursiva'),
    'Subrayado': (Icons.format_underlined, 'Subrayado'),
    'Tachado': (Icons.strikethrough_s, 'Tachado'),
    'Resaltado': (Icons.border_color, 'Resaltado'),
    'Código': (Icons.code, 'Código'),
    'Quitar formato': (Icons.format_clear, 'Quitar formato'),
    'Lista': (Icons.format_list_bulleted, 'Lista'),
    'Lista numerada': (Icons.format_list_numbered, 'Lista numerada'),
    'Tarea': (Icons.check_box_outlined, 'Tarea'),
    'Cita': (Icons.format_quote, 'Cita'),
    'Reducir sangría': (Icons.format_indent_decrease, 'Reducir sangría'),
    'Aumentar sangría': (Icons.format_indent_increase, 'Aumentar sangría'),
    'Enlazar una nota': (Icons.description_outlined, 'Enlazar una nota'),
    'Enlace web': (Icons.link, 'Enlace web'),
    'Insertar emoticono': (Icons.emoji_emotions_outlined, 'Insertar emoticono'),
    'Tabla': (Icons.table_chart_outlined, 'Tabla'),
    'Insertar': (Icons.add_box_outlined, 'Insertar'),
    'Números de línea': (Icons.tag, 'Números de línea'),
    'Vista viva': (Icons.auto_awesome_outlined, 'Vista viva'),
  };

  static List<String> _leer(ControladorBoveda c, String clave) =>
      switch (c.preferencias[clave]) {
        final List<dynamic> lista => lista.whereType<String>().toSet().toList(),
        _ => const [],
      };

  static List<String> enCapsula(ControladorBoveda c) {
    if (c.preferencias[claveCapsula] is! List) return capsulaDeFabrica;
    return _leer(
      c,
      claveCapsula,
    ).where(capsula.containsKey).take(maximoCapsula).toList();
  }

  /// Vacía si no se ha elegido ninguno: entonces manda el orden de fábrica.
  static List<String> enFormato(ControladorBoveda c) =>
      _leer(c, claveFormato).where(formato.containsKey).toList();
}

/// Elegir y ordenar una fila de botones. Arriba, los que se ven; debajo, el
/// resto.
class DialogoBotones extends StatefulWidget {
  const DialogoBotones({
    super.key,
    required this.titulo,
    required this.ayuda,
    required this.disponibles,
    required this.elegidos,
    required this.deFabrica,
    this.maximo,
  });

  final String titulo;
  final String ayuda;
  final Map<String, (IconData, String)> disponibles;
  final List<String> elegidos;
  final List<String> deFabrica;
  final int? maximo;

  @override
  State<DialogoBotones> createState() => _EstadoDialogoBotones();
}

class _EstadoDialogoBotones extends State<DialogoBotones> {
  late List<String> _elegidos = [...widget.elegidos];

  bool get _lleno =>
      widget.maximo != null && _elegidos.length >= widget.maximo!;

  @override
  Widget build(BuildContext context) {
    final resto = [
      for (final id in widget.disponibles.keys)
        if (!_elegidos.contains(id)) id,
    ];
    return AlertDialog(
      title: Text(widget.titulo),
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
      content: SizedBox(
        width: 420,
        child: CustomScrollView(
          shrinkWrap: true,
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(widget.ayuda),
              ),
            ),
            SliverReorderableList(
              itemCount: _elegidos.length,
              onReorderItem: (desde, hasta) => setState(
                () => _elegidos.insert(hasta, _elegidos.removeAt(desde)),
              ),
              itemBuilder: (context, indice) {
                final id = _elegidos[indice];
                return Material(
                  key: ValueKey('boton-elegido-$id'),
                  color: Colors.transparent,
                  child: Row(
                    children: [
                      Expanded(child: _entrada(id, elegido: true)),
                      ReorderableDragStartListener(
                        index: indice,
                        child: Tooltip(
                          message: t('Arrastra para ordenar'),
                          child: const SizedBox.square(
                            dimension: 48,
                            child: Icon(Icons.drag_handle, size: 20),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            if (resto.isNotEmpty)
              const SliverToBoxAdapter(child: Divider(height: 16)),
            SliverList.list(
              children: [for (final id in resto) _entrada(id, elegido: false)],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => setState(() => _elegidos = [...widget.deFabrica]),
          child: Text(t('Restablecer')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('Cancelar')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _elegidos),
          child: Text(t('Aplicar')),
        ),
      ],
    );
  }

  Widget _entrada(String id, {required bool elegido}) {
    final (icono, nombre) = widget.disponibles[id]!;
    return CheckboxListTile(
      key: ValueKey('boton-$id'),
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      secondary: Icon(icono, size: 20),
      title: Text(t(nombre)),
      value: elegido,
      onChanged: !elegido && _lleno
          ? null
          : (valor) => setState(
              () => valor! ? _elegidos.add(id) : _elegidos.remove(id),
            ),
    );
  }
}
