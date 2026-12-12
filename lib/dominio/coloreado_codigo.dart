/// Qué es cada trozo de un bloque de código, para darle color al leerlo.
enum TipoFicha {
  texto,
  palabraClave,
  literal,
  cadena,
  numero,
  comentario,
  funcion,
  tipo,
  propiedad,
  etiqueta,
}

typedef Ficha = ({String texto, TipoFicha tipo});

/// Cómo se escribe un lenguaje, lo justo para colorearlo: palabras clave,
/// comentarios y cadenas. No es un analizador: se equivoca en casos raros,
/// pero no pierde ni cambia ningún carácter.
class _Lenguaje {
  const _Lenguaje({
    this.claves = const {},
    this.literales = const {'true', 'false', 'null'},
    this.linea = const ['//'],
    this.bloque = const [('/*', '*/')],
    this.comillas = const ['"', "'"],
    this.triples = false,
    this.sinMayusculas = false,
    this.variables = false,
    this.tiposConMayuscula = true,
  });

  final Set<String> claves;
  final Set<String> literales;
  final List<String> linea;
  final List<(String, String)> bloque;
  final List<String> comillas;

  /// Cadenas de tres comillas, como en Python.
  final bool triples;

  /// SQL no distingue mayúsculas en sus palabras clave.
  final bool sinMayusculas;

  /// `$variable` y `${…}` del intérprete de órdenes.
  final bool variables;

  /// Un nombre que empieza por mayúscula es un tipo.
  final bool tiposConMayuscula;
}

const _comunesC = {
  'if',
  'else',
  'for',
  'while',
  'do',
  'switch',
  'case',
  'default',
  'break',
  'continue',
  'return',
  'goto',
  'sizeof',
  'typedef',
  'struct',
  'union',
  'enum',
  'const',
  'static',
  'extern',
  'void',
  'int',
  'char',
  'float',
  'double',
  'long',
  'short',
  'unsigned',
  'signed',
  'volatile',
  'inline',
  'auto',
  'register',
  'bool',
};

const _javascript = _Lenguaje(
  claves: {
    'var', 'let', 'const', 'function', 'return', 'if', 'else', 'for', 'while',
    'do', 'switch', 'case', 'default', 'break', 'continue', 'new', 'delete',
    'typeof', 'instanceof', 'in', 'of', 'class', 'extends', 'super', 'this',
    'import', 'export', 'from', 'as', 'async', 'await', 'yield', 'try',
    'catch', 'finally', 'throw', 'void', 'static', 'get', 'set', 'with',
    'debugger',
    // TypeScript
    'interface', 'type', 'enum', 'implements', 'private', 'public',
    'protected', 'readonly', 'declare', 'namespace', 'abstract', 'keyof',
    'satisfies', 'string', 'number', 'boolean', 'any', 'unknown', 'never',
  },
  literales: {'true', 'false', 'null', 'undefined', 'NaN', 'Infinity'},
  comillas: ['"', "'", '`'],
);

const _python = _Lenguaje(
  claves: {
    'def',
    'class',
    'return',
    'if',
    'elif',
    'else',
    'for',
    'while',
    'in',
    'not',
    'and',
    'or',
    'is',
    'import',
    'from',
    'as',
    'with',
    'try',
    'except',
    'finally',
    'raise',
    'pass',
    'break',
    'continue',
    'lambda',
    'yield',
    'global',
    'nonlocal',
    'del',
    'assert',
    'async',
    'await',
    'match',
    'case',
    'self',
  },
  literales: {'True', 'False', 'None'},
  linea: ['#'],
  bloque: [],
  triples: true,
);

