// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../idiomas/gestor_idiomas.dart';

/// Dónde guardar lo que llega de otro programa.
enum DestinoEntrada { nueva, hoy, abierta }

/// Enseña lo que otro programa quiere guardar y pregunta dónde. Nulo si se
/// cancela: entonces no se guarda nada.
Future<DestinoEntrada?> elegirDestinoEntrada(
  BuildContext context, {
  String titulo = '',
  String texto = '',
  List<String> archivos = const [],
  required List<DestinoEntrada> destinos,
  String notaAbierta = '',
}) => showDialog<DestinoEntrada>(
  context: context,
  builder: (contexto) {
    final colores = Theme.of(contexto).colorScheme;
    const maximo = 600;
    final resumen = texto.length > maximo
        ? '${texto.characters.take(maximo)}…'
        : texto;
    return AlertDialog(
      key: const ValueKey('guardar-entrada'),
      title: Text(t('Guardar en Notekat')),
      contentPadding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 24),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colores.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (titulo.isNotEmpty)
                        Text(
                          titulo,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      if (titulo.isNotEmpty && resumen.isNotEmpty)
                        const SizedBox(height: 6),
                      if (resumen.isNotEmpty) Text(resumen),
                      for (final archivo in archivos)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              const Icon(Icons.attach_file, size: 18),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  archivo,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            for (final destino in destinos)
              ListTile(
                key: ValueKey('destino-${destino.name}'),
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: Icon(switch (destino) {
                  DestinoEntrada.nueva => Icons.note_add_outlined,
                  DestinoEntrada.hoy => Icons.today_outlined,
                  DestinoEntrada.abierta => Icons.edit_note,
                }),
                title: Text(
                  switch (destino) {
                    DestinoEntrada.nueva => t('Crear una nota nueva'),
                    DestinoEntrada.hoy => t('Añadir a la nota de hoy'),
                    DestinoEntrada.abierta => t('Añadir a «{titulo}»', {
                      'titulo': notaAbierta,
                    }),
                  },
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => Navigator.pop(contexto, destino),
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
    );
  },
);
