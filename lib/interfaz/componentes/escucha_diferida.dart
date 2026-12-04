import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../aplicacion/controlador_boveda.dart';

/// Reconstruye [construir] cuando cambia la estructura de la bóveda (eso lo
/// hace ya la raíz de la interfaz) y, si solo cambia el texto de una nota,
/// cuando se deja de escribir durante [pausa] (AUD-25). Para lo que muestra
/// extractos, orden o encabezados, que no necesita seguir cada pulsación.
class EscuchaDiferida extends StatefulWidget {
  const EscuchaDiferida({
    super.key,
    required this.controlador,
    required this.construir,
    this.pausa = const Duration(milliseconds: 300),
  });

  final ControladorBoveda controlador;
  final WidgetBuilder construir;
  final Duration pausa;

  @override
  State<EscuchaDiferida> createState() => _EstadoEscuchaDiferida();
}

class _EstadoEscuchaDiferida extends State<EscuchaDiferida> {
  Timer? _espera;

  @override
  void initState() {
    super.initState();
    _escuchar(widget.controlador);
  }

  @override
  void didUpdateWidget(covariant EscuchaDiferida anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.controlador != widget.controlador) {
      _dejar(anterior.controlador);
      _escuchar(widget.controlador);
    }
  }

  void _escuchar(ControladorBoveda c) {
    c.addListener(_alCambiar);
    c.avisosEstructura.addListener(_alCambiarEstructura);
  }

  void _dejar(ControladorBoveda c) {
    c.removeListener(_alCambiar);
    c.avisosEstructura.removeListener(_alCambiarEstructura);
  }

  /// Llega antes que el de estructura; si es un cambio de estructura, ese lo
  /// cancela y la raíz ya reconstruye.
  void _alCambiar() {
    _espera?.cancel();
    _espera = Timer(widget.pausa, () {
      if (mounted) setState(() {});
    });
  }

  void _alCambiarEstructura() {
    _espera?.cancel();
    _espera = null;
  }

  @override
  void dispose() {
    _espera?.cancel();
    _dejar(widget.controlador);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.construir(context);
}
