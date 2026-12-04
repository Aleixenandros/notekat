// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/grupo_pestanas.dart';
import '../../dominio/nota.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../componentes/grupos_pestanas.dart';

class PanelPestanas extends StatelessWidget {
  const PanelPestanas({
    super.key,
    required this.controlador,
    required this.alAbrir,
  });
  final ControladorBoveda controlador;
  final ValueChanged<String> alAbrir;

  @override
  Widget build(BuildContext context) {
    final grupos = controlador.gruposPestanas;
    final abiertas = controlador.notasAbiertas;
    final fijadas = abiertas
        .where((nota) => controlador.pestanaFijada(nota.id))
        .toList();
    final porGrupo = <String?, List<Nota>>{};
    for (final nota in abiertas) {
      if (controlador.pestanaFijada(nota.id)) continue;
      (porGrupo[controlador.grupoDePestana(nota.id)?.id] ??= []).add(nota);
    }
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Text(
                  t('Pestañas'),
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                FilledButton.icon(
                  onPressed: () => editarGrupoPestanas(context, controlador),
                  icon: const Icon(Icons.add),
                  label: Text(t('Nuevo grupo')),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  t('Disposición'),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: false,
                      icon: const Icon(Icons.view_column_outlined),
                      label: Text(t('Horizontal')),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: const Icon(Icons.view_agenda_outlined),
                      label: Text(t('Vertical')),
                    ),
                  ],
                  selected: {controlador.pestanasVerticales},
                  onSelectionChanged: (valores) =>
                      controlador.orientarPestanas(vertical: valores.single),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (abiertas.isEmpty && grupos.isEmpty)
              Text(t('Abre una nota para verla aquí.')),
            if (fijadas.isNotEmpty) _seccionFijadas(context, fijadas),
            for (final grupo in <GrupoPestanas?>[null, ...grupos])
              if (grupo != null || porGrupo[null] != null)
                _seccion(context, grupo, porGrupo[grupo?.id] ?? const []),
          ],
        ),
      ),
    );
  }

  Widget _seccion(
    BuildContext context,
    GrupoPestanas? grupo,
    List<Nota> notas,
  ) => ExpansionTile(
    key: PageStorageKey((
      'grupo-pestanas',
      controlador.espacioActivo,
      grupo?.id,
    )),
    initiallyExpanded: true,
    tilePadding: EdgeInsets.zero,
    leading: Icon(
      grupo == null ? Icons.tab : Icons.folder_rounded,
      color: grupo == null ? null : tintaGrupo(context, grupo.color),
    ),
    title: Row(
      children: [
        Flexible(
          child: Text(
            grupo?.nombre ?? t('Sin grupo'),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Text('${notas.length}', style: Theme.of(context).textTheme.labelSmall),
      ],
    ),
    children: [
      if (grupo != null)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Wrap(
            children: [
              TextButton.icon(
                onPressed: controlador.notasAbiertas.isEmpty
                    ? null
                    : () => _elegir(context, grupo),
                icon: const Icon(Icons.checklist, size: 16),
                label: Text(t('Elegir pestañas')),
              ),
              TextButton.icon(
                onPressed: () =>
                    editarGrupoPestanas(context, controlador, grupo: grupo),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(t('Editar grupo')),
              ),
              TextButton(
                onPressed: () => _disolver(context, grupo),
                child: Text(t('Disolver grupo')),
              ),
              MenuAnchor(
                menuChildren: accionesGrupo(context, controlador, grupo),
                builder: (_, menu, _) => IconButton(
                  tooltip: t('Más acciones de {grupo}', {
                    'grupo': grupo.nombre,
                  }),
                  onPressed: menu.open,
                  icon: const Icon(Icons.more_horiz, size: 20),
                ),
              ),
            ],
          ),
        ),
      for (final nota in notas)
        ListTile(
          dense: true,
          selected: nota.id == controlador.notaSeleccionada?.id,
          leading: const Icon(Icons.description_outlined, size: 18),
          title: Text(
            nota.titulo,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () => alAbrir(nota.id),
          trailing: MenuAnchor(
            menuChildren: destinosGrupo(context, controlador, nota.id),
            builder: (_, menu, _) => IconButton(
              tooltip: t('Mover a grupo'),
              onPressed: menu.open,
              icon: const Icon(Icons.drive_file_move_outline, size: 20),
            ),
          ),
        ),
    ],
  );

  Widget _seccionFijadas(BuildContext context, List<Nota> notas) =>
      ExpansionTile(
        key: PageStorageKey(('fijadas', controlador.espacioActivo)),
        initiallyExpanded: true,
        tilePadding: EdgeInsets.zero,
        leading: const Icon(Icons.push_pin_outlined),
        title: Row(
          children: [
            Text(t('Fijadas')),
            const SizedBox(width: 8),
            Text(
              '${notas.length}',
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ),
        children: [
          for (final nota in notas)
            ListTile(
              dense: true,
              selected: nota.id == controlador.notaSeleccionada?.id,
              leading: const Icon(Icons.push_pin, size: 18),
              title: Text(
                nota.titulo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => alAbrir(nota.id),
              trailing: IconButton(
                tooltip: t('Desfijar pestaña'),
                onPressed: () =>
                    controlador.fijarPestana(nota.id, fijada: false),
                icon: const Icon(Icons.push_pin_outlined, size: 20),
              ),
            ),
        ],
      );

  Future<void> _elegir(BuildContext context, GrupoPestanas grupo) async {
    final espacio = controlador.espacioActivo;
    final notas = controlador.notasAbiertas
        .where((nota) => !controlador.pestanaFijada(nota.id))
        .toList();
    final iniciales = {
      for (final nota in notas)
        if (controlador.grupoDePestana(nota.id)?.id == grupo.id) nota.id,
    };
    final elegidas = {...iniciales};
    final aplicar = await showDialog<bool>(
      context: context,
      builder: (dialogo) => AlertDialog(
        title: Text(grupo.nombre),
        content: SizedBox(
          width: 360,
          height: (notas.length * 52.0).clamp(52, 360),
          child: StatefulBuilder(
            builder: (_, actualizar) => ListView.builder(
              itemCount: notas.length,
              itemBuilder: (_, indice) {
                final nota = notas[indice];
                return CheckboxListTile(
                  dense: true,
                  title: Text(
                    nota.titulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  value: elegidas.contains(nota.id),
                  onChanged: (marcada) => actualizar(() {
                    if (marcada == true) {
                      elegidas.add(nota.id);
                    } else {
                      elegidas.remove(nota.id);
                    }
                  }),
                );
              },
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogo),
            child: Text(t('Cancelar')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogo, true),
            child: Text(t('Aplicar')),
          ),
        ],
      ),
    );
    if (aplicar == true &&
        context.mounted &&
        controlador.espacioActivo == espacio &&
        controlador.gruposPestanas.any((g) => g.id == grupo.id)) {
      controlador.asignarGruposPestanas({
        for (final nota in elegidas.difference(iniciales)) nota: grupo.id,
        for (final nota in iniciales.difference(elegidas))
          if (controlador.grupoDePestana(nota)?.id == grupo.id) nota: null,
      });
    }
  }

  Future<void> _disolver(BuildContext context, GrupoPestanas grupo) async {
    final elegido = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: Text(t('Disolver grupo')),
        content: Text(
          t('Las pestañas de «{grupo}» pasarán a Sin grupo.', {
            'grupo': grupo.nombre,
          }),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(contexto),
            child: Text(t('Cancelar')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(contexto, true),
            child: Text(t('Disolver grupo')),
          ),
        ],
      ),
    );
    if (elegido == true && context.mounted) {
      controlador.disolverGrupoPestanas(grupo.id);
    }
  }
}
