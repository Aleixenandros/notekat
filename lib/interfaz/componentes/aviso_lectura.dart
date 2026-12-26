// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../dominio/aviso_destacado.dart';
import '../tema_aplicacion.dart';

/// El icono de cada clase de aviso.
IconData iconoAviso(ClaseAviso clase) => switch (clase) {
  ClaseAviso.nota => Icons.info_outline,
  ClaseAviso.resumen => Icons.subject_rounded,
  ClaseAviso.pendiente => Icons.check_circle_outline,
  ClaseAviso.consejo => Icons.lightbulb_outline,
  ClaseAviso.importante => Icons.priority_high_rounded,
  ClaseAviso.hecho => Icons.check_rounded,
  ClaseAviso.pregunta => Icons.help_outline,
  ClaseAviso.atencion => Icons.warning_amber_rounded,
  ClaseAviso.peligro => Icons.report_gmailerrorred_outlined,
  ClaseAviso.ejemplo => Icons.list_alt_outlined,
  ClaseAviso.cita => Icons.format_quote,
};

/// Un aviso destacado en la lectura: `> [!consejo] Título` y las líneas de
/// cita que le siguen, en un recuadro de su color. El que se escribe con `-`
/// o `+` se pliega pulsando su título.
class AvisoLectura extends StatefulWidget {
  const AvisoLectura({
    super.key,
    required this.clase,
    required this.titulo,
    required this.contenido,
    this.plegable = false,
    this.plegado = false,
  });
  final ClaseAviso clase;
  final Widget titulo;
  final List<Widget> contenido;
  final bool plegable;

  /// Si empieza con el contenido escondido.
  final bool plegado;

  @override
  State<AvisoLectura> createState() => _EstadoAvisoLectura();
}

class _EstadoAvisoLectura extends State<AvisoLectura> {
  late bool _abierto = !widget.plegado;

  @override
  Widget build(BuildContext context) {
    final tinta = TemaAplicacion.aviso(context, widget.clase);
    final plegable = widget.plegable && widget.contenido.isNotEmpty;
    final cabecera = Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Icon(iconoAviso(widget.clase), size: 20, color: tinta),
          ),
          const SizedBox(width: 10),
          Expanded(child: widget.titulo),
          if (plegable)
            AnimatedRotation(
              turns: _abierto ? .25 : 0,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 150),
              child: Icon(Icons.chevron_right_rounded, color: tinta),
            ),
        ],
      ),
    );
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: tinta.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (plegable)
            Semantics(
              button: true,
              expanded: _abierto,
              child: InkWell(
                onTap: () => setState(() => _abierto = !_abierto),
                child: cabecera,
              ),
            )
          else
            cabecera,
          if (widget.contenido.isNotEmpty && _abierto)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: widget.contenido,
              ),
            ),
        ],
      ),
    );
  }
}
