import 'dart:convert';

import '../dominio/evento_calendario.dart';
import '../dominio/tarea.dart';

enum OrigenAviso { tarea, evento }

/// Un recordatorio con la hora a la que toca enseñarlo.
class Aviso {
  const Aviso({
    required this.origen,
    required this.id,
    required this.titulo,
    required this.base,
    DateTime? cuando,
    this.empieza,
  }) : cuando = cuando ?? base;

  final OrigenAviso origen;

  /// Identificador de la tarea o del evento.
  final String id;
  final String titulo;

  /// La hora elegida en la tarea o en el evento.
  final DateTime base;

  /// Cuándo hay que enseñarlo: [base], o más tarde si se ha pospuesto.
  final DateTime cuando;

  /// Cuándo empieza el evento; nulo si es una tarea o dura todo el día.
  final DateTime? empieza;

  String get clave => '${origen.name}:$id';

  /// El sistema identifica cada aviso con un entero. Sale siempre el mismo de
  /// la misma clave, también en la web, donde no hay enteros de 64 bits.
  int get numero {
    var huella = 7;
    for (final unidad in clave.codeUnits) {
      huella = (huella * 31 + unidad) % 0x7FFFFFFF;
    }
    return huella;
  }

  Aviso alas(DateTime cuando) => Aviso(
    origen: origen,
    id: id,
    titulo: titulo,
    base: base,
    cuando: cuando,
    empieza: empieza,
  );

  @override
  bool operator ==(Object other) =>
      other is Aviso &&
      other.clave == clave &&
      other.titulo == titulo &&
      other.base == base &&
      other.cuando == cuando &&
      other.empieza == empieza;

  @override
  int get hashCode => Object.hash(clave, titulo, base, cuando, empieza);
}

/// Qué se ha hecho con un aviso.
enum AccionAviso { abrir, hecha, posponer }

class RespuestaAviso {
  const RespuestaAviso({
    required this.accion,
    required this.origen,
    required this.id,
    required this.base,
    this.hasta,
  });

  final AccionAviso accion;
  final OrigenAviso origen;
  final String id;

  /// La hora que tenía: si ya es otra, el aviso es de antes del cambio.
  final DateTime base;

  /// Hasta cuándo se pospone.
  final DateTime? hasta;

  String get clave => '${origen.name}:$id';

  String aTexto() => jsonEncode({
    'accion': accion.name,
    'clave': clave,
    'base': base.toIso8601String(),
    if (hasta != null) 'hasta': hasta!.toIso8601String(),
  });

  /// Nula si [texto] no es una respuesta.
  static RespuestaAviso? leer(String texto) {
    try {
      final datos = jsonDecode(texto) as Map<String, dynamic>;
      final partes = (datos['clave'] as String).split(':');
      final hasta = datos['hasta'];
      return RespuestaAviso(
        accion: AccionAviso.values.byName(datos['accion'] as String),
        origen: OrigenAviso.values.byName(partes.first),
        id: partes.skip(1).join(':'),
        base: DateTime.parse(datos['base'] as String),
        hasta: hasta is String ? DateTime.parse(hasta) : null,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Los recordatorios que hay en una bóveda.
abstract final class AgendaAvisos {
  /// Todos, pasados o no, por orden de llegada. [pospuestos] va de la clave
  /// de cada uno a la hora que tenía y a la que se ha dejado.
  static List<Aviso> todos({
    required List<Tarea> tareas,
    List<EventoCalendario> eventos = const [],
    Map<String, ({DateTime base, DateTime hasta})> pospuestos = const {},
  }) {
    final avisos = <Aviso>[];
    void anadir(Aviso aviso) {
      final pospuesto = pospuestos[aviso.clave];
      avisos.add(
        // Si después se ha cambiado la hora, vale la nueva.
        pospuesto != null && pospuesto.base == aviso.base
            ? aviso.alas(pospuesto.hasta)
            : aviso,
      );
    }

    void visitar(Tarea tarea) {
      if (tarea.completada) return;
      if (tarea.recordatorio case final recordatorio?) {
        anadir(
          Aviso(
            origen: OrigenAviso.tarea,
            id: tarea.id,
            titulo: tarea.titulo,
            base: recordatorio,
          ),
        );
      }
      tarea.subtareas.forEach(visitar);
    }

    tareas.forEach(visitar);
    for (final evento in eventos) {
      final avisoEl = evento.avisoEl;
      if (avisoEl == null || evento.eliminado) continue;
      anadir(
        Aviso(
          origen: OrigenAviso.evento,
          id: evento.id,
          titulo: evento.titulo,
          base: avisoEl,
          empieza: evento.todoElDia ? null : evento.inicio.toLocal(),
        ),
      );
    }
    return avisos..sort((a, b) => a.cuando.compareTo(b.cuando));
  }
}
