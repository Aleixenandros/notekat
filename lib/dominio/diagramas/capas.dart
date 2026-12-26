import 'dart:math' as math;

/// Dónde quedan las piezas y por dónde pasan las líneas, de arriba abajo.
class Colocacion {
  const Colocacion(
    this.ancho,
    this.alto,
    this.centros,
    this.bandas,
    this.rutas,
  );
  final double ancho;
  final double alto;
  final List<({double x, double y})> centros;

  /// Dónde empieza y acaba la fila de cada pieza. Dentro de ella las líneas
  /// van rectas: al lado puede haber una pieza más alta.
  final List<({double arriba, double abajo})> bandas;

  /// Una por línea, en su orden.
  final List<RutaLinea> rutas;
}

/// Las filas que una línea cruza entre sus extremos, del origen al destino, y
/// el centro de su texto. En cada fila baja recta para no pisar a nadie.
class RutaLinea {
  const RutaLinea(this.paradas, this.etiqueta);
  final List<({double x, double arriba, double abajo})> paradas;
  final ({double x, double y})? etiqueta;
}

typedef PiezaCapa = ({double ancho, double alto});

/// Una línea entre dos piezas; [ancho] y [alto] son los de su texto.
typedef LineaCapa = ({int de, int a, int largo, double ancho, double alto});

class _Nudo {
  _Nudo(this.fila, this.ancho, this.alto, {this.paso = false});
  final int fila;
  final double ancho;
  final double alto;

  /// Un sitio de paso de una línea, no una pieza.
  final bool paso;
  final arriba = <_Nudo>[];
  final abajo = <_Nudo>[];
  double x = 0;
  int orden = 0;
}

const _separacion = 28.0;
const _separacionPasos = 14.0;
const _entreFilas = 23.0;

/// Reparte las piezas en filas, a la manera de Sugiyama: ninguna línea va
/// hacia arriba salvo las que cierran un ciclo, las filas se ordenan para
/// que haya pocos cruces y cada pieza se acerca a sus vecinas.
///
/// Entre dos filas de piezas siempre hay una de paso, donde van los textos
/// de las líneas: así tampoco ellos se pisan.
Colocacion colocarEnCapas(List<PiezaCapa> piezas, List<LineaCapa> lineas) {
  final n = piezas.length;
  final giradas = _ciclos(n, lineas);
  final salidas = List.generate(n, (_) => <(int, int)>[]);
  final entradas = List.generate(n, (_) => <(int, int)>[]);
  for (final (i, linea) in lineas.indexed) {
    if (linea.de == linea.a) continue;
    final (de, a) = giradas.contains(i)
        ? (linea.a, linea.de)
        : (linea.de, linea.a);
    salidas[de].add((a, linea.largo * 2));
    entradas[a].add((de, linea.largo * 2));
  }
  final filas = _repartir(n, salidas, entradas);

  final nudos = [
    for (var i = 0; i < n; i++)
      _Nudo(filas[i], piezas[i].ancho, piezas[i].alto),
  ];
  final capas = List.generate(filas.fold(0, math.max) + 1, (_) => <_Nudo>[]);
  final cadenas = <int, List<_Nudo>>{};
  for (final (i, linea) in lineas.indexed) {
    if (linea.de == linea.a) continue;
    final (de, a) = giradas.contains(i)
        ? (linea.a, linea.de)
        : (linea.de, linea.a);
    final media = (filas[de] + filas[a]) ~/ 2;
    // El texto, en una fila de paso: las de las piezas son las pares.
    final conTexto = media.isOdd ? media : media - 1;
    final cadena = <_Nudo>[];
    var anterior = nudos[de];
    for (var fila = filas[de] + 1; fila < filas[a]; fila++) {
      final texto = fila == conTexto && linea.ancho > 0;
      final paso = _Nudo(
        fila,
        texto ? linea.ancho : 0,
        texto ? linea.alto : 0,
        paso: true,
      );
      anterior.abajo.add(paso);
      paso.arriba.add(anterior);
      cadena.add(paso);
      anterior = paso;
    }
    anterior.abajo.add(nudos[a]);
    nudos[a].arriba.add(anterior);
    cadenas[i] = cadena;
  }
  _ordenar(nudos, capas);
  _alinear(capas);

  final izquierda = [
    for (final capa in capas)
      for (final nudo in capa) nudo.x - nudo.ancho / 2,
  ].reduce(math.min);
  final derecha = [
    for (final capa in capas)
      for (final nudo in capa) nudo.x + nudo.ancho / 2,
  ].reduce(math.max);
  final arriba = <double>[];
  final altos = <double>[];
  var y = 0.0;
  for (final capa in capas) {
    final alto = capa.map((nudo) => nudo.alto).fold(0.0, math.max);
    arriba.add(y);
    altos.add(alto);
    y += alto + _entreFilas;
  }
  double centroFila(int fila) => arriba[fila] + altos[fila] / 2;
  return Colocacion(
    derecha - izquierda,
    y - _entreFilas,
    [
      for (final nudo in nudos)
        (x: nudo.x - izquierda, y: centroFila(nudo.fila)),
    ],
    [
      for (final nudo in nudos)
        (
          arriba: arriba[nudo.fila],
          abajo: arriba[nudo.fila] + altos[nudo.fila],
        ),
    ],
    [
      for (final (i, _) in lineas.indexed)
        () {
          var cadena = cadenas[i] ?? const <_Nudo>[];
          final conTexto = cadena.where((p) => p.ancho > 0).firstOrNull;
          if (giradas.contains(i)) cadena = cadena.reversed.toList();
          return RutaLinea(
            [
              for (final paso in cadena)
                (
                  x: paso.x - izquierda,
                  arriba: arriba[paso.fila],
                  abajo: arriba[paso.fila] + altos[paso.fila],
                ),
            ],
            conTexto == null
                ? null
                : (x: conTexto.x - izquierda, y: centroFila(conTexto.fila)),
          );
        }(),
    ],
  );
}

