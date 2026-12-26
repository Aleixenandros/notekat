import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../../dominio/color_resaltado.dart';
import 'edicion_tablas.dart';

enum FormatoLinea { encabezado, lista, listaNumerada, tarea, cita }

/// Cambios de texto y selección compartidos por botones y atajos del editor.
abstract final class OperacionesMarkdown {
  static TextEditingValue rodear(
    TextEditingValue valor,
    String apertura,
    String cierre,
    String relleno,
  ) {
    final seleccion = valor.selection;
    final inicio = seleccion.isValid ? seleccion.start : valor.text.length;
    final fin = seleccion.isValid ? seleccion.end : inicio;
    final texto = valor.text;
    final elegido = texto.substring(inicio, fin);
    if (inicio >= apertura.length &&
        fin + cierre.length <= texto.length &&
        texto.substring(inicio - apertura.length, inicio) == apertura &&
        texto.substring(fin, fin + cierre.length) == cierre) {
      return TextEditingValue(
        text: texto.replaceRange(
          inicio - apertura.length,
          fin + cierre.length,
          elegido,
        ),
        selection: TextSelection(
          baseOffset: inicio - apertura.length,
          extentOffset: fin - apertura.length,
        ),
      );
    }
    if (elegido.length >= apertura.length + cierre.length &&
        elegido.startsWith(apertura) &&
        elegido.endsWith(cierre)) {
      final interior = elegido.substring(
        apertura.length,
        elegido.length - cierre.length,
      );
      return TextEditingValue(
        text: texto.replaceRange(inicio, fin, interior),
        selection: TextSelection(
          baseOffset: inicio,
          extentOffset: inicio + interior.length,
        ),
      );
    }
    final contenido = elegido.isEmpty ? relleno : elegido;
    return TextEditingValue(
      text: texto.replaceRange(inicio, fin, '$apertura$contenido$cierre'),
      selection: TextSelection(
        baseOffset: inicio + apertura.length,
        extentOffset: inicio + apertura.length + contenido.length,
      ),
    );
  }

  static final _yaResaltado = RegExp(
    r'(?<![\w=])==(?=[^\s=])(?:(?!==|\n).)+?(?<=\S)==(?![\w=])',
  );

  /// Resalta la selección en [color], o en el de siempre. Si ya está dentro
  /// de un resaltado, lo cambia de color; con el que tenía, o sin elegir
  /// ninguno, lo quita.
  static TextEditingValue resaltar(
    TextEditingValue valor,
    String relleno, {
    ColorResaltado? color,
  }) {
    // El amarillo es el de siempre y no necesita decirse.
    final signo = color == null || color == ColorResaltado.amarillo
        ? ''
        : color.signo;
    final seleccion = valor.selection;
    final previo = seleccion.isValid
        ? _yaResaltado
              .allMatches(valor.text)
              .where(
                (m) => m.start <= seleccion.start && m.end >= seleccion.end,
              )
              .firstOrNull
        : null;
    if (previo == null) return rodear(valor, '==$signo', '==', relleno);
    final anterior = ColorResaltado.en(previo[0]!, 2)?.signo ?? '';
    final texto = previo[0]!.substring(
      2 + anterior.length,
      previo[0]!.length - 2,
    );
    final anteriorEfectivo = anterior == ColorResaltado.amarillo.signo
        ? ''
        : anterior;
    final abre = color == null || signo == anteriorEfectivo ? '' : '==$signo';
    return TextEditingValue(
      text: valor.text.replaceRange(
        previo.start,
        previo.end,
        '$abre$texto${abre.isEmpty ? '' : '=='}',
      ),
      selection: TextSelection(
        baseOffset: previo.start + abre.length,
        extentOffset: previo.start + abre.length + texto.length,
      ),
    );
  }

  /// Un aviso destacado de la clase [tipo] con lo seleccionado, o con
  /// [relleno] elegido para escribir encima.
  static TextEditingValue aviso(
    TextEditingValue valor,
    String tipo,
    String relleno,
  ) {
    final elegido = valor.selection.isValid
        ? valor.selection.textInside(valor.text).trim()
        : '';
    final cabecera = '> [!$tipo]\n';
    final cuerpo = (elegido.isEmpty ? relleno : elegido)
        .split('\n')
        .map((linea) => linea.isEmpty ? '>' : '> $linea')
        .join('\n');
    return insertarBloque(
      valor,
      '$cabecera$cuerpo',
      elegir: elegido.isEmpty
          ? TextRange(
              start: cabecera.length + 2,
              end: cabecera.length + cuerpo.length,
            )
          : null,
    );
  }

