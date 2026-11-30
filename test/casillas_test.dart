import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/dominio/casillas.dart';

void main() {
  test('Cambia solo la casilla pulsada, en el orden del renderizador', () {
    const texto = '- [ ] padre\n  - [x] hija\n- [ ] otra\n\n1. [X] numerada\n';
    // La anidada se crea antes que la que la contiene.
    expect(Casillas.estados(texto), [true, false, false, true]);
    expect(Casillas.alternar(texto, 0), texto.replaceFirst('[x]', '[ ]'));
    expect(
      Casillas.alternar(texto, 1),
      texto.replaceFirst('[ ] padre', '[x] padre'),
    );
    expect(
      Casillas.alternar(texto, 2),
      texto.replaceFirst('[ ] otra', '[x] otra'),
    );
    expect(Casillas.alternar(texto, 3), texto.replaceFirst('[X]', '[ ]'));
    // Un segundo recorrido sin reiniciar la cuenta apunta a la misma.
    expect(Casillas.alternar(texto, 4), Casillas.alternar(texto, 0));
  });

  test('No toca código ni texto parecido', () {
    const texto =
        '```\n- [ ] código\n```\n\n[ ] suelto\n\n> - [ ] citada\r\n\n- [ ] suelta\n\n- [ ] separada\n';
    expect(Casillas.estados(texto), [false, false, false]);
    expect(
      Casillas.alternar(texto, 0),
      texto.replaceFirst('[ ] citada', '[x] citada'),
    );
    expect(
      Casillas.alternar(texto, 2),
      texto.replaceFirst('[ ] separada', '[x] separada'),
    );
    expect(Casillas.alternar('```\n- [ ] a\n```', 0), isNull);
  });
}
