import 'nota.dart';

typedef NotaConMenciones = ({Nota nota, List<int> posiciones});

/// Dónde nombra cada nota a otra, recordado mientras no cambien ni el título
/// que se busca ni el texto de la nota. Quien lo enseña puede reconstruirse
/// sin volver a recorrer los textos, y editar una nota solo obliga a releer
/// esa (TEC-01).
class MencionesRecordadas {
  MencionesRecordadas(this._buscar);

  /// Dónde está un título en un texto: lo que se recuerda de cada nota.
  final List<int> Function(String fuente, String titulo) _buscar;

  /// Letras que se leen de una vez sin retener la interfaz.
  static const tandaHabitual = 100000;

  String _titulo = '';
  final _leidas = <String, ({String contenido, List<int> posiciones})>{};

  /// Lo recordado vale para un título: con otro se empieza de nuevo.
  void _para(String titulo) {
    if (titulo == _titulo) return;
    _titulo = titulo;
    _leidas.clear();
  }

  List<int>? _recordadas(Nota nota) {
    final leida = _leidas[nota.id];
    if (leida == null || leida.contenido != nota.contenido) return null;
    // El mismo texto en otra copia, tras volver a cargar la nota: se guarda la
    // nueva para que la próxima comparación no tenga que recorrerlas.
    if (!identical(leida.contenido, nota.contenido)) {
      _leidas[nota.id] = (
        contenido: nota.contenido,
        posiciones: leida.posiciones,
      );
    }
    return leida.posiciones;
  }

  List<int> _leer(Nota nota) {
    final posiciones = _buscar(nota.contenido, _titulo);
    _leidas[nota.id] = (contenido: nota.contenido, posiciones: posiciones);
    return posiciones;
  }

  /// Dónde nombra [nota] a [titulo].
  List<int> de(Nota nota, String titulo) {
    _para(titulo);
    return _recordadas(nota) ?? _leer(nota);
  }

  /// Las de [notas] que nombran a [titulo], en su orden, con dónde. De lo que
  /// no tenía recordado lee hasta llegar a [tanda] letras: si quedan notas
  /// por leer, `completo` es falso y al pedirlo otra vez sigue con ellas.
  ({List<NotaConMenciones> notas, bool completo}) entre(
    Iterable<Nota> notas,
    String titulo, {
    int tanda = tandaHabitual,
  }) {
    _para(titulo);
    final halladas = <NotaConMenciones>[];
    final vigentes = <String>{};
    var leidas = 0;
    var completo = true;
    for (final nota in notas) {
      vigentes.add(nota.id);
      var posiciones = _recordadas(nota);
      if (posiciones == null) {
        // Al menos una por tanda, para acabar siempre.
        if (leidas > 0 && leidas >= tanda) {
          completo = false;
          continue;
        }
        // Una nota vacía también cuenta.
        leidas += nota.contenido.length + 1;
        posiciones = _leer(nota);
      }
      if (posiciones.isNotEmpty) {
        halladas.add((nota: nota, posiciones: posiciones));
      }
    }
    // Lo de las notas que ya no están no se guarda.
    _leidas.removeWhere((id, _) => !vigentes.contains(id));
    return (notas: halladas, completo: completo);
  }
}
