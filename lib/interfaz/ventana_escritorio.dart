import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

import '../datos/memoria_ventana.dart';

/// La integración nativa solo se activa desde el arranque de escritorio.
class VentanaEscritorio extends ChangeNotifier with WindowListener {
  VentanaEscritorio({this.leer = leerVentana, this.escribir = guardarVentana});

  final Future<Map<String, dynamic>?> Function() leer;
  final Future<void> Function(Map<String, dynamic>) escribir;
  static final instancia = VentanaEscritorio();

  static const minimo = Size(640, 480);
  Size? _tamano;
  Timer? _espera;

  bool activa = false;
  bool maximizada = false;
  bool _cerrando = false;
  Future<bool> Function()? antesDeCerrar;

  Future<void> inicializar() async {
    if (kIsWeb ||
        !{
          TargetPlatform.linux,
          TargetPlatform.windows,
          TargetPlatform.macOS,
        }.contains(defaultTargetPlatform)) {
      return;
    }
    await windowManager.ensureInitialized();
    final recordada = await leer();
    _tamano = tamanoRecordado(recordada, _pantalla);
    windowManager.addListener(this);
    await windowManager.setPreventClose(true);
    await windowManager.waitUntilReadyToShow(
      WindowOptions(
        title: 'Notekat',
        size: _tamano,
        minimumSize: minimo,
        titleBarStyle: TitleBarStyle.hidden,
        windowButtonVisibility: false,
      ),
    );
    if (recordada?['maximizada'] == true) await windowManager.maximize();
    maximizada = await windowManager.isMaximized();
    activa = true;
  }

  static Size? get _pantalla {
    final pantallas = WidgetsBinding.instance.platformDispatcher.displays;
    var ancho = 0.0, alto = 0.0;
    for (final pantalla in pantallas) {
      ancho = math.max(ancho, pantalla.size.width / pantalla.devicePixelRatio);
      alto = math.max(alto, pantalla.size.height / pantalla.devicePixelRatio);
    }
    return ancho >= minimo.width && alto >= minimo.height
        ? Size(ancho, alto)
        : null;
  }

  /// El tamaño guardado, sin exceder la pantalla de ahora.
  static Size? tamanoRecordado(Map<String, dynamic>? datos, Size? pantalla) {
    final ancho = datos?['ancho'], alto = datos?['alto'];
    if (ancho is! num || alto is! num || !ancho.isFinite || !alto.isFinite) {
      return null;
    }
    return Size(
      ancho.toDouble().clamp(minimo.width, pantalla?.width ?? 10000),
      alto.toDouble().clamp(minimo.height, pantalla?.height ?? 10000),
    );
  }

  /// Maximizada o a pantalla completa, se conserva el tamaño anterior.
  Future<void> recordar() async {
    _espera?.cancel();
    _espera = null;
    try {
      final ampliada = await windowManager.isMaximized();
      if (!ampliada &&
          !await windowManager.isFullScreen() &&
          !await windowManager.isMinimized()) {
        _tamano = await windowManager.getSize();
      }
      await escribir({
        if (_tamano case final tamano?) ...{
          'ancho': tamano.width,
          'alto': tamano.height,
        },
        'maximizada': ampliada,
      });
    } catch (_) {
      // No recordar el tamaño no debe impedir cerrar.
    }
  }

  @override
  void onWindowResize() {
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 500), recordar);
  }

  @override
  void dispose() {
    _espera?.cancel();
    super.dispose();
  }

  Future<void> minimizar() => windowManager.minimize();
  Future<void> arrastrar() => windowManager.startDragging();

  Future<void> alternarMaximizada() async {
    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
  }

  /// También cubre Alt+F4 y el cierre solicitado por el sistema.
  Future<void> cerrar() async {
    if (_cerrando) return;
    _cerrando = true;
    try {
      if (await antesDeCerrar?.call() ?? true) {
        if (activa) await recordar();
        await windowManager.destroy();
      }
    } finally {
      _cerrando = false;
    }
  }

  @override
  void onWindowClose() => cerrar();

  @override
  void onWindowMaximize() {
    maximizada = true;
    notifyListeners();
  }

  @override
  void onWindowUnmaximize() {
    maximizada = false;
    notifyListeners();
  }
}

class BordeVentana extends StatelessWidget {
  const BordeVentana({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ventana = VentanaEscritorio.instancia;
    if (!ventana.activa) return child;
    return ListenableBuilder(
      listenable: ventana,
      builder: (_, _) => DragToResizeArea(
        resizeEdgeSize: 4,
        enableResizeEdges: ventana.maximizada ? [] : null,
        child: child,
      ),
    );
  }
}
