// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../../plugins/ajustes_planificacion.dart';
import '../../sincronizacion/gestor_origenes_tareas.dart';
import '../tema_aplicacion.dart';
import 'planificacion/ajustes_origenes.dart';

/// Opciones del plugin de tareas avanzadas.
class PanelAjustesPlanificacion extends StatelessWidget {
  const PanelAjustesPlanificacion({
    super.key,
    required this.controlador,
    required this.origenes,
  });
  final ControladorBoveda controlador;
  final GestorOrigenesTareas origenes;

  @override
  Widget build(BuildContext context) {
    final a = AjustesPlanificacion.desde(controlador.preferencias);
    Widget interruptor(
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
      onChanged: (nuevo) => controlador.configurar(clave, nuevo),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t('Tareas avanzadas'),
          style: TemaAplicacion.tituloPagina.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 16),
        interruptor(
          'plan_arrastrar',
          'Retrasar las tareas dependientes',
          'Al mover una tarea, las que dependen de ella empiezan cuando termina.',
          a.arrastrarDependientes,
        ),
        interruptor(
          'plan_critica',
          'Resaltar la ruta crítica',
          'Las tareas que, si se retrasan, alargan el proyecto.',
          a.rutaCritica,
        ),
        interruptor(
          'plan_base',
          'Mostrar la línea base',
          'Las fechas previstas al fijarla, bajo cada barra del Gantt.',
          a.lineaBase,
        ),
        interruptor(
          'plan_fines',
          'Sombrear los fines de semana',
          'En las escalas por días y por semanas.',
          a.finesDeSemana,
        ),
        const SizedBox(height: 14),
        Text(
          t(
            'Las tareas, los proyectos y los hitos se comparten al sincronizar las notas. Actualiza Notekat en todos los dispositivos.',
          ),
          style: TextStyle(
            fontSize: 13,
            height: 1.6,
            color: TemaAplicacion.tenue(context),
          ),
        ),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          key: const Key('restablecer-planificacion'),
          onPressed: () => AjustesPlanificacion.predeterminados.forEach(
            controlador.configurar,
          ),
          icon: const Icon(Icons.restart_alt, size: 18),
          label: Text(t('Restablecer')),
        ),
        const SizedBox(height: 24),
        const Divider(),
        const SizedBox(height: 20),
        AjustesOrigenes(gestor: origenes),
      ],
    );
  }
}
