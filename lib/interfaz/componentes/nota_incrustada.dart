// Compatibilidad con el renderizador Markdown hasta su migración a material_ui.
// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;

import '../../dominio/formatos_markdown.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../tema_aplicacion.dart';

/// Pinta cada `![[Nota]]` de la lectura con lo que devuelva [construir].
class ConstructorIncrustada extends MarkdownElementBuilder {
  ConstructorIncrustada(this.construir);
  final Widget Function(String destino) construir;

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) => construir(element.attributes['destino'] ?? '');

  /// La etiqueta que pinta, para la lista de constructores de la lectura.
  static const etiqueta = NotaIncrustada.etiqueta;
}

/// El recuadro de una nota incrustada: su título, que la abre, y debajo su
/// contenido o, si no se puede mostrar, por qué. Saltar a un encabezado de
/// la lectura no entra aquí: los de la nota incrustada no son de esta.
class MarcoIncrustada extends StatelessWidget {
  const MarcoIncrustada({
    super.key,
    required this.titulo,
    this.seccion,
    this.alAbrir,
    this.contenido,
    this.aviso,
  });
  final String titulo;
  final String? seccion;
  final VoidCallback? alAbrir;

  /// La lectura de la nota incrustada.
  final Widget? contenido;

  /// En lugar del contenido, cuando no se puede mostrar.
  final String? aviso;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    final tenue = TemaAplicacion.tenue(context);
    final nombre = seccion == null ? titulo : '$titulo › $seccion';
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.fromLTRB(14, 8, 12, 10),
      decoration: BoxDecoration(
        color: color.primary.withValues(alpha: .04),
        border: BorderDirectional(
          start: BorderSide(
            color: color.primary.withValues(alpha: .55),
            width: 3,
          ),
        ),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: alAbrir != null,
            hint: alAbrir == null
                ? null
                : t('Abrir {titulo}', {'titulo': nombre}),
            child: InkWell(
              onTap: alAbrir,
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Icon(
                      Icons.description_outlined,
                      size: 14,
                      color: color.primary,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        nombre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: color.primary,
                        ),
                      ),
                    ),
                    if (alAbrir != null) ...[
                      const SizedBox(width: 4),
                      Icon(Icons.north_east_rounded, size: 13, color: tenue),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (aviso case final texto?)
            Text(
              texto,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                fontStyle: FontStyle.italic,
                color: tenue,
              ),
            )
          else
            ?contenido,
        ],
      ),
    );
  }
}
