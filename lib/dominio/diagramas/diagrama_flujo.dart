import 'dart:math' as math;

import 'capas.dart';
import 'diagrama.dart';

enum FormaNodo {
  rectangulo,
  redondeado,
  estadio,
  subrutina,
  cilindro,
  circulo,
  dobleCirculo,
  bandera,
  rombo,
  hexagono,
  inclinadoDerecha,
  inclinadoIzquierda,
  trapecio,
  trapecioInvertido,

  // De los diagramas de estados.
  inicio,
  fin,
  eleccion,
  barra;

  /// Las líneas llegan al centro de su lado: fuera de él no hay borde.
  bool get central => const {
    circulo,
    dobleCirculo,
    rombo,
    hexagono,
    cilindro,
    inicio,
    fin,
    eleccion,
  }.contains(this);
}

enum TrazoArista { normal, gruesa, punteada, invisible }

/// Un nodo o un grupo: lo que ocupa sitio.
sealed class Pieza {
  Pieza(this.id, this.padre);
  final String id;
  GrupoFlujo? padre;

  /// Centro y medidas, ya en el dibujo.
  double x = 0, y = 0, ancho = 0, alto = 0;
}

class NodoFlujo extends Pieza {
  NodoFlujo(super.id, super.padre, this.texto, this.forma);
  String texto;
  FormaNodo forma;
  late BloqueTexto bloque;
}

class GrupoFlujo extends Pieza {
  GrupoFlujo(super.id, super.padre, this.titulo);
  final String titulo;
  String? direccion;
  final hijos = <Pieza>[];
  BloqueTexto? cabecera;

  /// La dirección con la que se ha colocado lo de dentro.
  late String sentido;
  Colocacion? colocacion;
}

class AristaFlujo {
  AristaFlujo(
    this.de,
    this.a,
    this.texto,
    this.trazo,
    this.inicio,
    this.fin,
    this.largo,
  );
  final String de;
  final String a;
  final String texto;
  final TrazoArista trazo;
  final PuntaLinea inicio;
  final PuntaLinea fin;

  /// Cuántas filas salta, como mínimo.
  final int largo;
  late Pieza origen;
  late Pieza destino;
  BloqueTexto? etiqueta;
}

/// `flowchart`: nodos con forma, líneas con texto y grupos. Cada grupo se
/// coloca por su cuenta y después cuenta como un nodo más, así que nunca se
/// pisan.
class DiagramaFlujo {
  DiagramaFlujo(String direccion) : _raiz = GrupoFlujo('', null, '') {
    _raiz.direccion = direccion;
  }

  final GrupoFlujo _raiz;
  late GrupoFlujo actual = _raiz;
  final _nodos = <String, NodoFlujo>{};
  final _grupos = <String, GrupoFlujo>{};
  final _aristas = <AristaFlujo>[];

  static const maximoNodos = 200;
  static const maximoAristas = 400;

  static String direccionDe(String texto) =>
      switch (texto.trim().toUpperCase()) {
        '' || 'TB' || 'TD' || 'V' => 'TB',
        'BT' || '^' => 'BT',
        'LR' || '>' => 'LR',
        'RL' || '<' => 'RL',
        _ => throw DiagramaNoAdmitido('dirección $texto'),
      };

  /// El nodo [id], que se crea si no existe. [formaNueva] solo vale al
  /// crearlo; [texto] y [forma] cambian el que ya haya.
  NodoFlujo nodo(
    String id, {
    String? texto,
    FormaNodo? forma,
    FormaNodo formaNueva = FormaNodo.rectangulo,
  }) {
    final nodo = _nodos.putIfAbsent(id, () {
      if (_nodos.length >= maximoNodos) {
        throw const DiagramaNoAdmitido('demasiados nodos');
      }
      final nuevo = NodoFlujo(id, actual, id, formaNueva);
      actual.hijos.add(nuevo);
      return nuevo;
    });
    if (texto != null) nodo.texto = texto;
    if (forma != null) nodo.forma = forma;
    return nodo;
  }

  void unir(
    String de,
    String a, {
    String texto = '',
    TrazoArista trazo = TrazoArista.normal,
    PuntaLinea inicio = PuntaLinea.ninguna,
    PuntaLinea fin = PuntaLinea.flecha,
    int largo = 1,
  }) {
    if (_aristas.length >= maximoAristas) {
      throw const DiagramaNoAdmitido('demasiadas líneas');
    }
    _aristas.add(AristaFlujo(de, a, texto, trazo, inicio, fin, largo));
  }

  void abrirGrupo(String id, String titulo) {
    if (_grupos.containsKey(id)) throw DiagramaNoAdmitido('grupo $id repetido');
    final grupo = GrupoFlujo(id, actual, titulo);
    actual.hijos.add(grupo);
    _grupos[id] = grupo;
    actual = grupo;
  }

  void cerrarGrupo() =>
      actual = actual.padre ?? (throw const DiagramaNoAdmitido('end de más'));

  // --- Lectura -------------------------------------------------------------

  static final _ignoradas = RegExp(
    r'^(classDef|class|style|linkStyle|click|accTitle|accDescr)\b',
  );
  static final _subgrafo = RegExp(
    r'^subgraph\s+(?:([\p{L}\p{N}_.-]+)\s*\[(.*)\]|(.+))$',
    unicode: true,
  );

