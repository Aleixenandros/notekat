// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../idiomas/gestor_idiomas.dart';
import 'controles_ventana.dart';
import 'logotipo_notekat.dart';

class CabeceraBoveda extends StatelessWidget {
  const CabeceraBoveda({super.key, required this.alCrear});
  final VoidCallback alCrear;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Expanded(
            child: ZonaArrastreVentana(
              child: Row(
                children: [
                  const LogotipoNotekat(tamano: 22),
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
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.fromLTRB(8, 0, 12, 0),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            onPressed: alCrear,
            icon: const Icon(Icons.add, size: 16),
            label: Text(t('Nueva nota')),
          ),
        ],
      ),
    ),
  );
}
