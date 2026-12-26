// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../idiomas/gestor_idiomas.dart';
import '../tema_aplicacion.dart';

typedef AccionPanel = (IconData icono, String etiqueta, VoidCallback accion);

/// Todos los formatos, en grande y por grupos, en el sitio que deja el
/// teclado del teléfono. La nota sigue a la vista y conserva la selección:
/// se pueden aplicar varios seguidos.
class PanelFormato extends StatelessWidget {
  const PanelFormato({
    super.key,
    required this.alto,
    required this.nivel,
    required this.alElegirNivel,
    required this.texto,
    required this.parrafo,
    this.colores = const [],
    required this.insertar,
    this.fragmentos = const [],
    required this.ajustes,
  });

  final double alto;

  /// Nivel del título de la línea del cursor; 0 si es texto normal.
  final int nivel;
  final ValueChanged<int> alElegirNivel;
  final List<AccionPanel> texto;
  final List<AccionPanel> parrafo;

  /// Los del resaltado: cada uno con su nombre.
  final List<(Color, String, VoidCallback)> colores;
  final List<AccionPanel> insertar;

  /// Los que aportan los plugins, con el nombre que ellos les dan.
  final List<(String, VoidCallback)> fragmentos;
  final List<(IconData, String, bool, VoidCallback)> ajustes;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: alto,
    child: ColoredBox(
      color: TemaAplicacion.sidebar(context),
      child: FocusTraversalGroup(
        child: ListView(
          key: const Key('panel-formato'),
          padding: EdgeInsets.fromLTRB(
            12,
            12,
            12,
            12 + MediaQuery.viewPaddingOf(context).bottom,
          ),
          children: [
            _fila(context, [
              for (final n in const [0, 1, 2, 3, 4, 5, 6])
                _Celda(
                  key: ValueKey('panel-nivel-$n'),
                  descripcion: t(n == 0 ? 'Texto normal' : 'Título $n'),
                  elegida: nivel == n,
                  alPulsar: () => alElegirNivel(n),
                  child: n == 0
                      ? const Icon(Icons.notes, size: 22)
                      : Text(
                          'T$n',
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            fontSize: 20 - n * 1.0,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
            ]),
            _fila(context, [for (final accion in texto) _icono(accion)]),
            if (colores.isNotEmpty)
              _fila(context, [
                for (final (color, nombre, accion) in colores)
                  _Celda(
                    key: ValueKey('panel-color-$nombre'),
                    descripcion: t('Resaltar en color: {color}', {
                      'color': t(nombre),
                    }),
                    alPulsar: accion,
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outline,
                          width: .8,
                        ),
                      ),
                    ),
                  ),
              ]),
            _fila(context, [for (final accion in parrafo) _icono(accion)]),
            _conNombre(context, [
              for (final (icono, etiqueta, accion) in insertar)
                (icono, etiqueta, false, accion),
            ]),
            if (fragmentos.isNotEmpty)
              _conNombre(context, [
                for (final (nombre, accion) in fragmentos)
                  (Icons.extension_outlined, nombre, false, accion),
              ]),
            _conNombre(context, ajustes),
          ],
        ),
      ),
    ),
  );

  Widget _icono(AccionPanel accion) => _Celda(
    key: ValueKey('mas-${accion.$2}'),
    descripcion: t(accion.$2),
    alPulsar: accion.$3,
    child: Icon(accion.$1, size: 22),
  );

  /// Un grupo de iconos pegados, como una sola pieza.
  Widget _fila(BuildContext context, List<Widget> celdas) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: TemaAplicacion.elevada(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [for (final celda in celdas) Expanded(child: celda)],
      ),
    ),
  );

  /// Lo que no se reconoce por el icono lleva su nombre, en dos columnas.
  Widget _conNombre(
    BuildContext context,
    List<(IconData, String, bool, VoidCallback)> entradas,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: LayoutBuilder(
      builder: (context, limites) {
        // Con el texto muy ampliado, cada nombre ocupa el ancho entero.
        final columnas = MediaQuery.textScalerOf(context).scale(1) > 1.4
            ? 1
            : 2;
        final ancho = (limites.maxWidth - 8 * (columnas - 1)) / columnas;
        final color = Theme.of(context).colorScheme.primary;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (icono, etiqueta, activa, accion) in entradas)
              SizedBox(
                width: ancho,
                child: Semantics(
                  button: true,
                  toggled: activa ? true : null,
                  child: Material(
                    color: activa
                        ? color.withValues(alpha: .16)
                        : TemaAplicacion.elevada(context),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: Theme.of(context).dividerColor),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: ValueKey('mas-$etiqueta'),
                      canRequestFocus: false,
                      onTap: accion,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                icono,
                                size: 20,
                                color: activa ? color : null,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  t(etiqueta),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class _Celda extends StatelessWidget {
  const _Celda({
    super.key,
    required this.descripcion,
    required this.alPulsar,
    required this.child,
    this.elegida = false,
  });

  final String descripcion;
  final VoidCallback alPulsar;
  final bool elegida;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    final tinta = elegida ? color.primary : color.onSurfaceVariant;
    return Tooltip(
      message: descripcion,
      child: Semantics(
        button: true,
        selected: elegida ? true : null,
        child: InkWell(
          // El foco se queda en la nota: es donde se aplica el formato.
          canRequestFocus: false,
          onTap: alPulsar,
          child: Container(
            height: 48,
            alignment: Alignment.center,
            color: elegida ? color.primary.withValues(alpha: .16) : null,
            child: IconTheme.merge(
              data: IconThemeData(color: tinta),
              child: DefaultTextStyle.merge(
                style: TextStyle(color: tinta),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
