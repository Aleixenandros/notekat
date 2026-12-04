// ignore_for_file: deprecated_member_use
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Si el sistema pide reducir el movimiento: los iconos se quedan quietos y
/// el estado se sigue leyendo por el color y el texto.
bool _sinMovimiento(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// El propio icono de la acción gira mientras trabaja, en lugar de cambiarlo
/// por una rueda genérica: se sigue reconociendo qué botón se ha pulsado. Al
/// parar termina la vuelta empezada, sin saltos.
class IconoGirando extends StatefulWidget {
  const IconoGirando({
    super.key,
    required this.icono,
    required this.activo,
    this.tamano,
    this.color,
  });

  final IconData icono;
  final bool activo;
  final double? tamano;
  final Color? color;

  /// Una vuelta completa, la misma cadencia que en Rustty.
  static const vuelta = Duration(milliseconds: 900);

  @override
  State<IconoGirando> createState() => _EstadoIconoGirando();
}

class _EstadoIconoGirando extends State<IconoGirando>
    with SingleTickerProviderStateMixin {
  late final _giro = AnimationController(
    vsync: this,
    duration: IconoGirando.vuelta,
  );
  bool _quieto = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _quieto = _sinMovimiento(context);
    _ajustar();
  }

  @override
  void didUpdateWidget(IconoGirando anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.activo != widget.activo) _ajustar();
  }

  void _ajustar() {
    if (widget.activo && !_quieto) {
      if (!_giro.isAnimating) _giro.repeat();
      return;
    }
    if (_quieto || _giro.value == 0) {
      _giro.stop();
      _giro.value = 0;
      return;
    }
    // Acaba la vuelta en curso y se queda derecho.
    _giro.forward(from: _giro.value).whenCompleteOrCancel(() {
      if (mounted && !widget.activo) _giro.value = 0;
    });
  }

  @override
  void dispose() {
    _giro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
    turns: _giro,
    child: Icon(widget.icono, size: widget.tamano, color: widget.color),
  );
}

/// Icono de estado con halo, como el punto de estado de Rustty: mientras
/// trabaja late (la opacidad baja a 0,4 y vuelve) con un halo suave de su
/// color; al terminar con un resultado que merece verse ([destacar]), el
/// icono nuevo entra con un destello de su color que se apaga solo.
class IconoEstadoSincronizacion extends StatefulWidget {
  const IconoEstadoSincronizacion({
    super.key,
    required this.icono,
    required this.tono,
    this.trabajando = false,
    this.destacar = false,
    this.tamano = 17,
  });

  final IconData icono;
  final Color tono;
  final bool trabajando;

  /// Si el estado al que se llega tras trabajar se celebra con un destello
  /// (al día) o se señala (error). Los estados neutros llegan sin él.
  final bool destacar;
  final double tamano;

  static const latido = Duration(milliseconds: 500);
  static const duracionDestello = Duration(milliseconds: 900);

  @override
  State<IconoEstadoSincronizacion> createState() =>
      _EstadoIconoEstadoSincronizacion();
}

class _EstadoIconoEstadoSincronizacion extends State<IconoEstadoSincronizacion>
    with TickerProviderStateMixin {
  late final _latido = AnimationController(
    vsync: this,
    duration: IconoEstadoSincronizacion.latido,
  );
  late final _destello = AnimationController(
    vsync: this,
    duration: IconoEstadoSincronizacion.duracionDestello,
  );
  bool _quieto = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _quieto = _sinMovimiento(context);
    _ajustarLatido();
  }

  @override
  void didUpdateWidget(IconoEstadoSincronizacion anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.trabajando != widget.trabajando) _ajustarLatido();
    if (anterior.trabajando &&
        !widget.trabajando &&
        widget.destacar &&
        !_quieto) {
      _destello.forward(from: 0);
    }
  }

  void _ajustarLatido() {
    if (widget.trabajando && !_quieto) {
      if (!_latido.isAnimating) _latido.repeat(reverse: true);
    } else {
      _latido.stop();
      _latido.value = 0;
    }
  }

  @override
  void dispose() {
    _latido.dispose();
    _destello.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tamano = widget.tamano;
    return SizedBox.square(
      dimension: tamano,
      child: AnimatedBuilder(
        animation: Listenable.merge([_latido, _destello]),
        builder: (context, hijo) {
          // Destello: sube deprisa y se apaga despacio.
          final d = _destello.isAnimating
              ? math.sin(math.pi * Curves.easeOut.transform(_destello.value))
              : 0.0;
          final halo = widget.trabajando ? .45 : .55 * d;
          final opacidad = 1 - .6 * Curves.easeInOut.transform(_latido.value);
          return Opacity(
            opacity: opacidad,
            child: Transform.scale(
              scale: 1 + .14 * d,
              child: DecoratedBox(
                key: const Key('halo-sincronizacion'),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    if (halo > 0)
                      BoxShadow(
                        color: widget.tono.withValues(alpha: halo),
                        blurRadius: widget.trabajando ? 8 : 10,
                      ),
                  ],
                ),
                child: hijo,
              ),
            ),
          );
        },
        child: AnimatedSwitcher(
          duration: _quieto ? Duration.zero : const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          transitionBuilder: (hijo, animacion) => FadeTransition(
            opacity: animacion,
            child: ScaleTransition(
              scale: Tween(begin: .8, end: 1.0).animate(animacion),
              child: hijo,
            ),
          ),
          child: Icon(
            widget.icono,
            key: ValueKey(widget.icono),
            size: tamano,
            color: widget.tono,
          ),
        ),
      ),
    );
  }
}
