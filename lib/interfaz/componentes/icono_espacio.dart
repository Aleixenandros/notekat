// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/espacio.dart';
import '../../idiomas/gestor_idiomas.dart';

/// Las claves se guardan en la bóveda y se sincronizan: no deben cambiar.
const iconosEspacio = <String, IconData>{
  'espacio': Icons.workspaces_outlined,
  'casa': Icons.home_outlined,
  'trabajo': Icons.work_outline,
  'persona': Icons.person_outline,
  'familia': Icons.family_restroom,
  'estudios': Icons.school_outlined,
  'libro': Icons.menu_book_outlined,
  'codigo': Icons.code,
  'terminal': Icons.terminal,
  'ciencia': Icons.science_outlined,
  'idea': Icons.lightbulb_outline,
  'proyecto': Icons.rocket_launch_outlined,
  'empresa': Icons.apartment,
  'dinero': Icons.savings_outlined,
  'compras': Icons.shopping_cart_outlined,
  'salud': Icons.favorite_border,
  'deporte': Icons.fitness_center,
  'cocina': Icons.restaurant_outlined,
  'viajes': Icons.flight_outlined,
  'mapa': Icons.map_outlined,
  'musica': Icons.music_note_outlined,
  'arte': Icons.palette_outlined,
  'fotos': Icons.photo_camera_outlined,
  'cine': Icons.movie_outlined,
  'juegos': Icons.sports_esports_outlined,
  'naturaleza': Icons.eco_outlined,
  'mascotas': Icons.pets_outlined,
  'coche': Icons.directions_car_outlined,
  'herramientas': Icons.build_outlined,
  'calendario': Icons.event_outlined,
  'archivo': Icons.inventory_2_outlined,
  'privado': Icons.lock_outline,
};

/// Un icono de una versión posterior se ve como el de siempre.
IconData iconoEspacio(Espacio espacio) =>
    iconosEspacio[espacio.icono] ?? Icons.workspaces_outlined;

Future<void> elegirIconoEspacio(
  BuildContext context,
  ControladorBoveda controlador,
  Espacio espacio,
) async {
  final actual = iconosEspacio.containsKey(espacio.icono)
      ? espacio.icono
      : 'espacio';
  final clave = await showDialog<String>(
    context: context,
    builder: (contexto) => AlertDialog(
      scrollable: true,
      title: Text(t('Icono del espacio')),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final (indice, entrada) in iconosEspacio.entries.indexed)
              IconButton(
                key: ValueKey('icono-${entrada.key}'),
                tooltip: t('Icono {numero}', {'numero': indice + 1}),
                isSelected: entrada.key == actual,
                style: IconButton.styleFrom(
                  backgroundColor: entrada.key == actual
                      ? Theme.of(contexto).colorScheme.primary
                            .withValues(alpha: .14)
                      : null,
                ),
                icon: Icon(
                  entrada.value,
                  size: 22,
                  color: entrada.key == actual
                      ? Theme.of(contexto).colorScheme.primary
                      : null,
                ),
                onPressed: () => Navigator.pop(contexto, entrada.key),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(contexto),
          child: Text(t('Cancelar')),
        ),
      ],
    ),
  );
  if (clave != null) controlador.cambiarIconoEspacio(espacio.id, clave);
}
