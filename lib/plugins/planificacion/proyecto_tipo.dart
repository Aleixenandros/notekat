import 'package:xml/xml.dart';

import '../../dominio/proyecto.dart';
import '../../dominio/tarea.dart';
import 'fechas_plan.dart';
import 'plan.dart';

/// Proyecto guardado como plantilla: los días se cuentan desde su comienzo.
class ProyectoTipo {
  const ProyectoTipo(this.proyecto, this.tareas, this.hitos);
  final Proyecto proyecto;
  final List<Tarea> tareas;
  final List<Hito> hitos;

  static String aXml(Proyecto proyecto, Plan plan) {
    final raices = plan.raicesDe(proyecto.id);
    final hitos = plan.hitos.where((h) => h.proyecto == proyecto.id).toList();
    final comienzo = plan.periodoDe(proyecto)?.inicio;
    String dia(DateTime? fecha) => fecha == null || comienzo == null
        ? ''
        : '${Dias.entre(comienzo, Dias.solo(fecha))}';
    // Los identificadores propios no salen del dispositivo.
    final ids = <String, String>{};
    for (final raiz in raices) {
      for (final nodo in [raiz, ...raiz.descendientes]) {
        ids[nodo.id] = 't${ids.length + 1}';
      }
    }
    final idsHitos = {
      for (final (i, hito) in hitos.indexed) hito.id: 'h${i + 1}',
    };
    final b = XmlNodeBuilder();
    b.processing('xml', 'version="1.0" encoding="UTF-8"');
    Map<String, String> llenos(Map<String, String> atributos) => {
      for (final a in atributos.entries)
        if (a.value.isNotEmpty) a.key: a.value,
    };
    void tarea(NodoPlan nodo) {
      final t = nodo.tarea;
      b.element(
        'tarea',
        attributes: llenos({
          'id': ids[t.id]!,
          'titulo': t.titulo,
          'inicio': dia(t.inicio),
          'fin': dia(t.vencimiento),
          'prioridad': t.prioridad == PrioridadTarea.ninguna
              ? ''
              : t.prioridad.name,
          'horas': t.estimacion > 0 ? '${t.estimacion}' : '',
          'etiquetas': t.etiquetas.join(','),
          'depende': t.dependencias.map((d) => ids[d]).nonNulls.join(' '),
          'hito': idsHitos[t.hito] ?? '',
        }),
        nest: () {
          if (t.descripcion.isNotEmpty) {
            b.element('descripcion', nest: t.descripcion);
          }
          nodo.hijos.forEach(tarea);
        },
      );
    }

    b.element(
      'proyecto',
      attributes: llenos({
        'nombre': proyecto.nombre,
        'color': '${proyecto.color}',
        'inicio': dia(proyecto.inicio),
        'fin': dia(proyecto.fin),
      }),
      nest: () {
        if (proyecto.descripcion.isNotEmpty) {
          b.element('descripcion', nest: proyecto.descripcion);
        }
        for (final hito in hitos) {
          b.element(
            'hito',
            attributes: llenos({
              'id': idsHitos[hito.id]!,
              'titulo': hito.titulo,
              'dia': dia(hito.fecha),
            }),
            nest: () {
              if (hito.descripcion.isNotEmpty) {
                b.element('descripcion', nest: hito.descripcion);
              }
            },
          );
        }
        raices.forEach(tarea);
      },
    );
    return b.buildDocument().toXmlString(pretty: true, indent: '  ');
  }

  /// Proyecto nuevo que empieza en [comienzo].
  static ProyectoTipo leer(
    String xml,
    DateTime comienzo,
    String Function() nuevoId,
  ) {
    Never fallo() => throw const FormatException(
      'El proyecto tipo del plugin no es válido.',
    );
    if (xml.contains('<!DOCTYPE') || xml.contains('<!ENTITY')) fallo();
    final XmlElement raiz;
    try {
      raiz = XmlDocument.parse(xml).rootElement;
    } on XmlException {
      fallo();
    }
    if (raiz.name.local != 'proyecto') fallo();
    final elementos = raiz.descendantElements
        .where((e) => e.name.local == 'tarea' || e.name.local == 'hito')
        .toList();
    if (elementos.length > 2000) fallo();
    String texto(XmlElement e, String atributo, {bool obligatorio = false}) {
      final valor = e.getAttribute(atributo)?.trim() ?? '';
      if (obligatorio && valor.isEmpty) fallo();
      return valor;
    }

    DateTime? dia(XmlElement e, String atributo) {
      final valor = texto(e, atributo);
      if (valor.isEmpty) return null;
      final dias = int.tryParse(valor);
      if (dias == null || dias.abs() > 36500) fallo();
      return Dias.sumar(comienzo, dias);
    }

    String descripcion(XmlElement e) =>
        e.getElement('descripcion')?.innerText.trim() ?? '';

    final idProyecto = nuevoId();
    final ids = <String, String>{};
    for (final e in elementos) {
      final id = texto(e, 'id');
      if (id.isNotEmpty) ids[id] = nuevoId();
    }
    Tarea tarea(XmlElement e, {bool enRaiz = true, int nivel = 0}) {
      if (nivel > 30) fallo();
      final horas = double.tryParse(texto(e, 'horas')) ?? 0;
      return Tarea(
        id: ids[texto(e, 'id')] ?? nuevoId(),
        titulo: texto(e, 'titulo', obligatorio: true),
        descripcion: descripcion(e),
        inicio: dia(e, 'inicio'),
        vencimiento: dia(e, 'fin'),
        prioridad:
            PrioridadTarea.values
                .where((p) => p.name == texto(e, 'prioridad'))
                .firstOrNull ??
            PrioridadTarea.ninguna,
        estimacion: horas.isFinite && horas > 0 ? horas : 0,
        etiquetas: [
          for (final etiqueta in texto(e, 'etiquetas').split(','))
            if (etiqueta.trim().isNotEmpty) etiqueta.trim(),
        ],
        dependencias: [
          for (final previa in texto(e, 'depende').split(RegExp(r'\s+')))
            ?ids[previa],
        ],
        hito: ids[texto(e, 'hito')] ?? '',
        proyecto: enRaiz ? idProyecto : '',
        subtareas: [
          for (final hija in e.findElements('tarea'))
            tarea(hija, enRaiz: false, nivel: nivel + 1),
        ],
      );
    }

    return ProyectoTipo(
      Proyecto(
        id: idProyecto,
        nombre: texto(raiz, 'nombre', obligatorio: true),
        descripcion: descripcion(raiz),
        color: int.tryParse(texto(raiz, 'color')) ?? 0,
        inicio: dia(raiz, 'inicio'),
        fin: dia(raiz, 'fin'),
      ),
      [for (final e in raiz.findElements('tarea')) tarea(e)],
      [
        for (final e in raiz.findElements('hito'))
          Hito(
            id: ids[texto(e, 'id')] ?? nuevoId(),
            titulo: texto(e, 'titulo', obligatorio: true),
            fecha: dia(e, 'dia') ?? comienzo,
            descripcion: descripcion(e),
            proyecto: idProyecto,
          ),
      ],
    );
  }
}
