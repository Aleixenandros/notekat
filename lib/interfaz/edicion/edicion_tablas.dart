import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../dominio/clave_busqueda.dart';
import 'operaciones_markdown.dart';

enum AlineacionColumna { ninguna, izquierda, centro, derecha }

enum AccionTabla {
  filaEncima,
  filaDebajo,
  duplicarFila,
  subirFila,
  bajarFila,
  eliminarFila,
  columnaIzquierda,
  columnaDerecha,
  moverIzquierda,
  moverDerecha,
  eliminarColumna,
  alinearIzquierda,
  alinearCentro,
  alinearDerecha,
  ordenarAscendente,
  ordenarDescendente,
  eliminarTabla,
}

/// Una fila leída del texto. De cada celda se guarda dónde está lo escrito y
/// dónde la barra que la cierra; lo escrito va tal cual, con sus `\|`.
class _Fila {
  _Fila(String linea, int base, int desde) {
    var i = desde;
    void blancos() {
      while (i < linea.length && (linea[i] == ' ' || linea[i] == '\t')) {
        i++;
      }
    }

    blancos();
    if (i < linea.length && linea[i] == '|') i++;
    while (true) {
      final principio = i;
      while (i < linea.length && linea[i] != '|') {
        i += linea[i] == r'\' && i + 1 < linea.length ? 2 : 1;
      }
      final trozo = linea.substring(principio, i);
      final texto = trozo.trim();
      // En una celda vacía se escribe dejando un espacio con la barra.
      final hueco = trozo.isEmpty ? 0 : 1;
      final inicio = principio + (texto.isEmpty ? hueco : trozo.indexOf(texto));
      celdas.add(texto);
      tramos.add(
        TextRange(start: base + inicio, end: base + inicio + texto.length),
      );
      cierres.add(base + i);
      if (i >= linea.length) break;
      i++;
      // Tras la última barra no hay otra celda.
      if (linea.substring(i).trim().isEmpty) break;
    }
  }

  final celdas = <String>[];
  final tramos = <TextRange>[];
  final cierres = <int>[];

  /// La celda en la que cae [posicion].
  int columna(int posicion) {
    final hallada = cierres.indexWhere((cierre) => posicion <= cierre);
    return hallada < 0 ? cierres.length - 1 : hallada;
  }
}

/// La tabla en la que está el cursor, leída del Markdown con las reglas de la
/// lectura: una cabecera, la fila de guiones y filas hasta una línea en
/// blanco o el principio de otro bloque.
class TablaEnTexto {
  TablaEnTexto._(
    this.inicio,
    this.fin,
    this._prefijo,
    this.alineaciones,
    this._filas,
    this.fila,
    this.columna, {
    required this.enGuiones,
    required this.variasFilas,
  });

  /// Lo que ocupa en el texto, sin el salto de línea final.
  final int inicio;
  final int fin;

  /// La sangría o las marcas de cita que llevan sus líneas.
  final String _prefijo;
  final List<AlineacionColumna> alineaciones;

  /// La primera es la cabecera; la de guiones no cuenta.
  final List<_Fila> _filas;

  /// Dónde está el cursor.
  final int fila;
  final int columna;

  /// El cursor está en la fila de guiones, bajo la cabecera.
  final bool enGuiones;

  /// La selección abarca más de una línea.
  final bool variasFilas;

  int get columnas => alineaciones.length;
  int get filas => _filas.length;

  static final _guiones = RegExp(
    r'^[ \t]*\|?[ \t]*(?::?-+:?[ \t]*\|[ \t]*)+(?::?-+:?[ \t]*)?$',
  );
  static final _cita = RegExp(r'^(?:[ \t]*>[ \t]?)*');

  /// Lo que acaba una tabla sin una línea en blanco de por medio.
  static final _otroBloque = RegExp(
    r'^[ \t]*(?:#{1,6}(?:[ \t]|$)|>|[-+*][ \t]|\d{1,9}[.)][ \t]|`{3}|~{3}|(?:-[ \t]*){3,}$|(?:\*[ \t]*){3,}$|(?:_[ \t]*){3,}$)',
  );