  static DibujoDiagrama leer(
    String cabecera,
    List<String> lineas,
    Medidas medidas,
  ) {
    // `graph TD; A-->B` lleva lo primero en la misma línea.
    final corte = cabecera.indexOf(';');
    final flujo = DiagramaFlujo(
      direccionDe(corte < 0 ? cabecera : cabecera.substring(0, corte)),
    );
    for (final linea in [
      if (corte >= 0) cabecera.substring(corte + 1),
      ...lineas,
    ]) {
      _sentencias(linea).forEach(flujo._leer);
    }
    return flujo.colocar(medidas);
  }

  /// Parte por los `;` que no están entre comillas ni en una entidad.
  static Iterable<String> _sentencias(String linea) sync* {
    var inicio = 0;
    var comillas = false;
    for (var i = 0; i < linea.length; i++) {
      if (linea[i] == '"') comillas = !comillas;
      if (linea[i] != ';' || comillas) continue;
      if (RegExp(r'[#&]\w+$').hasMatch(linea.substring(inicio, i))) continue;
      yield linea.substring(inicio, i).trim();
      inicio = i + 1;
    }
    yield linea.substring(inicio).trim();
  }

  void _leer(String linea) {
    if (linea.isEmpty || _ignoradas.hasMatch(linea)) return;
    if (linea == 'end') return cerrarGrupo();
    if (linea.startsWith('direction ')) {
      actual.direccion = direccionDe(linea.substring('direction '.length));
      return;
    }
    if (_subgrafo.firstMatch(linea) case final s?) {
      final titulo = textoMermaid(s[2] ?? s[3]!);
      return abrirGrupo(s[1] ?? titulo, titulo);
    }
    final lector = _LectorFlujo(linea, this);
    var origen = lector.nodos();
    while (!lector.fin) {
      final arista = lector.arista();
      final destino = lector.nodos();
      for (final de in origen) {
        for (final a in destino) {
          unir(
            de,
            a,
            texto: arista.texto,
            trazo: arista.trazo,
            inicio: arista.inicio,
            fin: arista.fin,
            largo: arista.largo,
          );
        }
      }
      origen = destino;
    }
  }

  // --- Colocación ----------------------------------------------------------

  static const _margen = 12.0;
  static const _aire = 18.0;

  DibujoDiagrama colocar(Medidas m) {
    if (actual != _raiz) throw const DiagramaNoAdmitido('falta un cierre');
    // Un grupo también puede ser el extremo de una línea escrita antes.
    for (final grupo in _grupos.values) {
      if (_nodos.remove(grupo.id) case final nodo?) {
        nodo.padre!.hijos.remove(nodo);
      }
    }
    if (_nodos.isEmpty) throw const DiagramaNoAdmitido('sin nodos');
    for (final arista in _aristas) {
      arista.origen = _grupos[arista.de] ?? _nodos[arista.de]!;
      arista.destino = _grupos[arista.a] ?? _nodos[arista.a]!;
      if (arista.texto.isNotEmpty) {
        arista.etiqueta = m.bloque(
          arista.texto,
          maximo: 160,
          tamano: Medidas.letraMenor,
        );
      }
    }
    _medir(_raiz, m, _raiz.direccion!);
    _situar(_raiz);

    final grupos = <ElementoDibujo>[];
    final titulos = <ElementoDibujo>[];
    void pintarGrupo(GrupoFlujo grupo) {
      for (final hijo in grupo.hijos.whereType<GrupoFlujo>()) {
        grupos.add(
          FiguraDibujo(
            Trazo.rectangulo(
              hijo.x - hijo.ancho / 2,
              hijo.y - hijo.alto / 2,
              hijo.ancho,
              hijo.alto,
              8,
            ),
            relleno: TonoDibujo.grupo,
            trazo: TonoDibujo.bordeGrupo,
            grosor: 1,
          ),
        );
        if (hijo.cabecera case final cabecera?) {
          // Encima de las líneas y con fondo: una puede entrar por aquí.
          // A la izquierda, porque casi todas entran por el centro.
          final x = hijo.x - hijo.ancho / 2 + 12 + cabecera.ancho / 2;
          final y = hijo.y - hijo.alto / 2 + 8;
          titulos
            ..add(
              FiguraDibujo(
                Trazo.rectangulo(
                  x - cabecera.ancho / 2 - 4,
                  y,
                  cabecera.ancho + 8,
                  cabecera.alto,
                ),
                relleno: TonoDibujo.grupo,
              ),
            )
            ..addAll(cabecera.centrado(x, y + cabecera.alto / 2));
        }
        pintarGrupo(hijo);
      }
    }

    pintarGrupo(_raiz);
    final lineas = <ElementoDibujo>[];
    final etiquetas = <ElementoDibujo>[];
    _pintarAristas(_raiz, lineas, etiquetas);
    return DibujoDiagrama(
      ancho: _raiz.ancho,
      alto: _raiz.alto,
      elementos: [
        ...grupos,
        ...lineas,
        ...titulos,
        for (final nodo in _nodos.values) ..._pintarNodo(nodo),
        ...etiquetas,
      ],
      descripcion: _describir(),
    );
  }