const _dart = _Lenguaje(
  claves: {
    'abstract',
    'as',
    'assert',
    'async',
    'await',
    'base',
    'break',
    'case',
    'catch',
    'class',
    'const',
    'continue',
    'covariant',
    'default',
    'deferred',
    'do',
    'dynamic',
    'else',
    'enum',
    'export',
    'extends',
    'extension',
    'external',
    'factory',
    'final',
    'finally',
    'for',
    'get',
    'hide',
    'if',
    'implements',
    'import',
    'in',
    'interface',
    'is',
    'late',
    'library',
    'mixin',
    'new',
    'on',
    'operator',
    'part',
    'required',
    'rethrow',
    'return',
    'sealed',
    'set',
    'show',
    'static',
    'super',
    'switch',
    'sync',
    'this',
    'throw',
    'try',
    'typedef',
    'var',
    'void',
    'when',
    'while',
    'with',
    'yield',
    'int',
    'double',
    'num',
    'bool',
  },
  triples: true,
);

const _java = _Lenguaje(
  claves: {
    'abstract', 'assert', 'boolean', 'break', 'byte', 'case', 'catch',
    'char', 'class', 'const', 'continue', 'default', 'do', 'double', 'else',
    'enum', 'extends', 'final', 'finally', 'float', 'for', 'if',
    'implements', 'import', 'instanceof', 'int', 'interface', 'long',
    'native', 'new', 'package', 'private', 'protected', 'public', 'return',
    'short', 'static', 'super', 'switch', 'synchronized', 'this', 'throw',
    'throws', 'transient', 'try', 'void', 'volatile', 'while', 'var',
    'record', 'yield',
    // Kotlin
    'fun', 'val', 'when', 'is', 'in', 'object', 'companion', 'data',
    'sealed', 'override', 'open', 'internal', 'lateinit', 'suspend',
  },
);

const _c = _Lenguaje(
  claves: {
    ..._comunesC,
    // C++
    'class', 'namespace', 'using', 'template', 'typename', 'public',
    'private', 'protected', 'virtual', 'override', 'new', 'delete', 'this',
    'throw', 'try', 'catch', 'operator', 'friend', 'constexpr', 'nullptr',
    'include', 'define', 'ifdef', 'ifndef', 'endif', 'pragma',
  },
  literales: {'true', 'false', 'NULL', 'nullptr'},
);

const _csharp = _Lenguaje(
  claves: {
    'abstract',
    'as',
    'async',
    'await',
    'base',
    'bool',
    'break',
    'byte',
    'case',
    'catch',
    'char',
    'class',
    'const',
    'continue',
    'decimal',
    'default',
    'delegate',
    'do',
    'double',
    'else',
    'enum',
    'event',
    'explicit',
    'extern',
    'finally',
    'float',
    'for',
    'foreach',
    'get',
    'if',
    'implicit',
    'in',
    'int',
    'interface',
    'internal',
    'is',
    'lock',
    'long',
    'namespace',
    'new',
    'object',
    'out',
    'override',
    'params',
    'private',
    'protected',
    'public',
    'readonly',
    'record',
    'ref',
    'return',
    'sealed',
    'set',
    'static',
    'string',
    'struct',
    'switch',
    'this',
    'throw',
    'try',
    'typeof',
    'using',
    'var',
    'virtual',
    'void',
    'while',
  },
);

const _go = _Lenguaje(
  claves: {
    'break',
    'case',
    'chan',
    'const',
    'continue',
    'default',
    'defer',
    'else',
    'fallthrough',
    'for',
    'func',
    'go',
    'goto',
    'if',
    'import',
    'interface',
    'map',
    'package',
    'range',
    'return',
    'select',
    'struct',
    'switch',
    'type',
    'var',
    'string',
    'int',
    'bool',
    'error',
    'byte',
    'rune',
    'float64',
    'int64',
  },
  literales: {'true', 'false', 'nil', 'iota'},
  comillas: ['"', "'", '`'],
);