  static TablaEnTexto? en(TextEditingValue valor) {
    final seleccion = valor.selection;
    if (!seleccion.isValid) return null;
    final texto = valor.text;
    final posicion = seleccion.extentOffset;
    int principio(int offset) =>
        offset == 0 ? 0 : texto.lastIndexOf('\n', offset - 1) + 1;
    int final_(int offset) {
      final salto = texto.indexOf('\n', offset);
      return salto < 0 ? texto.length : salto;
    }

    final desde = principio(posicion);
    final actual = texto.substring(desde, final_(posicion));
    // Casi siempre basta con esto: se pregunta en cada pulsación.
    if (!actual.contains('|')) return null;
    final cita = _cita.stringMatch(actual)!;
    final nivel = '>'.allMatches(cita).length;

    /// La línea sin las marcas de cita; nula si la tabla no puede seguir.
    String? limpia(String linea) {
      final marcas = _cita.stringMatch(linea)!;
      if ('>'.allMatches(marcas).length != nivel) return null;
      final resto = linea.substring(nivel == 0 ? 0 : marcas.length);
      return resto.trim().isEmpty || _otroBloque.hasMatch(resto) ? null : resto;
    }

    if (limpia(actual) == null) return null;
    var arriba = desde;
    while (arriba > 0) {
      final anterior = principio(arriba - 1);
      if (limpia(texto.substring(anterior, arriba - 1)) == null) break;
      arriba = anterior;
    }
    final lineas = <({int base, String texto})>[];
    for (var base = arriba; base <= texto.length;) {
      final hasta = final_(base);
      final linea = texto.substring(base, hasta);
      if (limpia(linea) == null) break;
      lineas.add((base: base, texto: linea));
      base = hasta + 1;
    }
    _Fila leer(({int base, String texto}) linea) => _Fila(
      linea.texto,
      linea.base,
      nivel == 0 ? 0 : _cita.stringMatch(linea.texto)!.length,
    );
    for (var i = 0; i + 1 < lineas.length; i++) {
      if (lineas[i].base > desde) return null;
      if (!_guiones.hasMatch(limpia(lineas[i + 1].texto)!)) continue;
      final cabecera = leer(lineas[i]);
      final guiones = leer(lineas[i + 1]).celdas;
      if (cabecera.celdas.length != guiones.length) continue;
      final elegidas = [
        cabecera,
        for (final linea in lineas.skip(i + 2)) leer(linea),
      ];
      final inicio = lineas[i].base;
      final fin = lineas.last.base + lineas.last.texto.length;
      final linea = lineas.indexWhere((l) => l.base == desde) - i;
      if (seleccion.start < inicio ||
          seleccion.end > fin ||
          OperacionesMarkdown.dentroDeCodigo(texto.substring(0, inicio))) {
        return null;
      }
      final fila = math.max(0, linea - 1);
      return TablaEnTexto._(
        inicio,
        fin,
        RegExp(r'^(?:[ \t]*>[ \t]?)*[ \t]*').stringMatch(lineas[i].texto)!,
        [
          for (final guion in guiones)
            switch ((guion.startsWith(':'), guion.endsWith(':'))) {
              (true, true) => AlineacionColumna.centro,
              (true, false) => AlineacionColumna.izquierda,
              (false, true) => AlineacionColumna.derecha,
              _ => AlineacionColumna.ninguna,
            },
        ],
        elegidas,
        fila,
        math.min(
          (linea == 1 ? leer(lineas[i + 1]) : elegidas[fila]).columna(posicion),
          guiones.length - 1,
        ),
        enGuiones: linea == 1,
        variasFilas: texto
            .substring(seleccion.start, seleccion.end)
            .contains('\n'),
      );
    }
    return null;
  }

