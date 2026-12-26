import 'dart:math' as math;

import 'diagrama.dart';

/// `pie`: un título y sus partes, con la leyenda al lado.
DibujoDiagrama leerTarta(String cabecera, List<String> lineas, Medidas m) {
  final parte = RegExp(r'^("(?:[^"]*)")\s*:\s*(\d+(?:\.\d+)?)$');
  var conDatos = false;
  var titulo = '';
  final partes = <({String nombre, double valor, String escrito})>[];

  void ajustes(String texto) {
    var resto = texto;
    if (resto.startsWith('showData')) {
      conDatos = true;
      resto = resto.substring('showData'.length).trim();
    }
    if (resto.startsWith('title ')) {
      titulo = textoMermaid(resto.substring('title '.length));
      resto = '';
    }
    if (resto.isNotEmpty) throw DiagramaNoAdmitido(resto);
  }

  ajustes(cabecera);
  for (final linea in lineas) {
    final leida = parte.firstMatch(linea);
    if (leida == null) {
      ajustes(linea);
      continue;
    }
    partes.add((
      nombre: textoMermaid(leida[1]!),
      valor: double.parse(leida[2]!),
      escrito: leida[2]!,
    ));
  }
  final total = partes.fold(0.0, (suma, p) => suma + p.valor);
  if (partes.isEmpty || partes.length > 40 || total <= 0) {
    throw const DiagramaNoAdmitido('tarta sin partes');
  }

  const radio = 100.0;
  const margen = 12.0;
  const fila = 24.0;
  final cabeza = titulo.isEmpty
      ? null
      : m.bloque(titulo, maximo: 360, tamano: 15, negrita: true);
  final altoCabeza = cabeza == null ? 0.0 : cabeza.alto + 12;
  String porciento(double valor) {
    final p = valor / total * 100;
    return '${p == 0 || p >= 1 ? p.round() : '<1'} %';
  }

  final leyenda = [
    for (final p in partes)
      '${p.nombre}  ${porciento(p.valor)}'
          '${conDatos ? ' (${p.escrito})' : ''}',
  ];
  final anchoLeyenda = leyenda.map((l) => m.medir(l)).fold(0.0, math.max);
  final altoCuerpo = math.max(radio * 2, partes.length * fila);
  final xLeyenda = margen + radio * 2 + 28;
  final ancho = math.max(
    xLeyenda + 22 + anchoLeyenda + margen,
    (cabeza?.ancho ?? 0) + margen * 2,
  );
  final alto = altoCabeza + altoCuerpo + margen * 2;
  final cy = margen + altoCabeza + altoCuerpo / 2;
  const cx = margen + radio;

  final elementos = <ElementoDibujo>[
    ...?cabeza?.centrado(ancho / 2, margen + cabeza.alto / 2),
  ];
  var angulo = 0.0;
  for (final (i, p) in partes.indexed) {
    final hasta = angulo + p.valor / total * 2 * math.pi;
    if (p.valor > 0) {
      elementos.add(
        FiguraDibujo(
          p.valor == total
              ? Trazo.elipse(cx, cy, radio, radio)
              : Trazo.sector(cx, cy, radio, angulo, hasta),
          sector: i,
          trazo: TonoDibujo.fondo,
          grosor: 2,
        ),
      );
    }
    angulo = hasta;
    final y = cy - partes.length * fila / 2 + fila * (i + .5);
    elementos
      ..add(
        FiguraDibujo(Trazo.rectangulo(xLeyenda, y - 7, 14, 14, 3), sector: i),
      )
      ..add(TextoDibujo(leyenda[i], xLeyenda + 22, y, alInicio: true));
  }
  return DibujoDiagrama(
    ancho: ancho,
    alto: alto,
    elementos: elementos,
    descripcion: [if (titulo.isNotEmpty) titulo, ...leyenda].join('. '),
  );
}
