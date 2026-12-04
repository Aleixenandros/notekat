// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/espacio.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../tema_aplicacion.dart';
import 'dialogo_texto.dart';
import 'elementos_comunes.dart';
import 'icono_espacio.dart';
import 'menu_color.dart';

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
              c.espacioDisponible(espacio.id)
                  ? iconoEspacio(espacio)
                  : Icons.folder_off_outlined,
              size: 18,
              color:
                  tintaColor(context, espacio.color) ??
                  (espacio.id == activo.id ? primario : null),
            ),
            trailingIcon: Text(
              '${c.todasLasNotas.where((n) => n.espacio == espacio.id && !n.eliminada).length}',
              style: TextStyle(
                fontSize: 11,
                fontFeatures: TemaAplicacion.cifrasTabulares,
                color: TemaAplicacion.tenue(context),
              ),
            ),
            onPressed: () => _abrir(context, espacio),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 120, maxWidth: 260),
              child: Text(
                nombreEspacio(espacio),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: espacio.id == activo.id
                    ? TextStyle(color: primario, fontWeight: FontWeight.w600)
                    : null,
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
        MenuItemButton(
          leadingIcon: const Icon(Icons.interests_outlined, size: 18),
          onPressed: () => elegirIconoEspacio(context, c, activo),
          child: Text(t('Cambiar icono')),
        ),
        menuColor(
          context,
          titulo: 'Color del espacio',
          actual: c.colorEspacio(activo.id),
          alElegir: (color) => c.cambiarColorEspacio(activo.id, color),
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
                  Icon(
                    iconoEspacio(activo),
                    size: 17,
                    color: tintaColor(context, activo.color) ?? primario,
                  ),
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

  /// Si su carpeta no estaba, se comprueba si ya se ha conectado.
  Future<void> _abrir(BuildContext context, Espacio espacio) async {
    if (!controlador.espacioDisponible(espacio.id)) {
      await controlador.recargar();
      if (!controlador.espacioDisponible(espacio.id)) {
        if (context.mounted) {
          mostrarAviso(
            context,
            t('La carpeta del espacio no está disponible.'),
          );
        }
        return;
      }
    }
    controlador.cambiarEspacio(espacio.id);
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
