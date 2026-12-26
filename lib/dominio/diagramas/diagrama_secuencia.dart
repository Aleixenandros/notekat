import 'dart:math' as math;

import 'diagrama.dart';

class _Participante {
  _Participante(this.nombre);
  String nombre;
  bool actor = false;
  late BloqueTexto bloque;
  double x = 0;
}

sealed class _Paso {}

class _Mensaje extends _Paso {
  _Mensaje(
    this.de,
    this.a,
    this.texto, {
    required this.discontinua,
    required this.punta,
    required this.dobleSentido,
  });
  final int de;
  final int a;
  final String texto;
  final bool discontinua;
  final PuntaLinea punta;
  final bool dobleSentido;
  int? numero;
}

/// Una nota sobre los participantes de [desde] a [hasta], o a un [lado]: -1
/// a la izquierda, 1 a la derecha y 0 encima.
class _Nota extends _Paso {
  _Nota(this.desde, this.hasta, this.lado, this.texto);
  final int desde;
  final int hasta;
  final int lado;
  final String texto;
}

class _Activacion extends _Paso {
  _Activacion(this.quien, {required this.empieza});
  final int quien;
  final bool empieza;
}

class _Abre extends _Paso {
  _Abre(this.tipo, this.texto);
  final String tipo;
  final String texto;
}

class _Parte extends _Paso {
  _Parte(this.texto);
  final String texto;
}

class _Cierra extends _Paso {}

class _Marco {
  _Marco(this.tipo, this.titulo, this.arriba);
  final String tipo;
  final BloqueTexto? titulo;
  final double arriba;
  final partes = <({double y, BloqueTexto? texto})>[];
  double izquierda = double.infinity;
  double derecha = double.negativeInfinity;
}

/// `sequenceDiagram`: quién le dice qué a quién, de arriba abajo.
class DiagramaSecuencia {
  final _gente = <_Participante>[];
  final _indice = <String, int>{};
  final _pasos = <_Paso>[];

  static const maximoParticipantes = 30;
  static const maximoPasos = 500;

  static final _participante = RegExp(
    r'^(participant|actor)\s+(.+?)(?:\s+as\s+(.+))?$',
  );
  static final _mensaje = RegExp(
    r'^(.+?)\s*(<<-{1,2}>>|-{1,2}(?:>>|>|x|\)))\s*([+-]?)\s*([^:]+?)\s*(?::\s*(.*))?$',
  );
  static final _nota = RegExp(
    r'^note\s+(right of|left of|over)\s+([^:]+?)\s*:\s*(.+)$',
    caseSensitive: false,
  );
  static final _bloque = RegExp(
    r'^(loop|alt|opt|par|critical|break|rect)\b\s*(.*)$',
  );
  static final _division = RegExp(r'^(else|and|option)\b\s*(.*)$');

  static DibujoDiagrama leer(
    String cabecera,
    List<String> lineas,
    Medidas medidas,
  ) {
    if (cabecera.isNotEmpty) throw DiagramaNoAdmitido(cabecera);
    final diagrama = DiagramaSecuencia();
    lineas.forEach(diagrama._leer);
    if (diagrama._abiertos != 0) {
      throw const DiagramaNoAdmitido('falta un end');
    }
    if (diagrama._gente.isEmpty) {
      throw const DiagramaNoAdmitido('sin participantes');
    }
    return diagrama._colocar(medidas);
  }

  var _abiertos = 0;
  int? _numero;

  int _quien(String nombre) {
    final id = nombre.trim();
    // Un nombre con signos de flecha es una línea mal leída.
    if (id.isEmpty || RegExp(r'->|[<>{}]').hasMatch(id)) {
      throw DiagramaNoAdmitido(nombre);
    }
    return _indice.putIfAbsent(id, () {
      if (_gente.length >= maximoParticipantes) {
        throw const DiagramaNoAdmitido('demasiados participantes');
      }
      _gente.add(_Participante(textoMermaid(id)));
      return _gente.length - 1;
    });
  }