  /// Principio y final de las líneas que toca la selección.
  static (int, int) _lineas(TextEditingValue valor) {
    final seleccion = valor.selection;
    final inicio = seleccion.isValid ? seleccion.start : valor.text.length;
    var fin = seleccion.isValid ? seleccion.end : inicio;
    if (fin > inicio && valor.text[fin - 1] == '\n') fin--;
    final desde = inicio == 0
        ? 0
        : valor.text.lastIndexOf('\n', inicio - 1) + 1;
    final salto = valor.text.indexOf('\n', fin);
    return (desde, salto < 0 ? valor.text.length : salto);
  }

  static final _marcaLinea = RegExp(
    r'^[ \t]*(?:>[ \t]?)*(?:#{1,6}[ \t]+|[-+*][ \t]+(?:\[[ xX]\][ \t]+)?|\d{1,9}[.)][ \t]+)?',
  );

  /// Nivel del encabezado en el que está el cursor; cero en el resto.
  static int nivelEncabezado(TextEditingValue valor) {
    if (!valor.selection.isValid) return 0;
    final (desde, hasta) = _lineas(valor);
    return RegExp(r'^ {0,3}(#{1,6})(?:[ \t]|$)')
            .firstMatch(valor.text.substring(desde, hasta))?[1]!
            .length ??
        0;
  }

  /// Retira encabezado, lista, tarea o cita de las líneas seleccionadas.
  static TextEditingValue textoNormal(TextEditingValue valor) =>
      _cambiarLineas(valor, (linea) => linea.replaceFirst(_marcaLinea, ''));

  /// Deja el texto seleccionado sin marcas; sin selección, su línea.
  static TextEditingValue quitarFormato(TextEditingValue valor) {
    final seleccion = valor.selection;
    String limpiar(String texto) {
      for (final patron in [
        RegExp(r'\*\*\*(?=\S)(.+?)(?<=\S)\*\*\*'),
        RegExp(r'\*\*(?=\S)(.+?)(?<=\S)\*\*'),
        RegExp(r'(?<!\w)__(?=\S)(.+?)(?<=\S)__(?!\w)'),
        RegExp(r'~~(?=\S)(.+?)(?<=\S)~~'),
        RegExp(
          '==(?:${ColorResaltado.values.map((c) => c.signo).join('|')})?'
          r'(?=\S)(.+?)(?<=\S)==',
        ),
        RegExp(r'<u>(.+?)</u>', caseSensitive: false),
        RegExp(r'(?<!\*)\*(?=[^\s*])([^*]+?)(?<=\S)\*(?!\*)'),
        RegExp(r'(?<![\w_])_(?=[^\s_])([^_]+?)(?<=\S)_(?![\w_])'),
        RegExp(r'`([^`\n]+)`'),
      ]) {
        texto = texto.replaceAllMapped(patron, (m) => m[1]!);
      }
      return texto;
    }

    final desdeInicio =
        !seleccion.isValid ||
        seleccion.isCollapsed ||
        seleccion.start == 0 ||
        valor.text[seleccion.start - 1] == '\n';
    if (desdeInicio) {
      return _cambiarLineas(
        valor,
        (linea) => limpiar(linea.replaceFirst(_marcaLinea, '')),
      );
    }
    // Las marcas suelen quedar justo fuera de lo seleccionado.
    var (inicio, fin) = (seleccion.start, seleccion.end);
    for (var crecio = true; crecio;) {
      crecio = false;
      for (final (abre, cierra) in [
        for (final color in ColorResaltado.values) ('==${color.signo}', '=='),
        ('**', '**'),
        ('__', '__'),
        ('~~', '~~'),
        ('==', '=='),
        ('<u>', '</u>'),
        ('*', '*'),
        ('_', '_'),
        ('`', '`'),
      ]) {
        if (inicio >= abre.length &&
            valor.text.startsWith(abre, inicio - abre.length) &&
            valor.text.startsWith(cierra, fin)) {
          inicio -= abre.length;
          fin += cierra.length;
          crecio = true;
          break;
        }
      }
    }
    final lineas = valor.text.substring(inicio, fin).split('\n');
    final nuevo = [
      limpiar(lineas.first),
      for (final linea in lineas.skip(1))
        limpiar(linea.replaceFirst(_marcaLinea, '')),
    ].join('\n');
    return TextEditingValue(
      text: valor.text.replaceRange(inicio, fin, nuevo),
      selection: TextSelection(
        baseOffset: inicio,
        extentOffset: inicio + nuevo.length,
      ),
    );
  }

