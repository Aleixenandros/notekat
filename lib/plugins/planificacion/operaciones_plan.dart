import '../../dominio/tarea.dart';
import 'fechas_plan.dart';
import 'plan.dart';

typedef FechasTarea = ({
  DateTime? inicio,
  DateTime? fin,
  DateTime? recordatorio,
});

/// Cambios sobre el árbol de tareas. Reciben las raíces y devuelven otras.
abstract final class OperacionesPlan {
  /// Aplica [cambio] a una tarea y ajusta las que la contienen.
  static List<Tarea> transformar(
    List<Tarea> tareas,
    String id,
    Tarea Function(Tarea) cambio,
  ) => _visitar(tareas, (t) => t.id == id ? cambio(t) : null);

  /// Sustituye cada tarea para la que [cambio] devuelve otra. Una tarea con
  /// subtareas está completada cuando lo están todas.
  static List<Tarea> _visitar(
    List<Tarea> tareas,
    Tarea? Function(Tarea) cambio,
  ) => [for (final tarea in tareas) _ajustar(tarea, cambio)];

  static Tarea _ajustar(Tarea tarea, Tarea? Function(Tarea) cambio) {
    final nueva = cambio(tarea);
    if (nueva != null) return nueva;
    if (tarea.subtareas.isEmpty) return tarea;
    return _conSubtareas(tarea, _visitar(tarea.subtareas, cambio));
  }

  static Tarea _conSubtareas(Tarea tarea, List<Tarea> subtareas) {
    if (subtareas.isEmpty) return tarea.copiar(subtareas: subtareas);
    DateTime? ultima;
    for (final hija in subtareas) {
      final fecha = hija.completadaEl;
      if (fecha != null && (ultima == null || fecha.isAfter(ultima))) {
        ultima = fecha;
      }
    }
    return tarea.copiar(
      subtareas: subtareas,
      completada: subtareas.every((h) => h.completada),
      completadaEl: tarea.completada ? null : ultima,
    );
  }

  /// Recalcula qué tareas con subtareas están completadas.
  static List<Tarea> ajustar(List<Tarea> tareas) => [
    for (final tarea in tareas)
      tarea.subtareas.isEmpty
          ? tarea
          : _conSubtareas(tarea, ajustar(tarea.subtareas)),
  ];

  static bool hayCiclos(Plan plan) => plan.nodos.any(
    (nodo) => nodo.tarea.dependencias.any(
      (previa) =>
          plan[previa] != null && !plan.admiteDependencia(nodo.id, previa),
    ),
  );

  static Tarea _todas(Tarea tarea, Tarea Function(Tarea) cambio) => cambio(
    tarea.copiar(
      subtareas: [for (final hija in tarea.subtareas) _todas(hija, cambio)],
    ),
  );

  static List<Tarea> cambiarEstado(
    List<Tarea> tareas,
    String id,
    EstadoTarea estado,
    DateTime ahora,
  ) => transformar(tareas, id, (tarea) {
    if (estado == EstadoTarea.completada) {
      return _todas(
        tarea,
        (t) =>
            t.completada ? t : t.copiar(completada: true, completadaEl: ahora),
      );
    }
    // Reabrir una tarea reabre sus subtareas: si no, volvería a cerrarse.
    final abierta = tarea.completada
        ? _todas(tarea, (t) => t.copiar(completada: false))
        : tarea;
    return abierta.copiar(estado: estado);
  });

  static List<Tarea> anadir(
    List<Tarea> tareas,
    Tarea nueva, {
    String? padre,
    int? posicion,
  }) {
    List<Tarea> con(List<Tarea> hermanas) => [...hermanas]
      ..insert((posicion ?? hermanas.length).clamp(0, hermanas.length), nueva);
    if (padre == null) return con(tareas);
    return transformar(
      tareas,
      padre,
      (t) => _conSubtareas(t, con(t.subtareas)),
    );
  }

  static List<Tarea> eliminar(List<Tarea> tareas, String id) {
    final borradas = {id, ...?Plan(tareas)[id]?.descendientes.map((n) => n.id)};
    Tarea limpiar(Tarea tarea) {
      final quedan = [
        for (final hija in tarea.subtareas)
          if (hija.id != id) limpiar(hija),
      ];
      final limpia = tarea.copiar(
        dependencias: tarea.dependencias
            .where((d) => !borradas.contains(d))
            .toList(),
      );
      return tarea.subtareas.isEmpty ? limpia : _conSubtareas(limpia, quedan);
    }

    return [
      for (final tarea in tareas)
        if (tarea.id != id) limpiar(tarea),
    ];
  }