/// Las líneas que hay que leer al revés para que no quede ningún ciclo.
Set<int> _ciclos(int n, List<LineaCapa> lineas) {
  final salen = List.generate(n, (_) => <int>[]);
  for (final (i, linea) in lineas.indexed) {
    if (linea.de != linea.a) salen[linea.de].add(i);
  }
  final estado = List.filled(n, 0);
  final giradas = <int>{};
  void visitar(int nodo) {
    estado[nodo] = 1;
    for (final i in salen[nodo]) {
      final siguiente = lineas[i].a;
      if (estado[siguiente] == 1) {
        giradas.add(i);
      } else if (estado[siguiente] == 0) {
        visitar(siguiente);
      }
    }
    estado[nodo] = 2;
  }

  for (var i = 0; i < n; i++) {
    if (estado[i] == 0) visitar(i);
  }
  return giradas;
}

/// La fila de cada pieza: la primera en la que caben todas las que la
/// preceden. Las que no tienen a nadie antes se acercan a la siguiente.
List<int> _repartir(
  int n,
  List<List<(int, int)>> salidas,
  List<List<(int, int)>> entradas,
) {
  final filas = List.filled(n, 0);
  final faltan = [for (final e in entradas) e.length];
  final lista = [
    for (var i = 0; i < n; i++)
      if (faltan[i] == 0) i,
  ];
  for (var i = 0; i < lista.length; i++) {
    for (final (a, largo) in salidas[lista[i]]) {
      filas[a] = math.max(filas[a], filas[lista[i]] + largo);
      if (--faltan[a] == 0) lista.add(a);
    }
  }
  for (final i in lista.reversed) {
    if (entradas[i].isEmpty && salidas[i].isNotEmpty) {
      filas[i] = salidas[i].map((s) => filas[s.$1] - s.$2).reduce(math.min);
    }
  }
  return filas;
}