const _rust = _Lenguaje(
  claves: {
    'as',
    'async',
    'await',
    'break',
    'const',
    'continue',
    'crate',
    'dyn',
    'else',
    'enum',
    'extern',
    'fn',
    'for',
    'if',
    'impl',
    'in',
    'let',
    'loop',
    'match',
    'mod',
    'move',
    'mut',
    'pub',
    'ref',
    'return',
    'self',
    'Self',
    'static',
    'struct',
    'super',
    'trait',
    'type',
    'unsafe',
    'use',
    'where',
    'while',
    'i32',
    'i64',
    'u8',
    'u32',
    'u64',
    'usize',
    'f64',
    'bool',
    'str',
  },
  literales: {'true', 'false', 'None', 'Some', 'Ok', 'Err'},
  comillas: ['"'],
);

const _swift = _Lenguaje(
  claves: {
    'class',
    'struct',
    'enum',
    'protocol',
    'extension',
    'func',
    'let',
    'var',
    'if',
    'else',
    'guard',
    'switch',
    'case',
    'default',
    'for',
    'while',
    'repeat',
    'return',
    'break',
    'continue',
    'import',
    'in',
    'init',
    'self',
    'Self',
    'super',
    'throw',
    'throws',
    'try',
    'catch',
    'do',
    'async',
    'await',
    'private',
    'public',
    'internal',
    'static',
    'final',
    'override',
    'mutating',
    'some',
    'any',
    'where',
    'as',
    'is',
  },
  literales: {'true', 'false', 'nil'},
  comillas: ['"'],
  triples: true,
);

const _php = _Lenguaje(
  claves: {
    'abstract',
    'array',
    'as',
    'break',
    'case',
    'catch',
    'class',
    'const',
    'continue',
    'default',
    'do',
    'echo',
    'else',
    'elseif',
    'enum',
    'extends',
    'final',
    'finally',
    'fn',
    'for',
    'foreach',
    'function',
    'global',
    'if',
    'implements',
    'include',
    'interface',
    'match',
    'namespace',
    'new',
    'print',
    'private',
    'protected',
    'public',
    'readonly',
    'require',
    'return',
    'static',
    'switch',
    'throw',
    'trait',
    'try',
    'use',
    'while',
    'yield',
  },
  literales: {'true', 'false', 'null', 'TRUE', 'FALSE', 'NULL'},
  linea: ['//', '#'],
  variables: true,
);

const _ruby = _Lenguaje(
  claves: {
    'alias',
    'and',
    'begin',
    'break',
    'case',
    'class',
    'def',
    'do',
    'else',
    'elsif',
    'end',
    'ensure',
    'for',
    'if',
    'in',
    'module',
    'next',
    'not',
    'or',
    'redo',
    'rescue',
    'retry',
    'return',
    'self',
    'super',
    'then',
    'unless',
    'until',
    'when',
    'while',
    'yield',
    'require',
    'attr_accessor',
  },
  literales: {'true', 'false', 'nil'},
  linea: ['#'],
  bloque: [],
);

const _bash = _Lenguaje(
  claves: {
    'if',
    'then',
    'else',
    'elif',
    'fi',
    'for',
    'while',
    'until',
    'do',
    'done',
    'case',
    'esac',
    'in',
    'function',
    'return',
    'exit',
    'export',
    'local',
    'readonly',
    'echo',
    'cd',
    'source',
    'set',
    'unset',
    'shift',
    'sudo',
    'printf',
    'read',
    'test',
  },
  literales: {'true', 'false'},
  linea: ['#'],
  bloque: [],
  variables: true,
  tiposConMayuscula: false,
);

const _powershell = _Lenguaje(
  claves: {
    'if',
    'else',
    'elseif',
    'foreach',
    'for',
    'while',
    'do',
    'until',
    'switch',
    'function',
    'param',
    'return',
    'try',
    'catch',
    'finally',
    'throw',
    'break',
    'continue',
    'in',
    'begin',
    'process',
    'end',
  },
  literales: {r'$true', r'$false', r'$null'},
  linea: ['#'],
  bloque: [('<#', '#>')],
  variables: true,
);

