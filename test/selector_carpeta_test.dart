// ignore_for_file: deprecated_member_use
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/carpeta_importacion.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/datos/ubicacion_boveda.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';
import 'package:notekat/interfaz/componentes/selector_carpeta.dart';
import 'package:notekat/interfaz/modulos/panel_sincronizacion.dart';
import 'package:notekat/interfaz/modulos/panel_ubicacion.dart';
import 'package:notekat/sincronizacion/almacen_secreto.dart';
import 'package:notekat/sincronizacion/cuenta_google.dart';
import 'package:notekat/sincronizacion/gestor_sincronizacion.dart';

import 'soporte/repositorio_memoria.dart';

/// Hace de selector del sistema. Como los de escritorio y los de Apple, deja
/// que la interfaz común convierta la ruta en un URI `file`; con [arbol]
/// responde como Android, con el árbol `content://` de la carpeta.
class _SelectorCarpetas extends FilePickerPlatform {
  _SelectorCarpetas(this.ruta, {this.arbol});
  final String? ruta;
  final Uri? arbol;
  final llamadas = <String>[];
  String? titulo;

  @override
  Future<Uri?> pickDirectory({
    String? dialogTitle,
    String? initialDirectory,
    AndroidOptions androidOptions = const AndroidOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) {
    llamadas.add('pickDirectory');
    if (arbol != null) return Future.value(arbol);
    return super.pickDirectory(dialogTitle: dialogTitle);
  }

  @override
  Future<String?> getDirectoryPath({
    String? dialogTitle,
    String? initialDirectory,
    AndroidOptions androidOptions = const AndroidOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    llamadas.add('getDirectoryPath');
    titulo = dialogTitle;
    return ruta;
  }
}

class _Llavero implements AlmacenSecreto {
  @override
  Future<String?> leer(String clave) async => null;
  @override
  Future<void> guardar(String clave, String? valor) async {}
}

class _Cuenta implements CuentaGoogle {
  @override
  bool get disponible => false;
  @override
  Future<void> desconectar() async {}
  @override
  Future<void> recordar(bool valor) async {}
  @override
  Future<String> token({bool renovar = false, bool interactivo = true}) =>
      throw const PermisoGoogleNecesario();
}

/// Solo examina: anota la carpeta que le llega del selector.
class _UbicacionExaminada implements UbicacionBoveda {
  final examinadas = <String>[];
  @override
  String get actual => '/fabrica';
  @override
  String get predeterminada => '/fabrica';
  @override
  bool get personalizada => false;
  @override
  String? carpetaEspacio(String id) => null;
  @override
  Future<DestinoBoveda> examinar(String carpeta) async {
    examinadas.add(carpeta);
    return (ruta: carpeta, tieneBoveda: false);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  _SelectorCarpetas instalar(String? ruta, {Uri? arbol}) {
    final anterior = FilePickerPlatform.instance;
    final selector = _SelectorCarpetas(ruta, arbol: arbol);
    FilePickerPlatform.instance = selector;
    addTearDown(() => FilePickerPlatform.instance = anterior);
    return selector;
  }

  // Las pruebas se ejecutan como si fueran Android si no se dice otra cosa.
  void enPlataforma(TargetPlatform plataforma) {
    debugDefaultTargetPlatformOverride = plataforma;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
  }

  test('Fuera de Android se pide con pickDirectory y llega la ruta de '
      'siempre, sin barra final', () async {
    const rutas = [
      '/home/ana/Notas',
      '/home/ana/Mis notas #1 (100%)',
      '/Volumes/Año 2026/Bóveda',
      '/',
    ];
    for (final plataforma in const [
      TargetPlatform.linux,
      TargetPlatform.macOS,
      TargetPlatform.iOS,
    ]) {
      enPlataforma(plataforma);
      for (final ruta in rutas) {
        final selector = instalar(ruta);
        expect(
          await seleccionarCarpeta(titulo: 'Importar carpeta'),
          ruta,
          reason: '$plataforma',
        );
        expect(selector.llamadas.first, 'pickDirectory');
        expect(selector.titulo, 'Importar carpeta');
      }
    }
  });

  test('En Windows se conservan la unidad, las barras invertidas y las rutas '
      'de red', () async {
    enPlataforma(TargetPlatform.windows);
    for (final ruta in const [
      r'C:\Users\Ana\Mis notas',
      r'D:\',
      r'\\nas\notas\Bóveda #2',
    ]) {
      final selector = instalar(ruta);
      expect(await seleccionarCarpeta(), ruta);
      expect(selector.llamadas.first, 'pickDirectory');
    }
  });

  test('En Android se conserva la ruta de archivos y no se pide el árbol '
      'content://', () async {
    enPlataforma(TargetPlatform.android);
    const ruta = '/storage/emulated/0/Documents/Notas';
    final selector = instalar(
      ruta,
      arbol: Uri.parse(
        'content://com.android.externalstorage.documents/tree/'
        'primary%3ADocuments%2FNotas',
      ),
    );
    expect(await seleccionarCarpeta(titulo: 'Importar carpeta'), ruta);
    expect(selector.llamadas, ['getDirectoryPath']);
    expect(selector.titulo, 'Importar carpeta');
  });

  test('Cancelar devuelve null en todas las plataformas', () async {
    for (final plataforma in TargetPlatform.values) {
      enPlataforma(plataforma);
      instalar(null);
      expect(await seleccionarCarpeta(), isNull, reason: '$plataforma');
    }
  });

  test('Un URI que no es de archivo no se entrega como si fuera una '
      'ruta', () async {
    enPlataforma(TargetPlatform.linux);
    instalar(
      null,
      arbol: Uri.parse('content://proveedor/tree/primary%3ANotas'),
    );
    await expectLater(seleccionarCarpeta(), throwsUnsupportedError);
  });

  test('La carpeta elegida se lee con sus subcarpetas', () async {
    final temporal = await Directory.systemTemp.createTemp('notekat-');
    addTearDown(() => temporal.delete(recursive: true));
    final raiz = Directory('${temporal.path}/Mis apuntes #1 (100%)');
    for (final nombre in const ['tema.md', 'sub/otro.md', 'sub/más/fin.md']) {
      final archivo = File('${raiz.path}/$nombre');
      await archivo.create(recursive: true);
      await archivo.writeAsString('Texto');
    }
    enPlataforma(TargetPlatform.linux);
    final selector = instalar(raiz.path);

    final ruta = await seleccionarCarpeta();
    expect(ruta, raiz.path);
    expect(selector.llamadas.first, 'pickDirectory');
    final origen = await archivosDeCarpeta(ruta!);
    expect(origen.map((a) => a.ruta).toSet(), {
      'Mis apuntes #1 (100%)/tema.md',
      'Mis apuntes #1 (100%)/sub/otro.md',
      'Mis apuntes #1 (100%)/sub/más/fin.md',
    });
  });

  group('Paneles', () {
    setUpAll(GestorIdiomas.instancia.cargar);

    Future<ControladorBoveda> controlador() async {
      final c = ControladorBoveda(RepositorioMemoria());
      await c.inicializar();
      addTearDown(c.dispose);
      return c;
    }

    testWidgets(
      'La carpeta de sincronización se guarda como la da el sistema y '
      'cancelar la conserva',
      (probador) async {
        const ruta = '/mnt/nas/Notas compartidas';
        final c = await controlador();
        c
          ..configurar('plugin_sincronizacion', true)
          ..configurar('tipo_sincronizacion', 'carpeta');
        final gestor = GestorSincronizacion(
          c,
          almacen: _Llavero(),
          cuenta: _Cuenta(),
        );
        addTearDown(gestor.dispose);
        await probador.pumpWidget(
          MaterialApp(
            home: Scaffold(body: PanelSincronizacion(gestor: gestor)),
          ),
        );
        expect(find.text('Ninguna carpeta seleccionada'), findsOneWidget);

        final selector = instalar(ruta);
        await probador.tap(find.text('Elegir carpeta'));
        await probador.pumpAndSettle();
        expect(selector.llamadas.first, 'pickDirectory');
        expect(gestor.carpeta, ruta);
        expect(find.text(ruta), findsOneWidget);

        instalar(null);
        await probador.tap(find.text('Elegir carpeta'));
        await probador.pumpAndSettle();
        expect(gestor.carpeta, ruta);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.linux),
    );

    testWidgets(
      'Cambiar la ubicación examina la carpeta que da el selector del sistema',
      (probador) async {
        final ruta = defaultTargetPlatform == TargetPlatform.windows
            ? r'D:\Bóvedas\Notas'
            : '/media/disco/Bóvedas/Notas';
        final c = await controlador();
        final sincronizacion = GestorSincronizacion(
          c,
          almacen: _Llavero(),
          cuenta: _Cuenta(),
        );
        addTearDown(sincronizacion.dispose);
        final ubicacion = _UbicacionExaminada();
        final selector = instalar(ruta);
        await probador.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: PanelUbicacion(
                  ubicacion: ubicacion,
                  controlador: c,
                  sincronizacion: sincronizacion,
                ),
              ),
            ),
          ),
        );
        await probador.tap(find.byKey(const Key('cambiar-ubicacion')));
        await probador.pumpAndSettle();
        expect(selector.llamadas.first, 'pickDirectory');
        expect(ubicacion.examinadas, [ruta]);
        expect(find.text(ruta), findsOneWidget);
        await probador.tap(find.text('Cancelar'));
        await probador.pumpAndSettle();
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.linux,
        TargetPlatform.windows,
      }),
    );
  });
}