void _ordenar(List<_Nudo> piezas, List<List<_Nudo>> capas) {
  // De partida, en el orden en que se llega a cada una desde arriba.
  final vistos = <_Nudo>{};
  void bajar(_Nudo nudo) {
    if (!vistos.add(nudo)) return;
    capas[nudo.fila].add(nudo);
    nudo.abajo.forEach(bajar);
  }

  final porFila = [...piezas.indexed]
    ..sort((a, b) {
      final fila = a.$2.fila.compareTo(b.$2.fila);
      return fila != 0 ? fila : a.$1.compareTo(b.$1);
    });
  for (final (_, pieza) in porFila) {
    bajar(pieza);
  }
  void numerar(List<_Nudo> capa) {
    for (final (i, nudo) in capa.indexed) {
      nudo.orden = i;
    }
  }

  capas.forEach(numerar);
  int cruces() {
    var total = 0;
    for (final capa in capas) {
      final tramos = [
        for (final nudo in capa)
          for (final otro in nudo.abajo) (nudo.orden, otro.orden),
      ];
      for (var i = 0; i < tramos.length; i++) {
        for (var j = i + 1; j < tramos.length; j++) {
          final (a, b) = (tramos[i], tramos[j]);
          if ((a.$1 - b.$1) * (a.$2 - b.$2) < 0) total++;
        }
      }
    }
    return total;
  }

  var mejor = [
    for (final capa in capas) [...capa],
  ];
  var menos = cruces();
  for (var vuelta = 0; vuelta < 12 && menos > 0; vuelta++) {
    final baja = vuelta.isEven;
    for (final capa in baja ? capas : capas.reversed) {
      final media = <_Nudo, double>{
        for (final nudo in capa)
          nudo: () {
            final vecinos = baja ? nudo.arriba : nudo.abajo;
            return vecinos.isEmpty
                ? nudo.orden.toDouble()
                : vecinos.fold(0, (s, v) => s + v.orden) / vecinos.length;
          }(),
      };
      capa.sort((a, b) {
        final orden = media[a]!.compareTo(media[b]!);
        return orden != 0 ? orden : a.orden.compareTo(b.orden);
      });
      numerar(capa);
    }
    final ahora = cruces();
    if (ahora < menos) {
      menos = ahora;
      mejor = [
        for (final capa in capas) [...capa],
      ];
    }
  }
  for (final (i, capa) in mejor.indexed) {
    capas[i] = capa;
    numerar(capa);
  }
}

/// Acerca cada nudo a la media de sus vecinos sin cambiar el orden de su
/// fila ni juntarlos más de la cuenta.
void _alinear(List<List<_Nudo>> capas) {
  double hueco(_Nudo a, _Nudo b) =>
      (a.ancho + b.ancho) / 2 +
      (a.paso && b.paso
          ? _separacionPasos
          : a.paso || b.paso
          ? (_separacion + _separacionPasos) / 2
          : _separacion);

  for (final capa in capas) {
    var x = 0.0;
    for (final (i, nudo) in capa.indexed) {
      if (i > 0) x += hueco(capa[i - 1], nudo);
      nudo.x = x;
    }
    final centro = x / 2;
    for (final nudo in capa) {
      nudo.x -= centro;
    }
  }

  void acercar(List<_Nudo> capa, List<_Nudo> Function(_Nudo) vecinos) {
    // Mínimos cuadrados con separación mínima: restado el hueco acumulado,
    // es una regresión creciente, y se resuelve juntando bloques.
    final bloques = <({double suma, double peso, int cuantos})>[];
    final acumulado = <double>[];
    var total = 0.0;
    for (final (i, nudo) in capa.indexed) {
      if (i > 0) total += hueco(capa[i - 1], nudo);
      acumulado.add(total);
      final cerca = vecinos(nudo);
      // Una línea larga se quiere recta: sus pasos tiran más.
      double peso(_Nudo otro) => nudo.paso && otro.paso ? 8 : 1;
      final pesos = cerca.fold(0.0, (s, v) => s + peso(v));
      final (deseo, fuerza) = cerca.isEmpty
          ? (nudo.x, .1)
          : (cerca.fold(0.0, (s, v) => s + v.x * peso(v)) / pesos, pesos);
      var bloque = (suma: (deseo - total) * fuerza, peso: fuerza, cuantos: 1);
      while (bloques.isNotEmpty &&
          bloques.last.suma / bloques.last.peso > bloque.suma / bloque.peso) {
        final previo = bloques.removeLast();
        bloque = (
          suma: previo.suma + bloque.suma,
          peso: previo.peso + bloque.peso,
          cuantos: previo.cuantos + bloque.cuantos,
        );
      }
      bloques.add(bloque);
    }
    var i = 0;
    for (final bloque in bloques) {
      for (var j = 0; j < bloque.cuantos; j++, i++) {
        capa[i].x = bloque.suma / bloque.peso + acumulado[i];
      }
    }
  }

  for (var vuelta = 0; vuelta < 16; vuelta++) {
    for (final capa in capas.skip(1)) {
      acercar(capa, (nudo) => nudo.arriba);
    }
    for (final capa in capas.reversed.skip(1)) {
      acercar(capa, (nudo) => nudo.abajo);
    }
  }
  for (final capa in capas) {
    acercar(capa, (nudo) => [...nudo.arriba, ...nudo.abajo]);
  }
}
