import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => GestorIdiomas.instancia.cargar());
  tearDown(() => GestorIdiomas.instancia.actual = 'es');

  test(
    'Los cinco catálogos tienen las mismas claves y sustituyen marcadores',
    () {
      final gestor = GestorIdiomas.instancia;
      for (final codigo in GestorIdiomas.disponibles.keys) {
        final textos = gestor.validar(
          File('recursos/idiomas/$codigo.xml').readAsStringSync(),
          codigo,
        );
        expect(textos.length, greaterThan(170));
        gestor.actual = codigo;
        expect(t('{cantidad} palabras', {'cantidad': 12}), startsWith('12 '));
      }
      gestor.actual = 'en';
      expect(t('Nueva nota'), 'New note');
    },
  );

  test(
    'El editor rechaza XML inválido, catálogos incompletos y cambios de idioma',
    () {
      final gestor = GestorIdiomas.instancia;
      expect(
        () => gestor.validar(
          '<idioma codigo="en"><texto clave="x">X</texto></idioma>',
          'en',
        ),
        throwsFormatException,
      );
      expect(
        () => gestor.validar(gestor.original('fr'), 'en'),
        throwsFormatException,
      );
      expect(
        () => gestor.validar('<!DOCTYPE x><idioma codigo="es"/>', 'es'),
        throwsFormatException,
      );
    },
  );

  test('Se aplica una traducción editada sin cambiar las claves', () {
    final gestor = GestorIdiomas.instancia;
    final original = gestor.original('en');
    gestor.aplicar('en', original.replaceFirst('>New note<', '>My new note<'));
    gestor.actual = 'en';
    expect(t('Nueva nota'), 'My new note');
    gestor.aplicar('en', original);
  });

  test('Las traducciones propias de una bóveda no pasan a otra', () {
    final gestor = GestorIdiomas.instancia..actual = 'en';
    gestor.usarPersonales({
      'idioma_xml_en':
          '<idioma codigo="en"><texto clave="Nueva nota">My note</texto>'
          '</idioma>',
    });
    expect(t('Nueva nota'), 'My note');
    // Otra bóveda sin traducciones propias.
    gestor.usarPersonales(const {});
    expect(t('Nueva nota'), 'New note');
    gestor.actual = 'es';
  });

  test('Las entidades XML se rechazan aunque vayan en minúsculas', () {
    expect(
      () => GestorIdiomas.instancia.validar(
        '<!doctype idioma><idioma codigo="es"/>',
        'es',
      ),
      throwsFormatException,
    );
  });

  test('Una actualización completa claves nuevas y conserva ediciones XML', () {
    final gestor = GestorIdiomas.instancia;
    const anterior =
        '<idioma codigo="en"><texto clave="Nueva nota">My note</texto></idioma>';
    final completo = gestor.completarCatalogo('en', anterior);
    final textos = gestor.validar(completo, 'en');
    expect(textos['Nueva nota'], 'My note');
    expect(textos['Exportar a…'], 'Export to…');
    expect(() => gestor.validar(anterior, 'en'), throwsFormatException);
  });

  test('Una traducción no puede perder ni inventar marcadores', () {
    final gestor = GestorIdiomas.instancia;
    String catalogo(String texto) =>
        '<idioma codigo="en"><texto clave="{cantidad} palabras">$texto</texto>'
        '</idioma>';
    Map<String, String> validar(String texto) =>
        gestor.validar(catalogo(texto), 'en', exigirTodasLasClaves: false);

    expect(validar('{cantidad} words'), {
      '{cantidad} palabras': '{cantidad} words',
    });
    expect(
      () => validar('many words'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'mensaje',
          'Faltan marcadores de sustitución en: {cantidad} palabras',
        ),
      ),
    );
    // Antes pasaba: «{count}» no se sustituye nunca y se vería tal cual.
    expect(
      () => validar('{cantidad} of {count} words'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'mensaje',
          'Sobran marcadores de sustitución ({count}) en: {cantidad} palabras',
        ),
      ),
    );
    // Las llaves que no forman un marcador siguen siendo texto corriente.
    expect(validar('{cantidad} words { }'), isNotEmpty);
  });

  test('Un catálogo guardado con marcadores de más no impide arrancar', () {
    final gestor = GestorIdiomas.instancia;
    const guardado =
        '<idioma codigo="en">'
        '<texto clave="Nueva nota">My note</texto>'
        '<texto clave="{cantidad} palabras">{cantidad} of {count} words</texto>'
        '</idioma>';
    expect(
      () => gestor.validar(guardado, 'en', exigirTodasLasClaves: false),
      throwsFormatException,
    );
    final textos = gestor.validar(
      gestor.completarCatalogo('en', guardado),
      'en',
    );
    expect(textos['Nueva nota'], 'My note');
    expect(textos['{cantidad} palabras'], '{cantidad} words');
  });
}