  String _describir() {
    String nombre(Pieza pieza) => switch (pieza) {
      NodoFlujo(:final texto) => texto.replaceAll('\n', ' '),
      GrupoFlujo(:final titulo) => titulo.replaceAll('\n', ' '),
    };
    final unidos = {
      for (final a in _aristas) ...[a.origen, a.destino],
    };
    return [
      for (final nodo in _nodos.values)
        if (!unidos.contains(nodo) && nodo.texto.isNotEmpty) nombre(nodo),
      for (final a in _aristas)
        if (a.trazo != TrazoArista.invisible)
          [
            nombre(a.origen),
            if (a.texto.isNotEmpty) a.texto.replaceAll('\n', ' '),
            nombre(a.destino),
          ].where((parte) => parte.isNotEmpty).join(' → '),
    ].join('. ');
  }

  /// El hijo directo de [grupo] que contiene [pieza], si es suya.
  static Pieza? _dentroDe(GrupoFlujo grupo, Pieza pieza) {
    Pieza? p = pieza;
    while (p != null && p.padre != grupo) {
      p = p.padre;
    }
    return p;
  }

  /// Las líneas que se reparten en [grupo]: van de un hijo suyo a otro, o
  /// vuelven al mismo nodo.
  Iterable<({AristaFlujo arista, Pieza de, Pieza a})> _propias(
    GrupoFlujo grupo,
  ) sync* {
    for (final arista in _aristas) {
      final de = _dentroDe(grupo, arista.origen);
      final a = _dentroDe(grupo, arista.destino);
      if (de == null || a == null) continue;
      if (de == a) {
        if (arista.origen != arista.destino) {
          // Entre un grupo y algo que lleva dentro no hay por dónde ir.
          if (de == arista.origen || a == arista.destino) {
            throw const DiagramaNoAdmitido('línea de un grupo a sí mismo');
          }
          continue;
        }
        if (de != arista.origen) continue;
        if (de is GrupoFlujo) {
          throw const DiagramaNoAdmitido('línea de un grupo a sí mismo');
        }
      }
      yield (arista: arista, de: de, a: a);
    }
  }

  void _medir(GrupoFlujo grupo, Medidas m, String heredada) {
    grupo.sentido = grupo.direccion ?? heredada;
    if (grupo.hijos.isEmpty) {
      throw const DiagramaNoAdmitido('grupo vacío');
    }
    final girado = grupo.sentido == 'LR' || grupo.sentido == 'RL';
    for (final hijo in grupo.hijos) {
      switch (hijo) {
        case GrupoFlujo():
          _medir(hijo, m, grupo.sentido);
        case NodoFlujo():
          _medirNodo(hijo, m, girado);
      }
    }
    final indice = {for (final (i, hijo) in grupo.hijos.indexed) hijo: i};
    final propias = _propias(grupo).toList();
    // Un bucle necesita sitio a un lado de su nodo; se le da a los dos para
    // que el nodo siga centrado.
    final bucles = <Pieza, double>{};
    for (final p in propias.where((p) => p.de == p.a)) {
      final etiqueta = p.arista.etiqueta;
      final sitio =
          _salienteBucle +
          (etiqueta == null
              ? 6
              : (girado ? etiqueta.alto : etiqueta.ancho) + 10);
      bucles[p.de] = math.max(bucles[p.de] ?? 0, sitio);
    }
    grupo.colocacion = colocarEnCapas(
      [
        for (final hijo in grupo.hijos)
          (
            ancho: (girado ? hijo.alto : hijo.ancho) + 2 * (bucles[hijo] ?? 0),
            alto: girado ? hijo.ancho : hijo.alto,
          ),
      ],
      [
        for (final p in propias)
          (
            de: indice[p.de]!,
            a: indice[p.a]!,
            largo: p.arista.largo,
            ancho: switch (p.arista.etiqueta) {
              null => 0.0,
              final e => (girado ? e.alto : e.ancho) + 10,
            },
            alto: switch (p.arista.etiqueta) {
              null => 0.0,
              final e => (girado ? e.ancho : e.alto) + 6,
            },
          ),
      ],
    );
    final c = grupo.colocacion!;
    final (dentroAncho, dentroAlto) = girado
        ? (c.alto, c.ancho)
        : (c.ancho, c.alto);
    if (grupo == _raiz) {
      grupo.ancho = dentroAncho + 2 * _margen;
      grupo.alto = dentroAlto + 2 * _margen;
      return;
    }
    final cabecera = grupo.titulo.trim().isEmpty
        ? null
        : m.bloque(grupo.titulo, maximo: math.max(200, dentroAncho));
    grupo.cabecera = cabecera;
    grupo.ancho = math.max(dentroAncho, cabecera?.ancho ?? 0) + 2 * _aire;
    grupo.alto = dentroAlto + 2 * _aire + _altoCabecera(grupo);
  }

  static double _altoCabecera(GrupoFlujo grupo) =>
      grupo.cabecera == null ? 0 : grupo.cabecera!.alto;

  static const _salienteBucle = 22.0;

