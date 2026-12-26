// ignore_for_file: deprecated_member_use
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../dominio/color_resaltado.dart';
import '../../dominio/coloreado_codigo.dart';
import '../tema_aplicacion.dart';

/// Partes del Markdown que se distinguen al editar.
enum ParteMarkdown {
  encabezado,
  marca,
  negrita,
  cursiva,
  tachado,
  resaltado,
  subrayado,
  codigo,
  enlace,
  etiqueta,
  cita,
  separador,
}

typedef TramoMarkdown = ({int inicio, int fin, ParteMarkdown parte});

/// Un trozo de un bloque de código cuyo lenguaje se conoce.
typedef TramoCodigo = ({int inicio, int fin, TipoFicha tipo});

/// Lo que la vista viva dibuja en el sitio de un carácter del Markdown.
enum PiezaViva {
  /// El guion, asterisco o más de una lista sin numerar.
  vineta,

  /// El espacio o la equis de `[ ]`, `[x]`.
  casilla,

  /// El primer signo de una línea divisoria.
  separador,

  /// Cada `>` de una cita.
  cita,

  /// El `!` de `![texto](destino)`.
  imagen,
}

typedef PiezaTexto = ({
  int posicion,
  PiezaViva pieza,
  String? destino,
  String? alternativa,
});

/// El Markdown como se ve en la vista viva: los [tramos] del resaltado, las
/// [marcas] que se ocultan lejos del cursor y las [piezas], de un carácter
/// cada una, que se dibujan con un widget.
class AnalisisVivo {
  const AnalisisVivo(
    this.tramos,
    this.marcas,
    this.piezas,
    this.bloques,
    this.codigo,
  );
  final List<TramoMarkdown> tramos;
  final List<({int inicio, int fin})> marcas;
  final List<PiezaTexto> piezas;

  /// Las líneas de los bloques de código y de la cabecera YAML.
  final List<({int inicio, int fin})> bloques;

  /// Las partes del código escrito en un lenguaje conocido, sin las vallas.
  final List<TramoCodigo> codigo;
}

/// Dónde apunta `_linea` lo que la vista viva necesita, relativo a la línea.
class _Vivo {
  const _Vivo(this.ocultar, this.pieza);
  final void Function(int desde, int hasta) ocultar;
  final void Function(
    int posicion,
    PiezaViva pieza, {
    String? destino,
    String? alternativa,
  })
  pieza;
}

/// Colores del editor, independientes del tema de la aplicación.
class EsquemaEditor {
  const EsquemaEditor(this.nombre, [this._claro, this._oscuro]);
  final String nombre;
  final _Colores? _claro;
  final _Colores? _oscuro;

  static const predeterminado = 'vivo';

  static const todos = {
    'vivo': EsquemaEditor(
      'Vivo',
      (
        encabezado: 0xFF0F7B73,
        marca: 0xFFC2410C,
        codigo: 0xFF4C51BF,
        enlace: 0xFF1D5FB8,
        etiqueta: 0xFFA21CAF,
        cita: 0xFF566579,
      ),
      (
        encabezado: 0xFF5FD0C5,
        marca: 0xFFFF9E64,
        codigo: 0xFFA5ABFF,
        enlace: 0xFF7DB7FF,
        etiqueta: 0xFFE59BF0,
        cita: 0xFF9FB0C4,
      ),
    ),
    'tema': EsquemaEditor('Según el tema'),
    'atardecer': EsquemaEditor(
      'Atardecer',
      (
        encabezado: 0xFFB4235A,
        marca: 0xFFA84A06,
        codigo: 0xFF7A3FB5,
        enlace: 0xFF0B6A85,
        etiqueta: 0xFFBE185D,
        cita: 0xFF75574D,
      ),
      (
        encabezado: 0xFFFF8FA8,
        marca: 0xFFFFC27A,
        codigo: 0xFFC9A6FF,
        enlace: 0xFF7FD3E8,
        etiqueta: 0xFFFF9CCB,
        cita: 0xFFC9B3A8,
      ),
    ),
    'musgo': EsquemaEditor(
      'Musgo',
      (
        encabezado: 0xFF2F6B3A,
        marca: 0xFF8A5200,
        codigo: 0xFF356371,
        enlace: 0xFF1B657F,
        etiqueta: 0xFF735700,
        cita: 0xFF586455,
      ),
      (
        encabezado: 0xFF8FD39B,
        marca: 0xFFE8B86B,
        codigo: 0xFF8CC7D6,
        enlace: 0xFF78C6E6,
        etiqueta: 0xFFD9C46A,
        cita: 0xFFA9B8A5,
      ),
    ),
    'sobrio': EsquemaEditor('Sobrio'),
    'ninguno': EsquemaEditor('Sin color'),
  };