  static TextEditingValue _cambiarLineas(
    TextEditingValue valor,
    String Function(String linea) cambiar,
  ) {
    final (desde, hasta) = _lineas(valor);
    final lineas = valor.text.substring(desde, hasta).split('\n');
    final nuevas = lineas.map(cambiar).toList();
    final resultado = nuevas.join('\n');
    final seleccion = valor.selection;
    final TextSelection nueva;
    if (!seleccion.isValid || seleccion.isCollapsed) {
      // El cursor acompaña al texto que tenía a su derecha.
      final derecha = hasta - (seleccion.isValid ? seleccion.start : hasta);
      nueva = TextSelection.collapsed(
        offset: desde + math.max(0, resultado.length - derecha),
      );
    } else {
      nueva = TextSelection(
        baseOffset: desde,
        extentOffset: desde + resultado.length,
      );
    }
    return TextEditingValue(
      text: valor.text.replaceRange(desde, hasta, resultado),
      selection: nueva,
    );
  }

  static final _elemento = RegExp(
    r'^([ \t]*)((?:>[ \t]?)*)(?:([-+*])|(\d{1,9})([.)]))([ \t]+)(\[[ xX]\][ \t]+)?',
  );

  /// Lo que hay que sangrar un elemento para que quede dentro del anterior.
  static int _ancho(String linea) {
    final m = _elemento.firstMatch(linea);
    if (m == null) return 2;
    return m[4] == null ? 2 : m[4]!.length + 2;
  }

  static TextEditingValue sangrar(TextEditingValue valor) => _cambiarLineas(
    valor,
    (linea) => linea.trim().isEmpty && !valor.selection.isCollapsed
        ? linea
        : '${' ' * _ancho(linea)}$linea',
  );

  static TextEditingValue quitarSangria(TextEditingValue valor) =>
      _cambiarLineas(valor, (linea) {
        if (linea.startsWith('\t')) return linea.substring(1);
        final espacios = linea.length - linea.trimLeft().length;
        return linea.substring(math.min(espacios, _ancho(linea)));
      });

  /// El tabulador sangra listas y varias líneas; en el texto, deja espacios.
  static TextEditingValue tabular(TextEditingValue valor) {
    final (desde, hasta) = _lineas(valor);
    final texto = valor.text.substring(desde, hasta);
    if (texto.contains('\n') || _elemento.hasMatch(texto)) {
      return sangrar(valor);
    }
    final seleccion = valor.selection;
    final inicio = seleccion.isValid ? seleccion.start : valor.text.length;
    final fin = seleccion.isValid ? seleccion.end : inicio;
    return TextEditingValue(
      text: valor.text.replaceRange(inicio, fin, '  '),
      selection: TextSelection.collapsed(offset: inicio + 2),
    );
  }

  /// Intro en una lista o cita la continúa; en un elemento vacío, la termina.
  /// Devuelve `null` si basta con el salto de línea. [posicion] es la del salto.
  static TextEditingValue? continuarLinea(String texto, int posicion) {
    final desde = posicion == 0 ? 0 : texto.lastIndexOf('\n', posicion - 1) + 1;
    final salto = texto.indexOf('\n', posicion);
    final linea = texto.substring(desde, salto < 0 ? texto.length : salto);
    if (dentroDeCodigo(texto.substring(0, desde))) return null;
    if (RegExp(r'^ {0,3}(?:(?:-[ \t]*){3,}|(?:\*[ \t]*){3,})$')
        .hasMatch(linea)) {
      return null;
    }
    final m = _elemento.firstMatch(linea);
    final prefijo = m?[0] ?? RegExp(r'^[ \t]*(?:>[ \t]?)+').stringMatch(linea);
    if (prefijo == null || posicion < desde + prefijo.length) return null;
    if (linea.trim() == prefijo.trim()) {
      return TextEditingValue(
        text: texto.replaceRange(desde, desde + linea.length, ''),
        selection: TextSelection.collapsed(offset: desde),
      );
    }
    final siguiente = m == null
        ? prefijo
        : '${m[1]}${m[2]}'
              '${m[3] ?? '${int.parse(m[4]!) + 1}${m[5]}'}${m[6]}'
              '${m[7] == null ? '' : '[ ] '}';
    return TextEditingValue(
      text: texto.replaceRange(posicion, posicion, '\n$siguiente'),
      selection: TextSelection.collapsed(
        offset: posicion + 1 + siguiente.length,
      ),
    );
  }