const _sql = _Lenguaje(
  claves: {
    'select',
    'from',
    'where',
    'and',
    'or',
    'not',
    'insert',
    'into',
    'values',
    'update',
    'set',
    'delete',
    'create',
    'table',
    'drop',
    'alter',
    'add',
    'column',
    'index',
    'view',
    'join',
    'inner',
    'left',
    'right',
    'outer',
    'full',
    'on',
    'as',
    'group',
    'by',
    'order',
    'having',
    'limit',
    'offset',
    'distinct',
    'union',
    'all',
    'case',
    'when',
    'then',
    'else',
    'end',
    'in',
    'is',
    'like',
    'between',
    'exists',
    'primary',
    'key',
    'foreign',
    'references',
    'default',
    'unique',
    'asc',
    'desc',
    'with',
    'returning',
    'begin',
    'commit',
    'rollback',
    'transaction',
    'integer',
    'int',
    'text',
    'varchar',
    'boolean',
    'date',
    'timestamp',
    'count',
    'sum',
    'avg',
    'min',
    'max',
  },
  literales: {'true', 'false', 'null'},
  linea: ['--'],
  sinMayusculas: true,
  tiposConMayuscula: false,
);

const _json = _Lenguaje(linea: [], bloque: [], comillas: ['"']);

const _yaml = _Lenguaje(
  literales: {'true', 'false', 'null', 'yes', 'no', 'on', 'off', '~'},
  linea: ['#'],
  bloque: [],
  tiposConMayuscula: false,
);

const _css = _Lenguaje(
  literales: {'!important'},
  linea: [],
  tiposConMayuscula: false,
);

/// Los nombres con que se suele escribir cada lenguaje tras las comillas.
const _lenguajes = <String, _Lenguaje>{
  'javascript': _javascript,
  'js': _javascript,
  'jsx': _javascript,
  'mjs': _javascript,
  'cjs': _javascript,
  'typescript': _javascript,
  'ts': _javascript,
  'tsx': _javascript,
  'python': _python,
  'py': _python,
  'dart': _dart,
  'java': _java,
  'kotlin': _java,
  'kt': _java,
  'c': _c,
  'h': _c,
  'cpp': _c,
  'c++': _c,
  'cc': _c,
  'hpp': _c,
  'csharp': _csharp,
  'cs': _csharp,
  'c#': _csharp,
  'go': _go,
  'golang': _go,
  'rust': _rust,
  'rs': _rust,
  'swift': _swift,
  'php': _php,
  'ruby': _ruby,
  'rb': _ruby,
  'bash': _bash,
  'sh': _bash,
  'shell': _bash,
  'zsh': _bash,
  'console': _bash,
  'powershell': _powershell,
  'ps1': _powershell,
  'sql': _sql,
  'json': _json,
  'jsonc': _javascript,
  'yaml': _yaml,
  'yml': _yaml,
  'css': _css,
  'scss': _css,
  'less': _css,
};

const _marcado = {'html', 'xml', 'svg', 'xhtml', 'vue', 'plist'};

abstract final class ColoreadoCodigo {
  /// El lenguaje de un bloque tal como lo escribe Markdown: la primera
  /// palabra tras las comillas, en minúsculas.
  static String? lenguaje(String? clase) {
    if (clase == null) return null;
    final nombre = clase.startsWith('language-')
        ? clase.substring('language-'.length)
        : clase;
    final limpio = nombre.trim().split(RegExp(r'\s')).first.toLowerCase();
    return limpio.isEmpty ? null : limpio;
  }

  /// Si Notekat sabe dar color a [lenguaje].
  static bool conoce(String? lenguaje) =>
      lenguaje != null &&
      (_lenguajes.containsKey(lenguaje) || _marcado.contains(lenguaje));

  /// Los trozos de [codigo]; unidos, vuelven a dar el texto exacto. Sin un
  /// lenguaje conocido, todo es texto.
  static List<Ficha> fichas(String codigo, String? lenguaje) {
    if (lenguaje == null || codigo.isEmpty) {
      return [(texto: codigo, tipo: TipoFicha.texto)];
    }
    if (_marcado.contains(lenguaje)) return _Marcado(codigo).fichas();
    final reglas = _lenguajes[lenguaje];
    if (reglas == null) return [(texto: codigo, tipo: TipoFicha.texto)];
    return _Lector(codigo, reglas, lenguaje).fichas();
  }
}

