// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../idiomas/gestor_idiomas.dart';
import '../../componentes/elementos_comunes.dart';
import '../../tema_aplicacion.dart';

/// Un tablero de tres estados con lo mínimo y con todo lo que se sabe pintar.
/// Es el mismo ejemplo de `documentacion/origen_de_tareas.md`.
const ejemploTableroRemoto = '''
{
  "tablero": { "nombre": "Obras del local" },
  "puede_modificar": true,
  "campos_editables": ["responsable", "prioridad", "fecha_limite"],
  "personas": [{ "id": "7", "nombre": "María" }],
  "detalle": true,
  "puede_comentar": true,
  "columnas": [
    { "id": "nueva", "nombre": "Por empezar", "tipo": "inicial" },
    { "id": "obra", "nombre": "En obras", "tipo": "en_curso" },
    { "id": "lista", "nombre": "Terminada", "tipo": "completado" }
  ],
  "tareas": [
    { "id": "1", "titulo": "Pintar la fachada", "columna": "nueva" },
    {
      "id": "2",
      "titulo": "Cambiar la puerta",
      "columna": "obra",
      "descripcion": "La medida está en el plano.",
      "prioridad": "alta",
      "fecha_limite": "2027-02-10",
      "responsable": "María",
      "responsable_id": "7",
      "grupo": "Planta baja",
      "etiquetas": ["carpintería"],
      "subtareas": [{ "titulo": "Pedir presupuesto", "hecha": true }]
    }
  ]
}''';

final _guia = Uri.parse(
  'https://github.com/Aleixenandros/notekat/blob/main/documentacion/origen_de_tareas.md',
);

/// Lo que tiene que devolver una API para que Notekat pinte su tablero.
Future<void> mostrarFormatoOrigen(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text(t('Cómo debe responder su API')),
    content: SizedBox(
      width: 560,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final punto in [
              'Los estados los pones tú: cada columna es uno, tantos como necesites y en el orden en que deban verse. Notekat solo los pinta.',
              '«tipo» elige el icono y el color: inicial, en_curso, en_revision, bloqueado o completado. Si no viene, la primera columna es la inicial, la última la completada y el resto, en curso.',
              'De cada tarea solo hacen falta «id», «titulo» y «columna».',
              'Notekat lee el tablero con GET en la dirección que escribas. Al mover una tarjeta envía PATCH a esa dirección seguida de «/» y el id de la tarea. El usuario y la contraseña van en HTTP Basic.',
              'Lo demás es opcional y lo decide tu API: «campos_editables» dice qué se puede cambiar, «personas» a quién se puede asignar, «detalle» que cada tarea tiene su ficha, con comentarios y adjuntos, y «puede_comentar» que se pueden escribir. Lo que no venga, Notekat no lo ofrece.',
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  t(punto),
                  style: const TextStyle(fontSize: 13.5, height: 1.5),
                ),
              ),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: TemaAplicacion.sidebar(context),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SelectableText(
                  ejemploTableroRemoto,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 12,
                    height: 1.5,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () async {
          final abierta = await launchUrl(_guia).catchError((_) => false);
          if (!abierta && context.mounted) {
            mostrarAviso(context, t('No se ha podido abrir el enlace.'));
          }
        },
        child: Text(t('Guía completa')),
      ),
      TextButton(
        key: const Key('copiar-ejemplo-origen'),
        onPressed: () async {
          await Clipboard.setData(
            const ClipboardData(text: ejemploTableroRemoto),
          );
          if (context.mounted) mostrarAviso(context, t('Ejemplo copiado.'));
        },
        child: Text(t('Copiar ejemplo')),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: Text(t('Cerrar')),
      ),
    ],
  ),
);