  bool puede(AccionTabla accion) => switch (accion) {
    AccionTabla.subirFila => fila >= 2,
    AccionTabla.bajarFila => fila >= 1 && fila < filas - 1,
    AccionTabla.eliminarFila => fila >= 1,
    AccionTabla.moverIzquierda => columna > 0,
    AccionTabla.moverDerecha => columna < columnas - 1,
    AccionTabla.eliminarColumna => columnas > 1,
    AccionTabla.ordenarAscendente ||
    AccionTabla.ordenarDescendente => filas > 2,
    _ => true,
  };

  AlineacionColumna get alineacion => alineaciones[columna];
}

/// Cambios en las tablas de Markdown y el paso de una celda a otra.
abstract final class EdicionTablas {
  /// Hasta esta anchura las columnas se cuadran con espacios. Más anchas, las
  /// líneas se parten y los espacios solo estorban.
  static const _anchoCuadrado = 80;

  /// Aplica [accion] a la celda del cursor. Nulo si no está en una tabla o
  /// ahí no se puede. Con [comaDecimal], «1.500» se ordena como mil
  /// quinientos.
  static TextEditingValue? aplicar(
    TextEditingValue valor,
    AccionTabla accion, {
    bool comaDecimal = true,
  }) {
    final tabla = TablaEnTexto.en(valor);
    if (tabla == null || !tabla.puede(accion)) return null;
    if (accion == AccionTabla.eliminarTabla) return _eliminar(valor, tabla);
    final filas = _celdas(tabla);
    final alineaciones = [...tabla.alineaciones];
    var fila = tabla.fila;
    var columna = tabla.columna;
    var misma = true;

    void insertarColumna(int lugar) {
      for (final celdas in filas) {
        celdas.insert(lugar, '');
      }
      alineaciones.insert(lugar, AlineacionColumna.ninguna);
      columna = lugar;
      misma = false;
    }

    void insertarFila(int lugar, List<String> celdas) {
      filas.insert(lugar, celdas);
      fila = lugar;
      misma = false;
    }

    void moverColumna(int destino) {
      for (final celdas in filas) {
        celdas.insert(destino, celdas.removeAt(columna));
      }
      alineaciones.insert(destino, alineaciones.removeAt(columna));
      columna = destino;
    }

    void alinear(AlineacionColumna alineacion) => alineaciones[columna] =
        // Volver a elegir la misma la quita.
        alineaciones[columna] == alineacion
        ? AlineacionColumna.ninguna
        : alineacion;

    List<String> vacia() => List.filled(tabla.columnas, '', growable: true);
    switch (accion) {
      case AccionTabla.filaEncima:
        // Encima de la cabecera no puede ir nada: queda la primera.
        insertarFila(math.max(1, fila), vacia());
      case AccionTabla.filaDebajo:
        insertarFila(fila + 1, vacia());
      case AccionTabla.duplicarFila:
        insertarFila(fila + 1, [...filas[fila]]);
      case AccionTabla.subirFila:
        filas.insert(fila - 1, filas.removeAt(fila));
        fila--;
      case AccionTabla.bajarFila:
        filas.insert(fila + 1, filas.removeAt(fila));
        fila++;
      case AccionTabla.eliminarFila:
        filas.removeAt(fila);
        fila = math.min(fila, filas.length - 1);
        misma = false;
      case AccionTabla.columnaIzquierda:
        insertarColumna(columna);
      case AccionTabla.columnaDerecha:
        insertarColumna(columna + 1);
      case AccionTabla.moverIzquierda:
        moverColumna(columna - 1);
      case AccionTabla.moverDerecha:
        moverColumna(columna + 1);
      case AccionTabla.eliminarColumna:
        for (final celdas in filas) {
          celdas.removeAt(columna);
        }
        alineaciones.removeAt(columna);
        columna = math.min(columna, alineaciones.length - 1);
        misma = false;
      case AccionTabla.alinearIzquierda:
        alinear(AlineacionColumna.izquierda);
      case AccionTabla.alinearCentro:
        alinear(AlineacionColumna.centro);
      case AccionTabla.alinearDerecha:
        alinear(AlineacionColumna.derecha);
      case AccionTabla.ordenarAscendente || AccionTabla.ordenarDescendente:
        final elegida = filas[fila];
        final cuerpo = _ordenar(
          filas.sublist(1),
          columna,
          descendente: accion == AccionTabla.ordenarDescendente,
          comaDecimal: comaDecimal,
        );
        filas.replaceRange(1, filas.length, cuerpo);
        // El cursor sigue en su fila, esté donde esté ahora.
        fila = filas.indexWhere((celdas) => identical(celdas, elegida));
      case AccionTabla.eliminarTabla:
        return null;
    }
    return _escribir(
      valor,
      tabla,
      filas,
      alineaciones,
      fila,
      columna,
      dentro: misma && !tabla.enGuiones ? _dentro(valor, tabla) : null,
    );
  }