  void _leer(String linea) {
    if (_pasos.length >= maximoPasos) {
      throw const DiagramaNoAdmitido('demasiados pasos');
    }
    if (_participante.firstMatch(linea) case final p?) {
      final quien = _gente[_quien(p[2]!)]..actor = p[1] == 'actor';
      if (p[3] != null) quien.nombre = textoMermaid(p[3]!);
      return;
    }
    if (linea == 'autonumber') {
      _numero = 1;
      return;
    }
    if (linea == 'end') {
      if (--_abiertos < 0) throw const DiagramaNoAdmitido('end de más');
      _pasos.add(_Cierra());
      return;
    }
    if (RegExp(r'^(de)?activate\s+(.+)$').firstMatch(linea) case final a?) {
      _pasos.add(_Activacion(_quien(a[2]!), empieza: a[1] == null));
      return;
    }
    if (_nota.firstMatch(linea) case final n?) {
      final quienes = n[2]!.split(',').map(_quien).toList()..sort();
      _pasos.add(
        _Nota(quienes.first, quienes.last, switch (n[1]!.toLowerCase()) {
          'left of' => -1,
          'right of' => 1,
          _ => 0,
        }, textoMermaid(n[3]!)),
      );
      return;
    }
    if (_mensaje.firstMatch(linea) case final m?) {
      final flecha = m[2]!;
      final (de, a) = (_quien(m[1]!), _quien(m[4]!));
      _pasos.add(
        _Mensaje(
          de,
          a,
          textoMermaid(m[5] ?? ''),
          discontinua: flecha.contains('--'),
          punta: flecha.endsWith('>>')
              ? PuntaLinea.flecha
              : flecha.endsWith('x')
              ? PuntaLinea.cruz
              : flecha.endsWith(')')
              ? PuntaLinea.abierta
              : PuntaLinea.ninguna,
          dobleSentido: flecha.startsWith('<'),
        )..numero = _numero,
      );
      if (_numero != null) _numero = _numero! + 1;
      if (m[3] == '+') _pasos.add(_Activacion(a, empieza: true));
      if (m[3] == '-') _pasos.add(_Activacion(de, empieza: false));
      return;
    }
    if (_bloque.firstMatch(linea) case final b?) {
      _abiertos++;
      // El texto de `rect` es un color, que aquí no se usa.
      _pasos.add(_Abre(b[1]!, b[1] == 'rect' ? '' : textoMermaid(b[2]!)));
      return;
    }
    if (_division.firstMatch(linea) case final d? when _abiertos > 0) {
      _pasos.add(_Parte(textoMermaid(d[2]!)));
      return;
    }
    throw DiagramaNoAdmitido(linea);
  }

  static const _margen = 12.0;
  static const _bucle = 34.0;
  static const _marcoFuera = 14.0;