  /// Copia con identificadores nuevos, sin completar y sin dependencias ajenas.
  static Tarea duplicar(
    Tarea tarea,
    String Function() nuevoId, {
    String? titulo,
  }) {
    final ids = <String, String>{};
    void asignar(Tarea t) {
      ids[t.id] = nuevoId();
      t.subtareas.forEach(asignar);
    }

    asignar(tarea);
    final copia = _todas(
      tarea,
      (t) => t.copiar(
        id: ids[t.id],
        completada: false,
        avance: 0,
        dedicado: 0,
        estado: EstadoTarea.pendiente,
        dependencias: t.dependencias.map((d) => ids[d]).nonNulls.toList(),
        quitarBase: true,
      ),
    );
    return titulo == null ? copia : copia.copiar(titulo: titulo);
  }

  /// Desplaza una tarea con sus subtareas.
  static Tarea desplazar(Tarea tarea, int dias) => dias == 0
      ? tarea
      : _todas(
          tarea,
          (t) => t.copiar(
            inicio: t.inicio == null
                ? null
                : Dias.sumar(Dias.solo(t.inicio!), dias),
            vencimiento: t.vencimiento == null
                ? null
                : Dias.sumar(Dias.solo(t.vencimiento!), dias),
            recordatorio: t.recordatorio == null
                ? null
                : Dias.sumarConHora(t.recordatorio!, dias),
          ),
        );

  static List<Tarea> mover(
    List<Tarea> tareas,
    String id,
    int dias, {
    bool arrastrar = true,
  }) {
    final movidas = transformar(tareas, id, (t) => desplazar(t, dias));
    return arrastrar ? empujar(movidas, id) : movidas;
  }

  static List<Tarea> programar(
    List<Tarea> tareas,
    String id,
    Periodo periodo, {
    bool arrastrar = true,
  }) {
    final movidas = transformar(
      tareas,
      id,
      (t) => t.copiar(inicio: periodo.inicio, vencimiento: periodo.fin),
    );
    return arrastrar ? empujar(movidas, id) : movidas;
  }

  /// Retrasa lo necesario las tareas abiertas que dependen de [id]. Nunca las
  /// adelanta: el hueco que quede es decisión de quien planifica.
  static List<Tarea> empujar(List<Tarea> tareas, String id) {
    var actuales = tareas;
    final cola = [id];
    // Cada dependencia puede procesarse más de una vez, pero nunca sin fin.
    var restantes = 2000;
    while (cola.isNotEmpty && restantes-- > 0) {
      final plan = Plan(actuales);
      final origen = plan[cola.removeAt(0)];
      if (origen == null) continue;
      final afectadas = {
        for (final n in [
          origen,
          ...origen.ascendientes,
          ...origen.descendientes,
        ])
          ...plan.sucesoras(n).map((s) => s.id),
      };
      for (final destino in afectadas) {
        final alDia = Plan(actuales);
        final nodo = alDia[destino]!;
        final periodo = nodo.periodo;
        if (periodo == null || nodo.tarea.completada) continue;
        DateTime? minimo;
        for (final previa in alDia.predecesoras(nodo)) {
          final fin = previa.periodo?.fin;
          if (fin == null) continue;
          final siguiente = Dias.sumar(fin, 1);
          minimo = minimo == null ? siguiente : Dias.mayor(minimo, siguiente);
        }
        if (minimo == null || !periodo.inicio.isBefore(minimo)) continue;
        final dias = Dias.entre(periodo.inicio, minimo);
        actuales = transformar(actuales, destino, (t) => desplazar(t, dias));
        cola.add(destino);
      }
    }
    return actuales;
  }

  /// Fechas actuales, para poder recuperarlas con [restaurarFechas].
  static Map<String, FechasTarea> fechas(List<Tarea> tareas) => {
    for (final nodo in Plan(tareas).nodos)
      nodo.id: (
        inicio: nodo.tarea.inicio,
        fin: nodo.tarea.vencimiento,
        recordatorio: nodo.tarea.recordatorio,
      ),
  };

  static List<Tarea> restaurarFechas(
    List<Tarea> tareas,
    Map<String, FechasTarea> fechas,
  ) => [
    for (final tarea in tareas)
      _todas(tarea, (t) {
        final previas = fechas[t.id];
        if (previas == null) return t;
        return t.copiar(
          inicio: previas.inicio,
          quitarInicio: previas.inicio == null,
          vencimiento: previas.fin,
          quitarVencimiento: previas.fin == null,
          recordatorio: previas.recordatorio,
          quitarRecordatorio: previas.recordatorio == null,
        );
      }),
  ];

  static List<Tarea> fijarBase(
    List<Tarea> tareas,
    Set<String> ids, {
    bool quitar = false,
  }) {
    final plan = Plan(tareas);
    return [
      for (final tarea in tareas)
        _todas(tarea, (t) {
          if (!ids.contains(t.id)) return t;
          final periodo = plan[t.id]?.periodo;
          if (quitar || periodo == null) return t.copiar(quitarBase: true);
          return t.copiar(inicioBase: periodo.inicio, finBase: periodo.fin);
        }),
    ];
  }

