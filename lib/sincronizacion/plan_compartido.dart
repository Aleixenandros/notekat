import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../dominio/boveda.dart';
import '../dominio/espacio.dart';
import '../dominio/proyecto.dart';
import '../dominio/tarea.dart';
import '../plugins/planificacion/operaciones_plan.dart';
import '../plugins/planificacion/plan.dart';

typedef Registro = Map<String, dynamic>;

/// Tareas, proyectos e hitos como fichas sueltas, que es como se mezclan. Las
/// claves llevan delante su clase: «t:», «p:» o «h:».
class PlanCompartido {
  const PlanCompartido({
    this.registros = const {},
    this.orden = const {},
    this.eliminados = const {},
  });

  final Map<String, Registro> registros;

  /// Tareas de cada tarea y, con «/» y su espacio, las de la raíz, por orden.
  final Map<String, List<String>> orden;

  /// Lo borrado, con su fecha. Que algo falte no significa que se borrara: una
  /// versión anterior de Notekat reescribe el documento sin tareas.
  final Map<String, DateTime> eliminados;

  bool get vacio => registros.isEmpty && eliminados.isEmpty;

  factory PlanCompartido.de(Boveda boveda) {
    final registros = <String, Registro>{};
    final orden = <String, List<String>>{};
    void tarea(Tarea t, String padre) {
      registros['t:${t.id}'] = t.aJson()
        ..remove('subtareas')
        ..addAll({if (padre.isNotEmpty) 'padre': padre});
      (orden[padre.isEmpty ? '/${t.espacio}' : padre] ??= []).add(t.id);
      for (final hija in t.subtareas) {
        tarea(hija, t.id);
      }
    }

    for (final t in boveda.tareas) {
      tarea(t, '');
    }
    for (final p in boveda.proyectos) {
      registros['p:${p.id}'] = p.aJson();
    }
    for (final h in boveda.hitos) {
      registros['h:${h.id}'] = h.aJson();
    }
    return PlanCompartido(
      registros: registros,
      orden: orden,
      eliminados: boveda.planEliminado,
    );
  }

  /// Fichas de la bóveda sin fecha de cambio, para saber cuáles han cambiado.
  static Map<String, String> contenidos(Boveda boveda) => {
    for (final e in PlanCompartido.de(boveda).registros.entries)
      e.key: jsonEncode({...e.value}..remove('modificadaEl')),
  };

  Map<String, Object> aJson() => {
    'registros': registros,
    'orden': orden,
    if (eliminados.isNotEmpty)
      'eliminados': {
        for (final e in eliminados.entries)
          e.key: e.value.toUtc().toIso8601String(),
      },
  };

  /// Sin datos si el documento es de una versión que no los conoce.
  factory PlanCompartido.desdeJson(Object? json) {
    if (json is! Map) return const PlanCompartido();
    final registros = <String, Registro>{};
    for (final e in (json['registros'] as Map? ?? {}).entries) {
      final ficha = Map<String, dynamic>.from(e.value as Map);
      final clave = e.key as String;
      // Se comprueba ahora: después ya no se podría dar marcha atrás.
      final Registro normal;
      switch (clave.split(':').first) {
        case 't':
          normal = Tarea.desdeJson({...ficha, 'subtareas': const []}).aJson()
            ..remove('subtareas')
            ..addAll({
              if (ficha['padre'] case final String padre) 'padre': padre,
            });
        case 'p':
          normal = Proyecto.desdeJson(ficha).aJson();
        case 'h':
          normal = Hito.desdeJson(ficha).aJson();
        default:
          continue;
      }
      if (ficha['id'] != clave.substring(2)) {
        throw const FormatException('El plan compartido no es válido.');
      }
      Espacio.validarId(ficha['espacio'] as String? ?? '');
      registros[clave] = normal;
    }
    return PlanCompartido(
      registros: registros,
      orden: {
        for (final e in (json['orden'] as Map? ?? {}).entries)
          e.key as String: (e.value as List).cast<String>().toList(),
      },
      eliminados: {
        for (final e in (json['eliminados'] as Map? ?? {}).entries)
          e.key as String: DateTime.parse(e.value as String),
      },
    );
  }