final _identificador = RegExp(r'[A-Za-z_$@][A-Za-z0-9_$\-]*');
final _soloIdentificador = RegExp(r'[A-Za-z_@][A-Za-z0-9_]*');
final _numero = RegExp(
  r'(?:0[xX][0-9a-fA-F_]+|0[bB][01_]+|(?:\d[\d_]*\.?\d*|\.\d+)(?:[eE][+-]?\d+)?)[a-zA-Z%]*',
);
final _hueco = RegExp(r'[ \t]*');
final _variable = RegExp(
  r'\$(?:\{[^}\n]*\}|[A-Za-z_][A-Za-z0-9_]*|[0-9@#?*!$-])',
);
final _colorCss = RegExp(r'#[0-9a-fA-F]{3,8}\b');

class _Lector {
  _Lector(this.codigo, this.reglas, this.lenguaje);
  final String codigo;
  final _Lenguaje reglas;
  final String lenguaje;
  final _fichas = <Ficha>[];
  final _texto = StringBuffer();
  var _i = 0;

  bool get _css =>
      lenguaje == 'css' || lenguaje == 'scss' || lenguaje == 'less';
  bool get _json => lenguaje == 'json';
  bool get _yaml => lenguaje == 'yaml' || lenguaje == 'yml';

  void _anadir(String texto, TipoFicha tipo) {
    if (texto.isEmpty) return;
    if (tipo == TipoFicha.texto) {
      _texto.write(texto);
      return;
    }
    _soltarTexto();
    _fichas.add((texto: texto, tipo: tipo));
  }

  void _soltarTexto() {
    if (_texto.isEmpty) return;
    _fichas.add((texto: _texto.toString(), tipo: TipoFicha.texto));
    _texto.clear();
  }

  bool _empieza(String marca) => codigo.startsWith(marca, _i);

  /// Hasta [fin] incluido, o hasta el final si no se cierra.
  void _hasta(String fin, TipoFicha tipo, {int desde = 0}) {
    final cierre = codigo.indexOf(fin, _i + desde);
    final hasta = cierre < 0 ? codigo.length : cierre + fin.length;
    _anadir(codigo.substring(_i, hasta), tipo);
    _i = hasta;
  }

  void _cadena(String comilla) {
    final inicio = _i;
    _i += comilla.length;
    while (_i < codigo.length) {
      final c = codigo[_i];
      if (c == '\\') {
        _i += 2;
        continue;
      }
      if (codigo.startsWith(comilla, _i)) {
        _i += comilla.length;
        break;
      }
      // Una cadena de una comilla no pasa de línea.
      if (c == '\n' && comilla.length == 1 && comilla != '`') break;
      _i++;
    }
    _i = _i.clamp(0, codigo.length);
    final texto = codigo.substring(inicio, _i);
    // En JSON y YAML, una cadena seguida de «:» es una clave.
    final despues = _hueco.matchAsPrefix(codigo, _i)?.end ?? _i;
    final clave = (_json || _yaml) && codigo.startsWith(':', despues);
    _anadir(texto, clave ? TipoFicha.propiedad : TipoFicha.cadena);
  }

  bool _principioDeLinea() {
    for (var j = _i - 1; j >= 0; j--) {
      final c = codigo[j];
      if (c == '\n') return true;
      if (c != ' ' && c != '\t' && c != '-') return false;
    }
    return true;
  }

