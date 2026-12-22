// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../dominio/tablero_remoto.dart';
import '../../../idiomas/gestor_idiomas.dart';
import '../../../sincronizacion/gestor_origenes_tareas.dart';
import '../../componentes/selector_espacio.dart';
import '../../tema_aplicacion.dart';
import 'dialogo_origen.dart';

/// Los orígenes de datos, dentro de Opciones → Tareas avanzadas.
class AjustesOrigenes extends StatelessWidget {
  const AjustesOrigenes({super.key, required this.gestor});
  final GestorOrigenesTareas gestor;

  Future<void> _quitar(BuildContext context, OrigenTareas origen) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: Text(t('Quitar «{nombre}»', {'nombre': origen.nombre})),
        content: Text(
          t(
            'Notekat olvidará su dirección y su contraseña. Las tareas siguen en su programa.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(contexto, false),
            child: Text(t('Cancelar')),
          ),
          FilledButton(
            key: const Key('confirmar-quitar-origen'),
            onPressed: () => Navigator.pop(contexto, true),
            child: Text(t('Quitar')),
          ),
        ],
      ),
    );
    if (confirmar == true) await gestor.quitar(origen.id);
  }

  /// Si su espacio se ha eliminado, el origen no se ve en ninguno: se dice
  /// aquí para asociarlo a otro o quitarlo.
  String _espacio(OrigenTareas origen) {
    final espacio = gestor.controlador.espacios
        .where((e) => e.id == origen.espacio)
        .firstOrNull;
    return espacio == null ? t('Sin espacio') : nombreEspacio(espacio);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([gestor, gestor.controlador]),
    builder: (context, _) {
      final origenes = gestor.origenes;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t('Orígenes de datos'),
            style: TemaAplicacion.tituloApartado.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            t(
              'Cada origen se ve en el módulo Tareas de su espacio. Notekat los consulta en directo y no guarda sus tareas en tu bóveda.',
            ),
            style: TextStyle(
              fontSize: 13,
              height: 1.6,
              color: TemaAplicacion.tenue(context),
            ),
          ),
          const SizedBox(height: 20),
          for (final origen in origenes)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  key: ValueKey('origen-${origen.id}'),
                  leading: const Icon(Icons.view_kanban_outlined),
                  title: Text(origen.nombre),
                  subtitle: Text(
                    '${_espacio(origen)} · ${origen.usuario} · ${origen.direccion}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: t('Editar origen'),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        onPressed: () =>
                            editarOrigenTareas(context, gestor, origen: origen),
                      ),
                      IconButton(
                        tooltip: t('Quitar'),
                        icon: const Icon(Icons.delete_outline, size: 18),
                        onPressed: () => _quitar(context, origen),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 4),
          OutlinedButton.icon(
            key: const Key('anadir-origen'),
            onPressed: () => editarOrigenTareas(context, gestor),
            icon: const Icon(Icons.add, size: 18),
            label: Text(t('Añadir origen de datos')),
          ),
        ],
      );
    },
  );
}