  /// Vacía si no hay nada, para que la huella de las notas no cambie.
  String get huella {
    if (vacio) return '';
    final claves = registros.keys.toList()..sort();
    final padres = orden.keys.where((p) => orden[p]!.isNotEmpty).toList()
      ..sort();
    final borradas = eliminados.keys.toList()..sort();
    return sha256
        .convert(
          utf8.encode(
            jsonEncode([
              for (final c in claves) _ordenado(registros[c]!),
              for (final p in padres) [p, orden[p]],
              for (final b in borradas)
                [b, eliminados[b]!.toUtc().toIso8601String()],
            ]),
          ),
        )
        .toString();
  }

  static List<Object?> _ordenado(Registro r) => [
    for (final clave in r.keys.toList()..sort()) [clave, r[clave]],
  ];

  List<Tarea> get tareas {
    final hijas = <String, List<String>>{};
    for (final e in registros.entries) {
      if (!e.key.startsWith('t:')) continue;
      final padre =
          e.value['padre'] as String? ?? '/${e.value['espacio'] ?? ''}';
      (hijas[padre] ??= []).add(e.key.substring(2));
    }
    List<Tarea> dentro(String padre) {
      final lugar = {
        for (final (i, id) in (orden[padre] ?? const <String>[]).indexed) id: i,
      };
      final ids = hijas[padre] ?? const <String>[];
      final previas = {for (final (i, id) in ids.indexed) id: i};
      final ordenadas = [...ids]
        ..sort((a, b) {
          final p = (lugar[a] ?? 1 << 30).compareTo(lugar[b] ?? 1 << 30);
          return p != 0 ? p : previas[a]!.compareTo(previas[b]!);
        });
      return [
        for (final id in ordenadas)
          Tarea.desdeJson({...registros['t:$id']!, 'subtareas': const []})
              .copiar(subtareas: dentro(id)),
      ];
    }

    final raices = hijas.keys.where((p) => p.startsWith('/')).toList()..sort();
    return raices.expand(dentro).toList();
  }

  List<Proyecto> get proyectos => [
    for (final e in registros.entries)
      if (e.key.startsWith('p:')) Proyecto.desdeJson(e.value),
  ];

  List<Hito> get hitos => [
    for (final e in registros.entries)
      if (e.key.startsWith('h:')) Hito.desdeJson(e.value),
  ];
}

class ResultadoPlan {
  const ResultadoPlan(this.plan, this.conflictos);
  final PlanCompartido plan;

  /// Tareas que se han tenido que duplicar para no perder un texto.
  final int conflictos;
}

/// Mezcla de tres versiones. [espacios] son los que existen tras mezclarlos.
ResultadoPlan mezclarPlanes(
  PlanCompartido local,
  PlanCompartido remoto,
  PlanCompartido base, {
  required Set<String> espacios,
}) {
  final eliminados = {...local.eliminados};
  for (final e in remoto.eliminados.entries) {
    final actual = eliminados[e.key];
    if (actual == null || e.value.isAfter(actual)) eliminados[e.key] = e.value;
  }
  Registro? vigente(String clave, Registro? ficha) {
    final borrado = eliminados[clave];
    if (ficha == null || borrado == null) return ficha;
    final previa = base.registros[clave];
    // Quien la cambió sin saber que se borraba quería conservarla.
    final cambiada = previa != null
        ? !_iguales(ficha, previa)
        : _fecha(ficha).isAfter(borrado);
    return cambiada ? ficha : null;
  }

  final registros = <String, Registro>{};
  var conflictos = 0;
  for (final clave in {...local.registros.keys, ...remoto.registros.keys}) {
    final previa = base.registros[clave];
    var l = vigente(clave, local.registros[clave]);
    final r = vigente(clave, remoto.registros[clave]);
    // Una versión anterior de Notekat olvida los campos que no conoce.
    if (l != null &&
        previa != null &&
        l['modificadaEl'] == null &&
        previa['modificadaEl'] != null) {
      l = {...previa, ...l};
    }
    if (l == null && r == null) continue;
    if (l == null || r == null) {
      registros[clave] = l ?? r!;
    } else {
      final fusion = _fusionar(l, r, previa);
      registros[clave] = fusion.ficha;
      final perdida = fusion.perdida;
      if (perdida != null && clave.startsWith('t:')) {
        final huella = sha256
            .convert(utf8.encode(jsonEncode(PlanCompartido._ordenado(perdida))))
            .toString();
        final id = '${perdida['id']}-${huella.substring(0, 12)}';
        if (!local.registros.containsKey('t:$id') &&
            !remoto.registros.containsKey('t:$id') &&
            !eliminados.containsKey('t:$id')) {
          registros['t:$id'] = {
            ...perdida,
            'id': id,
            'titulo':
                '${perdida['titulo']} (conflicto ${huella.substring(0, 6)})',
          }..remove('dependencias');
          conflictos++;
        }
      }
    }
  }
  eliminados.removeWhere((clave, _) => registros.containsKey(clave));

  final orden = <String, List<String>>{
    for (final padre in {...local.orden.keys, ...remoto.orden.keys})
      padre: _mezclarOrden(
        local.orden[padre] ?? const [],
        remoto.orden[padre] ?? const [],
        base.orden[padre] ?? const [],
      ),
  };
  return ResultadoPlan(
    _coherente(registros, orden, eliminados, espacios),
    conflictos,
  );
}