  void _medirNodo(NodoFlujo nodo, Medidas m, bool girado) {
    final b = nodo.bloque = m.bloque(nodo.texto);
    final (w, h) = (b.ancho, b.alto);
    final (ancho, alto) = switch (nodo.forma) {
      FormaNodo.rectangulo || FormaNodo.redondeado => (w + 30, h + 20),
      FormaNodo.estadio => (w + h + 26, h + 20),
      FormaNodo.subrutina => (w + 44, h + 20),
      FormaNodo.cilindro => (w + 30, h + 38),
      FormaNodo.circulo || FormaNodo.dobleCirculo => () {
        final d =
            math.sqrt(w * w + h * h) +
            (nodo.forma == FormaNodo.circulo ? 14 : 24);
        return (d, d);
      }(),
      FormaNodo.bandera => (w + 44, h + 20),
      // Un texto cabe en un rombo si w/ancho + h/alto no pasa de uno.
      FormaNodo.rombo => () {
        final a = w * 1.45 + 24;
        return (a, math.max(h / (1 - w / (a - 8)) + 8, h + 24));
      }(),
      FormaNodo.hexagono => (w + 52, h + 20),
      FormaNodo.inclinadoDerecha ||
      FormaNodo.inclinadoIzquierda => (w + 54, h + 20),
      FormaNodo.trapecio || FormaNodo.trapecioInvertido => (w + 58, h + 20),
      FormaNodo.inicio => (16.0, 16.0),
      FormaNodo.fin => (20.0, 20.0),
      FormaNodo.eleccion => (28.0, 28.0),
      FormaNodo.barra => girado ? (8.0, 70.0) : (70.0, 8.0),
    };
    nodo
      ..ancho = ancho
      ..alto = alto;
  }

  /// Pasa de las coordenadas de la colocación de [grupo], siempre de arriba
  /// abajo, a las del dibujo. [alReves] deshace el camino.
  static Punto _convertir(
    GrupoFlujo grupo,
    double a,
    double b, {
    bool alReves = false,
  }) {
    final c = grupo.colocacion!;
    final girado = grupo.sentido == 'LR' || grupo.sentido == 'RL';
    final cx = grupo.x;
    final cy = grupo.y + _altoCabecera(grupo) / 2;
    final (dentroAncho, dentroAlto) = girado
        ? (c.alto, c.ancho)
        : (c.ancho, c.alto);
    final (x0, y0) = (cx - dentroAncho / 2, cy - dentroAlto / 2);
    if (alReves) {
      final (x, y) = (a - x0, b - y0);
      return switch (grupo.sentido) {
        'BT' => (x: x, y: c.alto - y),
        'LR' => (x: y, y: x),
        'RL' => (x: y, y: c.alto - x),
        _ => (x: x, y: y),
      };
    }
    final p = switch (grupo.sentido) {
      'BT' => (x: a, y: c.alto - b),
      'LR' => (x: b, y: a),
      'RL' => (x: c.alto - b, y: a),
      _ => (x: a, y: b),
    };
    return (x: p.x + x0, y: p.y + y0);
  }

  void _situar(GrupoFlujo grupo) {
    if (grupo == _raiz) {
      grupo
        ..x = grupo.ancho / 2
        ..y = grupo.alto / 2;
    }
    for (final (i, hijo) in grupo.hijos.indexed) {
      final centro = grupo.colocacion!.centros[i];
      final p = _convertir(grupo, centro.x, centro.y);
      hijo
        ..x = p.x
        ..y = p.y;
      if (hijo is GrupoFlujo) _situar(hijo);
    }
  }

  // --- Dibujo --------------------------------------------------------------

