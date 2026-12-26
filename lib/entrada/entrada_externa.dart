import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../dominio/enlace_notekat.dart';
import '../interfaz/edicion/adjuntos_entrantes.dart' show nombreFoto;
import 'archivo_externo.dart';

/// Algo que otro programa entrega a Notekat: un enlace propio, archivos para
/// abrir o texto y archivos compartidos.
class EntradaExterna {
  const EntradaExterna({
    this.enlace,
    this.titulo = '',
    this.texto = '',
    this.archivos = const [],
    this.fallidos = 0,
  });

  final String? enlace;
  final String titulo;
  final String texto;
  final List<ArchivoExterno> archivos;

  /// Archivos que no se han podido recoger de quien los comparte.
  final int fallidos;

  /// Lo que envía la parte nativa. Nulo si no hay nada que hacer con ello.
  static EntradaExterna? deMapa(Object? dato) {
    if (dato is! Map) return null;
    var enlace = dato['enlace'] as String?;
    final archivos = [
      for (final archivo in dato['archivos'] as List? ?? const [])
        if (archivo is Map && archivo['ruta'] is String)
          ArchivoExterno(
            archivo['ruta'] as String,
            nombre: archivo['nombre'] as String?,
            temporal: true,
          ),
    ];
    // En el escritorio llega lo escrito en la orden: un enlace o una ruta.
    final argumento = dato['argumento'] as String?;
    if (argumento != null && argumento.isNotEmpty) {
      if (EnlaceNotekat.esEnlace(argumento)) {
        enlace = argumento;
      } else if (ArchivoExterno.deArgumento(argumento) case final archivo?) {
        archivos.add(archivo);
      }
    }
    final entrada = EntradaExterna(
      enlace: enlace,
      titulo: (dato['titulo'] as String? ?? '').trim(),
      texto: (dato['texto'] as String? ?? '').trim(),
      archivos: archivos,
      fallidos: dato['fallidos'] as int? ?? 0,
    );
    return entrada.vacia ? null : entrada;
  }

  bool get vacia =>
      enlace == null && texto.isEmpty && archivos.isEmpty && fallidos == 0;
}

/// Recoge lo que llega de otros programas y lo pasa, de uno en uno y en su
/// orden, a la pantalla que esté escuchando. La parte nativa lo guarda hasta
/// que la bóveda está abierta y alguien lo pide.
class BuzonEntrada {
  BuzonEntrada._();
  static final instancia = BuzonEntrada._();

  static const _canal = MethodChannel('notekat/entrada');

  Future<void> Function(EntradaExterna entrada)? _atender;
  Future<void> _turno = Future.value();
  bool _fotoRecuperada = false;

  void escuchar(Future<void> Function(EntradaExterna entrada) atender) {
    _atender = atender;
    // Un aviso de la pantalla anterior, si quedó abierto, ya no termina.
    _turno = Future.value();
    if (kIsWeb) return;
    _canal.setMethodCallHandler((llamada) async {
      if (llamada.method == 'llega') _recoger();
    });
    unawaited(_recuperarFoto());
    _recoger();
  }

  /// Android puede cerrar Notekat mientras la cámara está abierta: la foto que
  /// se hizo entonces espera a que vuelva.
  Future<void> _recuperarFoto() async {
    if (_fotoRecuperada || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    _fotoRecuperada = true;
    final List<XFile> fotos;
    try {
      fotos = (await ImagePicker().retrieveLostData()).files ?? const [];
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
    if (fotos.isEmpty) return;
    final entrada = EntradaExterna(
      archivos: [
        for (final foto in fotos)
          ArchivoExterno(
            foto.path,
            nombre: nombreFoto(foto.name, DateTime.now()),
            temporal: true,
          ),
      ],
    );
    _turno = _turno.then((_) => _entregar(entrada));
  }

  /// Al cambiar de bóveda, la pantalla nueva escucha antes de que se retire
  /// la anterior: solo deja de atender quien lo estaba haciendo.
  void dejar(Future<void> Function(EntradaExterna entrada) atender) {
    if (_atender == atender) _atender = null;
  }

  void _recoger() {
    _turno = _turno.then((_) async {
      if (_atender == null) return;
      final List<Object?>? datos;
      try {
        datos = await _canal.invokeListMethod<Object?>('pendientes');
      } on MissingPluginException {
        return;
      } on PlatformException {
        return;
      }
      // Los archivos que se abren a la vez llegan como una sola entrega.
      final sueltos = <ArchivoExterno>[];
      final entradas = <EntradaExterna>[];
      for (final dato in datos ?? const []) {
        final entrada = EntradaExterna.deMapa(dato);
        if (entrada == null) continue;
        if (dato is Map &&
            dato['argumento'] != null &&
            entrada.enlace == null) {
          sueltos.addAll(entrada.archivos);
        } else {
          entradas.add(entrada);
        }
      }
      if (sueltos.isNotEmpty) entradas.add(EntradaExterna(archivos: sueltos));
      for (final entrada in entradas) {
        await _entregar(entrada);
      }
    });
  }

  Future<void> _entregar(EntradaExterna entrada) async {
    try {
      await _atender?.call(entrada);
    } catch (error, traza) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: traza, library: 'entrada'),
      );
    }
  }
}
