// ignore_for_file: deprecated_member_use
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../idiomas/gestor_idiomas.dart';
import '../tema_aplicacion.dart';
import 'pintor_diagrama.dart';
import '../../dominio/diagramas/diagrama.dart';

/// Un diagrama dentro de la nota, encogido si no cabe a lo ancho. Al tocarlo
/// se ve grande.
class BloqueDiagrama extends StatelessWidget {
  const BloqueDiagrama({super.key, required this.dibujo});
  final DibujoDiagrama dibujo;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limites) {
      final escala = math.min(1.0, limites.maxWidth / dibujo.ancho);
      return Center(
        child: Semantics(
          image: true,
          button: true,
          label: '${t('Diagrama')}. ${dibujo.descripcion}',
          child: Tooltip(
            message: t('Ampliar'),
            excludeFromSemantics: true,
            child: InkWell(
              key: const Key('diagrama'),
              borderRadius: BorderRadius.circular(6),
              onTap: () => showDialog<void>(
                context: context,
                builder: (_) => _DiagramaGrande(dibujo: dibujo),
              ),
              child: CustomPaint(
                size: Size(dibujo.ancho * escala, dibujo.alto * escala),
                painter: PintorDiagrama(
                  dibujo,
                  ColoresDiagrama.de(context, TemaAplicacion.sidebar(context)),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _DiagramaGrande extends StatelessWidget {
  const _DiagramaGrande({required this.dibujo});
  final DibujoDiagrama dibujo;

  @override
  Widget build(BuildContext context) {
    final fondo = Theme.of(context).colorScheme.surface;
    return Dialog.fullscreen(
      backgroundColor: fondo,
      child: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                maxScale: 8,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 56, 16, 16),
                  child: FittedBox(
                    child: Semantics(
                      image: true,
                      label: dibujo.descripcion,
                      child: CustomPaint(
                        size: Size(dibujo.ancho, dibujo.alto),
                        painter: PintorDiagrama(
                          dibujo,
                          ColoresDiagrama.de(context, fondo),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            PositionedDirectional(
              top: 4,
              end: 4,
              child: IconButton(
                tooltip: t('Cerrar'),
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
