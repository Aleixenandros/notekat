import 'dart:math' as math;

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

/// El formato de un trozo de texto.
class _Formato {
  const _Formato({
    this.negrita = false,
    this.cursiva = false,
    this.tachado = false,
    this.subrayado = false,
    this.resaltado = false,
    this.codigo = false,
    this.enlace,
  });

  final bool negrita;
  final bool cursiva;
  final bool tachado;
  final bool subrayado;
  final bool resaltado;
  final bool codigo;
  final String? enlace;

  _Formato con({
    bool? negrita,
    bool? cursiva,
    bool? tachado,
    bool? subrayado,
    bool? resaltado,
    bool? codigo,
    String? enlace,
  }) => _Formato(
    negrita: negrita ?? this.negrita,
    cursiva: cursiva ?? this.cursiva,
    tachado: tachado ?? this.tachado,
    subrayado: subrayado ?? this.subrayado,
    resaltado: resaltado ?? this.resaltado,
    codigo: codigo ?? this.codigo,
    enlace: enlace ?? this.enlace,
  );

  /// Lo que tienen los dos: el formato de los espacios que los separan.
  _Formato comun(_Formato otro) => _Formato(
    negrita: negrita && otro.negrita,
    cursiva: cursiva && otro.cursiva,
    tachado: tachado && otro.tachado,
    subrayado: subrayado && otro.subrayado,
    resaltado: resaltado && otro.resaltado,
    codigo: codigo && otro.codigo,
    enlace: enlace == otro.enlace ? enlace : null,
  );

  /// Las marcas que lo escriben, de fuera adentro.
  List<_Marca> get marcas => [
    if (enlace != null) _Marca.enlace,
    if (negrita) _Marca.negrita,
    if (cursiva) _Marca.cursiva,
    if (tachado) _Marca.tachado,
    if (resaltado) _Marca.resaltado,
    if (subrayado) _Marca.subrayado,
    if (codigo) _Marca.codigo,
  ];

  bool get ninguno => marcas.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is _Formato &&
      other.negrita == negrita &&
      other.cursiva == cursiva &&
      other.tachado == tachado &&
      other.subrayado == subrayado &&
      other.resaltado == resaltado &&
      other.codigo == codigo &&
      other.enlace == enlace;

  @override
  int get hashCode => Object.hash(
    negrita,
    cursiva,
    tachado,
    subrayado,
    resaltado,
    codigo,
    enlace,
  );
}

enum _Marca {
  enlace,
  negrita,
  cursiva,
  tachado,
  resaltado,
  subrayado,
  codigo;

  /// Las que Markdown solo reconoce según las letras que tienen al lado.
  bool get pegada => switch (this) {
    negrita || cursiva || tachado || resaltado => true,
    _ => false,
  };
}

/// Texto con un solo formato. [literal] es Markdown ya escrito, como una
/// imagen, y `\n` en [texto] es un salto de línea.
typedef _Trozo = ({String texto, _Formato formato, bool literal});

enum _Clase {
  /// Un párrafo: se separa de los demás con una línea en blanco.
  parrafo,

  /// Una línea de las que se siguen sin separación, como los `<div>` de un
  /// correo.
  linea,
  lista,
  otro,
}

typedef _Bloque = ({_Clase clase, String texto});

/// Convierte en Markdown lo copiado de una web, un documento o una hoja de
/// cálculo, con lo que Notekat sabe mostrar: títulos, listas, casillas,
/// tablas, citas, código, enlaces, imágenes de la web y formato del texto.
/// Los tipos de letra, los tamaños y los colores se quedan fuera.
class HtmlAMarkdown {
  HtmlAMarkdown._();

  /// Más largo que esto no se convierte: bloquearía la pantalla.
  static const _maximo = 4000000;

  /// Si se ha encontrado algo que el texto sin formato no dice.
  var _conFormato = false;

  /// El Markdown de [fuente], o nulo si no lleva ningún formato: entonces lo
  /// mejor es el texto tal como lo copió la otra aplicación.
  static ({String texto, bool enLinea})? convertir(String fuente) {
    if (fuente.isEmpty || fuente.length > _maximo) return null;
    try {
      return _convertir(fuente);
    } on StackOverflowError {
      // Etiquetas anidadas sin fin: queda el texto.
      return null;
    }
  }

  static ({String texto, bool enLinea})? _convertir(String fuente) {
    final cuerpo = html.parse(_fragmento(fuente)).body;
    if (cuerpo == null || _esCodigoDeEditor(cuerpo)) return null;
    final conversor = HtmlAMarkdown._();
    final bloques = conversor._bloques(cuerpo.nodes, const _Formato());
    final texto = _unir(bloques).trimRight();
    if (!conversor._conFormato || texto.trim().isEmpty) return null;
    return (
      texto: texto,
      enLinea:
          bloques.length == 1 &&
          const {_Clase.parrafo, _Clase.linea}.contains(bloques.single.clase),
    );
  }