  /// Cambia una tarea de sitio entre sus hermanas.
  static List<Tarea> reordenar(List<Tarea> tareas, String id, int salto) {
    List<Tarea>? en(List<Tarea> hermanas) {
      final i = hermanas.indexWhere((t) => t.id == id);
      if (i < 0) return null;
      final destino = (i + salto).clamp(0, hermanas.length - 1);
      final copia = [...hermanas];
      copia.insert(destino, copia.removeAt(i));
      return copia;
    }

    Tarea visitar(Tarea tarea) => tarea.copiar(
      subtareas: en(tarea.subtareas) ?? tarea.subtareas.map(visitar).toList(),
    );
    return en(tareas) ?? tareas.map(visitar).toList();
  }

  /// Coloca una tarea dentro de otra, o en la raíz si [padre] es nulo.
  /// Devuelve la lista sin cambios si no es posible.
  static List<Tarea> cambiarPadre(
    List<Tarea> tareas,
    String id,
    String? padre, {
    int? posicion,
  }) {
    final plan = Plan(tareas);
    final nodo = plan[id];
    final destino = padre == null ? null : plan[padre];
    if (nodo == null ||
        (padre != null && destino == null) ||
        destino == nodo ||
        nodo.descendientes.contains(destino)) {
      return tareas;
    }
    Tarea? extraida;
    Tarea quitar(Tarea tarea) {
      if (!tarea.subtareas.any((h) => h.id == id)) {
        return tarea.copiar(subtareas: tarea.subtareas.map(quitar).toList());
      }
      extraida = tarea.subtareas.firstWhere((h) => h.id == id);
      return tarea.copiar(
        subtareas: tarea.subtareas.where((h) => h.id != id).toList(),
      );
    }

    final sinElla = <Tarea>[];
    for (final tarea in tareas) {
      if (tarea.id == id) {
        extraida = tarea;
      } else {
        sinElla.add(quitar(tarea));
      }
    }
    // El espacio y el proyecto son los de la raíz.
    final movida = extraida!.copiar(
      espacio: padre == null ? nodo.raiz.tarea.espacio : '',
      proyecto: padre == null ? nodo.proyecto : '',
    );
    final familia = {id, ...nodo.descendientes.map((n) => n.id)};
    final superiores = {
      if (destino != null) ...[
        destino.id,
        ...destino.ascendientes.map((n) => n.id),
      ],
    };
    // Dentro de una tarea no se puede depender de ella, ni ella de lo suyo.
    Tarea sinCiclos(Tarea t) => t.copiar(
      dependencias: t.dependencias.where((d) {
        if (familia.contains(t.id)) return !superiores.contains(d);
        if (superiores.contains(t.id)) return !familia.contains(d);
        return true;
      }).toList(),
    );
    final colocada = anadir(sinElla, movida, padre: padre, posicion: posicion);
    final limpias = [for (final t in colocada) _todas(t, sinCiclos)];
    return quitarCiclos(limpias);
  }

  /// Descarta las dependencias que formarían un ciclo.
  static List<Tarea> quitarCiclos(List<Tarea> tareas) {
    var resultado = [
      for (final t in tareas)
        _todas(t, (t) => t.copiar(dependencias: const [])),
    ];
    for (final nodo in Plan(tareas).nodos) {
      for (final previa in nodo.tarea.dependencias) {
        if (!Plan(resultado).admiteDependencia(nodo.id, previa)) continue;
        resultado = [
          for (final t in resultado)
            _todas(
              t,
              (t) => t.id == nodo.id
                  ? t.copiar(dependencias: [...t.dependencias, previa])
                  : t,
            ),
        ];
      }
    }
    return resultado;
  }

  /// Siguiente aparición de una tarea periódica, o nula si no se repite.
  static Tarea? siguiente(
    Tarea tarea,
    String Function() nuevoId,
    DateTime hoy,
  ) {
    if (tarea.repeticion == RepeticionTarea.ninguna) return null;
    final referencia = Dias.solo(
      tarea.vencimiento ?? tarea.inicio ?? tarea.recordatorio ?? hoy,
    );
    DateTime tras(int veces) => switch (tarea.repeticion) {
      RepeticionTarea.diaria => Dias.sumar(referencia, veces),
      RepeticionTarea.semanal => Dias.sumar(referencia, 7 * veces),
      RepeticionTarea.mensual => Dias.sumarMeses(referencia, veces),
      RepeticionTarea.anual => Dias.sumarMeses(referencia, 12 * veces),
      RepeticionTarea.ninguna => referencia,
    };
    // Si se completa con mucho retraso no se crea otra ya vencida.
    var veces = 1;
    while (tras(veces).isBefore(hoy) && veces < 4000) {
      veces++;
    }
    final dias = Dias.entre(referencia, tras(veces));
    final copia = desplazar(duplicar(tarea, nuevoId), dias);
    return tarea.vencimiento == null &&
            tarea.inicio == null &&
            tarea.recordatorio == null
        ? copia.copiar(vencimiento: tras(veces))
        : copia;
  }

  static List<Tarea> conTodas(
    List<Tarea> tareas,
    Tarea Function(Tarea) cambio,
  ) => [for (final tarea in tareas) _todas(tarea, cambio)];
}