  /// Si lo que sigue a [anterior], que acaba en un salto de línea, queda
  /// dentro de un bloque de código.
  static bool dentroDeCodigo(String anterior) {
    String? valla;
    for (final linea in anterior.split('\n')) {
      final marca = RegExp(r'^ {0,3}(`{3,}|~{3,})').firstMatch(linea)?[1];
      if (marca == null) continue;
      if (valla == null) {
        valla = marca;
      } else if (marca[0] == valla[0] &&
          marca.length >= valla.length &&
          linea.trim().replaceAll(valla[0], '').isEmpty) {
        valla = null;
      }
    }
    return valla != null;
  }

  /// Sube o baja las líneas seleccionadas, sin perder la selección.
  static TextEditingValue? moverLineas(
    TextEditingValue valor, {
    required bool arriba,
  }) {
    if (!valor.selection.isValid) return null;
    final texto = valor.text;
    final (desde, hasta) = _lineas(valor);
    final bloque = texto.substring(desde, hasta);
    final int salto;
    final String nuevo;
    if (arriba) {
      if (desde == 0) return null;
      final anterior = desde == 1 ? 0 : texto.lastIndexOf('\n', desde - 2) + 1;
      nuevo = texto.replaceRange(
        anterior,
        hasta,
        '$bloque\n${texto.substring(anterior, desde - 1)}',
      );
      salto = anterior - desde;
    } else {
      if (hasta == texto.length) return null;
      final fin = texto.indexOf('\n', hasta + 1);
      final siguiente = texto.substring(
        hasta + 1,
        fin < 0 ? texto.length : fin,
      );
      nuevo = texto.replaceRange(
        desde,
        fin < 0 ? texto.length : fin,
        '$siguiente\n$bloque',
      );
      salto = siguiente.length + 1;
    }
    int mover(int posicion) => (posicion + salto).clamp(0, nuevo.length);
    return TextEditingValue(
      text: nuevo,
      selection: TextSelection(
        baseOffset: mover(valor.selection.baseOffset),
        extentOffset: mover(valor.selection.extentOffset),
      ),
    );
  }

  static TextEditingValue duplicarLineas(TextEditingValue valor) {
    final (desde, hasta) = _lineas(valor);
    final bloque = valor.text.substring(desde, hasta);
    final seleccion = valor.selection.isValid
        ? valor.selection
        : TextSelection.collapsed(offset: hasta);
    return TextEditingValue(
      text: valor.text.replaceRange(hasta, hasta, '\n$bloque'),
      selection: TextSelection(
        baseOffset: seleccion.baseOffset + bloque.length + 1,
        extentOffset: seleccion.extentOffset + bloque.length + 1,
      ),
    );
  }

  /// Rodea las líneas con una valla, o la retira si ya las rodea.
  static TextEditingValue bloqueCodigo(TextEditingValue valor, String relleno) {
    final (desde, hasta) = _lineas(valor);
    final bloque = valor.text.substring(desde, hasta);
    final lineas = bloque.split('\n');
    final valla = RegExp(r'^(`{3,})[^`]*$');
    if (lineas.length >= 2 &&
        valla.hasMatch(lineas.first) &&
        lineas.last.trim() == valla.firstMatch(lineas.first)![1]) {
      final interior = lineas.sublist(1, lineas.length - 1).join('\n');
      return TextEditingValue(
        text: valor.text.replaceRange(desde, hasta, interior),
        selection: TextSelection(
          baseOffset: desde,
          extentOffset: desde + interior.length,
        ),
      );
    }
    final contenido = bloque.trim().isEmpty ? relleno : bloque;
    // La valla debe ser más larga que cualquiera que haya dentro.
    var largo = 3;
    for (final m in RegExp('`{3,}').allMatches(contenido)) {
      largo = math.max(largo, m.end - m.start + 1);
    }
    final marca = '`' * largo;
    return TextEditingValue(
      text: valor.text.replaceRange(desde, hasta, '$marca\n$contenido\n$marca'),
      selection: TextSelection(
        baseOffset: desde + largo + 1,
        extentOffset: desde + largo + 1 + contenido.length,
      ),
    );
  }