  void _pintarAristas(
    GrupoFlujo grupo,
    List<ElementoDibujo> lineas,
    List<ElementoDibujo> etiquetas,
  ) {
    final propias = _propias(grupo).toList();
    final Colocacion(:rutas, :bandas) = grupo.colocacion!;
    final girado = grupo.sentido == 'LR' || grupo.sentido == 'RL';

    // El sitio de una pieza en las coordenadas de la colocación.
    ({double x, double y, double ancho, double alto}) caja(Pieza pieza) {
      final p = _convertir(grupo, pieza.x, pieza.y, alReves: true);
      return (
        x: p.x,
        y: p.y,
        ancho: girado ? pieza.alto : pieza.ancho,
        alto: girado ? pieza.ancho : pieza.alto,
      );
    }

    // Cada línea sale de un punto distinto del lado: se reparten según dónde
    // van, para que no se crucen nada más salir.
    final porLado = <(Pieza, bool), List<({int linea, double hacia})>>{};
    for (final (i, p) in propias.indexed) {
      if (p.de == p.a) continue;
      final (o, d) = (caja(p.arista.origen), caja(p.arista.destino));
      final baja = o.y <= d.y;
      final via = rutas[i].paradas;
      (porLado[(p.arista.origen, baja)] ??= []).add((
        linea: i,
        hacia: via.isEmpty ? d.x : via.first.x,
      ));
      (porLado[(p.arista.destino, !baja)] ??= []).add((
        linea: i,
        hacia: via.isEmpty ? o.x : via.last.x,
      ));
    }
    double puerto(Pieza pieza, bool abajo, int linea) {
      final c = caja(pieza);
      if (pieza is NodoFlujo && pieza.forma.central) return c.x;
      final lado = porLado[(pieza, abajo)]!
        ..sort((a, b) {
          final orden = a.hacia.compareTo(b.hacia);
          return orden != 0 ? orden : a.linea.compareTo(b.linea);
        });
      final puesto = lado.indexWhere((l) => l.linea == linea);
      final paso = math.min(28.0, c.ancho * .7 / lado.length);
      return c.x + (puesto - (lado.length - 1) / 2) * paso;
    }

    for (final (i, p) in propias.indexed) {
      final arista = p.arista;
      if (arista.trazo == TrazoArista.invisible) continue;
      final (o, d) = (caja(arista.origen), caja(arista.destino));
      final puntos = <Punto>[];
      final pasos = <Paso>[];
      void curva(double x, double y) {
        final a = puntos.last;
        final medio = (a.y + y) / 2;
        pasos.add(Trazo.c(a.x, medio, x, medio, x, y));
        puntos
          ..add((x: a.x, y: medio))
          ..add((x: x, y: medio))
          ..add((x: x, y: y));
      }

      ({double x, double y})? etiqueta;
      if (p.de == p.a) {
        final borde = o.x + o.ancho / 2;
        final (y1, y2) = (o.y - o.alto * .22, o.y + o.alto * .22);
        final hueco = _hueco(arista.origen, girado: !girado);
        final fuera = borde + _salienteBucle * 1.3;
        puntos
          ..add((x: borde - hueco, y: y1))
          ..add((x: fuera, y: y1 - 10))
          ..add((x: fuera, y: y2 + 10))
          ..add((x: borde - hueco, y: y2));
        pasos
          ..add(Trazo.m(borde - hueco, y1))
          ..add(Trazo.c(fuera, y1 - 10, fuera, y2 + 10, borde - hueco, y2));
        if (arista.etiqueta case final e?) {
          etiqueta = (
            x: borde + _salienteBucle + (girado ? e.alto : e.ancho) / 2 + 4,
            y: o.y,
          );
        }
      } else {
        final baja = o.y <= d.y;
        final signo = baja ? 1 : -1;
        final hueco1 = _hueco(arista.origen, girado: girado);
        final hueco2 = _hueco(arista.destino, girado: girado);
        final y1 = o.y + signo * (o.alto / 2 - hueco1);
        final y2 = d.y - signo * (d.alto / 2 - hueco2);
        // Lo que está dentro de un grupo se alcanza en línea recta desde su
        // borde o, si hay algo en medio, por un lado.
        final (co, cd) = (caja(p.de), caja(p.a));
        final salida = p.de == arista.origen ? y1 : co.y + signo * co.alto / 2;
        final entrada = p.a == arista.destino ? y2 : cd.y - signo * cd.alto / 2;
        final puerto1 = puerto(arista.origen, baja, i);
        final puerto2 = puerto(arista.destino, !baja, i);
        final x1 = _carril(arista.origen, p.de, puerto1, salida, caja);
        final x2 = _carril(arista.destino, p.a, puerto2, entrada, caja);

        void recta(double x, double y) {
          if (puntos.last == (x: x, y: y)) return;
          pasos.add(Trazo.l(x, y));
          puntos.add((x: x, y: y));
        }

        // El punto del costado por el que se entra desde un carril.
        double costado(Pieza pieza, double x) {
          final c = caja(pieza);
          final hueco = _hueco(pieza, girado: !girado);
          return c.x + (x < c.x ? -1 : 1) * (c.ancho / 2 - hueco);
        }

        final inicio = x1 == puerto1
            ? (x: x1, y: y1)
            : (x: costado(arista.origen, x1), y: o.y);
        puntos.add(inicio);
        pasos.add(Trazo.m(inicio.x, inicio.y));
        recta(x1, inicio.y);
        recta(x1, salida);
        final fila1 = bandas[grupo.hijos.indexOf(p.de)];
        final fila2 = bandas[grupo.hijos.indexOf(p.a)];
        recta(x1, baja ? fila1.abajo : fila1.arriba);
        for (final via in rutas[i].paradas) {
          final (entra, sale) = baja
              ? (via.arriba, via.abajo)
              : (via.abajo, via.arriba);
          curva(via.x, entra);
          recta(via.x, sale);
        }
        curva(x2, baja ? fila2.arriba : fila2.abajo);
        recta(x2, entrada);
        if (x2 == puerto2) {
          recta(x2, y2);
        } else {
          recta(x2, d.y);
          recta(costado(arista.destino, x2), d.y);
        }
        etiqueta = rutas[i].etiqueta;
      }

      Punto aqui(Punto q) => _convertir(grupo, q.x, q.y);
      lineas.add(
        FiguraDibujo(
          [
            for (final paso in pasos)
              (orden: paso.orden, puntos: paso.puntos.map(aqui).toList()),
          ],
          trazo: TonoDibujo.linea,
          grosor: arista.trazo == TrazoArista.gruesa ? 2.6 : 1.3,
          discontinua: arista.trazo == TrazoArista.punteada,
        ),
      );
      void punta(PuntaLinea forma, Punto en, Iterable<Punto> desde) {
        final fin = aqui(en);
        for (final q in desde.map(aqui)) {
          final (dx, dy) = (fin.x - q.x, fin.y - q.y);
          if (dx.abs() + dy.abs() < .5) continue;
          lineas.addAll(dibujarPunta(forma, fin.x, fin.y, dx, dy));
          return;
        }
      }

      punta(arista.fin, puntos.last, puntos.reversed.skip(1));
      punta(arista.inicio, puntos.first, puntos.skip(1));
      if (arista.etiqueta case final bloque? when etiqueta != null) {
        final centro = aqui(etiqueta);
        etiquetas
          ..add(
            FiguraDibujo(
              Trazo.rectangulo(
                centro.x - bloque.ancho / 2 - 3,
                centro.y - bloque.alto / 2 - 1,
                bloque.ancho + 6,
                bloque.alto + 2,
                3,
              ),
              relleno: grupo == _raiz ? TonoDibujo.fondo : TonoDibujo.grupo,
            ),
          )
          ..addAll(bloque.centrado(centro.x, centro.y));
      }
    }
    for (final hijo in grupo.hijos.whereType<GrupoFlujo>()) {
      _pintarAristas(hijo, lineas, etiquetas);
    }
  }