  static String valido(Object? clave) =>
      clave is String && todos.containsKey(clave) ? clave : predeterminado;

  /// Estilos de [clave] para el tema actual. Solo cambian color y trazo, nunca
  /// el tamaño: los números de línea y el cursor no se mueven.
  static Map<ParteMarkdown, TextStyle> estilos(
    BuildContext context,
    String clave,
  ) {
    if (clave == 'ninguno') return const {};
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final propio = tema.brightness == Brightness.dark
        ? todos[clave]?._oscuro
        : todos[clave]?._claro;
    final tenue = TemaAplicacion.tenue(context);
    final sobrio = clave == 'sobrio';
    Color elegir(int? valor, Color tematico) => valor != null
        ? Color(valor)
        : sobrio
        ? tenue
        : tematico;
    final encabezado = propio != null
        ? Color(propio.encabezado)
        : sobrio
        ? esquema.onSurface
        : esquema.primary;
    return {
      ParteMarkdown.encabezado: TextStyle(
        color: encabezado,
        fontWeight: FontWeight.w700,
      ),
      ParteMarkdown.marca: TextStyle(
        color: elegir(propio?.marca, esquema.tertiary),
        fontWeight: FontWeight.w700,
      ),
      ParteMarkdown.negrita: const TextStyle(fontWeight: FontWeight.w700),
      ParteMarkdown.cursiva: const TextStyle(fontStyle: FontStyle.italic),
      ParteMarkdown.tachado: TextStyle(
        color: tenue,
        decoration: TextDecoration.lineThrough,
      ),
      ParteMarkdown.resaltado: TextStyle(
        backgroundColor: TemaAplicacion.resaltado(context),
        color: esquema.onSurface,
      ),
      ParteMarkdown.subrayado: const TextStyle(
        decoration: TextDecoration.underline,
      ),
      ParteMarkdown.codigo: TextStyle(
        color: elegir(propio?.codigo, esquema.secondary),
      ),
      ParteMarkdown.enlace: TextStyle(
        color: elegir(propio?.enlace, esquema.primary),
      ),
      ParteMarkdown.etiqueta: TextStyle(
        color: elegir(propio?.etiqueta, esquema.tertiary),
      ),
      ParteMarkdown.cita: TextStyle(
        color: elegir(propio?.cita, tenue),
        fontStyle: FontStyle.italic,
      ),
      ParteMarkdown.separador: TextStyle(
        color: sobrio ? tenue : encabezado,
        fontWeight: FontWeight.w700,
      ),
    };
  }
}

typedef _Colores = ({
  int encabezado,
  int marca,
  int codigo,
  int enlace,
  int etiqueta,
  int cita,
});

abstract final class ResaltadoMarkdown {
  /// Con textos enormes se prefiere escribir sin esperas.
  static const limite = 200000;
  static const _limiteLinea = 4000;

  static final _valla = RegExp(r'^ {0,3}(`{3,}|~{3,})');
  static final _encabezado = RegExp(r'^ {0,3}#{1,6}(?:[ \t]|$)');
  static final _separador = RegExp(
    r'^ {0,3}(?:-[ \t]*){3,}$|^ {0,3}(?:\*[ \t]*){3,}$|^ {0,3}(?:_[ \t]*){3,}$',
  );
  static final _cita = RegExp(r'^ {0,3}>');
  static final _tipoAviso = RegExp(r'^ {0,3}>[ \t]*(\[![^\]\n]+\][-+]?)');
  static final _lista = RegExp(
    r'^[ \t>]*((?:[-+*]|\d{1,9}[.)])(?:[ \t]+\[[ xX]\])?)(?=[ \t]|$)',
  );
  static final _escape = RegExp(r'\\[!-/:-@\[-`{-~]');
  static final _codigo = RegExp(r'(?<!`)(`+)(?!`)(.+?)(?<!`)\1(?!`)');
  static final _interno = RegExp(r'\[\[[^\]\n]+\]\]');
  static final _enlace = RegExp(
    r'!?\[[^\[\]\n]*\]\([^()\s]*(?:\s"[^"\n]*")?\)',
  );
  static final _url = RegExp(r'(?:https?://|mailto:)[^\s<>)\]]+');
  static final _etiqueta = RegExp(r'(?<=^|\s)#[\p{L}\p{N}_/-]+', unicode: true);
  static final _tachado = RegExp(r'~~(?=\S)[^~]+?(?<=\S)~~');
  static final _resaltado = RegExp(
    r'(?<![\w=])==(?=[^\s=])(?:(?!==).)+?(?<=\S)==(?![\w=])',
  );
  static final _subrayado = RegExp(r'<u>.+?</u>', caseSensitive: false);
  static final _negrita = RegExp(
    r'\*\*(?=\S)(?:(?!\*\*).)+?(?<=\S)\*\*|(?<!\w)__(?=\S)(?:(?!__).)+?(?<=\S)__(?!\w)',
  );
  static final _cursiva = RegExp(
    r'(?<!\*)\*(?=[^\s*])[^*]+?(?<=\S)\*(?!\*)|(?<![\w_])_(?=[^\s_])[^_]+?(?<=\S)_(?![\w_])',
  );