  DibujoDiagrama _colocar(Medidas m) {
    for (final p in _gente) {
      p.bloque = m.bloque(p.nombre, maximo: 160);
    }
    double anchoDe(_Participante p) => math.max(p.bloque.ancho + 28, 70);
    final altoCajas = _gente
        .map((p) => p.bloque.alto + (p.actor ? 44 : 18))
        .reduce(math.max);

    BloqueTexto? textoDe(_Mensaje mensaje) {
      final texto = [
        if (mensaje.numero != null) '${mensaje.numero}.',
        if (mensaje.texto.isNotEmpty) mensaje.texto,
      ].join(' ');
      return texto.isEmpty
          ? null
          : m.bloque(texto, maximo: 320, tamano: Medidas.letraMenor);
    }

    BloqueTexto textoNota(_Nota nota) =>
        m.bloque(nota.texto, maximo: 180, tamano: Medidas.letraMenor);

    // El sitio que pide cada paso entre dos participantes.
    final pide = <(int, int), double>{};
    void pedir(int a, int b, double sitio) =>
        pide[(a, b)] = math.max(pide[(a, b)] ?? 0, sitio);
    for (var i = 1; i < _gente.length; i++) {
      pedir(i - 1, i, (anchoDe(_gente[i - 1]) + anchoDe(_gente[i])) / 2 + 24);
    }
    var antes = anchoDe(_gente.first) / 2;
    var despues = anchoDe(_gente.last) / 2;
    void aLaDerecha(int quien, double sitio) {
      if (quien + 1 < _gente.length) {
        pedir(quien, quien + 1, sitio + 12);
      } else {
        despues = math.max(despues, sitio);
      }
    }

    void aLaIzquierda(int quien, double sitio) {
      if (quien > 0) {
        pedir(quien - 1, quien, sitio + 12);
      } else {
        antes = math.max(antes, sitio);
      }
    }

    for (final paso in _pasos) {
      switch (paso) {
        case _Mensaje():
          final ancho = textoDe(paso)?.ancho ?? 0;
          if (paso.de == paso.a) {
            aLaDerecha(paso.de, _bucle + ancho + 14);
          } else {
            pedir(
              math.min(paso.de, paso.a),
              math.max(paso.de, paso.a),
              ancho + 34,
            );
          }
        case _Nota():
          final ancho = textoNota(paso).ancho + 20;
          if (paso.lado > 0) {
            aLaDerecha(paso.hasta, ancho + 14);
          } else if (paso.lado < 0) {
            aLaIzquierda(paso.desde, ancho + 14);
          } else if (paso.desde == paso.hasta) {
            aLaDerecha(paso.hasta, ancho / 2);
            aLaIzquierda(paso.desde, ancho / 2);
          } else {
            pedir(paso.desde, paso.hasta, ancho - 40);
          }
        default:
          break;
      }
    }
    final hondura = _hondura();
    final borde = _margen + hondura * _marcoFuera;
    for (var i = 0; i < _gente.length; i++) {
      _gente[i].x = i == 0
          ? borde + antes
          : [
              for (final MapEntry(key: (a, b), value: sitio) in pide.entries)
                if (b == i) _gente[a].x + sitio,
            ].reduce(math.max);
    }

    const arriba = _margen;
    var y = arriba + altoCajas + 14;
    final marcos = <ElementoDibujo>[];
    final cuerpo = <ElementoDibujo>[];
    final barras = <ElementoDibujo>[];
    final abiertos = <_Marco>[];
    final activas = <int, List<double>>{};
    var derecha = _gente.last.x + despues;

    void abarcar(double desde, double hasta) {
      derecha = math.max(derecha, hasta);
      for (final marco in abiertos) {
        marco
          ..izquierda = math.min(marco.izquierda, desde)
          ..derecha = math.max(marco.derecha, hasta);
      }
    }

    // El borde de la barra de actividad, si [quien] tiene alguna.
    double lado(int quien, int sentido) {
      final cuantas = activas[quien]?.length ?? 0;
      return _gente[quien].x +
          (cuantas == 0 ? 0 : sentido * 5 + (cuantas - 1) * 4);
    }

    for (final paso in _pasos) {
      switch (paso) {
        case _Mensaje():
          final texto = textoDe(paso);
          y += (texto?.alto ?? 0) + 10;
          final propio = paso.de == paso.a;
          final haciaDerecha = paso.a >= paso.de;
          final x1 = lado(paso.de, haciaDerecha ? 1 : -1);
          if (propio) {
            final x2 = x1 + _bucle;
            cuerpo
              ..add(
                FiguraDibujo(
                  [
                    Trazo.m(x1, y),
                    Trazo.l(x2, y),
                    Trazo.l(x2, y + 18),
                    Trazo.l(x1, y + 18),
                  ],
                  trazo: TonoDibujo.linea,
                  discontinua: paso.discontinua,
                ),
              )
              ..addAll(dibujarPunta(paso.punta, x1, y + 18, -1, 0));
            if (texto != null) {
              final medio = x1 + 4 + texto.ancho / 2;
              cuerpo.addAll(texto.centrado(medio, y - 4 - texto.alto / 2));
              abarcar(x1 - 10, medio + texto.ancho / 2 + 6);
            }
            abarcar(x1 - 10, x2 + 6);
            y += 18;
          } else {
            final x2 = lado(paso.a, haciaDerecha ? -1 : 1);
            cuerpo
              ..add(
                FiguraDibujo(
                  Trazo.linea(x1, y, x2, y),
                  trazo: TonoDibujo.linea,
                  discontinua: paso.discontinua,
                ),
              )
              ..addAll(dibujarPunta(paso.punta, x2, y, x2 - x1, 0));
            if (paso.dobleSentido) {
              cuerpo.addAll(dibujarPunta(paso.punta, x1, y, x1 - x2, 0));
            }
            final medio = (x1 + x2) / 2;
            if (texto != null) {
              cuerpo.addAll(texto.centrado(medio, y - 4 - texto.alto / 2));
            }
            final mitad = math.max(
              (x2 - x1).abs() / 2 + 10,
              (texto?.ancho ?? 0) / 2,
            );
            abarcar(medio - mitad, medio + mitad);
          }
          y += 12;
        case _Nota():
          final texto = textoNota(paso);
          final (a, b) = (_gente[paso.desde].x, _gente[paso.hasta].x);
          final ancho = paso.lado == 0
              ? math.max(texto.ancho + 20, b - a + 50)
              : texto.ancho + 20;
          final centro = switch (paso.lado) {
            0 => (a + b) / 2,
            1 => b + 14 + ancho / 2,
            _ => a - 14 - ancho / 2,
          };
          final alto = texto.alto + 12;
          y += 4;
          cuerpo
            ..add(
              FiguraDibujo(
                Trazo.rectangulo(centro - ancho / 2, y, ancho, alto, 3),
                relleno: TonoDibujo.nota,
                trazo: TonoDibujo.bordeNota,
                grosor: 1,
              ),
            )
            ..addAll(texto.centrado(centro, y + alto / 2));
          abarcar(centro - ancho / 2 - 4, centro + ancho / 2 + 4);
          y += alto + 10;
        case _Activacion(:final quien, :final empieza):
          final pila = activas[quien] ??= [];
          if (empieza) {
            pila.add(y - 12);
          } else {
            if (pila.isEmpty) {
              throw const DiagramaNoAdmitido(
                'desactiva a quien no está activo',
              );
            }
            final desde = pila.removeLast();
            barras.add(
              _barra(_gente[quien].x + pila.length * 4, desde, y - 12),
            );
          }
        case _Abre():
          final titulo = paso.texto.isEmpty
              ? null
              : m.bloque(
                  '[${paso.texto}]',
                  maximo: 260,
                  tamano: Medidas.letraMenor,
                );
          abiertos.add(_Marco(paso.tipo, titulo, y));
          y += paso.tipo == 'rect' ? 8 : math.max(20, titulo?.alto ?? 0) + 6;
        case _Parte():
          final texto = paso.texto.isEmpty
              ? null
              : m.bloque(
                  '[${paso.texto}]',
                  maximo: 260,
                  tamano: Medidas.letraMenor,
                );
          y += 4;
          abiertos.last.partes.add((y: y, texto: texto));
          y += (texto?.alto ?? 0) + 8;
        case _Cierra():
          final marco = abiertos.removeLast();
          if (marco.izquierda > marco.derecha) {
            marco
              ..izquierda = _gente.first.x - 20
              ..derecha = _gente.last.x + 20;
          }
          final etiqueta = marco.tipo == 'rect'
              ? null
              : m.bloque(marco.tipo, tamano: Medidas.letraMenor, negrita: true);
          final anchoEtiqueta = etiqueta == null ? 0.0 : etiqueta.ancho + 18;
          final pideTitulo = [
            anchoEtiqueta + (marco.titulo?.ancho ?? 0) + 16,
            for (final parte in marco.partes) (parte.texto?.ancho ?? 0) + 20,
          ].reduce(math.max);
          // Con fondo: las líneas de los participantes pasan por detrás.
          void condicion(BloqueTexto texto, double x, double y) => cuerpo
            ..add(
              FiguraDibujo(
                Trazo.rectangulo(x - 3, y, texto.ancho + 6, texto.alto),
                relleno: TonoDibujo.grupo,
              ),
            )
            ..addAll(texto.centrado(x + texto.ancho / 2, y + texto.alto / 2));
          final x1 = marco.izquierda - _marcoFuera / 2;
          final x2 = math.max(marco.derecha + _marcoFuera / 2, x1 + pideTitulo);
          y += 4;
          marcos.insert(
            0,
            FiguraDibujo(
              Trazo.rectangulo(x1, marco.arriba, x2 - x1, y - marco.arriba, 4),
              relleno: TonoDibujo.grupo,
              trazo: TonoDibujo.bordeGrupo,
              grosor: 1,
            ),
          );
          if (etiqueta != null) {
            cuerpo
              ..add(
                FiguraDibujo(
                  Trazo.rectangulo(x1, marco.arriba, anchoEtiqueta, 19, 4),
                  relleno: TonoDibujo.nodo,
                  trazo: TonoDibujo.bordeGrupo,
                  grosor: 1,
                ),
              )
              ..addAll(
                etiqueta.centrado(x1 + anchoEtiqueta / 2, marco.arriba + 9.5),
              );
          }
          if (marco.titulo case final titulo?) {
            condicion(titulo, x1 + anchoEtiqueta + 8, marco.arriba + 2);
          }
          for (final parte in marco.partes) {
            cuerpo.add(
              FiguraDibujo(
                Trazo.linea(x1, parte.y, x2, parte.y),
                trazo: TonoDibujo.bordeGrupo,
                grosor: 1,
                discontinua: true,
              ),
            );
            if (parte.texto case final texto?) {
              condicion(texto, x1 + 10, parte.y + 3);
            }
          }
          abarcar(x1, x2);
          y += 10;
      }
    }
    // Lo que nadie ha desactivado llega hasta el final.
    for (final MapEntry(key: quien, value: pila) in activas.entries) {
      for (final (i, desde) in pila.indexed) {
        barras.add(_barra(_gente[quien].x + i * 4, desde, y));
      }
    }
    y += 6;

    final cajas = <ElementoDibujo>[];
    for (final p in _gente) {
      cajas.addAll(_caja(p, anchoDe(p), arriba, altoCajas));
      // En los largos se repiten abajo, para no tener que subir a mirar.
      if (y > 420) cajas.addAll(_caja(p, anchoDe(p), y, altoCajas));
    }
    return DibujoDiagrama(
      ancho: derecha + _margen,
      alto: y + (y > 420 ? altoCajas : 0) + _margen,
      elementos: [
        ...marcos,
        for (final p in _gente)
          FiguraDibujo(
            Trazo.linea(p.x, arriba + altoCajas, p.x, y),
            trazo: TonoDibujo.bordeGrupo,
            grosor: 1,
            discontinua: true,
          ),
        ...barras,
        ...cajas,
        ...cuerpo,
      ],
      descripcion: [
        for (final paso in _pasos)
          if (paso case _Mensaje(:final de, :final a, :final texto))
            '${_gente[de].nombre} → ${_gente[a].nombre}'
                '${texto.isEmpty ? '' : ': $texto'}'
          else if (paso case _Nota(:final texto))
            texto
          else if (paso case _Abre(:final tipo, :final texto)
              when tipo != 'rect')
            '$tipo $texto'.trim()
          else if (paso case _Parte(:final texto) when texto.isNotEmpty)
            texto,
      ].join('. ').replaceAll('\n', ' '),
    );
  }