  /// Windows pone delante una cabecera con posiciones y señala lo copiado con
  /// dos comentarios, que también usan otros sistemas.
  static String _fragmento(String fuente) {
    // La cadena de Windows puede traer ceros al final.
    var texto = fuente.replaceAll('\u0000', '');
    if (RegExp(r'^\s*Version:[\d.]+\s').hasMatch(texto)) {
      final inicio = texto.indexOf('<');
      texto = inicio < 0 ? '' : texto.substring(inicio);
    }
    return texto;
  }

  /// Los editores de código copian cada línea con sus colores, dentro de un
  /// bloque de letra fija: ahí manda el texto.
  static bool _esCodigoDeEditor(dom.Element cuerpo) {
    final hijos = cuerpo.nodes
        .where((nodo) => nodo is dom.Element || (nodo.text ?? '').trim() != '')
        .toList();
    if (hijos.length != 1) return false;
    final unico = hijos.single;
    if (unico is! dom.Element || unico.localName == 'pre') return false;
    final estilo = _estilo(unico);
    return (estilo['white-space'] ?? '').startsWith('pre') &&
        RegExp('mono|consolas|courier|menlo')
            .hasMatch(estilo['font-family'] ?? '');
  }

  static Map<String, String> _estilo(dom.Element elemento) {
    final estilo = elemento.attributes['style'];
    if (estilo == null) return const {};
    return {
      for (final declaracion in estilo.split(';'))
        if (declaracion.indexOf(':') case final corte when corte > 0)
          declaracion.substring(0, corte).trim().toLowerCase(): declaracion
              .substring(corte + 1)
              .trim()
              .toLowerCase(),
    };
  }

  static const _ignoradas = {
    'head',
    'style',
    'script',
    'noscript',
    'template',
    'title',
    'meta',
    'link',
    'svg',
    'math',
    'canvas',
    'iframe',
    'object',
    'audio',
    'video',
    'button',
    'select',
    'textarea',
    'xml',
  };

  static const _deBloque = {
    'address',
    'article',
    'aside',
    'blockquote',
    'body',
    'center',
    'dd',
    'details',
    'div',
    'dl',
    'dt',
    'fieldset',
    'figcaption',
    'figure',
    'footer',
    'form',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'header',
    'hr',
    'li',
    'main',
    'nav',
    'ol',
    'p',
    'pre',
    'section',
    'summary',
    'table',
    'ul',
  };

  static bool _oculto(dom.Element elemento) =>
      _ignoradas.contains(elemento.localName) ||
      elemento.attributes.containsKey('hidden') ||
      _estilo(elemento)['display'] == 'none' ||
      // El signo que Word escribe delante de cada elemento de una lista.
      (elemento.attributes['style'] ?? '').contains('mso-list:Ignore');

  /// Lo ya mirado: cada nivel pregunta por los de dentro.
  final _conBloques = Map<dom.Node, bool>.identity();

  bool _tieneBloques(dom.Node nodo) => _conBloques[nodo] ??= nodo.nodes.any(
    (hijo) =>
        hijo is dom.Element &&
        !_oculto(hijo) &&
        (_deBloque.contains(hijo.localName) || _tieneBloques(hijo)),
  );

  /// El formato que añade [elemento] al que ya hay: el de su etiqueta y,
  /// por encima, el de su estilo.
  _Formato _formato(dom.Element elemento, _Formato formato) {
    var nuevo = switch (elemento.localName) {
      'b' || 'strong' => formato.con(negrita: true),
      'i' || 'em' || 'cite' || 'dfn' || 'var' => formato.con(cursiva: true),
      's' || 'strike' || 'del' => formato.con(tachado: true),
      'u' || 'ins' => formato.con(subrayado: true),
      'mark' => formato.con(resaltado: true),
      'code' || 'kbd' || 'samp' || 'tt' => formato.con(codigo: true),
      'a' => formato.con(
        enlace: _direccion(elemento.attributes['href']),
        subrayado: false,
      ),
      _ => formato,
    };
    final estilo = _estilo(elemento);
    if (estilo.isEmpty) return nuevo;
    if (estilo['font-weight'] case final peso?) {
      nuevo = nuevo.con(
        negrita: switch (peso) {
          'bold' || 'bolder' => true,
          'normal' || 'lighter' => false,
          _ => switch (int.tryParse(peso)) {
            final numero? => numero >= 600,
            null => null,
          },
        },
      );
    }
    if (estilo['font-style'] case final inclinacion?) {
      nuevo = nuevo.con(
        cursiva: switch (inclinacion) {
          'italic' || 'oblique' => true,
          'normal' => false,
          _ => null,
        },
      );
    }
    final raya =
        '${estilo['text-decoration'] ?? ''} '
        '${estilo['text-decoration-line'] ?? ''}';
    if (raya.contains('line-through')) nuevo = nuevo.con(tachado: true);
    // Los enlaces ya se ven subrayados.
    if (raya.contains('underline') && nuevo.enlace == null) {
      nuevo = nuevo.con(subrayado: true);
    }
    return nuevo;
  }