  static List<TramoMarkdown> analizar(String texto) => _analisis(texto).tramos;

  /// Los tramos y las partes del código, sin lo que solo usa la vista viva.
  static AnalisisVivo analizarConCodigo(String texto) => _analisis(texto);

  /// Además de los tramos, lo que la vista viva oculta y lo que dibuja.
  static AnalisisVivo analizarVivo(String texto) =>
      _analisis(texto, vivo: true);

  /// Una cabecera YAML al principio: `---`, claves y `---`. Se deja como texto.
  static final _cabeceraYaml = RegExp(
    r'^---[ \t]*\n(?:[\p{L}\p{N}_"'
    "'"
    r'][^:\n]*:[^\n]*\n(?:[^\n]*\n)*?)---[ \t]*(?:\n|$)',
    unicode: true,
  );
  static final _signosEncabezado = RegExp(r'^ {0,3}#{1,6}[ \t]*');
  static final _prefijoCita = RegExp(r'^[ \t>]*');

  static AnalisisVivo _analisis(String texto, {bool vivo = false}) {
    final tramos = <TramoMarkdown>[];
    final marcas = <({int inicio, int fin})>[];
    final piezas = <PiezaTexto>[];
    final bloques = <({int inicio, int fin})>[];
    final codigo = <TramoCodigo>[];
    if (texto.length > limite) {
      return AnalisisVivo(tramos, marcas, piezas, bloques, codigo);
    }
    // La cabecera YAML no es un separador ni un título: se ve como código.
    final cabecera = vivo ? _cabeceraYaml.firstMatch(texto)?.end ?? 0 : 0;
    String? valla;
    String? lenguaje;
    var desdeCodigo = 0;
    var inicio = 0;
    for (final linea in texto.split('\n')) {
      final fin = inicio + linea.length;
      final base = inicio;
      void anadir(int desde, int hasta, ParteMarkdown parte) {
        if (hasta > desde) {
          tramos.add((inicio: base + desde, fin: base + hasta, parte: parte));
        }
      }

      final marcaValla = _valla.firstMatch(linea)?[1];
      if (vivo && (inicio < cabecera || valla != null || marcaValla != null)) {
        bloques.add((inicio: inicio, fin: fin));
      }
      if (inicio < cabecera) {
        anadir(0, linea.length, ParteMarkdown.codigo);
      } else if (valla != null) {
        anadir(0, linea.length, ParteMarkdown.codigo);
        if (marcaValla != null &&
            marcaValla[0] == valla[0] &&
            marcaValla.length >= valla.length &&
            linea.trim().replaceAll(valla[0], '').isEmpty) {
          _colorear(texto, desdeCodigo, inicio, lenguaje, codigo);
          valla = null;
        }
      } else if (marcaValla != null) {
        valla = marcaValla;
        lenguaje = ColoreadoCodigo.lenguaje(
          linea.trimLeft().substring(marcaValla.length),
        );
        desdeCodigo = math.min(fin + 1, texto.length);
        anadir(0, linea.length, ParteMarkdown.codigo);
      } else if (linea.isNotEmpty && linea.length <= _limiteLinea) {
        _linea(
          linea,
          anadir,
          vivo
              ? _Vivo(
                  (desde, hasta) {
                    if (hasta > desde) {
                      marcas.add((inicio: base + desde, fin: base + hasta));
                    }
                  },
                  (posicion, pieza, {destino, alternativa}) => piezas.add((
                    posicion: base + posicion,
                    pieza: pieza,
                    destino: destino,
                    alternativa: alternativa,
                  )),
                )
              : null,
        );
      }
      inicio = fin + 1;
    }
    // Mientras se escribe, el bloque todavía no tiene su valla de cierre.
    if (valla != null) {
      _colorear(texto, desdeCodigo, texto.length, lenguaje, codigo);
    }
    return AnalisisVivo(tramos, marcas, piezas, bloques, codigo);
  }