  /// La celda siguiente, o la anterior, con su contenido seleccionado. Tras
  /// la última añade una fila. Nulo si el cursor no está en una tabla o hay
  /// varias filas seleccionadas.
  static TextEditingValue? pasarCelda(
    TextEditingValue valor, {
    bool atras = false,
  }) {
    final tabla = TablaEnTexto.en(valor);
    if (tabla == null || tabla.variasFilas) return null;
    var (fila, columna) = (tabla.fila, tabla.columna);
    if (tabla.enGuiones) {
      (fila, columna) = atras ? (0, tabla.columnas - 1) : (1, 0);
    } else if (atras) {
      if (columna > 0) {
        columna--;
      } else if (fila > 0) {
        (fila, columna) = (fila - 1, tabla.columnas - 1);
      }
    } else if (columna < tabla.columnas - 1) {
      columna++;
    } else {
      (fila, columna) = (fila + 1, 0);
    }
    return _irA(valor, tabla, fila, columna, seleccionar: true);
  }

  /// Intro dentro de una celda baja a la de debajo y, en la última fila,
  /// añade otra; si esa fila está vacía, la quita y sale de la tabla. Al
  /// final de la línea es un salto de siempre, para quien escribe la tabla a
  /// mano. Nulo si basta con el salto. [posicion] es la del salto.
  static TextEditingValue? intro(String texto, int posicion) {
    final valor = TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: posicion),
    );
    final tabla = TablaEnTexto.en(valor);
    if (tabla == null || tabla.enGuiones) return null;
    final salto = texto.indexOf('\n', posicion);
    final detras = texto.substring(posicion, salto < 0 ? texto.length : salto);
    final desde = posicion == 0 ? 0 : texto.lastIndexOf('\n', posicion - 1) + 1;
    if (detras.trim().isEmpty ||
        !texto.substring(desde, posicion).contains('|')) {
      return null;
    }
    final ultima = tabla.fila == tabla.filas - 1;
    if (ultima &&
        tabla.fila > 0 &&
        tabla._filas.last.celdas.every((celda) => celda.isEmpty)) {
      final antes = '${texto.substring(0, desde - 1)}\n\n';
      return TextEditingValue(
        text: '$antes${texto.substring(tabla.fin)}',
        selection: TextSelection.collapsed(offset: antes.length),
      );
    }
    return _irA(valor, tabla, tabla.fila + 1, tabla.columna);
  }

  static TextEditingValue _irA(
    TextEditingValue valor,
    TablaEnTexto tabla,
    int fila,
    int columna, {
    bool seleccionar = false,
  }) {
    if (fila < tabla.filas && columna < tabla._filas[fila].tramos.length) {
      final tramo = tabla._filas[fila].tramos[columna];
      return valor.copyWith(
        selection: TextSelection(
          baseOffset: seleccionar ? tramo.start : tramo.end,
          extentOffset: tramo.end,
        ),
        composing: TextRange.empty,
      );
    }
    // Falta la fila, o la celda en una fila corta: se escribe.
    return _escribir(
      valor,
      tabla,
      [
        ..._celdas(tabla),
        if (fila == tabla.filas) List.filled(tabla.columnas, ''),
      ],
      tabla.alineaciones,
      fila,
      columna,
    );
  }

  /// Lo escrito en cada celda. Las filas cortas se completan; lo que sobra en
  /// las largas no se ve al leer, pero no se pierde.
  static List<List<String>> _celdas(TablaEnTexto tabla) => [
    for (final fila in tabla._filas)
      [
        ...fila.celdas,
        for (var i = fila.celdas.length; i < tabla.columnas; i++) '',
      ],
  ];

  /// Lo que se ha avanzado dentro de la celda, para seguir en el mismo sitio.
  static int _dentro(TextEditingValue valor, TablaEnTexto tabla) {
    final tramos = tabla._filas[tabla.fila].tramos;
    return tabla.columna < tramos.length
        ? math.max(
            0,
            valor.selection.extentOffset - tramos[tabla.columna].start,
          )
        : 0;
  }

  /// Escribe la tabla entera y deja el cursor en la celda indicada: a
  /// [dentro] letras de su principio o, si es nulo, con lo que tiene
  /// seleccionado.
  static TextEditingValue _escribir(
    TextEditingValue valor,
    TablaEnTexto tabla,
    List<List<String>> filas,
    List<AlineacionColumna> alineaciones,
    int fila,
    int columna, {
    int? dentro,
  }) {
    final columnas = alineaciones.length;
    final anchos = [
      for (var i = 0; i < columnas; i++)
        filas.fold(3, (ancho, f) => math.max(ancho, f[i].characters.length)),
    ];
    final cuadrar =
        anchos.fold(1, (total, ancho) => total + ancho + 3) <= _anchoCuadrado;
    final salida = StringBuffer();
    var inicio = 0;
    void escribirFila(List<String> celdas, {bool elegida = false}) {
      salida.write('${tabla._prefijo}|');
      for (final (i, celda) in celdas.indexed) {
        final hueco = cuadrar && i < columnas
            ? anchos[i] - celda.characters.length
            : 0;
        final antes = switch (i < columnas ? alineaciones[i] : null) {
          AlineacionColumna.derecha => hueco,
          AlineacionColumna.centro => hueco ~/ 2,
          _ => 0,
        };
        // Una celda vacía se escribe desde su principio.
        salida.write(' ${celda.isEmpty ? '' : ' ' * antes}');
        if (elegida && i == columna) inicio = tabla.inicio + salida.length;
        salida.write(
          '$celda${' ' * (celda.isEmpty ? hueco : hueco - antes)} |',
        );
      }
    }

    for (final (i, celdas) in filas.indexed) {
      if (i > 0) salida.write('\n');
      escribirFila(celdas, elegida: i == fila);
      if (i > 0) continue;
      salida.write('\n${tabla._prefijo}|');
      for (final (c, alineacion) in alineaciones.indexed) {
        final largo = cuadrar ? anchos[c] : 3;
        salida.write(switch (alineacion) {
          AlineacionColumna.ninguna => ' ${'-' * largo} |',
          AlineacionColumna.izquierda => ' :${'-' * (largo - 1)} |',
          AlineacionColumna.centro => ' :${'-' * (largo - 2)}: |',
          AlineacionColumna.derecha => ' ${'-' * (largo - 1)}: |',
        });
      }
    }
    final largo = filas[fila][columna].length;
    return TextEditingValue(
      text: valor.text.replaceRange(tabla.inicio, tabla.fin, salida.toString()),
      selection: dentro == null
          ? TextSelection(baseOffset: inicio, extentOffset: inicio + largo)
          : TextSelection.collapsed(offset: inicio + math.min(dentro, largo)),
    );
  }

  static TextEditingValue _eliminar(
    TextEditingValue valor,
    TablaEnTexto tabla,
  ) {
    final antes = valor.text.substring(0, tabla.inicio);
    var despues = valor.text.substring(tabla.fin);
    // Las líneas en blanco que la separaban no se quedan dobladas.
    if (antes.isEmpty || antes.endsWith('\n\n')) {
      despues = despues.replaceFirst(RegExp(r'^\n{1,2}'), '');
    }
    return TextEditingValue(
      text: '$antes$despues',
      selection: TextSelection.collapsed(offset: antes.length),
    );
  }

  /// Ordena por [columna] sin alterar el orden de las que empatan. Si todo lo
  /// escrito en ella son números, por su valor. Las vacías, siempre al final.
  static List<List<String>> _ordenar(
    List<List<String>> filas,
    int columna, {
    required bool descendente,
    required bool comaDecimal,
  }) {
    final textos = [
      for (final fila in filas)
        fila[columna].replaceAll(RegExp(r'[*_~=`\\]|</?u>'), '').trim(),
    ];
    final numeros = _numeros(textos, comaDecimal: comaDecimal);
    final claves = numeros == null
        ? [for (final texto in textos) claveBusqueda(texto)]
        : const <String>[];
    final orden = [for (var i = 0; i < filas.length; i++) i]
      ..sort((a, b) {
        if (textos[a].isEmpty || textos[b].isEmpty) {
          if (textos[a].isEmpty && textos[b].isEmpty) return a - b;
          return textos[a].isEmpty ? 1 : -1;
        }
        final comparado = numeros == null
            ? claves[a].compareTo(claves[b])
            : numeros[a]!.compareTo(numeros[b]!);
        if (comparado == 0) return a - b;
        return descendente ? -comparado : comparado;
      });
    return [for (final i in orden) filas[i]];
  }

  static final _numero = RegExp(
    r'^[-+−]?[ \u00A0]?[€$£¥]?[ \u00A0]?([-+−]?\d[\d., \u00A0\u202F]*)[ \u00A0\u202F]?[€$£¥%]?$',
  );

  /// El valor de cada texto, o nulo si alguno no es un número. Las cifras de
  /// la columna dicen cuál es el signo decimal; si no se sabe («1.500»),
  /// decide [comaDecimal].
  static List<double?>? _numeros(
    List<String> textos, {
    required bool comaDecimal,
  }) {
    final cifras = <String?>[];
    for (final texto in textos) {
      final hallado = _numero.firstMatch(texto);
      if (hallado == null && texto.isNotEmpty) return null;
      final negativo = texto.startsWith(RegExp('[-−]'));
      final cifra = hallado?[1]!
          .replaceAll(RegExp(r'[ \u00A0\u202F+−-]'), '')
          .replaceFirst(RegExp(r'[.,]$'), '');
      cifras.add(cifra == null ? null : '${negativo ? '-' : ''}$cifra');
    }
    if (cifras.every((cifra) => cifra == null)) return null;
    String? decimal;
    for (final cifra in cifras.nonNulls) {
      final (punto, coma) = (cifra.lastIndexOf('.'), cifra.lastIndexOf(','));
      if (punto >= 0 && coma >= 0) {
        decimal = punto > coma ? '.' : ',';
        break;
      }
      final signo = math.max(punto, coma);
      // Uno solo y sin tres cifras detrás no separa miles.
      if (signo >= 0 &&
          cifra.length - signo - 1 != 3 &&
          cifra.indexOf(cifra[signo]) == signo) {
        decimal ??= cifra[signo];
      }
    }
    decimal ??= comaDecimal ? ',' : '.';
    final miles = decimal == ',' ? '.' : ',';
    // Los miles van de tres en tres: «1.10.2» es una versión, no un número.
    final bien = RegExp(
      '^-?(?:\\d+|\\d{1,3}(?:\\$miles\\d{3})+)(?:\\$decimal\\d+)?\$',
    );
    if (!cifras.nonNulls.every(bien.hasMatch)) return null;
    return [
      for (final cifra in cifras)
        cifra == null
            ? null
            : double.parse(
                cifra.replaceAll(miles, '').replaceAll(decimal, '.'),
              ),
    ];
  }
}
