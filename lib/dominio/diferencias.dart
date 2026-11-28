import 'dart:typed_data';

enum TipoLinea { igual, anadida, eliminada }

class LineaDiferencia {
  const LineaDiferencia(this.tipo, this.texto);
  final TipoLinea tipo;
  final String texto;
}

/// Compara por líneas, como `git diff`: qué se ha quitado de [antes] y qué se
/// ha añadido para llegar a [despues].
List<LineaDiferencia> compararLineas(String antes, String despues) {
  final a = antes.isEmpty ? <String>[] : antes.split('\n');
  final b = despues.isEmpty ? <String>[] : despues.split('\n');
  var inicio = 0;
  while (inicio < a.length && inicio < b.length && a[inicio] == b[inicio]) {
    inicio++;
  }
  var finA = a.length;
  var finB = b.length;
  while (finA > inicio && finB > inicio && a[finA - 1] == b[finB - 1]) {
    finA--;
    finB--;
  }
  final filas = finA - inicio;
  final columnas = finB - inicio;
  final resultado = [
    for (final linea in a.take(inicio)) LineaDiferencia(TipoLinea.igual, linea),
  ];
  var i = 0;
  var j = 0;
  // La tabla crece con el producto: una reescritura enorme se muestra entera
  // como eliminada y añadida en vez de bloquear la interfaz.
  if (filas * columnas <= 4000000) {
    final ancho = columnas + 1;
    final comunes = Int32List((filas + 1) * ancho);
    for (var f = filas - 1; f >= 0; f--) {
      for (var c = columnas - 1; c >= 0; c--) {
        final abajo = comunes[(f + 1) * ancho + c];
        final derecha = comunes[f * ancho + c + 1];
        comunes[f * ancho + c] = a[inicio + f] == b[inicio + c]
            ? comunes[(f + 1) * ancho + c + 1] + 1
            : (abajo > derecha ? abajo : derecha);
      }
    }
    while (i < filas && j < columnas) {
      if (a[inicio + i] == b[inicio + j]) {
        resultado.add(LineaDiferencia(TipoLinea.igual, a[inicio + i]));
        i++;
        j++;
      } else if (comunes[(i + 1) * ancho + j] >= comunes[i * ancho + j + 1]) {
        resultado.add(LineaDiferencia(TipoLinea.eliminada, a[inicio + i++]));
      } else {
        resultado.add(LineaDiferencia(TipoLinea.anadida, b[inicio + j++]));
      }
    }
  }
  while (i < filas) {
    resultado.add(LineaDiferencia(TipoLinea.eliminada, a[inicio + i++]));
  }
  while (j < columnas) {
    resultado.add(LineaDiferencia(TipoLinea.anadida, b[inicio + j++]));
  }
  return resultado..addAll([
    for (final linea in a.skip(finA)) LineaDiferencia(TipoLinea.igual, linea),
  ]);
}