  /// Las fichas de los últimos bloques: al escribir en una nota, los demás
  /// bloques no cambian y no hace falta leerlos otra vez.
  static final _fichas = <(String, String), List<Ficha>>{};
  static const _maximoFichas = 32;

  static void _colorear(
    String texto,
    int inicio,
    int fin,
    String? lenguaje,
    List<TramoCodigo> salida,
  ) {
    if (inicio >= fin || !ColoreadoCodigo.conoce(lenguaje)) return;
    final clave = (lenguaje!, texto.substring(inicio, fin));
    final fichas =
        _fichas.remove(clave) ?? ColoreadoCodigo.fichas(clave.$2, lenguaje);
    _fichas[clave] = fichas;
    if (_fichas.length > _maximoFichas) _fichas.remove(_fichas.keys.first);
    var posicion = inicio;
    for (final ficha in fichas) {
      final hasta = posicion + ficha.texto.length;
      salida.add((inicio: posicion, fin: hasta, tipo: ficha.tipo));
      posicion = hasta;
    }
  }

  /// Los estilos de [codigo]: los mismos colores que al leer.
  static Iterable<({int inicio, int fin, TextStyle estilo})> estilosCodigo(
    BuildContext context,
    List<TramoCodigo> codigo,
  ) sync* {
    if (codigo.isEmpty) return;
    final estilos = TemaAplicacion.estilosCodigo(context);
    final normal = TextStyle(color: Theme.of(context).colorScheme.onSurface);
    for (final tramo in codigo) {
      yield (
        inicio: tramo.inicio,
        fin: tramo.fin,
        estilo: estilos[tramo.tipo] ?? normal,
      );
    }
  }

  static void _linea(
    String linea,
    void Function(int, int, ParteMarkdown) anadir, [
    _Vivo? vivo,
  ]) {
    if (_separador.hasMatch(linea)) {
      anadir(0, linea.length, ParteMarkdown.separador);
      if (vivo != null) {
        final primero = linea.indexOf(RegExp(r'[-*_]'));
        vivo.ocultar(0, primero);
        vivo.pieza(primero, PiezaViva.separador);
        vivo.ocultar(primero + 1, linea.length);
      }
      return;
    }
    if (_encabezado.hasMatch(linea)) {
      anadir(0, linea.length, ParteMarkdown.encabezado);
      // Un título vacío conserva sus signos: si no, la línea desaparece.
      final signos = _signosEncabezado.firstMatch(linea)!.end;
      if (signos < linea.length) vivo?.ocultar(0, signos);
    } else {
      if (_cita.hasMatch(linea)) {
        anadir(0, linea.length, ParteMarkdown.cita);
        if (vivo != null) {
          final prefijo = _prefijoCita.firstMatch(linea)![0]!;
          for (var i = 0; i < prefijo.length; i++) {
            if (prefijo[i] == '>') vivo.pieza(i, PiezaViva.cita);
          }
        }
        // `[!consejo]`, el tipo de un aviso destacado.
        if (_tipoAviso.firstMatch(linea) case final tipo?) {
          anadir(tipo.end - tipo[1]!.length, tipo.end, ParteMarkdown.marca);
        }
      }
    }
    // Lo ya reconocido se tapa, con la misma longitud, para no interpretarlo
    // otra vez: un guion bajo dentro de una dirección no abre una cursiva.
    var resto = linea;
    void tapar(int desde, int hasta) =>
        resto = resto.replaceRange(desde, hasta, '\u0001' * (hasta - desde));
    // Oculta [antes] signos al principio de [m] y [despues] al final.
    void bordes(Match m, int antes, int despues) {
      vivo?.ocultar(m.start, m.start + antes);
      vivo?.ocultar(m.end - despues, m.end);
    }

    final lista = _lista.firstMatch(linea);
    if (lista != null) {
      final desde = lista.end - lista[1]!.length;
      anadir(desde, lista.end, ParteMarkdown.marca);
      tapar(desde, lista.end);
      if (vivo != null && '-+*'.contains(linea[desde])) {
        final corchete = linea.indexOf('[', desde);
        if (corchete >= 0 && corchete < lista.end) {
          vivo.ocultar(desde, corchete + 1);
          vivo.pieza(corchete + 1, PiezaViva.casilla);
          vivo.ocultar(corchete + 2, corchete + 3);
        } else {
          vivo.pieza(desde, PiezaViva.vineta);
        }
      }
    }
    void buscar(
      RegExp patron,
      ParteMarkdown? parte, {
      bool tapa = true,
      void Function(Match)? viva,
    }) {
      for (final m in patron.allMatches(resto).toList()) {
        if (parte != null) anadir(m.start, m.end, parte);
        if (tapa) tapar(m.start, m.end);
        if (vivo != null) viva?.call(m);
      }
    }

    buscar(
      _codigo,
      ParteMarkdown.codigo,
      viva: (m) => bordes(m, m[1]!.length, m[1]!.length),
    );
    buscar(_escape, null, viva: (m) => bordes(m, 1, 0));
    buscar(
      _interno,
      ParteMarkdown.enlace,
      viva: (m) {
        // `[[Nota|alias]]` deja ver el alias; `![[Nota]]`, solo la nota.
        final barra = m[0]!.indexOf('|');
        bordes(m, barra >= 0 ? barra + 1 : 2, 2);
        if (m.start > 0 && linea[m.start - 1] == '!') {
          vivo!.ocultar(m.start - 1, m.start);
        }
      },
    );
    buscar(
      _enlace,
      ParteMarkdown.enlace,
      viva: (m) {
        final enlace = m[0]!;
        final cierre = enlace.indexOf('](');
        if (enlace.startsWith('!')) {
          final destino = enlace.substring(cierre + 2, enlace.length - 1);
          vivo!.pieza(
            m.start,
            PiezaViva.imagen,
            destino: destino.split(RegExp(r'\s')).first,
            alternativa: enlace.substring(2, cierre),
          );
          vivo.ocultar(m.start + 1, m.end);
        } else {
          bordes(m, 1, enlace.length - cierre);
        }
      },
    );
    buscar(_url, ParteMarkdown.enlace);
    buscar(_etiqueta, ParteMarkdown.etiqueta, tapa: false);
    buscar(
      _resaltado,
      ParteMarkdown.resaltado,
      tapa: false,
      // El círculo del color se oculta con los signos.
      viva: (m) =>
          bordes(m, 2 + (ColorResaltado.en(m[0]!, 2)?.signo.length ?? 0), 2),
    );
    buscar(
      _subrayado,
      ParteMarkdown.subrayado,
      tapa: false,
      viva: (m) => bordes(m, 3, 4),
    );
    buscar(
      _tachado,
      ParteMarkdown.tachado,
      tapa: false,
      viva: (m) => bordes(m, 2, 2),
    );
    for (final m in _negrita.allMatches(resto).toList()) {
      anadir(m.start, m.end, ParteMarkdown.negrita);
      bordes(m, 2, 2);
      // Solo los signos: dentro puede haber una cursiva.
      tapar(m.start, m.start + 2);
      tapar(m.end - 2, m.end);
    }
    buscar(
      _cursiva,
      ParteMarkdown.cursiva,
      tapa: false,
      viva: (m) => bordes(m, 1, 1),
    );
  }

