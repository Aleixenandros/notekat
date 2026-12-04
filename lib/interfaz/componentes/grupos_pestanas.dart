// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/grupo_pestanas.dart';
import '../../idiomas/gestor_idiomas.dart';

Color tintaGrupo(BuildContext context, ColorGrupo color) {
  final oscuro = Theme.of(context).brightness == Brightness.dark;
  final (claro, noche) = switch (color) {
    ColorGrupo.zafiro => (0xff25569a, 0xff9ec2ff),
    ColorGrupo.esmeralda => (0xff16704f, 0xff89dcaf),
    ColorGrupo.amatista => (0xff71459c, 0xffd0b1fa),
    ColorGrupo.ambar => (0xff885607, 0xffffce7c),
    ColorGrupo.coral => (0xffa43e49, 0xffffadb2),
    ColorGrupo.turquesa => (0xff006a70, 0xff76d6dc),
    ColorGrupo.rosa => (0xff9a3a78, 0xffffaedf),
    ColorGrupo.grafito => (0xff4b535e, 0xffc4cad3),
  };
  return Color(oscuro ? noche : claro);
}

Future<void> editarGrupoPestanas(
  BuildContext context,
  ControladorBoveda c, {
  GrupoPestanas? grupo,
  String? incluirNota,
}) {
  final espacio = c.espacioActivo;
  return showDialog<void>(
    context: context,
    builder: (_) => _DialogoGrupo(
      grupo: grupo,
      alGuardar: (nombre, color) => c.espacioActivo != espacio
          ? 'Grupo no disponible.'
          : c.guardarGrupoPestanas(
              nombre,
              color,
              id: grupo?.id,
              incluirNota: incluirNota,
            ),
    ),
  );
}

class _DialogoGrupo extends StatefulWidget {
  const _DialogoGrupo({required this.grupo, required this.alGuardar});
  final GrupoPestanas? grupo;
  final String? Function(String, ColorGrupo) alGuardar;

  @override
  State<_DialogoGrupo> createState() => _EstadoDialogoGrupo();
}

class _EstadoDialogoGrupo extends State<_DialogoGrupo> {
  late final _nombre = TextEditingController(text: widget.grupo?.nombre);
  late var _color = widget.grupo?.color ?? ColorGrupo.zafiro;
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  void _guardar() {
    final error = widget.alGuardar(_nombre.text, _color);
    if (error == null) {
      Navigator.pop(context);
    } else {
      setState(() => _error = t(error));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(t(widget.grupo == null ? 'Nuevo grupo' : 'Editar grupo')),
    content: SizedBox(
      width: 360,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            autofocus: true,
            controller: _nombre,
            onSubmitted: (_) => _guardar(),
            decoration: InputDecoration(
              labelText: t('Nombre del grupo'),
              errorText: _error,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            t('Color del grupo'),
            style: Theme.of(context).textTheme.labelLarge,
          ),
          Wrap(
            children: [
              for (final opcion in ColorGrupo.values)
                IconButton(
                  tooltip: t(opcion.etiqueta),
                  isSelected: _color == opcion,
                  icon: Icon(
                    _color == opcion ? Icons.check_circle : Icons.circle,
                    color: tintaGrupo(context, opcion),
                  ),
                  onPressed: () => setState(() => _color = opcion),
                ),
            ],
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(t('Cancelar')),
      ),
      FilledButton(onPressed: _guardar, child: Text(t('Guardar'))),
    ],
  );
}

/// Las mismas opciones al abrir el menú de una pestaña o su fila en el módulo.
List<Widget> destinosGrupo(
  BuildContext context,
  ControladorBoveda c,
  String nota,
) {
  final actual = c.grupoDePestana(nota);
  return [
    MenuItemButton(
      leadingIcon: Icon(actual == null ? Icons.check : Icons.tab_outlined),
      onPressed: actual == null
          ? null
          : () => c.asignarGruposPestanas({nota: null}),
      child: Text(t('Sin grupo')),
    ),
    for (final grupo in c.gruposPestanas)
      MenuItemButton(
        leadingIcon: Icon(
          actual?.id == grupo.id ? Icons.check_circle : Icons.circle,
          size: 16,
          color: tintaGrupo(context, grupo.color),
        ),
        onPressed: actual?.id == grupo.id
            ? null
            : () => c.asignarGruposPestanas({nota: grupo.id}),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 200),
          child: Text(
            grupo.nombre,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    MenuItemButton(
      leadingIcon: const Icon(Icons.add),
      onPressed: () => editarGrupoPestanas(context, c, incluirNota: nota),
      child: Text(t('Nuevo grupo')),
    ),
  ];
}

/// Lo que se puede hacer con un grupo desde su etiqueta en la fila o desde el
/// módulo de pestañas.
List<Widget> accionesGrupo(
  BuildContext context,
  ControladorBoveda c,
  GrupoPestanas grupo, {
  bool vertical = false,
}) {
  final orden = c.gruposPestanas.map((g) => g.id).toList();
  final lugar = orden.indexOf(grupo.id);
  return [
    MenuItemButton(
      leadingIcon: const Icon(Icons.edit_outlined, size: 18),
      onPressed: () => editarGrupoPestanas(context, c, grupo: grupo),
      child: Text(t('Editar grupo')),
    ),
    MenuItemButton(
      leadingIcon: Icon(
        grupo.plegado ? Icons.unfold_more : Icons.unfold_less,
        size: 18,
      ),
      onPressed: () => c.plegarGrupoPestanas(grupo.id),
      child: Text(t(grupo.plegado ? 'Desplegar grupo' : 'Plegar grupo')),
    ),
    MenuItemButton(
      leadingIcon: Icon(
        vertical ? Icons.arrow_upward : Icons.arrow_back,
        size: 18,
      ),
      onPressed: lugar <= 0 ? null : () => c.moverGrupoPestanas(grupo.id, -1),
      child: Text(t('Adelantar grupo')),
    ),
    MenuItemButton(
      leadingIcon: Icon(
        vertical ? Icons.arrow_downward : Icons.arrow_forward,
        size: 18,
      ),
      onPressed: lugar < 0 || lugar == orden.length - 1
          ? null
          : () => c.moverGrupoPestanas(grupo.id, 1),
      child: Text(t('Atrasar grupo')),
    ),
    MenuItemButton(
      leadingIcon: const Icon(Icons.layers_clear_outlined, size: 18),
      onPressed: () => c.disolverGrupoPestanas(grupo.id),
      child: Text(t('Desagrupar')),
    ),
    MenuItemButton(
      leadingIcon: const Icon(Icons.close, size: 18),
      onPressed: () => c.cerrarGrupoPestanas(grupo.id),
      child: Text(t('Cerrar grupo')),
    ),
  ];
}