  List<Ficha> fichas() {
    while (_i < codigo.length) {
      final c = codigo[_i];
      // Comentarios.
      final bloque = reglas.bloque.where((b) => _empieza(b.$1)).firstOrNull;
      if (bloque != null) {
        _hasta(bloque.$2, TipoFicha.comentario, desde: bloque.$1.length);
        continue;
      }
      final linea = reglas.linea.where(_empieza).firstOrNull;
      // En la orden de un intérprete, «#» dentro de una palabra no comenta.
      if (linea != null &&
          !(linea == '#' &&
              _i > 0 &&
              !RegExp(r'\s').hasMatch(codigo[_i - 1]) &&
              reglas.variables)) {
        final salto = codigo.indexOf('\n', _i);
        final fin = salto < 0 ? codigo.length : salto;
        _anadir(codigo.substring(_i, fin), TipoFicha.comentario);
        _i = fin;
        continue;
      }
      // Cadenas.
      if (reglas.triples) {
        final triple = ['"""', "'''"].where(_empieza).firstOrNull;
        if (triple != null) {
          _hasta(triple, TipoFicha.cadena, desde: 3);
          continue;
        }
      }
      if (reglas.comillas.contains(c)) {
        // En YAML, el apóstrofo de «it's» no abre una cadena.
        if (!(c == "'" && _i > 0 && RegExp(r'\w').hasMatch(codigo[_i - 1]))) {
          _cadena(c);
          continue;
        }
      }
      if (reglas.variables && c == r'$') {
        final variable = _variable.matchAsPrefix(codigo, _i);
        if (variable != null) {
          final texto = variable[0]!;
          _anadir(
            texto,
            reglas.literales.contains(texto)
                ? TipoFicha.literal
                : TipoFicha.tipo,
          );
          _i = variable.end;
          continue;
        }
      }
      if (_css && c == '#') {
        final color = _colorCss.matchAsPrefix(codigo, _i);
        if (color != null) {
          _anadir(color[0]!, TipoFicha.numero);
          _i = color.end;
          continue;
        }
      }
      if (_css && c == '@') {
        final regla = _identificador.matchAsPrefix(codigo, _i);
        if (regla != null) {
          _anadir(regla[0]!, TipoFicha.palabraClave);
          _i = regla.end;
          continue;
        }
      }
      if (_css && c == '!' && _empieza('!important')) {
        _anadir('!important', TipoFicha.palabraClave);
        _i += '!important'.length;
        continue;
      }
      // Números, que no estén pegados a una palabra.
      final anterior = _i == 0 ? '' : codigo[_i - 1];
      if (RegExp(r'[0-9.]').hasMatch(c) &&
          !RegExp(r'[A-Za-z0-9_$]').hasMatch(anterior)) {
        final numero = _numero.matchAsPrefix(codigo, _i);
        if (numero != null && RegExp(r'\d').hasMatch(numero[0]!)) {
          _anadir(numero[0]!, TipoFicha.numero);
          _i = numero.end;
          continue;
        }
      }
      // Palabras.
      final palabra = (_css || _yaml ? _identificador : _soloIdentificador)
          .matchAsPrefix(codigo, _i);
      if (palabra != null && !RegExp(r'[A-Za-z0-9_$]').hasMatch(anterior)) {
        _palabra(palabra[0]!);
        _i = palabra.end;
        continue;
      }
      _anadir(c, TipoFicha.texto);
      _i++;
    }
    _soltarTexto();
    return _fichas;
  }

  void _palabra(String palabra) {
    final despues = _hueco.matchAsPrefix(codigo, _i + palabra.length)!.end;
    final siguiente = despues < codigo.length ? codigo[despues] : '';
    final comparable = reglas.sinMayusculas ? palabra.toLowerCase() : palabra;
    if (_css) {
      // `color: red`: la propiedad antes de los dos puntos.
      if (siguiente == ':' && !_dentroDeSelector()) {
        _anadir(palabra, TipoFicha.propiedad);
      } else if (siguiente == '(') {
        _anadir(palabra, TipoFicha.funcion);
      } else {
        _anadir(palabra, TipoFicha.texto);
      }
      return;
    }
    if (_yaml) {
      final clave = siguiente == ':' && _principioDeLinea();
      _anadir(
        palabra,
        clave
            ? TipoFicha.propiedad
            : reglas.literales.contains(palabra.toLowerCase())
            ? TipoFicha.literal
            : TipoFicha.texto,
      );
      return;
    }
    final TipoFicha tipo;
    if (reglas.literales.contains(comparable)) {
      tipo = TipoFicha.literal;
    } else if (reglas.claves.contains(comparable)) {
      tipo = TipoFicha.palabraClave;
    } else if (siguiente == '(') {
      tipo = TipoFicha.funcion;
    } else if (reglas.tiposConMayuscula &&
        RegExp(r'^[A-Z][a-z0-9]').hasMatch(palabra)) {
      tipo = TipoFicha.tipo;
    } else {
      tipo = TipoFicha.texto;
    }
    _anadir(palabra, tipo);
  }

