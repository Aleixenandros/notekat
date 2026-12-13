import 'clave_busqueda.dart';
import 'nota.dart';

typedef LecturaDestino = ({String nota, String? seccion});
typedef DestinoResuelto = ({Nota nota, String? seccion});
typedef Encabezado = ({String text, int level, int offset});

/// A qué lleva un enlace interno: `[[Nota]]`, `[[Nota#Sección]]` o, dentro de
/// la misma nota, `[[#Sección]]`.
abstract final class DestinoEnlace {
  /// Las formas de leer [destino], en el orden en que se prueban. Primero el
  /// título entero, porque un título puede llevar «#» («C#»); después, partido
  /// en cada «#» tras el que queda texto, del último al primero. Una nota
  /// vacía es la propia.
  static List<LecturaDestino> lecturas(String destino) {
    final limpio = destino.trim();
    final lecturas = <LecturaDestino>[(nota: limpio, seccion: null)];
    var i = limpio.lastIndexOf('#');
    while (i >= 0) {
      final seccion = limpio.substring(i + 1).trim();
      if (seccion.isNotEmpty) {
        lecturas.add((nota: limpio.substring(0, i).trim(), seccion: seccion));
      }
      i = i == 0 ? -1 : limpio.lastIndexOf('#', i - 1);
    }
    return lecturas;
  }

  /// La lectura de [destino] que vale: la primera cuya nota existe, según
  /// [existe], en el mismo orden que [resolver]. Con las notas «Plan» y
  /// «Plan#Hoy», `Plan#Hoy` es la segunda y no una sección de la primera.
  /// Sin título es la propia nota, que siempre existe.
  static LecturaDestino? lectura(
    String destino,
    bool Function(String titulo) existe,
  ) =>
      lecturas(destino)
          .where((lectura) => lectura.nota.isEmpty || existe(lectura.nota))
          .firstOrNull;

  /// La primera lectura de [destino] cuya nota existe, según [buscar]. Sin
  /// título, la nota es [origen].
  static DestinoResuelto? resolver(
    String destino,
    Nota? Function(String titulo) buscar, {
    Nota? origen,
  }) {
    for (final lectura in lecturas(destino)) {
      final nota = lectura.nota.isEmpty ? origen : buscar(lectura.nota);
      if (nota != null) return (nota: nota, seccion: lectura.seccion);
    }
    return null;
  }

  /// El título de la nota que se crea al pulsar un enlace a una que no
  /// existe. `[[Nueva#Idea]]` crea «Nueva»; «C# avanzado» no se parte,
  /// porque tras su «#» viene un espacio.
  static String tituloNuevo(String destino) {
    final limpio = destino.trim();
    final i = limpio.lastIndexOf('#');
    if (i <= 0 || i == limpio.length - 1) return limpio;
    if (RegExp(r'\s').hasMatch(limpio[i + 1])) return limpio;
    final nota = limpio.substring(0, i).trim();
    return nota.isEmpty ? limpio : nota;
  }

  static final _noAlfanumerico = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

  /// Para comparar secciones sin mayúsculas, tildes, marcas ni signos:
  /// `[[Nota#plan de acción]]` encuentra «## **Plan de acción:**».
  static String claveSeccion(String texto) =>
      claveBusqueda(texto).replaceAll(_noAlfanumerico, ' ').trim();

  /// El encabezado de [nota] que se llama [seccion], el primero si se repite.
  static Encabezado? encabezado(Nota nota, String seccion) {
    final buscada = claveSeccion(seccion);
    if (buscada.isEmpty) return null;
    return nota.encabezados
        .where((e) => claveSeccion(e.text) == buscada)
        .firstOrNull;
  }

  /// El tramo de la nota que ocupa una sección: desde su encabezado hasta el
  /// siguiente de igual o mayor nivel.
  static ({int inicio, int fin})? tramoSeccion(Nota nota, String seccion) {
    final inicio = encabezado(nota, seccion);
    if (inicio == null) return null;
    final fin = nota.encabezados
        .where((e) => e.offset > inicio.offset && e.level <= inicio.level)
        .firstOrNull;
    return (inicio: inicio.offset, fin: fin?.offset ?? nota.contenido.length);
  }

  /// El texto de una sección, con su encabezado, hasta el siguiente de igual
  /// o mayor nivel.
  static String? textoSeccion(Nota nota, String seccion) {
    final tramo = tramoSeccion(nota, seccion);
    if (tramo == null) return null;
    return nota.contenido.substring(tramo.inicio, tramo.fin).trimRight();
  }
}

/// Dónde se nombra una nota sin enlazarla: su título escrito tal cual, como
/// palabra suelta, fuera de enlaces y de código.
abstract final class MencionesSinEnlazar {
  /// Los títulos más cortos aparecerían en cualquier parte.
  static const largoMinimo = 3;

  static final _protegidos = RegExp(
    r'\[\[[^\]\n]*\]\]'
    r'|!?\[(?:\\.|[^\]\\\n])*\]\([^)\n]*\)'
    r'|<[^>\n]+>'
    r'|https?://\S+'
    r'|^ {0,3}(`{3,}|~{3,})[^\n]*\n[\s\S]*?(?:^ {0,3}\1[^\n]*$|(?![\s\S]))'
    r'|`[^`\n]*`',
    multiLine: true,
  );
  static final _letra = RegExp(r'[\p{L}\p{N}_]', unicode: true);

  /// Dónde empieza cada mención de [titulo] en [fuente]. Sin mayúsculas ni
  /// tildes, y cada una mide lo que el título.
  static List<int> buscar(String fuente, String titulo) {
    final buscado = claveBusqueda(titulo.trim());
    if (buscado.length < largoMinimo) return const [];
    // Lo protegido se tapa con espacios: las posiciones no cambian.
    final texto = claveBusqueda(
      fuente.replaceAllMapped(_protegidos, (m) => ' ' * m[0]!.length),
    );
    final posiciones = <int>[];
    var desde = 0;
    while (true) {
      final i = texto.indexOf(buscado, desde);
      if (i < 0) break;
      final fin = i + buscado.length;
      final suelta =
          (i == 0 || !_letra.hasMatch(texto[i - 1])) &&
          (fin == texto.length || !_letra.hasMatch(texto[fin]));
      if (suelta) posiciones.add(i);
      desde = suelta ? fin : i + 1;
    }
    return posiciones;
  }

  /// [fuente] con la mención de [offset] convertida en enlace a [titulo]. Si
  /// estaba escrita distinto, se conserva lo escrito como texto del enlace.
  /// Nulo si en [offset] ya no está el título.
  static String? enlazar(String fuente, int offset, String titulo) {
    final largo = titulo.trim().length;
    if (offset < 0 || offset + largo > fuente.length) return null;
    final escrito = fuente.substring(offset, offset + largo);
    if (claveBusqueda(escrito) != claveBusqueda(titulo.trim())) return null;
    final limpio = titulo.trim();
    final enlace = escrito == limpio ? '[[$limpio]]' : '[[$limpio|$escrito]]';
    return fuente.replaceRange(offset, offset + largo, enlace);
  }
}