  /// Por dónde baja, dentro del grupo [hijo], la línea que va de su borde, en
  /// [borde], a [pieza]: por [x] si no hay nada en medio o, si no, por el
  /// hueco libre más cercano a su lado.
  static double _carril(
    Pieza pieza,
    Pieza hijo,
    double x,
    double borde,
    ({double x, double y, double ancho, double alto}) Function(Pieza) caja,
  ) {
    if (pieza == hijo) return x;
    final estorbos = <({double x, double y, double ancho, double alto})>[];
    void reunir(GrupoFlujo grupo) {
      for (final p in grupo.hijos) {
        if (p == pieza) continue;
        if (p is GrupoFlujo && _dentroDe(p, pieza) != null) {
          reunir(p);
        } else {
          estorbos.add(caja(p));
        }
      }
    }

    reunir(hijo as GrupoFlujo);
    bool libre(double xa, double xb, double ya, double yb) => !estorbos.any(
      (e) =>
          e.x + e.ancho / 2 + 3 > math.min(xa, xb) &&
          e.x - e.ancho / 2 - 3 < math.max(xa, xb) &&
          e.y + e.alto / 2 > math.min(ya, yb) &&
          e.y - e.alto / 2 < math.max(ya, yb),
    );
    final c = caja(pieza);
    final cara = c.y + (borde < c.y ? -1 : 1) * c.alto / 2;
    if (libre(x, x, borde, cara)) return x;
    final dentro = caja(hijo);
    final huecos = [
      for (final e in [c, ...estorbos])
        for (final lado in [-1, 1]) e.x + lado * (e.ancho / 2 + 10),
    ]..sort((a, b) => (a - c.x).abs().compareTo((b - c.x).abs()));
    for (final hueco in huecos) {
      final a = (hueco - c.x).abs();
      if (a > c.ancho / 2 + 6 &&
          (hueco - dentro.x).abs() < dentro.ancho / 2 - 3 &&
          libre(hueco, hueco, borde, c.y) &&
          libre(hueco, c.x, c.y, c.y)) {
        return hueco;
      }
    }
    throw const DiagramaNoAdmitido('una línea taparía otro nodo');
  }

  /// Lo que el borde de una forma queda por dentro de su caja en el punto al
  /// que llegan las líneas: los lados inclinados y la muesca de la bandera.
  static double _hueco(Pieza pieza, {required bool girado}) =>
      !girado || pieza is! NodoFlujo
      ? 0
      : switch (pieza.forma) {
          FormaNodo.inclinadoDerecha ||
          FormaNodo.inclinadoIzquierda ||
          FormaNodo.trapecio ||
          FormaNodo.trapecioInvertido => _inclinacion / 2,
          _ => 0,
        };

  static const _inclinacion = 14.0;

