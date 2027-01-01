// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../idiomas/gestor_idiomas.dart';
import '../tema_aplicacion.dart';

/// Icono de las notas que sirven de plantilla.
const iconoPlantilla = Icons.dashboard_customize_outlined;

/// Casillas hechas de una nota, `2/4`. Nada si no tiene.
class CuentaCasillas extends StatelessWidget {
  const CuentaCasillas(this.cuenta, {super.key});
  final ({int hechas, int total}) cuenta;

  @override
  Widget build(BuildContext context) {
    final (:hechas, :total) = cuenta;
    if (total == 0) return const SizedBox.shrink();
    final color = hechas == total
        ? TemaAplicacion.exito(context)
        : TemaAplicacion.tenue(context);
    return Semantics(
      label: t('{hechas} de {total} casillas hechas', {
        'hechas': hechas,
        'total': total,
      }),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            hechas == total
                ? Icons.check_box_outlined
                : Icons.check_box_outline_blank_rounded,
            size: 12,
            color: color,
          ),
          const SizedBox(width: 3),
          Text(
            '$hechas/$total',
            style: TextStyle(
              fontSize: 11,
              fontFeatures: TemaAplicacion.cifrasTabulares,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Tecla o combinación de teclas, tal como se pulsa.
class Tecla extends StatelessWidget {
  const Tecla(this.texto, {super.key});
  final String texto;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: tema.colorScheme.onSurface.withValues(alpha: .05),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: tema.dividerColor),
      ),
      child: Text(
        texto,
        style: TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 11,
          height: 1.3,
          color: tema.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// Estado vacío que explica qué aparecerá y, si procede, cómo empezar.
class EstadoVacio extends StatelessWidget {
  const EstadoVacio({
    super.key,
    required this.icono,
    required this.mensaje,
    this.accion,
  });
  final IconData icono;
  final String mensaje;
  final Widget? accion;

  @override
  // Si no cabe se desplaza, en lugar de recortarse.
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, size: 32, color: TemaAplicacion.tenue(context)),
          const SizedBox(height: 14),
          Text(
            mensaje,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.6,
              color: TemaAplicacion.tenue(context),
            ),
          ),
          if (accion != null) ...[const SizedBox(height: 18), accion!],
        ],
      ),
    ),
  );
}

/// Con ratón, las acciones secundarias de una fila aparecen al pasar por
/// ella o al enfocarla; en pantallas táctiles permanecen siempre visibles.
class RevelarAlPasar extends StatefulWidget {
  const RevelarAlPasar({super.key, required this.construir});
  final Widget Function(BuildContext context, bool visible) construir;

  @override
  State<RevelarAlPasar> createState() => _EstadoRevelarAlPasar();
}

class _EstadoRevelarAlPasar extends State<RevelarAlPasar> {
  bool _encima = false;
  bool _enfocada = false;

  @override
  Widget build(BuildContext context) {
    final conRaton = RendererBinding.instance.mouseTracker.mouseIsConnected;
    return MouseRegion(
      onEnter: (_) => setState(() => _encima = true),
      onExit: (_) => setState(() => _encima = false),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (valor) => setState(() => _enfocada = valor),
        child: widget.construir(context, !conRaton || _encima || _enfocada),
      ),
    );
  }
}

/// Aviso breve. En pantallas anchas no ocupa todo el ancho de la ventana.
void mostrarAviso(
  BuildContext context,
  String texto, {
  SnackBarAction? accion,
}) {
  final ancho = MediaQuery.sizeOf(context).width;
  ScaffoldMessenger.of(context)
    ..removeCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        width: ancho >= 600 ? 460 : null,
        content: Text(texto),
        action: accion,
        // Con un botón, Flutter lo dejaría hasta cerrarlo a mano.
        persist: false,
        duration: Duration(seconds: accion == null ? 4 : 6),
      ),
    );
}