bool _iguales(Object? a, Object? b) => (a is Registro && b is Registro)
    ? jsonEncode(PlanCompartido._ordenado(a)) ==
          jsonEncode(PlanCompartido._ordenado(b))
    : jsonEncode(a) == jsonEncode(b);

DateTime _fecha(Registro ficha) =>
    DateTime.tryParse(ficha['modificadaEl'] as String? ?? '') ??
    DateTime.fromMillisecondsSinceEpoch(0);

/// Campos que solo tienen sentido juntos.
const _grupos = [
  ['completada', 'completadaEl', 'estado', 'avance'],
  ['inicio', 'vencimiento'],
  ['inicio', 'fin'],
  ['inicioBase', 'finBase'],
];

({Registro ficha, Registro? perdida}) _fusionar(
  Registro l,
  Registro r,
  Registro? base,
) {
  if (_iguales(l, r)) return (ficha: l, perdida: null);
  if (base != null && _iguales(r, base)) return (ficha: l, perdida: null);
  if (base != null && _iguales(l, base)) return (ficha: r, perdida: null);
  final comparadas = _fecha(l).compareTo(_fecha(r));
  // A igual fecha, los dos dispositivos deben decidir lo mismo.
  final ganaLocal = comparadas != 0
      ? comparadas > 0
      : jsonEncode(PlanCompartido._ordenado(l))
                .compareTo(jsonEncode(PlanCompartido._ordenado(r))) >
            0;
  final reciente = ganaLocal ? l : r;
  final otra = ganaLocal ? r : l;
  final ficha = <String, dynamic>{};
  var textoPerdido = false;
  final esTarea = l.containsKey('completada');
  final pendientes = {...l.keys, ...r.keys, ...?base?.keys}
    ..remove('modificadaEl');
  while (pendientes.isNotEmpty) {
    final campo = pendientes.first;
    final grupo =
        _grupos
            .where((g) => g.contains(campo) && (esTarea != (g.contains('fin'))))
            .firstOrNull ??
        [campo];
    pendientes.removeAll(grupo);
    List<Object?> valores(Registro de) => [for (final c in grupo) de[c]];
    void tomar(Registro de) {
      for (final c in grupo) {
        if (de[c] != null) ficha[c] = de[c];
      }
    }

    final vl = valores(l), vr = valores(r);
    final vb = base == null ? null : valores(base);
    if (_iguales(vl, vr) || (vb != null && _iguales(vr, vb))) {
      tomar(l);
    } else if (vb != null && _iguales(vl, vb)) {
      tomar(r);
    } else if (vl.single0 is List || vr.single0 is List) {
      final a = {...?(vl.single0 as List?)};
      final b = {...?(vr.single0 as List?)};
      final previos = {...?(vb?.single0 as List?)};
      final unidos = [
        for (final valor in {...a, ...b})
          if (!previos.contains(valor) ||
              (a.contains(valor) && b.contains(valor)))
            valor,
      ];
      if (unidos.isNotEmpty) ficha[campo] = unidos;
    } else if (campo == 'descripcion' && !esTarea) {
      ficha[campo] = [
        vl.single0,
        vr.single0,
      ].whereType<String>().where((s) => s.isNotEmpty).join('\n\n');
    } else {
      tomar(reciente);
      textoPerdido |= campo == 'titulo' || campo == 'descripcion';
    }
  }
  final ultima = reciente['modificadaEl'];
  if (ultima != null) ficha['modificadaEl'] = ultima;
  return (ficha: ficha, perdida: textoPerdido ? otra : null);
}