  static Iterable<ElementoDibujo> _pintarNodo(NodoFlujo nodo) sync* {
    final (w, h) = (nodo.ancho, nodo.alto);
    final (x, y) = (nodo.x - w / 2, nodo.y - h / 2);
    final (dx, dy) = (x + w, y + h);
    FiguraDibujo cuerpo(List<Paso> pasos) =>
        FiguraDibujo(pasos, relleno: TonoDibujo.nodo, trazo: TonoDibujo.borde);
    FiguraDibujo raya(List<Paso> pasos) =>
        FiguraDibujo(pasos, trazo: TonoDibujo.borde);
    const i = _inclinacion;
    var centroTexto = nodo.y;
    switch (nodo.forma) {
      case FormaNodo.rectangulo:
        yield cuerpo(Trazo.rectangulo(x, y, w, h, 3));
      case FormaNodo.redondeado:
        yield cuerpo(Trazo.rectangulo(x, y, w, h, 9));
      case FormaNodo.estadio:
        yield cuerpo(Trazo.rectangulo(x, y, w, h, h / 2));
      case FormaNodo.subrutina:
        yield cuerpo(Trazo.rectangulo(x, y, w, h));
        yield raya(Trazo.linea(x + 8, y, x + 8, dy));
        yield raya(Trazo.linea(dx - 8, y, dx - 8, dy));
      case FormaNodo.cilindro:
        const r = 8.0;
        const k = r * 4 / 3;
        yield cuerpo([
          Trazo.m(x, y + r),
          Trazo.c(x, y + r - k, dx, y + r - k, dx, y + r),
          Trazo.l(dx, dy - r),
          Trazo.c(dx, dy - r + k, x, dy - r + k, x, dy - r),
          Trazo.z,
        ]);
        yield raya([
          Trazo.m(x, y + r),
          Trazo.c(x, y + r + k, dx, y + r + k, dx, y + r),
        ]);
        centroTexto += r / 2;
      case FormaNodo.circulo:
        yield cuerpo(Trazo.elipse(nodo.x, nodo.y, w / 2, h / 2));
      case FormaNodo.dobleCirculo:
        yield cuerpo(Trazo.elipse(nodo.x, nodo.y, w / 2, h / 2));
        yield raya(Trazo.elipse(nodo.x, nodo.y, w / 2 - 4, h / 2 - 4));
      case FormaNodo.bandera:
        yield cuerpo(
          Trazo.poligono([
            (x: x, y: y),
            (x: dx, y: y),
            (x: dx, y: dy),
            (x: x, y: dy),
            (x: x + i, y: nodo.y),
          ]),
        );
      case FormaNodo.rombo || FormaNodo.eleccion:
        yield cuerpo(
          Trazo.poligono([
            (x: nodo.x, y: y),
            (x: dx, y: nodo.y),
            (x: nodo.x, y: dy),
            (x: x, y: nodo.y),
          ]),
        );
      case FormaNodo.hexagono:
        yield cuerpo(
          Trazo.poligono([
            (x: x + i, y: y),
            (x: dx - i, y: y),
            (x: dx, y: nodo.y),
            (x: dx - i, y: dy),
            (x: x + i, y: dy),
            (x: x, y: nodo.y),
          ]),
        );
      case FormaNodo.inclinadoDerecha ||
          FormaNodo.inclinadoIzquierda ||
          FormaNodo.trapecio ||
          FormaNodo.trapecioInvertido:
        // Qué esquinas se meten hacia dentro.
        final (ai, ad, bd, bi) = switch (nodo.forma) {
          FormaNodo.inclinadoDerecha => (i, 0.0, i, 0.0),
          FormaNodo.inclinadoIzquierda => (0.0, i, 0.0, i),
          FormaNodo.trapecio => (i, i, 0.0, 0.0),
          _ => (0.0, 0.0, i, i),
        };
        yield cuerpo(
          Trazo.poligono([
            (x: x + ai, y: y),
            (x: dx - ad, y: y),
            (x: dx - bd, y: dy),
            (x: x + bi, y: dy),
          ]),
        );
      case FormaNodo.inicio:
        yield FiguraDibujo(
          Trazo.elipse(nodo.x, nodo.y, w / 2, h / 2),
          relleno: TonoDibujo.linea,
        );
      case FormaNodo.fin:
        yield FiguraDibujo(
          Trazo.elipse(nodo.x, nodo.y, w / 2, h / 2),
          relleno: TonoDibujo.fondo,
          trazo: TonoDibujo.linea,
        );
        yield FiguraDibujo(
          Trazo.elipse(nodo.x, nodo.y, w / 2 - 4, h / 2 - 4),
          relleno: TonoDibujo.linea,
        );
      case FormaNodo.barra:
        yield FiguraDibujo(
          Trazo.rectangulo(x, y, w, h, 3),
          relleno: TonoDibujo.linea,
        );
    }
    if (nodo.texto.isNotEmpty) {
      final desplazado = nodo.forma == FormaNodo.bandera ? i / 2 : 0;
      yield* nodo.bloque.centrado(nodo.x + desplazado, centroTexto);
    }
  }
}

/// Recorre una línea de nodos y flechas.
class _LectorFlujo {
  _LectorFlujo(this.linea, this.flujo);
  final String linea;
  final DiagramaFlujo flujo;
  var _i = 0;

  static final _espacio = RegExp(r'\s*');
  static final _id = RegExp(
    r'(?:[\p{L}\p{N}_]|[.](?=[\p{L}\p{N}_])|-(?=[\p{L}\p{N}_]))+',
    unicode: true,
  );
  static final _clase = RegExp(r':::[\w-]+');
  static final _flecha = RegExp(
    r'([<xo])?(?:(-{2,})([->xo])|(={2,})([=>xo])|-(\.+)-([>xo])?|(~{3,}))',
  );
  static final _abre = RegExp(r'([<xo])?(--|==|-\.)');
  static final _cierres = {
    '--': RegExp(r'(-{2,})([->xo])'),
    '==': RegExp(r'(={2,})([=>xo])'),
    '-.': RegExp(r'(\.+)-([>xo])?'),
  };
  static final _entreBarras = RegExp(r'\|((?:"[^"]*"|[^|"])*)\|');

