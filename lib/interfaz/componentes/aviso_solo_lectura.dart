// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';

import '../../aplicacion/control_pestanas.dart';
import '../../aplicacion/controlador_boveda.dart';
import '../../datos/control_escritura.dart';
import '../../idiomas/gestor_idiomas.dart';

/// Pone al alcance de la interfaz si esta pestaña puede escribir, y vuelve a
/// comprobarlo cuando la pestaña recupera el foco. Sin permiso compartido
/// entre pestañas, como en las plataformas nativas, no cambia nada.
class AmbitoControlEscritura extends StatefulWidget {
  const AmbitoControlEscritura({
    super.key,
    required this.controlador,
    required this.child,
  });

  final ControladorBoveda controlador;
  final Widget child;

  /// Verdadero si otra pestaña tiene el control; quien pregunta se vuelve a
  /// construir cuando cambia.
  static bool soloLectura(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_AmbitoControl>()
          ?.notifier
          ?.soloLectura ??
      false;

  @override
  State<AmbitoControlEscritura> createState() => _EstadoAmbitoControl();
}

class _EstadoAmbitoControl extends State<AmbitoControlEscritura>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final control = controlEscrituraDe(widget.controlador);
    if (control != null) unawaited(control.comprobar());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final control = controlEscrituraDe(widget.controlador);
    if (control == null) return widget.child;
    return _AmbitoControl(notifier: control, child: widget.child);
  }
}

class _AmbitoControl extends InheritedNotifier<ControlEscritura> {
  const _AmbitoControl({required super.notifier, required super.child});
}

/// Aviso fijo de la pestaña que no puede escribir, con el relevo.
class AvisoSoloLectura extends StatefulWidget {
  const AvisoSoloLectura({super.key, required this.controlador});

  final ControladorBoveda controlador;

  @override
  State<AvisoSoloLectura> createState() => _EstadoAvisoSoloLectura();
}

class _EstadoAvisoSoloLectura extends State<AvisoSoloLectura> {
  bool _tomando = false;

  Future<void> _tomarControl() async {
    setState(() => _tomando = true);
    try {
      await tomarControlPestana(widget.controlador);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t('No se ha podido tomar el control: {error}', {'error': error}),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _tomando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AmbitoControlEscritura.soloLectura(context)) {
      return const SizedBox.shrink();
    }
    return MaterialBanner(
      key: const Key('aviso-solo-lectura'),
      content: Text(
        t(
          'Esta bóveda se está editando en otra pestaña. Aquí solo puedes leer; lo que no se había guardado se conserva como copia.',
        ),
        maxLines: 3,
      ),
      leading: const Icon(Icons.lock_outline_rounded),
      actions: [
        TextButton(
          key: const Key('tomar-control'),
          onPressed: _tomando ? null : _tomarControl,
          child: Text(t('Tomar el control')),
        ),
      ],
    );
  }
}
