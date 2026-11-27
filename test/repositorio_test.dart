import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/datos/repositorio_boveda_nativo.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';

void main() {
  late Directory directorio;
  setUp(() async {
    directorio = await Directory.systemTemp.createTemp('notekat-pruebas-');
  });
  tearDown(() async {
    await directorio.delete(recursive: true);
  });

  test('Notekat reabre la bóveda instalada de Glosala en Windows', () async {
    final anterior = Directory(
      '${directorio.path}/app.glosala/Glosala/Glosala/vault',
    );
    final nota = Nota(
      id: 'antes-del-cambio',
      titulo: 'Mi nota de Glosala',
      contenido: 'Conservar el texto del usuario, incluido [[Glosala]].',
      creadaEl: DateTime(2026),
      modificadaEl: DateTime(2026),
    );
    await RepositorioBovedaNativo(anterior)
        .guardar(Boveda(notas: [nota], preferencias: {'idioma': 'de'}));
    final elegida = await directorioBovedaInstalada(
      Directory('${directorio.path}/app.glosala/Notekat'),
      esWindows: true,
    );
    final cargada = await RepositorioBovedaNativo(elegida).cargar();
    expect(elegida.path, anterior.path);
    expect(cargada!.notas.single.aJson(), nota.aJson());
    expect(cargada.preferencias['idioma'], 'de');
    expect(
      await Directory('${directorio.path}/app.glosala/Notekat').exists(),
      isFalse,
    );
  });

  test('Conserva el soporte nativo y la ruta histórica de Linux', () async {
    final soporte = Directory('${directorio.path}/app.glosala.glosala');
    final actual = Directory('${soporte.path}/Glosala/vault');
    expect(
      (await directorioBovedaInstalada(soporte, esWindows: false)).path,
      actual.path,
    );
    final anterior = await Directory('${directorio.path}/glosala/Glosala/vault')
        .create(recursive: true);
    expect(
      (await directorioBovedaInstalada(
        soporte,
        esWindows: false,
        esLinux: true,
      )).path,
      anterior.path,
    );
    await actual.create(recursive: true);
    expect(
      (await directorioBovedaInstalada(
        soporte,
        esWindows: false,
        esLinux: true,
      )).path,
      actual.path,
    );
  });

  test(
    'El marcador portable anterior conserva datos junto al ejecutable',
    () async {
      await File('${directorio.path}/glosala.portable')
          .writeAsString('Glosala portable');
      final elegida = await directorioBovedaPortable(
        directorio,
        esWindows: true,
      );
      expect(elegida!.path, '${directorio.path}/datos/boveda');
      expect(
        await directorioBovedaPortable(directorio, esWindows: false),
        isNull,
      );
    },
  );

  test('Solo el marcador de Windows activa la bóveda portable', () async {
    expect(await directorioBovedaPortable(directorio, esWindows: true), isNull);
    await File('${directorio.path}/notekat.portable').writeAsString('portable');
    expect(
      await directorioBovedaPortable(directorio, esWindows: false),
      isNull,
    );
    final portable = await directorioBovedaPortable(
      directorio,
      esWindows: true,
    );
    // Un destino inaccesible debe fallar sin sustituirlo por otra bóveda.
    await File('${directorio.path}/datos').writeAsString('No es una carpeta');
    await expectLater(
      RepositorioBovedaNativo(portable!).guardar(const Boveda(notas: [])),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('Mover la carpeta portable conserva las notas y preferencias', () async {
    final aplicacion = await Directory('${directorio.path}/Notekat USB')
        .create();
    await File('${aplicacion.path}/notekat.portable').writeAsString('portable');
    final ubicacion = await directorioBovedaPortable(
      aplicacion,
      esWindows: true,
    );
    final nota = Nota(
      id: 'portable',
      titulo: 'Mi nota portátil',
      contenido: 'Conservar al mover la aplicación.',
      creadaEl: DateTime(2026),
      modificadaEl: DateTime(2026),
    );
    await RepositorioBovedaNativo(ubicacion!)
        .guardar(Boveda(notas: [nota], preferencias: {'idioma': 'fr'}));
    final trasladada = await aplicacion.rename('${directorio.path}/Otra ruta');
    final nueva = await directorioBovedaPortable(trasladada, esWindows: true);
    final reabierta = await RepositorioBovedaNativo(nueva!).cargar();
    expect(nueva.path, startsWith(trasladada.path));
    expect(reabierta!.notas.single.aJson(), nota.aJson());
    expect(reabierta.preferencias['idioma'], 'fr');
    expect(await ubicacion.exists(), isFalse);
  });

  test(
    'El lanzador conserva la bóveda fuera del temporal de extracción',
    () async {
      final extraida = await Directory('${directorio.path}/Temporal').create();
      final original = await Directory('${directorio.path}/USB con espacios')
          .create();
      expect(
        await directorioBovedaPortable(
          extraida,
          esWindows: true,
          raizPortable: original.path,
        ),
        isNull,
      );
      await File('${extraida.path}/notekat.portable').writeAsString('portable');
      final boveda = await directorioBovedaPortable(
        extraida,
        esWindows: true,
        raizPortable: original.path,
      );
      await RepositorioBovedaNativo(boveda!)
          .guardar(const Boveda(notas: [], preferencias: {'idioma': 'fr'}));
      await extraida.delete(recursive: true);
      expect(
        (await RepositorioBovedaNativo(
          boveda,
        ).cargar())!.preferencias['idioma'],
        'fr',
      );
      expect(boveda.path, startsWith(original.path));
    },
  );

  test('Reabre archivos Markdown, metadatos Unicode y preferencias', () async {
    final repositorio = RepositorioBovedaNativo(directorio);
    final nota = Nota(
      id: 'segura',
      titulo: 'Diseño: "ñ"',
      contenido: '# Hola\n\nTexto con áéíóú y [[Idea]].\n',
      carpeta: 'Personal',
      creadaEl: DateTime(2026),
      modificadaEl: DateTime(2026),
      favorita: true,
    );
    await repositorio.guardar(
      Boveda(
        notas: [nota],
        carpetas: ['Vacía'],
        preferencias: {'idioma': 'fr'},
      ),
    );
    final cargada = await RepositorioBovedaNativo(directorio).cargar();
    expect(cargada!.notas.single.aJson(), nota.aJson());
    expect(cargada.preferencias['idioma'], 'fr');
    expect(cargada.carpetas, ['Vacía']);
    expect(
      await File('${directorio.path}/notes/segura.md').readAsString(),
      contains('# Hola'),
    );
    await repositorio.guardar(
      Boveda(
        notas: [nota.copiar(contenido: 'Segunda versión', eliminada: true)],
      ),
    );
    final actualizada = await RepositorioBovedaNativo(directorio).cargar();
    expect(actualizada!.notas.single.contenido, 'Segunda versión');
    expect(actualizada.notas.single.eliminada, isTrue);
  });

  test(
    'Un archivo dañado no se sustituye por una bóveda de bienvenida',
    () async {
      await Directory('${directorio.path}/notes').create();
      final archivo = File('${directorio.path}/notes/rota.md');
      await archivo.writeAsString('Contenido sin metadatos');
      expect(RepositorioBovedaNativo(directorio).cargar, throwsFormatException);
      expect(await archivo.readAsString(), 'Contenido sin metadatos');
    },
  );
}
