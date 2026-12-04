import 'diferencias.dart';
import 'nota.dart';

/// Una nota y la copia que la sincronización conservó al encontrar otra
/// versión del mismo documento.
///
/// La sincronización (`mezclarNotas`) nombra cada copia de forma
/// determinista: su identificador es el de la nota original seguido de un
/// guion y los doce primeros caracteres hexadecimales de la huella de la
/// versión recibida, y su título termina en «(conflicto xxxxxx)», con los seis
/// primeros. Las dos cosas viajan con la nota, así que cualquier dispositivo, y
/// cualquier versión anterior de Notekat, reconoce las parejas sin guardar
/// nada más.
class ParejaConflicto {
  const ParejaConflicto({required this.original, required this.copia});

  /// La versión que había en el dispositivo que encontró el conflicto.
  final Nota original;

  /// La versión que llegó del destino de sincronización.
  final Nota copia;
}

final _idCopia = RegExp(r'^(.+)-([0-9a-f]{12})$');

/// Marca que la sincronización añade al título; puede seguirle « (2)» si el
/// título ya estaba ocupado.
final _marcaTitulo = RegExp(r' \(conflicto [0-9a-f]{6}\)(?: \(\d+\))?$');

/// Las copias en conflicto que nadie ha resuelto todavía: siguen fuera de la
/// papelera, conservan la marca en el título y su nota original existe y
/// tampoco está en la papelera. Cambiar el título de la copia o eliminar
/// cualquiera de las dos ya es una forma de resolverlo.
List<ParejaConflicto> parejasEnConflicto(Iterable<Nota> notas) {
  final porId = {for (final nota in notas) nota.id: nota};
  final parejas = <ParejaConflicto>[];
  for (final copia in porId.values) {
    if (copia.eliminada) continue;
    final partes = _idCopia.firstMatch(copia.id);
    if (partes == null) continue;
    final original = porId[partes[1]!];
    if (original == null || original.eliminada) continue;
    if (!copia.titulo.contains(' (conflicto ${partes[2]!.substring(0, 6)})')) {
      continue;
    }
    parejas.add(ParejaConflicto(original: original, copia: copia));
  }
  // Las más recientes primero.
  return parejas
    ..sort((a, b) => b.copia.modificadaEl.compareTo(a.copia.modificadaEl));
}

/// El título que tenía la nota en el otro dispositivo.
String tituloSinConflicto(Nota copia) {
  final titulo = copia.titulo.replaceFirst(_marcaTitulo, '').trim();
  return titulo.isEmpty ? copia.titulo : titulo;
}

/// Las dos versiones en un solo texto: lo común una vez y cada tramo distinto
/// entre marcas, como hace `git`, para editarlo a mano. Sin una versión común
/// anterior no se puede saber quién añadió o quitó cada línea, así que todos
/// los tramos distintos quedan marcados.
String mezclaConMarcas(
  String local,
  String remota, {
  required String etiquetaLocal,
  required String etiquetaRemota,
}) {
  if (local == remota) return local;
  final lineas = <String>[];
  final soloLocal = <String>[];
  final soloRemota = <String>[];
  void cerrarTramo() {
    if (soloLocal.isEmpty && soloRemota.isEmpty) return;
    lineas
      ..add('<<<<<<< $etiquetaLocal')
      ..addAll(soloLocal)
      ..add('=======')
      ..addAll(soloRemota)
      ..add('>>>>>>> $etiquetaRemota');
    soloLocal.clear();
    soloRemota.clear();
  }

  for (final linea in compararLineas(local, remota)) {
    switch (linea.tipo) {
      case TipoLinea.igual:
        cerrarTramo();
        lineas.add(linea.texto);
      case TipoLinea.eliminada:
        soloLocal.add(linea.texto);
      case TipoLinea.anadida:
        soloRemota.add(linea.texto);
    }
  }
  cerrarTramo();
  return lineas.join('\n');
}

/// Si el texto conserva alguna marca de [mezclaConMarcas] sin resolver.
bool tieneMarcasDeConflicto(String texto) =>
    RegExp(r'^(<{7} |={7}$|>{7} )', multiLine: true).hasMatch(texto);
