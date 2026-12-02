// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../idiomas/gestor_idiomas.dart';
import '../tema_aplicacion.dart';
import 'controles_ventana.dart';
import 'logotipo_notekat.dart';

class CabeceraBoveda extends StatelessWidget {
  const CabeceraBoveda({
    super.key,
    required this.alCrear,
    this.alAbrirDiaria,
    this.compacta = false,
  });
  final bool compacta;
  final VoidCallback alCrear;

  /// Abre o crea la nota del día.
  final VoidCallback? alAbrirDiaria;

  @override
  Widget build(BuildContext context) => SizedBox(
    // En pantallas táctiles, dentro del panel deslizante, mantiene su altura.
    height: compacta ? TemaAplicacion.altoCabecera : 44,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Expanded(
            child: ZonaArrastreVentana(
              child: Row(
                children: [
                  LogotipoNotekat(tamano: compacta ? 20 : 22),
                  const SizedBox(width: 9),
                  Flexible(
                    child: Text(
                      'Notekat',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.2,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (alAbrirDiaria != null) ...[
            IconButton(
              key: const Key('nota-de-hoy'),
              tooltip: t('Nota de hoy'),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              style: IconButton.styleFrom(
                minimumSize: Size.square(compacta ? 26 : 34),
                fixedSize: Size.square(compacta ? 26 : 34),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
              onPressed: alAbrirDiaria,
              icon: const Icon(Icons.today_outlined, size: 17),
            ),
            const SizedBox(width: 4),
          ],
          IconButton.filled(
            tooltip: t('Nueva nota'),
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            style: IconButton.styleFrom(
              minimumSize: Size.square(compacta ? 26 : 34),
              fixedSize: Size.square(compacta ? 26 : 34),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(7),
              ),
            ),
            onPressed: alCrear,
            icon: Icon(
              Icons.add,
              size: 17,
              color: Theme.of(context).colorScheme.onPrimary,
            ),
          ),
        ],
      ),
    ),
  );
}