  /// Sustituye la selección por un bloque separado por líneas en blanco.
  /// [elegir] es la parte del bloque que queda seleccionada.
  static TextEditingValue insertarBloque(
    TextEditingValue valor,
    String bloque, {
    TextRange? elegir,
  }) {
    final seleccion = valor.selection;
    final inicio = seleccion.isValid ? seleccion.start : valor.text.length;
    final fin = seleccion.isValid ? seleccion.end : inicio;
    final antes = valor.text.substring(0, inicio);
    final despues = valor.text.substring(fin);
    final previo = antes.isEmpty || antes.endsWith('\n\n')
        ? ''
        : antes.endsWith('\n')
        ? '\n'
        : '\n\n';
    final posterior = despues.startsWith('\n\n')
        ? ''
        : despues.startsWith('\n')
        ? '\n'
        : '\n\n';
    final base = inicio + previo.length;
    return TextEditingValue(
      text: '$antes$previo$bloque$posterior$despues',
      selection: elegir == null
          ? TextSelection.collapsed(
              offset: base + bloque.length + math.max(1, posterior.length),
            )
          : TextSelection(
              baseOffset: base + elegir.start,
              extentOffset: base + elegir.end,
            ),
    );
  }

  /// Pega Markdown ya convertido. Lo que cabe en una línea entra donde está
  /// el cursor; los bloques, separados de lo que tienen alrededor. Nulo si
  /// ahí se rompería algo: un bloque dentro de la celda de una tabla.
  static TextEditingValue? pegar(
    TextEditingValue valor,
    String texto, {
    required bool enLinea,
  }) {
    if (TablaEnTexto.en(valor) != null) {
      if (!enLinea) return null;
      return insertar(
        valor,
        texto
            .replaceAll(RegExp(r'(?<!\\)\|'), r'\|')
            .replaceAll(RegExp(r'\n+'), '<br>'),
      );
    }
    if (enLinea) return insertar(valor, texto);
    final fin = valor.selection.isValid
        ? valor.selection.end
        : valor.text.length;
    final pegado = insertarBloque(
      valor,
      texto,
      elegir: TextRange.collapsed(texto.length),
    );
    // Al final de la nota no quedan líneas en blanco detrás.
    return valor.text.substring(fin).trim().isEmpty
        ? pegado.copyWith(text: pegado.text.substring(0, pegado.selection.end))
        : pegado;
  }

  static TextEditingValue insertar(TextEditingValue valor, String texto) {
    final seleccion = valor.selection;
    final inicio = seleccion.isValid ? seleccion.start : valor.text.length;
    final fin = seleccion.isValid ? seleccion.end : inicio;
    return TextEditingValue(
      text: valor.text.replaceRange(inicio, fin, texto),
      selection: TextSelection.collapsed(offset: inicio + texto.length),
    );
  }

  static String tabla(int columnas, int filas, String titulo) {
    String fila(String Function(int) celda) =>
        '| ${[for (var i = 1; i <= columnas; i++) celda(i)].join(' | ')} |';
    return [
      fila((i) => '$titulo $i'),
      fila((_) => '---'),
      for (var i = 0; i < filas; i++) fila((_) => '   '),
    ].join('\n');
  }

  static String enlace(String texto, String direccion) {
    final etiqueta = texto.replaceAllMapped(
      RegExp(r'[\[\]\\]'),
      (m) => '\\${m[0]}',
    );
    final destino = direccion
        .replaceAll(' ', '%20')
        .replaceAll('(', '%28')
        .replaceAll(')', '%29');
    return '[$etiqueta]($destino)';
  }