  /// En CSS, `a:hover` es un selector y no una propiedad: está fuera de las
  /// llaves.
  bool _dentroDeSelector() {
    final abre = codigo.lastIndexOf('{', _i);
    final cierra = codigo.lastIndexOf('}', _i);
    return abre <= cierra;
  }
}

/// HTML y XML: etiquetas, atributos, valores y comentarios.
class _Marcado {
  _Marcado(this.codigo);
  final String codigo;

  static final _comentario = RegExp(r'<!--[\s\S]*?(?:-->|$)');
  static final _etiqueta = RegExp(r'</?[A-Za-z][\w:.-]*|<!DOCTYPE|<\?\w+');
  static final _atributo = RegExp(r'[A-Za-z_:@][\w:.\-]*');
  static final _valor = RegExp(r'''"[^"]*"?|'[^']*'?''');
  static final _cierre = RegExp(r'/?>|\?>');
  static final _entidad = RegExp(r'&[#\w]+;');

  List<Ficha> fichas() {
    final fichas = <Ficha>[];
    final texto = StringBuffer();
    void anadir(String trozo, TipoFicha tipo) {
      if (tipo == TipoFicha.texto) {
        texto.write(trozo);
        return;
      }
      if (texto.isNotEmpty) {
        fichas.add((texto: texto.toString(), tipo: TipoFicha.texto));
        texto.clear();
      }
      fichas.add((texto: trozo, tipo: tipo));
    }

    var i = 0;
    while (i < codigo.length) {
      final comentario = _comentario.matchAsPrefix(codigo, i);
      if (comentario != null) {
        anadir(comentario[0]!, TipoFicha.comentario);
        i = comentario.end;
        continue;
      }
      final etiqueta = _etiqueta.matchAsPrefix(codigo, i);
      if (etiqueta != null) {
        anadir(etiqueta[0]!, TipoFicha.etiqueta);
        i = etiqueta.end;
        // Dentro de la etiqueta, hasta su cierre.
        while (i < codigo.length) {
          final cierre = _cierre.matchAsPrefix(codigo, i);
          if (cierre != null) {
            anadir(cierre[0]!, TipoFicha.etiqueta);
            i = cierre.end;
            break;
          }
          if (codigo[i] == '<') break;
          final valor = _valor.matchAsPrefix(codigo, i);
          if (valor != null) {
            anadir(valor[0]!, TipoFicha.cadena);
            i = valor.end;
            continue;
          }
          final atributo = _atributo.matchAsPrefix(codigo, i);
          if (atributo != null) {
            anadir(atributo[0]!, TipoFicha.propiedad);
            i = atributo.end;
            continue;
          }
          anadir(codigo[i], TipoFicha.texto);
          i++;
        }
        continue;
      }
      final entidad = _entidad.matchAsPrefix(codigo, i);
      if (entidad != null) {
        anadir(entidad[0]!, TipoFicha.literal);
        i = entidad.end;
        continue;
      }
      anadir(codigo[i], TipoFicha.texto);
      i++;
    }
    if (texto.isNotEmpty) {
      fichas.add((texto: texto.toString(), tipo: TipoFicha.texto));
    }
    return fichas;
  }
}
