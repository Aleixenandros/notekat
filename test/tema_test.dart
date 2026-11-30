// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/interfaz/tema_aplicacion.dart';

double contraste(Color a, Color b) {
  final la = a.computeLuminance() + .05, lb = b.computeLuminance() + .05;
  return la > lb ? la / lb : lb / la;
}

void main() {
  test('El tema predeterminado es Zafiro, azul sobre fondo blanco', () {
    expect(TemaAplicacion.predeterminado, 'zafiro');
    final tema = TemaAplicacion.build(Brightness.light);
    expect(tema.scaffoldBackgroundColor, const Color(0xFFFFFFFF));
    expect(tema.colorScheme.primary, const Color(0xFF1D4F9E));
    final desconocido = TemaAplicacion.build(
      Brightness.light,
      tema: 'inexistente',
    );
    expect(desconocido.colorScheme.primary, tema.colorScheme.primary);
  });

  for (final clave in ['zafiro', 'esmeralda']) {
    for (final apariencia in Brightness.values) {
      test('$clave ${apariencia.name} tiene contraste suficiente', () {
        final tema = TemaAplicacion.build(apariencia, tema: clave);
        final colores = tema.extension<ColoresNotekat>()!;
        final fondos = [
          tema.scaffoldBackgroundColor,
          colores.lateral,
          colores.carril,
          colores.elevada,
          tema.inputDecorationTheme.fillColor!,
        ];
        for (final fondo in fondos) {
          for (final texto in [
            colores.tenue,
            tema.colorScheme.primary,
            tema.textTheme.bodyMedium!.color!,
          ]) {
            expect(contraste(texto, fondo), greaterThanOrEqualTo(4.5));
          }
          expect(
            contraste(tema.iconTheme.color!, fondo),
            greaterThanOrEqualTo(3),
          );
        }
        expect(
          contraste(tema.colorScheme.onPrimary, tema.colorScheme.primary),
          greaterThanOrEqualTo(4.5),
        );
      });
    }
  }
}