  /// Reparte el texto en fragmentos contiguos; los estilos que se solapan se
  /// combinan en el orden de la lista.
  static List<TextSpan> fragmentos(
    String texto,
    List<({int inicio, int fin, TextStyle estilo})> tramos,
  ) {
    final abren = <int, List<int>>{};
    final cierran = <int, List<int>>{};
    for (var i = 0; i < tramos.length; i++) {
      (abren[tramos[i].inicio] ??= []).add(i);
      (cierran[tramos[i].fin] ??= []).add(i);
    }
    final cortes = {...abren.keys, ...cierran.keys, texto.length}.toList()
      ..sort();
    final activos = <int>{};
    final resultado = <TextSpan>[];
    var anterior = 0;
    for (final corte in cortes) {
      if (corte > anterior) {
        TextStyle? estilo;
        for (final i in activos.toList()..sort()) {
          estilo = estilo?.merge(tramos[i].estilo) ?? tramos[i].estilo;
        }
        resultado.add(
          TextSpan(text: texto.substring(anterior, corte), style: estilo),
        );
        anterior = corte;
      }
      activos
        ..removeAll(cierran[corte] ?? const [])
        ..addAll(abren[corte] ?? const []);
    }
    return resultado;
  }

  /// Muestra estática, como la de Opciones.
  static TextSpan muestra(
    BuildContext context,
    String texto,
    String esquema, {
    TextStyle? estilo,
  }) {
    final estilos = EsquemaEditor.estilos(context, esquema);
    return TextSpan(
      style: estilo,
      children: fragmentos(texto, [
        for (final tramo in analizar(texto))
          if (estilos[tramo.parte] case final propio?)
            (inicio: tramo.inicio, fin: tramo.fin, estilo: propio),
      ]),
    );
  }
}
