// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/espacio.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../tema_aplicacion.dart';
import 'dialogo_texto.dart';

String nombreEspacio(Espacio espacio) =>
    espacio.nombre.isEmpty ? t('Principal') : espacio.nombre;

Future<void> crearEspacio(BuildContext context, ControladorBoveda c) =>
    showDialog<String>(
      context: context,
      builder: (_) => DialogoTexto(
        titulo: t('Nuevo espacio'),
        validar: (nombre) => _traducir(c.crearEspacio(nombre)),
      ),
    );

String? _traducir(String? error) => error == null ? null : t(error);

/// Muestra el espacio abierto y permite cambiar, crear, renombrar o eliminar.
class SelectorEspacio extends StatelessWidget {
  const SelectorEspacio({super.key, required this.controlador});
  final ControladorBoveda controlador;

  @override
  Widget build(BuildContext context) {
    final c = controlador;
    final espacios = c.espacios;
    final activo = espacios.firstWhere((e) => e.id == c.espacioActivo);
    final primario = Theme.of(context).colorScheme.primary;
    return MenuAnchor(
      consumeOutsideTap: true,
      useRootOverlay: true,
      menuChildren: [
        for (final espacio in espacios)
          MenuItemButton(
            key: ValueKey('espacio-${espacio.id}'),
            leadingIcon: Icon(
              Icons.check,
              size: 18,
              color: espacio.id == activo.id ? primario : Colors.transparent,
            ),
            trailingIcon: Text(
              '${c.todasLasNotas.where((n) => n.espacio == espacio.id && !n.eliminada).length}',
              style: TextStyle(
                fontSize: 11,
                fontFeatures: TemaAplicacion.cifrasTabulares,
                color: TemaAplicacion.tenue(context),
              ),
            ),
            onPressed: () => c.cambiarEspacio(espacio.id),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 120, maxWidth: 260),
              child: Text(
                nombreEspacio(espacio),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        const Divider(),
        MenuItemButton(
          leadingIcon: const Icon(Icons.add, size: 18),
          onPressed: () => crearEspacio(context, c),
          child: Text(t('Nuevo espacio')),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.edit_outlined, size: 18),
          onPressed: () => _renombrar(context, activo),
          child: Text(t('Renombrar espacio')),
        ),
        if (activo.id != Espacio.idPrincipal)
          MenuItemButton(
            leadingIcon: const Icon(Icons.delete_outline, size: 18),
            onPressed: () => _eliminar(context, activo),
            child: Text(t('Eliminar espacio')),
          ),
      ],
      builder: (context, menu, _) => Tooltip(
        message: t('Cambiar de espacio'),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            key: const Key('selector-espacio'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => menu.isOpen ? menu.close() : menu.open(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.workspaces_outlined, size: 17, color: primario),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      nombreEspacio(activo),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.unfold_more,
                    size: 16,
                    color: TemaAplicacion.tenue(context),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _renombrar(BuildContext context, Espacio espacio) =>
      showDialog<String>(
        context: context,
        builder: (_) => DialogoTexto(
          titulo: t('Renombrar espacio'),
          inicial: nombreEspacio(espacio),
          validar: (nombre) =>
              _traducir(controlador.renombrarEspacio(espacio.id, nombre)),
        ),
      );

  Future<void> _eliminar(BuildContext context, Espacio espacio) async {
    final principal = controlador.espacios.first;
    final conservar = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: Text(t('Eliminar espacio')),
        content: SizedBox(
          width: 420,
          child: Text(
            t(
              'Puedes pasar las notas, carpetas y tareas de «{espacio}» a «{principal}», o eliminar también el contenido: las notas irán a la papelera de «{principal}» y las tareas se borrarán.',
              {
                'espacio': nombreEspacio(espacio),
                'principal': nombreEspacio(principal),
              },
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(contexto),
            child: Text(t('Cancelar')),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(contexto).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(contexto, false),
            child: Text(t('Eliminar el contenido')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(contexto, true),
            child: Text(t('Conservar el contenido')),
          ),
        ],
      ),
    );
    if (conservar != null) {
      controlador.eliminarEspacio(espacio.id, conservar: conservar);
    }
  }
}