  static TextEditingValue formatearLineas(
    TextEditingValue valor,
    FormatoLinea formato,
    String relleno, {
    int nivel = 2,
  }) {
    final (desde, hasta) = _lineas(valor);
    final lineas = valor.text.substring(desde, hasta).split('\n');
    final patron = RegExp(switch (formato) {
      FormatoLinea.encabezado => '^#{$nivel}[ \\t]+',
      FormatoLinea.lista => r'^[-+*][ \t]+(?!\[[ xX]\][ \t])',
      FormatoLinea.listaNumerada => r'^\d+[.)][ \t]+',
      FormatoLinea.tarea => r'^[-+*][ \t]+\[[ xX]\][ \t]+',
      FormatoLinea.cita => r'^>[ \t]?',
    });
    final conTexto = lineas.where((linea) => linea.trim().isNotEmpty);
    final quitar =
        conTexto.isNotEmpty &&
        conTexto.every((linea) => patron.hasMatch(linea.trimLeft()));
    var numero = 0;
    final nuevas = <String>[];
    for (final linea in lineas) {
      if (linea.trim().isEmpty && lineas.length > 1) {
        nuevas.add(linea);
        continue;
      }
      final sangria = RegExp(r'^[ \t]*').stringMatch(linea)!;
      var contenido = linea.substring(sangria.length);
      if (quitar) {
        nuevas.add('$sangria${contenido.replaceFirst(patron, '')}');
        continue;
      }
      final anterior = switch (formato) {
        FormatoLinea.encabezado ||
        FormatoLinea.lista ||
        FormatoLinea.listaNumerada ||
        FormatoLinea.tarea => RegExp(
          r'^(?:#{1,6}[ \t]+|[-+*][ \t]+(?:\[[ xX]\][ \t]+)?|\d+[.)][ \t]+)',
        ),
        FormatoLinea.cita => RegExp(r'^>[ \t]?'),
      };
      contenido = contenido.replaceFirst(anterior, '');
      if (contenido.isEmpty) contenido = relleno;
      final prefijo = switch (formato) {
        FormatoLinea.encabezado => '${'#' * nivel} ',
        FormatoLinea.lista => '- ',
        FormatoLinea.listaNumerada => '${++numero}. ',
        FormatoLinea.tarea => '- [ ] ',
        FormatoLinea.cita => '> ',
      };
      nuevas.add('$sangria$prefijo$contenido');
    }
    final resultado = nuevas.join('\n');
    return TextEditingValue(
      text: valor.text.replaceRange(desde, hasta, resultado),
      selection: TextSelection(
        baseOffset: desde,
        extentOffset: desde + resultado.length,
      ),
    );
  }
}

/// Continúa listas y citas al pulsar Intro, con cualquier teclado. En una
/// tabla baja a la celda de debajo.
class ContinuadorListas extends TextInputFormatter {
  const ContinuadorListas();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final posicion = oldValue.selection.start;
    if (!oldValue.selection.isValid ||
        !oldValue.selection.isCollapsed ||
        newValue.text.length != oldValue.text.length + 1 ||
        newValue.selection.baseOffset != posicion + 1 ||
        newValue.text[posicion] != '\n' ||
        newValue.text != oldValue.text.replaceRange(posicion, posicion, '\n')) {
      return newValue;
    }
    return EdicionTablas.intro(oldValue.text, posicion) ??
        OperacionesMarkdown.continuarLinea(oldValue.text, posicion) ??
        newValue;
  }
}

/// Pegar una dirección web sobre un texto seleccionado lo convierte en enlace:
/// `[texto](dirección)`. Al escribir nunca entra una dirección entera de
/// golpe, así que solo ocurre al pegar.
class EnlazadorPegado extends TextInputFormatter {
  const EnlazadorPegado();

  static final _direccion = RegExp(
    r'^(https?://|mailto:)[^\s<>]+$',
    caseSensitive: false,
  );

  static bool esDireccion(String texto) => _direccion.hasMatch(texto.trim());

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final seleccion = oldValue.selection;
    if (!seleccion.isValid ||
        seleccion.isCollapsed ||
        newValue.composing.isValid) {
      return newValue;
    }
    final antes = oldValue.text.substring(0, seleccion.start);
    final despues = oldValue.text.substring(seleccion.end);
    final nuevo = newValue.text;
    if (nuevo.length < antes.length + despues.length ||
        !nuevo.startsWith(antes) ||
        !nuevo.endsWith(despues)) {
      return newValue;
    }
    final pegado = nuevo
        .substring(antes.length, nuevo.length - despues.length)
        .trim();
    final elegido = seleccion.textInside(oldValue.text);
    // Una dirección sobre otra la sustituye, y unos corchetes dentro del
    // texto romperían el enlace.
    if (!_direccion.hasMatch(pegado) ||
        elegido.trim().isEmpty ||
        elegido.contains(RegExp(r'[\n\[\]]')) ||
        _direccion.hasMatch(elegido.trim())) {
      return newValue;
    }
    final destino = pegado.replaceAll('(', '%28').replaceAll(')', '%29');
    final enlace = '[$elegido]($destino)';
    return TextEditingValue(
      text: '$antes$enlace$despues',
      selection: TextSelection.collapsed(offset: antes.length + enlace.length),
    );
  }
}