  static String? _direccion(String? href) {
    final direccion = href?.trim() ?? '';
    final uri = Uri.tryParse(direccion);
    return uri != null &&
            const {'http', 'https', 'mailto'}.contains(uri.scheme.toLowerCase())
        ? direccion
              .replaceAll(' ', '%20')
              .replaceAll('(', '%28')
              .replaceAll(')', '%29')
        : null;
  }

  // ---------------------------------------------------------------- Bloques

  static String _unir(List<_Bloque> bloques) {
    final salida = StringBuffer();
    for (final (i, bloque) in bloques.indexed) {
      if (i > 0) {
        final juntas =
            bloque.clase == _Clase.linea &&
            bloques[i - 1].clase == _Clase.linea;
        salida.write(juntas ? '\n' : '\n\n');
      }
      salida.write(bloque.texto);
    }
    // Una línea vacía de un correo ya separa: no hacen falta más.
    return salida.toString().replaceAll(RegExp(r'\n{3,}'), '\n\n');
  }

  /// Los bloques de [nodos]. El texto suelto entre ellos forma los suyos, de
  /// la clase [suelto].
  List<_Bloque> _bloques(
    Iterable<dom.Node> nodos,
    _Formato formato, {
    _Clase suelto = _Clase.parrafo,
  }) {
    final salida = <_Bloque>[];
    var linea = <_Trozo>[];
    void volcar() {
      final texto = _parrafo(linea);
      if (texto.isNotEmpty) salida.add((clase: suelto, texto: texto));
      linea = [];
    }

    final pendientes = nodos.toList();
    for (var i = 0; i < pendientes.length; i++) {
      final nodo = pendientes[i];
      if (nodo is! dom.Element) {
        if (nodo is dom.Text) _enLinea(nodo, formato, linea);
        continue;
      }
      if (_oculto(nodo)) continue;
      if (!_deBloque.contains(nodo.localName) && !_tieneBloques(nodo)) {
        _enLinea(nodo, formato, linea);
        continue;
      }
      volcar();
      if (_nivelWord(nodo) != null) {
        // Word no agrupa los elementos de una lista: son párrafos seguidos.
        final elementos = <dom.Element>[];
        for (; i < pendientes.length; i++) {
          final hermano = pendientes[i];
          if (hermano is dom.Element && _nivelWord(hermano) != null) {
            elementos.add(hermano);
          } else if (hermano is dom.Element ||
              (hermano.text ?? '').trim().isNotEmpty) {
            break;
          }
        }
        i--;
        salida.add(_listaWord(elementos, formato));
        continue;
      }
      salida.addAll(_bloque(nodo, formato));
    }
    volcar();
    return salida;
  }

  List<_Bloque> _bloque(dom.Element elemento, _Formato formato) {
    final etiqueta = elemento.localName!;
    switch (etiqueta) {
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        return _titulo(elemento, int.parse(etiqueta[1]), formato);
      case 'hr':
        _conFormato = true;
        return [(clase: _Clase.otro, texto: '---')];
      case 'pre':
        return _codigo(elemento);
      case 'blockquote':
        final dentro = _unir(_bloques(elemento.nodes, formato));
        if (dentro.isEmpty) return const [];
        _conFormato = true;
        return [
          (
            clase: _Clase.otro,
            texto: dentro
                .split('\n')
                .map((linea) => linea.isEmpty ? '>' : '> $linea')
                .join('\n'),
          ),
        ];
      case 'ul' || 'ol':
        final texto = _lista(elemento, formato);
        return texto.isEmpty ? const [] : [(clase: _Clase.lista, texto: texto)];
      case 'table':
        return _tabla(elemento, formato);
    }
    if (elemento.className.contains('MsoTitle')) {
      return _titulo(elemento, 1, formato);
    }
    final propio = _formato(elemento, formato);
    // Un `<div>` sin párrafos es una línea; vacío, una en blanco.
    final suelto =
        const {'div', 'dt', 'dd', 'summary'}.contains(etiqueta) &&
            !_tieneBloques(elemento)
        ? _Clase.linea
        : _Clase.parrafo;
    final dentro = _bloques(elemento.nodes, propio, suelto: suelto);
    return dentro.isEmpty && suelto == _Clase.linea
        ? const [(clase: _Clase.linea, texto: '')]
        : dentro;
  }