  /// De más larga a más corta: `((` no puede leerse como `(`.
  static const _formas = [
    ('(((', ')))', FormaNodo.dobleCirculo),
    ('((', '))', FormaNodo.circulo),
    ('([', '])', FormaNodo.estadio),
    ('[[', ']]', FormaNodo.subrutina),
    ('[(', ')]', FormaNodo.cilindro),
    ('[/', '/]', FormaNodo.inclinadoDerecha),
    ('[/', r'\]', FormaNodo.trapecio),
    (r'[\', r'\]', FormaNodo.inclinadoIzquierda),
    (r'[\', '/]', FormaNodo.trapecioInvertido),
    ('{{', '}}', FormaNodo.hexagono),
    ('[', ']', FormaNodo.rectangulo),
    ('(', ')', FormaNodo.redondeado),
    ('{', '}', FormaNodo.rombo),
    ('>', ']', FormaNodo.bandera),
  ];

  Never _fallo() => throw DiagramaNoAdmitido(linea.substring(_i));

  void _saltar() => _i = _espacio.matchAsPrefix(linea, _i)!.end;

  bool get fin {
    _saltar();
    return _i >= linea.length;
  }

  /// Uno o varios nodos unidos con `&`.
  List<String> nodos() {
    final ids = [_nodo()];
    while (!fin && linea[_i] == '&') {
      _i++;
      ids.add(_nodo());
    }
    return ids;
  }

  String _nodo() {
    _saltar();
    final id = _id.matchAsPrefix(linea, _i);
    if (id == null) _fallo();
    _i = id.end;
    final forma = _forma();
    flujo.nodo(id[0]!, texto: forma?.$1, forma: forma?.$2);
    if (_clase.matchAsPrefix(linea, _i) case final clase?) _i = clase.end;
    return id[0]!;
  }

  (String, FormaNodo)? _forma() {
    for (final (abre, cierra, forma) in _formas) {
      if (!linea.startsWith(abre, _i)) continue;
      final desde = _i + abre.length;
      var hasta = -1;
      // Entre comillas puede haber cualquier signo.
      final comilla = _espacio.matchAsPrefix(linea, desde)!.end;
      if (comilla < linea.length && linea[comilla] == '"') {
        final cierre = linea.indexOf('"', comilla + 1);
        if (cierre < 0) _fallo();
        final despues = _espacio.matchAsPrefix(linea, cierre + 1)!.end;
        if (linea.startsWith(cierra, despues)) hasta = despues;
      } else {
        hasta = linea.indexOf(cierra, desde);
        // `[/a/]` y `[/a\]` empiezan igual: manda el cierre más cercano.
        if (hasta >= 0 && abre.length == 2 && abre[0] == '[') {
          final corchete = linea.indexOf(']', desde);
          if (corchete < hasta) hasta = -1;
        }
      }
      if (hasta < 0) continue;
      final texto = textoMermaid(linea.substring(desde, hasta));
      if (texto.isEmpty) _fallo();
      _i = hasta + cierra.length;
      return (texto, forma);
    }
    // Un signo pegado que no es una forma conocida, como `@{ … }`.
    if (_i < linea.length && '[({>@'.contains(linea[_i])) _fallo();
    return null;
  }

  static PuntaLinea _punta(String? signo) => switch (signo) {
    '>' || '<' => PuntaLinea.flecha,
    'x' => PuntaLinea.cruz,
    'o' => PuntaLinea.circulo,
    _ => PuntaLinea.ninguna,
  };

  ({
    String texto,
    TrazoArista trazo,
    PuntaLinea inicio,
    PuntaLinea fin,
    int largo,
  })
  arista() {
    _saltar();
    final entera = _flecha.matchAsPrefix(linea, _i);
    var texto = '';
    final TrazoArista trazo;
    final String? inicio, cola;
    final int trazos;
    if (entera != null) {
      _i = entera.end;
      inicio = entera[1];
      if (entera[8] case final tildes?) {
        trazo = TrazoArista.invisible;
        cola = null;
        trazos = tildes.length - 2;
      } else if (entera[6] case final puntos?) {
        trazo = TrazoArista.punteada;
        cola = entera[7];
        trazos = puntos.length;
      } else {
        final gruesa = entera[4] != null;
        trazo = gruesa ? TrazoArista.gruesa : TrazoArista.normal;
        cola = entera[3] ?? entera[5];
        trazos = (entera[2] ?? entera[4])!.length - 1;
      }
    } else {
      // `-- texto -->`, `== texto ==>` y `-. texto .->`.
      final abre = _abre.matchAsPrefix(linea, _i);
      if (abre == null) _fallo();
      final cierre = _cierres[abre[2]]!.allMatches(linea, abre.end).firstOrNull;
      if (cierre == null) _fallo();
      texto = linea.substring(abre.end, cierre.start);
      if (texto.trim().isEmpty) _fallo();
      _i = cierre.end;
      inicio = abre[1];
      cola = cierre[2];
      trazo = switch (abre[2]) {
        '--' => TrazoArista.normal,
        '==' => TrazoArista.gruesa,
        _ => TrazoArista.punteada,
      };
      trazos = cierre[1]!.length - (trazo == TrazoArista.punteada ? 0 : 1);
    }
    _saltar();
    if (_entreBarras.matchAsPrefix(linea, _i) case final barras?) {
      texto = barras[1]!;
      _i = barras.end;
    }
    return (
      texto: textoMermaid(texto),
      trazo: trazo,
      inicio: _punta(inicio),
      fin: _punta(cola),
      largo: trazos.clamp(1, 5),
    );
  }
}