  /// Cuántos marcos hay, como mucho, unos dentro de otros.
  int _hondura() {
    var (ahora, maxima) = (0, 0);
    for (final paso in _pasos) {
      if (paso is _Abre) maxima = math.max(maxima, ++ahora);
      if (paso is _Cierra) ahora--;
    }
    return maxima;
  }

  static FiguraDibujo _barra(double x, double desde, double hasta) =>
      FiguraDibujo(
        Trazo.rectangulo(x - 5, desde, 10, math.max(hasta - desde, 8), 2),
        relleno: TonoDibujo.nodo,
        trazo: TonoDibujo.borde,
        grosor: 1,
      );

  static Iterable<ElementoDibujo> _caja(
    _Participante p,
    double ancho,
    double y,
    double alto,
  ) sync* {
    if (!p.actor) {
      yield FiguraDibujo(
        Trazo.rectangulo(p.x - ancho / 2, y, ancho, alto, 4),
        relleno: TonoDibujo.nodo,
        trazo: TonoDibujo.borde,
      );
      yield* p.bloque.centrado(p.x, y + alto / 2);
      return;
    }
    final x = p.x;
    yield FiguraDibujo(
      Trazo.elipse(x, y + 7, 6, 6),
      relleno: TonoDibujo.nodo,
      trazo: TonoDibujo.borde,
    );
    yield FiguraDibujo([
      Trazo.m(x, y + 13),
      Trazo.l(x, y + 26),
      Trazo.m(x - 11, y + 18),
      Trazo.l(x + 11, y + 18),
      Trazo.m(x - 9, y + 37),
      Trazo.l(x, y + 26),
      Trazo.l(x + 9, y + 37),
    ], trazo: TonoDibujo.borde);
    yield* p.bloque.centrado(x, y + 40 + p.bloque.alto / 2);
  }
}