  List<_Bloque> _titulo(dom.Element elemento, int nivel, _Formato formato) {
    final trozos = <_Trozo>[];
    for (final nodo in elemento.nodes) {
      _enLinea(nodo, _formato(elemento, formato), trozos);
    }
    // Un título ya va en negrita y ocupa una sola línea.
    final texto = _parrafo([
      for (final trozo in trozos)
        (
          texto: trozo.texto.replaceAll('\n', ' '),
          formato: trozo.formato.con(negrita: false),
          literal: trozo.literal,
        ),
    ], alPrincipio: false);
    if (texto.isEmpty) return const [];
    _conFormato = true;
    return [(clase: _Clase.otro, texto: '${'#' * nivel} $texto')];
  }

  List<_Bloque> _codigo(dom.Element elemento) {
    final salida = StringBuffer();
    void recorrer(dom.Node nodo) {
      if (nodo is dom.Text) {
        salida.write(nodo.data);
      } else if (nodo is dom.Element) {
        if (nodo.localName == 'br') salida.write('\n');
        nodo.nodes.forEach(recorrer);
      }
    }

    recorrer(elemento);
    final codigo = salida
        .toString()
        .replaceAll(RegExp(r'\r\n?'), '\n')
        .replaceAll('\u00A0', ' ')
        .replaceFirst(RegExp(r'^\n'), '')
        .trimRight();
    if (codigo.trim().isEmpty) return const [];
    _conFormato = true;
    final clases = [
      elemento.className,
      ...elemento.querySelectorAll('code').map((codigo) => codigo.className),
      elemento.parent?.className ?? '',
    ].join(' ');
    final lenguaje =
        RegExp(r'(?:language|lang|highlight-source)-([\w+#-]+)')
            .firstMatch(clases)?[1] ??
        '';
    final valla = _comillas(codigo, 3);
    return [(clase: _Clase.otro, texto: '$valla$lenguaje\n$codigo\n$valla')];
  }

  /// Comillas invertidas que no se confunden con las de [codigo].
  static String _comillas(String codigo, int minimo) {
    var largo = minimo;
    for (final m in RegExp('`+').allMatches(codigo)) {
      if (m.end - m.start >= largo) largo = m.end - m.start + 1;
    }
    return '`' * largo;
  }

  // ----------------------------------------------------------------- Listas

  String _lista(dom.Element lista, _Formato formato) {
    final ordenada = lista.localName == 'ol';
    var numero = int.tryParse(lista.attributes['start'] ?? '') ?? 1;
    final salida = <String>[];
    var sangria = 2;
    for (final hijo in lista.children) {
      if (_oculto(hijo)) continue;
      if (hijo.localName == 'ul' || hijo.localName == 'ol') {
        // Una lista dentro de otra sin su elemento: cuelga del anterior.
        final dentro = _lista(hijo, formato);
        if (dentro.isNotEmpty) salida.add(_sangrar(dentro, sangria));
        continue;
      }
      final marca = ordenada ? '${numero++}. ' : '- ';
      sangria = marca.length;
      final casilla = _casilla(hijo);
      final bloques = _bloques(
        hijo.nodes,
        _formato(hijo, formato),
        suelto: _Clase.linea,
      );
      final texto = _elemento(bloques);
      if (texto.isEmpty && casilla == null) continue;
      _conFormato = true;
      salida.add(
        '$marca${casilla == null ? '' : '[${casilla ? 'x' : ' '}] '}'
        '${_sangrar(texto, sangria).trimLeft()}',
      );
    }
    return salida.join('\n');
  }

  static String _elemento(List<_Bloque> bloques) {
    final salida = StringBuffer();
    for (final (i, bloque) in bloques.indexed) {
      if (i > 0) {
        final junto =
            bloque.clase == _Clase.lista || bloque.clase == _Clase.linea;
        salida.write(junto ? '\n' : '\n\n');
      }
      salida.write(bloque.texto);
    }
    return salida.toString();
  }

  static String _sangrar(String texto, int ancho) => texto
      .split('\n')
      .map((linea) => linea.isEmpty ? linea : '${' ' * ancho}$linea')
      .join('\n');

  /// Si el elemento es una tarea, si está hecha.
  static bool? _casilla(dom.Element elemento) {
    if (elemento.attributes['role'] == 'checkbox') {
      return elemento.attributes['aria-checked'] == 'true';
    }
    dom.Element? buscar(dom.Element dentro) {
      for (final hijo in dentro.children) {
        if (const {'ul', 'ol'}.contains(hijo.localName)) continue;
        if (hijo.localName == 'input' &&
            hijo.attributes['type']?.toLowerCase() == 'checkbox') {
          return hijo;
        }
        if (buscar(hijo) case final hallada?) return hallada;
      }
      return null;
    }

    return buscar(elemento)?.attributes.containsKey('checked');
  }

  static final _listaDeWord = RegExp(r'mso-list:\s*\S+\s+level(\d+)');

  /// El nivel del párrafo en una lista de Word; nulo si no es de una.
  static int? _nivelWord(dom.Element elemento) {
    if (elemento.localName != 'p') return null;
    final hallado = _listaDeWord.firstMatch(elemento.attributes['style'] ?? '');
    return hallado == null ? null : int.parse(hallado[1]!);
  }

  _Bloque _listaWord(List<dom.Element> elementos, _Formato formato) {
    _conFormato = true;
    final primero = elementos.map(_nivelWord).nonNulls.reduce(math.min);
    // El ancho de la marca y el número en cada nivel abierto.
    final abiertos = <({int ancho, int numero})>[];
    final salida = <String>[];
    for (final elemento in elementos) {
      final nivel = math.min(_nivelWord(elemento)! - primero, abiertos.length);
      final signo = elemento
          .querySelectorAll('span')
          .where(
            (span) =>
                (span.attributes['style'] ?? '').contains('mso-list:Ignore'),
          )
          .map((span) => span.text.replaceAll('\u00A0', ' ').trim())
          .firstOrNull;
      final ordenada = RegExp(r'^\(?[\dA-Za-z]{1,4}[.)]$')
          .hasMatch(signo ?? '');
      final numero = !ordenada
          ? 0
          : nivel < abiertos.length
          ? abiertos[nivel].numero + 1
          : int.tryParse(signo!.replaceAll(RegExp(r'\D'), '')) ?? 1;
      final marca = ordenada ? '$numero. ' : '- ';
      abiertos
        ..removeRange(nivel, abiertos.length)
        ..add((ancho: marca.length, numero: numero));
      final sangria = abiertos
          .take(nivel)
          .fold(0, (total, abierto) => total + abierto.ancho);
      final texto = _elemento(
        _bloques(elemento.nodes, formato, suelto: _Clase.linea),
      );
      salida.add(
        _sangrar('$marca${_sangrar(texto, marca.length).trimLeft()}', sangria),
      );
    }
    return (clase: _Clase.lista, texto: salida.join('\n'));
  }

  // ----------------------------------------------------------------- Tablas

  List<_Bloque> _tabla(dom.Element tabla, _Formato formato) {
    // Las que solo colocan cosas en la página no son tablas de datos.
    if (tabla.querySelector('table') != null ||
        tabla.attributes['role'] == 'presentation') {
      return [
        for (final celda in _filasDe(tabla).expand((fila) => fila))
          ..._bloques(celda.nodes, formato),
      ];
    }
    final filas = <List<String?>>[];
    final alineaciones = <int, Set<String>>{};
    List<String?> fila(int indice) {
      while (filas.length <= indice) {
        filas.add([]);
      }
      return filas[indice];
    }

    void poner(int f, int c, String texto) {
      final celdas = fila(f);
      while (celdas.length <= c) {
        celdas.add(null);
      }
      celdas[c] = texto;
    }

    for (final (f, celdas) in _filasDe(tabla).indexed) {
      var c = 0;
      fila(f);
      for (final celda in celdas) {
        // El sitio que ocupa una celda alta de una fila anterior.
        while (c < filas[f].length && filas[f][c] != null) {
          c++;
        }
        final texto = _celda(celda, formato);
        int abarca(String atributo) =>
            (int.tryParse(celda.attributes[atributo] ?? '') ?? 1).clamp(1, 100);
        final (ancho, alto) = (abarca('colspan'), abarca('rowspan'));
        if (texto.isNotEmpty) {
          (alineaciones[c] ??= {}).add(
            _estilo(celda)['text-align'] ??
                celda.attributes['align']?.toLowerCase() ??
                '',
          );
        }
        for (var y = 0; y < alto; y++) {
          for (var x = 0; x < ancho; x++) {
            poner(f + y, c + x, x == 0 && y == 0 ? texto : '');
          }
        }
        c += ancho;
      }
    }
    bool vacia(List<String?> fila) =>
        fila.every((celda) => celda == null || celda.isEmpty);
    filas.removeWhere(vacia);
    var columnas = filas.fold(0, (n, fila) => math.max(n, fila.length));
    // Las hojas de cálculo copian a veces columnas vacías al final.
    while (columnas > 0 &&
        filas.every(
          (fila) => fila.length < columnas || (fila[columnas - 1] ?? '') == '',
        )) {
      columnas--;
    }
    if (columnas == 0) return const [];
    if (columnas == 1 && filas.length == 1) {
      return [(clase: _Clase.parrafo, texto: filas.single.first!)];
    }
    _conFormato = true;
    String escribir(List<String?> fila) =>
        '| ${[for (var c = 0; c < columnas; c++) c < fila.length ? fila[c] ?? '' : ''].join(' | ')} |';
    return [
      (
        clase: _Clase.otro,
        texto: [
          escribir(filas.first),
          escribir([
            for (var c = 0; c < columnas; c++)
              // Solo si coinciden todas las celdas de la columna.
              switch (alineaciones[c]?.length == 1
                  ? alineaciones[c]!.single
                  : '') {
                'center' => ':-:',
                'right' || 'end' => '--:',
                _ => '---',
              },
          ]),
          ...filas.skip(1).map(escribir),
        ].join('\n'),
      ),
    ];
  }

  /// Las celdas de cada fila de [tabla], sin entrar en las de dentro.
  static List<List<dom.Element>> _filasDe(dom.Element tabla) => [
    for (final hijo in tabla.children)
      if (hijo.localName == 'tr')
        [
          for (final celda in hijo.children)
            if (celda.localName == 'td' || celda.localName == 'th') celda,
        ]
      else if (const {'thead', 'tbody', 'tfoot'}.contains(hijo.localName))
        ..._filasDe(hijo),
  ];

  /// Una celda ocupa una línea: sus párrafos y saltos se separan con `<br>`.
  String _celda(dom.Element celda, _Formato formato) {
    final cabecera = celda.localName == 'th';
    final trozos = <_Trozo>[];
    void recorrer(dom.Node nodo, _Formato formato) {
      if (nodo is dom.Element) {
        if (_oculto(nodo)) return;
        if (_deBloque.contains(nodo.localName) || _tieneBloques(nodo)) {
          void salto() {
            if (trozos.isNotEmpty && !trozos.last.texto.endsWith('\n')) {
              trozos.add(_salto);
            }
          }

          salto();
          for (final hijo in nodo.nodes) {
            recorrer(hijo, _formato(nodo, formato));
          }
          salto();
          return;
        }
      }
      _enLinea(nodo, formato, trozos);
    }

    for (final nodo in celda.nodes) {
      recorrer(nodo, _formato(celda, formato));
    }
    return _parrafo([
      for (final trozo in trozos)
        cabecera
            ? (
                texto: trozo.texto,
                formato: trozo.formato.con(negrita: false),
                literal: trozo.literal,
              )
            : trozo,
    ], alPrincipio: false).replaceAll('|', r'\|').replaceAll('\n', '<br>');
  }

  // ------------------------------------------------------------------ Texto

  static const _Trozo _salto = (
    texto: '\n',
    formato: _Formato(),
    literal: false,
  );

  void _enLinea(dom.Node nodo, _Formato formato, List<_Trozo> salida) {
    if (nodo is dom.Text) {
      // El espacio de no separación es, casi siempre, un espacio más.
      final texto = nodo.data.replaceAll(RegExp(r'[ \t\r\n\f\u00A0]+'), ' ');
      if (texto.isNotEmpty) {
        salida.add((texto: texto, formato: formato, literal: false));
      }
      return;
    }
    if (nodo is! dom.Element || _oculto(nodo)) return;
    switch (nodo.localName) {
      case 'br':
        salida.add(_salto);
        return;
      case 'img':
        final origen = _direccion(nodo.attributes['src']);
        // Las de un punto no se ven: solo sirven para contar visitas.
        final medidas = [nodo.attributes['width'], nodo.attributes['height']];
        if (origen == null ||
            origen.startsWith('mailto:') ||
            medidas.any((medida) => medida == '1' || medida == '0')) {
          return;
        }
        _conFormato = true;
        final alternativo = (nodo.attributes['alt'] ?? '')
            .replaceAll(RegExp(r'[\[\]\\\s]+'), ' ')
            .trim();
        salida.add((
          texto: '![$alternativo]($origen)',
          formato: const _Formato(),
          literal: true,
        ));
        return;
    }
    final propio = _formato(nodo, formato);
    for (final hijo in nodo.nodes) {
      _enLinea(hijo, propio, salida);
    }
  }

  static final _letra = RegExp(r'[\p{L}\p{N}]', unicode: true);
  static final _signo = RegExp(r'[^\p{L}\p{N}\s]', unicode: true);

  /// El Markdown de una sucesión de trozos: junta los que tienen el mismo
  /// formato, saca de las marcas los espacios y escapa lo que se leería como
  /// Markdown sin serlo. [alPrincipio] dice si empieza una línea.
  String _parrafo(List<_Trozo> trozos, {bool alPrincipio = true}) {
    final partes = _repartir(trozos);
    if (partes.isEmpty) return '';
    final salida = StringBuffer();
    // Lo que se escribió para abrir cada marca, para cerrarla igual.
    final abiertas = <(_Marca, String)>[];
    String cierre(_Marca marca, String apertura, _Formato formato) =>
        switch (marca) {
          _Marca.enlace => '](${formato.enlace})',
          _Marca.subrayado => '</u>',
          _ => apertura,
        };
    var anterior = const _Formato();
    var ultimo = '';
    void escribir(String texto) {
      if (texto.isEmpty) return;
      salida.write(texto);
      ultimo = texto[texto.length - 1];
    }

    void cambiar(_Formato formato, String siguiente) {
      final quiere = formato.marcas;
      // Siguen abiertas las de fuera que aún valen; el código, solo si nada
      // cambia, porque dentro de él no hay formato.
      final cambia = formato != anterior;
      var iguales = 0;
      while (iguales < abiertas.length) {
        final marca = abiertas[iguales].$1;
        if (!quiere.contains(marca) ||
            marca == _Marca.enlace && formato.enlace != anterior.enlace ||
            marca == _Marca.codigo && cambia) {
          break;
        }
        iguales++;
      }
      while (abiertas.length > iguales) {
        final (marca, apertura) = abiertas.removeLast();
        escribir(cierre(marca, apertura, anterior));
      }
      final siguen = {for (final (marca, _) in abiertas) marca};
      final previo = ultimo;
      for (final marca in quiere.where((m) => !siguen.contains(m))) {
        final apertura = switch (marca) {
          _Marca.enlace => '[',
          _Marca.negrita => '**',
          // Dos asteriscos seguidos de otro que abre se leerían juntos.
          _Marca.cursiva => previo == '*' ? '_' : '*',
          _Marca.tachado => '~~',
          _Marca.resaltado => '==',
          _Marca.subrayado => '<u>',
          _Marca.codigo => _comillas(siguiente, 1),
        };
        abiertas.add((marca, apertura));
        escribir(apertura);
        _conFormato = true;
      }
      anterior = formato;
    }

    var principio = alPrincipio;
    for (final parte in partes) {
      // Una dirección que es su propio enlace se escribe sola.
      if (parte.formato.enlace case final enlace?
          when parte.texto == enlace &&
              abiertas.every((abierta) => abierta.$1 != _Marca.enlace)) {
        cambiar(const _Formato(), '');
        escribir(enlace);
        principio = false;
        continue;
      }
      cambiar(parte.formato, parte.texto);
      if (parte.literal) {
        escribir(parte.texto);
      } else if (parte.formato.codigo) {
        final codigo = parte.texto.replaceAll('\n', ' ');
        // Una comilla en el borde se separa de las que lo rodean.
        final hueco = codigo.startsWith('`') || codigo.endsWith('`') ? ' ' : '';
        escribir('$hueco$codigo$hueco');
      } else {
        escribir(
          _escapar(
            parte.texto,
            alPrincipio: principio && parte.formato.ninguno,
            enEnlace: parte.formato.enlace != null,
          ),
        );
      }
      principio = parte.texto.endsWith('\n') && alPrincipio;
    }
    cambiar(const _Formato(), '');
    return salida.toString();
  }

  static List<_Trozo> _repartir(List<_Trozo> trozos) {
    // Cada trozo se parte en espacios y texto: las marcas no pueden tocar un
    // espacio por dentro.
    final piezas = <_Trozo>[];
    for (final trozo in trozos) {
      if (trozo.literal) {
        piezas.add(trozo);
        continue;
      }
      for (final m in RegExp(r'\n|[^\S\n]+|\S+').allMatches(trozo.texto)) {
        final texto = m[0]!;
        final blanco = texto.trim().isEmpty;
        final previa = piezas.lastOrNull;
        if (blanco && (previa == null || previa.texto == '\n')) {
          // Ni espacios ni líneas vacías al empezar.
          if (texto != '\n' || previa == null) continue;
        }
        if (texto == '\n' && previa?.texto == ' ') piezas.removeLast();
        if (blanco && texto != '\n' && previa?.texto == ' ') continue;
        piezas.add((
          texto: blanco && texto != '\n' ? ' ' : texto,
          formato: texto == '\n' ? const _Formato() : trozo.formato,
          literal: false,
        ));
      }
    }
    while (piezas.isNotEmpty && piezas.last.texto.trim().isEmpty) {
      piezas.removeLast();
    }
    // Un espacio lleva el formato que comparten los textos de sus lados.
    for (var i = 1; i < piezas.length - 1; i++) {
      if (piezas[i].texto != ' ') continue;
      piezas[i] = (
        texto: ' ',
        formato: piezas[i - 1].formato.comun(piezas[i + 1].formato),
        literal: false,
      );
    }
    final juntas = <_Trozo>[];
    void juntar(_Trozo pieza) {
      final previa = juntas.lastOrNull;
      if (previa != null &&
          !previa.literal &&
          !pieza.literal &&
          previa.formato == pieza.formato) {
        juntas.last = (
          texto: '${previa.texto}${pieza.texto}',
          formato: previa.formato,
          literal: false,
        );
      } else if (pieza.texto.isNotEmpty) {
        juntas.add(pieza);
      }
    }

    piezas.forEach(juntar);
    // «**Nota:**texto» no cierra la negrita: entre un signo y una letra las
    // marcas no valen. El signo sale fuera, «**Nota**:texto».
    final salida = <_Trozo>[];
    for (var i = 0; i < juntas.length; i++) {
      final pieza = juntas[i];
      final previa = i > 0 ? juntas[i - 1] : null;
      final siguiente = i + 1 < juntas.length ? juntas[i + 1] : null;
      bool cambia(_Trozo? otra) =>
          otra != null &&
          pieza.formato.marcas.any(
            (marca) => marca.pegada && !otra.formato.marcas.contains(marca),
          );
      var texto = pieza.texto;
      var (antes, despues) = ('', '');
      if (!pieza.literal && !pieza.formato.codigo) {
        if (cambia(siguiente) && siguiente!.texto.startsWith(_letra)) {
          while (texto.isNotEmpty &&
              _signo.hasMatch(texto.substring(texto.length - 1))) {
            despues = texto[texto.length - 1] + despues;
            texto = texto.substring(0, texto.length - 1);
          }
        }
        if (cambia(previa) &&
            previa!.texto.isNotEmpty &&
            _letra.hasMatch(previa.texto.substring(previa.texto.length - 1))) {
          while (texto.isNotEmpty && _signo.matchAsPrefix(texto) != null) {
            antes += texto[0];
            texto = texto.substring(1);
          }
        }
      }
      for (final (parte, formato) in [
        (
          antes,
          previa == null ? pieza.formato : pieza.formato.comun(previa.formato),
        ),
        (texto, pieza.formato),
        (
          despues,
          siguiente == null
              ? pieza.formato
              : pieza.formato.comun(siguiente.formato),
        ),
      ]) {
        if (parte.isNotEmpty) {
          salida.add((texto: parte, formato: formato, literal: pieza.literal));
        }
      }
    }
    return salida;
  }

  /// Protege lo que Markdown leería como formato. Solo donde haría algo: en
  /// una nota se lee mejor «2 * 3» que «2 \* 3».
  static String _escapar(
    String texto, {
    required bool alPrincipio,
    bool enEnlace = false,
  }) {
    var salida = texto
        .replaceAllMapped(RegExp(r'\\(?=[!-/:-@\[-`{-~])'), (m) => r'\\')
        .replaceAll('`', r'\`')
        // Un asterisco o un guion bajo entre espacios no abre nada.
        .replaceAllMapped(RegExp(r'(?<=\S)\*|\*(?=\S)'), (m) => r'\*')
        .replaceAllMapped(
          RegExp(
            r'(?<![\p{L}\p{N}])_(?=\S)|(?<=\S)_(?![\p{L}\p{N}])',
            unicode: true,
          ),
          (m) => r'\_',
        )
        .replaceAllMapped(RegExp(r'~~|==(?=\S)'), (m) {
          final signo = m[0]![0];
          return '\\$signo\\$signo';
        })
        .replaceAll('[[', r'\[\[')
        .replaceAll('](', r'\](')
        .replaceAll('[^', r'\[^')
        .replaceAllMapped(
          RegExp(r'<(?=/?(?:u|br)\b|!--|[a-z]+:|\S+@)', caseSensitive: false),
          (m) => r'\<',
        );
    if (enEnlace) {
      salida = salida.replaceAllMapped(
        RegExp(r'(?<!\\)[\[\]]'),
        (m) => '\\${m[0]}',
      );
    }
    final lineas = salida.split('\n');
    return [
      for (final (i, linea) in lineas.indexed)
        i > 0 || alPrincipio ? _escaparPrincipio(linea) : linea,
    ].join('\n');
  }

  static String _escaparPrincipio(String linea) => linea
      .replaceFirstMapped(
        RegExp(r'^(#{1,6}(?=\s|$)|>|[-+](?=\s|$)|[-=]+\s*$|~{3,})'),
        (m) => '\\${m[0]}',
      )
      .replaceFirstMapped(
        RegExp(r'^(\d{1,9})([.)])(?=\s|$)'),
        (m) => '${m[1]}\\${m[2]}',
      );
}
