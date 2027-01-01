import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;

import '../aplicacion/controlador_boveda.dart';
import '../avisos/aviso.dart';
import '../avisos/servicio_avisos.dart';

/// Da al widget de Android lo que enseña: los próximos recordatorios y las
/// últimas notas del espacio abierto. El widget lo guarda, porque casi siempre
/// se ve con Notekat cerrada.
class WidgetInicio {
  WidgetInicio(
    this.controlador, {
    required this.avisos,
    this.espera = const Duration(seconds: 1),
  }) {
    if (!disponible) return;
    controlador.addListener(_alCambiar);
    _ciclo = AppLifecycleListener(onHide: () => unawaited(enviar()));
    _alCambiar();
  }

  final ControladorBoveda controlador;
  final ServicioAvisos avisos;
  final Duration espera;

  static const _canal = MethodChannel('notekat/widget');

  /// Lo que cabe en el widget más alto.
  static const maximo = 10;

  static bool get disponible =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Timer? _pendiente;
  AppLifecycleListener? _ciclo;
  String? _enviado;

  void _alCambiar() {
    _pendiente?.cancel();
    _pendiente = Timer(espera, () => unawaited(enviar()));
  }

  static String _enlace(String peticion, String id) =>
      'notekat://$peticion?id=${Uri.encodeQueryComponent(id)}';

  Map<String, Object?> get contenido {
    final notas = [
      for (final nota in controlador.notasActivas)
        if (!nota.plantilla) nota,
    ]..sort((a, b) => b.modificadaEl.compareTo(a.modificadaEl));
    return {
      'recordatorios': [
        for (final aviso in avisos.proximos.take(maximo))
          {
            'titulo': aviso.titulo,
            'cuando': aviso.cuando.millisecondsSinceEpoch,
            'enlace': _enlace(switch (aviso.origen) {
              OrigenAviso.tarea => 'tarea',
              OrigenAviso.evento => 'evento',
            }, aviso.id),
          },
      ],
      'notas': [
        for (final nota in notas.take(maximo))
          {'titulo': nota.titulo, 'enlace': _enlace('nota', nota.id)},
      ],
    };
  }

  Future<void> enviar() async {
    _pendiente?.cancel();
    final datos = jsonEncode(contenido);
    if (datos == _enviado) return;
    _enviado = datos;
    try {
      await _canal.invokeMethod<void>('mostrar', datos);
    } on PlatformException catch (error) {
      debugPrint('No se ha actualizado el widget: $error');
    } on MissingPluginException {
      // En las pruebas no hay parte nativa.
    }
  }

  void cerrar() {
    _pendiente?.cancel();
    _ciclo?.dispose();
    controlador.removeListener(_alCambiar);
  }
}
