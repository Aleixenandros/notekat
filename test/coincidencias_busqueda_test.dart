import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/dominio/coincidencias_busqueda.dart';

void main() {
  List<String> halladas(String texto, String consulta) => [
    for (final tramo in coincidenciasEn(texto, palabrasBusqueda(consulta)))
      texto.substring(tramo.inicio, tramo.fin),
  ];

  test('Las palabras de la consulta se comparan sin mayúsculas ni tildes', () {
    expect(palabrasBusqueda('  CANCIÓN   de\tcuna '), [
      'cancion',
      'de',
      'cuna',
    ]);
    expect(palabrasBusqueda('   '), isEmpty);
    expect(palabrasBusqueda(''), isEmpty);
  });

  test('«cancion» encuentra «canción», «CANCIÓN» y «cancion», cada una en '
      'su sitio', () {
    const texto = 'La canción, otra CANCIÓN y una cancion más.';
    expect(halladas(texto, 'cancion'), ['canción', 'CANCIÓN', 'cancion']);
    expect(halladas(texto, 'CANCIÓN'), ['canción', 'CANCIÓN', 'cancion']);
    // La eñe es otra letra: «ano» no es «año».
    expect(halladas('Un año y un ano.', 'ano'), ['ano']);
  });

  test('Con varias palabras se señalan todas, en el orden del texto', () {
    const texto = 'El mar trae la marea; otra vez el MAR.';
    expect(halladas(texto, 'marea mar'), ['mar', 'marea', 'MAR']);
    // Repetir una palabra en la consulta no repite sus coincidencias.
    expect(halladas(texto, 'mar mar'), ['mar', 'mar', 'MAR']);
  });

  test('Las coincidencias no se solapan: gana la que empieza antes y, a '
      'igual principio, la más larga', () {
    expect(halladas('aaaa', 'aa'), ['aa', 'aa']);
    expect(halladas('cantante', 'canta ante'), ['canta']);
  });

  test('Una frase se busca entera', () {
    const texto = 'La canción del final y la canción de cuna.';
    final tramos = coincidenciasEn(texto, ['cancion del final']);
    expect(tramos, hasLength(1));
    expect(
      texto.substring(tramos.single.inicio, tramos.single.fin),
      'canción del final',
    );
  });

  test('Sin términos o sin texto no hay coincidencias', () {
    expect(coincidenciasEn('Algo de texto.', const []), isEmpty);
    expect(coincidenciasEn('Algo de texto.', const ['']), isEmpty);
    expect(coincidenciasEn('', const ['algo']), isEmpty);
  });
}