extension on List<Object?> {
  Object? get single0 => length == 1 ? first : null;
}

/// Manda el lado que haya reordenado; lo nuevo del otro va tras su anterior.
List<String> _mezclarOrden(
  List<String> local,
  List<String> remoto,
  List<String> base,
) {
  List<String> comunes(List<String> lista) => [
    for (final id in lista)
      if (local.contains(id) && remoto.contains(id) && base.contains(id)) id,
  ];
  final localCambia = !_iguales(comunes(local), comunes(base));
  final manda = localCambia ? local : remoto;
  final sigue = localCambia ? remoto : local;
  final resultado = [...manda];
  final puestos = {...manda};
  for (final (i, id) in sigue.indexed) {
    if (!puestos.add(id)) continue;
    final lugar = i == 0 ? -1 : resultado.indexOf(sigue[i - 1]);
    resultado.insert(lugar + 1, id);
  }
  return resultado;
}

/// Repara lo que cada lado dejó bien por separado pero juntos no encaja.
PlanCompartido _coherente(
  Map<String, Registro> registros,
  Map<String, List<String>> orden,
  Map<String, DateTime> eliminados,
  Set<String> espacios,
) {
  final fichas = {
    for (final e in registros.entries) e.key: {...e.value},
  };
  // Los identificadores ordenados hacen que todos reparen igual.
  final tareas = [
    for (final clave in fichas.keys)
      if (clave.startsWith('t:')) clave,
  ]..sort();
  String padreDe(String clave) => fichas[clave]!['padre'] as String? ?? '';
  for (final clave in tareas) {
    final vistas = {clave};
    var actual = clave;
    while (padreDe(actual).isNotEmpty) {
      final superior = 't:${padreDe(actual)}';
      if (!fichas.containsKey(superior)) {
        fichas[actual]!.remove('padre');
        break;
      }
      if (!vistas.add(superior)) {
        fichas[clave]!.remove('padre');
        break;
      }
      actual = superior;
    }
  }
  for (final e in fichas.entries) {
    final ficha = e.value;
    if (!espacios.contains(ficha['espacio'] as String? ?? '')) {
      ficha.remove('espacio');
    }
    if (e.key.startsWith('p:')) continue;
    if (!fichas.containsKey('p:${ficha['proyecto']}')) ficha.remove('proyecto');
    if (e.key.startsWith('h:')) continue;
    if (!fichas.containsKey('h:${ficha['hito']}')) ficha.remove('hito');
    // Dentro de otra, el espacio y el proyecto son los de su raíz.
    if (ficha['padre'] != null) {
      ficha
        ..remove('espacio')
        ..remove('proyecto');
    }
    final dependencias = [
      for (final id in ficha['dependencias'] as List? ?? const [])
        if (fichas.containsKey('t:$id')) id,
    ];
    dependencias.isEmpty
        ? ficha.remove('dependencias')
        : ficha['dependencias'] = dependencias;
  }
  var arbol = PlanCompartido(registros: fichas, orden: orden).tareas;
  // Una tarea con subtareas está completada cuando lo están todas.
  arbol = OperacionesPlan.ajustar(arbol);
  if (OperacionesPlan.hayCiclos(Plan(arbol))) {
    arbol = OperacionesPlan.quitarCiclos(arbol);
  }
  final limpio = PlanCompartido.de(Boveda(notas: const [], tareas: arbol));
  return PlanCompartido(
    registros: {
      ...limpio.registros,
      for (final e in fichas.entries)
        if (!e.key.startsWith('t:')) e.key: e.value,
    },
    orden: limpio.orden,
    eliminados: eliminados,
  );
}
