import 'fechas_plan.dart';
import 'plan.dart';

/// Textos ya traducidos que necesita la exportación.
typedef Traductor = String Function(String clave);

/// Copias del plan para usar fuera de las vistas.
abstract final class ExportacionPlan {
  static String nombreEstado(NodoPlan nodo) => nombresEstado[nodo.estado.name]!;

  static const nombresEstado = {
    'pendiente': 'Pendiente',
    'enCurso': 'En curso',
    'enRevision': 'En revisión',
    'bloqueada': 'Bloqueada',
    'completada': 'Completada',
  };

  static const nombresPrioridad = {
    'ninguna': 'Sin prioridad',
    'baja': 'Baja',
    'media': 'Media',
    'alta': 'Alta',
    'urgente': 'Urgente',
  };

  static String horas(double valor) => valor == valor.roundToDouble()
      ? valor.toStringAsFixed(0)
      : valor.toStringAsFixed(1);

  /// Valores separados por comas (RFC 4180), para hojas de cálculo.
  static String csv(Plan plan, Iterable<NodoPlan> nodos, Traductor t) {
    String celda(String valor) {
      // Una hoja de cálculo ejecutaría como fórmula lo que empiece así.
      final seguro = RegExp(r'^[=+\-@\t\r]').hasMatch(valor)
          ? "'$valor"
          : valor;
      return RegExp(r'[",\r\n]').hasMatch(seguro)
          ? '"${seguro.replaceAll('"', '""')}"'
          : seguro;
    }

    final hitos = {for (final h in plan.hitos) h.id: h.titulo};
    final proyectos = {for (final p in plan.proyectos) p.id: p.nombre};
    final lineas = [
      for (final clave in const [
        'Tarea',
        'Dentro de',
        'Proyecto',
        'Hito',
        'Estado',
        'Prioridad',
        'Responsable',
        'Etiquetas',
        'Inicio',
        'Fin',
        'Avance (%)',
        'Horas previstas',
        'Horas dedicadas',
        'Depende de',
      ])
        t(clave),
    ].map(celda).join(',');
    final filas = [
      for (final nodo in nodos)
        [
          nodo.tarea.titulo,
          nodo.ascendientes
              .map((n) => n.tarea.titulo)
              .toList()
              .reversed
              .join(' › '),
          proyectos[nodo.proyecto] ?? '',
          hitos[nodo.hito] ?? '',
          t(nombreEstado(nodo)),
          t(nombresPrioridad[nodo.tarea.prioridad.name]!),
          nodo.tarea.responsable,
          nodo.tarea.etiquetas.join(' '),
          nodo.periodo == null ? '' : Dias.iso(nodo.periodo!.inicio),
          nodo.periodo == null ? '' : Dias.iso(nodo.periodo!.fin),
          '${nodo.avance}',
          nodo.tarea.estimacion > 0 ? horas(nodo.tarea.estimacion) : '',
          nodo.tarea.dedicado > 0 ? horas(nodo.tarea.dedicado) : '',
          plan.predecesoras(nodo).map((n) => n.tarea.titulo).join('; '),
        ].map(celda).join(','),
    ];
    return '﻿${[lineas, ...filas].join('\r\n')}\r\n';
  }

  /// Informe para guardar como nota.
  static String markdown(Plan plan, Set<String> visibles, Traductor t) {
    // Lo escrito por el usuario no debe cambiar la estructura del informe.
    String limpio(String texto) => texto
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAllMapped(RegExp(r'([\\`*_\[\]|<>#=])'), (m) => '\\${m[1]}');

    final salida = StringBuffer();
    void seccion(String titulo, String id) {
      final raices = plan
          .raicesDe(id)
          .where((n) => visibles.contains(n.id))
          .toList();
      final hitos = plan.hitos.where((h) => h.proyecto == id).toList()
        ..sort((a, b) => a.fecha.compareTo(b.fecha));
      if (raices.isEmpty && hitos.isEmpty) return;
      salida
        ..writeln('## ${limpio(titulo)} · ${plan.avanceDe(raices)} %')
        ..writeln();
      if (hitos.isNotEmpty) {
        salida
          ..writeln('### ${t('Hitos')}')
          ..writeln();
        for (final hito in hitos) {
          salida.writeln(
            '- [${hito.alcanzado ? 'x' : ' '}] ${Dias.iso(Dias.solo(hito.fecha))} · ${limpio(hito.titulo)}',
          );
        }
        salida.writeln();
      }
      if (raices.isEmpty) return;
      salida
        ..writeln('### ${t('Tareas')}')
        ..writeln();
      void fila(NodoPlan nodo) {
        if (!visibles.contains(nodo.id)) return;
        final datos = [
          if (nodo.periodo case final p?)
            p.dias == 1
                ? Dias.iso(p.inicio)
                : '${Dias.iso(p.inicio)} → ${Dias.iso(p.fin)}',
          if (nodo.tarea.responsable.isNotEmpty) limpio(nodo.tarea.responsable),
          if (!nodo.tarea.completada && nodo.avance > 0) '${nodo.avance} %',
        ];
        salida.writeln(
          '${'  ' * nodo.nivel}- [${nodo.tarea.completada ? 'x' : ' '}] '
          '${limpio(nodo.tarea.titulo)}'
          '${datos.isEmpty ? '' : ' (${datos.join(' · ')})'}',
        );
        nodo.hijos.forEach(fila);
      }

      raices.forEach(fila);
      salida.writeln();
    }

    for (final proyecto in plan.proyectos) {
      seccion(proyecto.nombre, proyecto.id);
    }
    seccion(t('Sin proyecto'), '');
    return salida.toString().trimRight();
  }
}
