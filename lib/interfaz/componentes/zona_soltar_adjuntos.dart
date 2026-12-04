// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:typed_data';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';

import '../../idiomas/gestor_idiomas.dart';
import '../edicion/adjuntos_entrantes.dart';

/// Recibe los archivos soltados sobre la nota para adjuntarlos. La columna de
/// notas tiene su propia zona, que importa Markdown como notas nuevas.
class ZonaSoltarAdjuntos extends StatefulWidget {
  const ZonaSoltarAdjuntos({
    super.key,
    required this.habilitada,
    required this.alSoltar,
    required this.alFallar,
    required this.child,
  });
  final bool habilitada;
  final void Function(List<ArchivoEntrante> archivos) alSoltar;
  final void Function(String mensaje) alFallar;
  final Widget child;

  @override
  State<ZonaSoltarAdjuntos> createState() => _EstadoZonaSoltarAdjuntos();
}

class _EstadoZonaSoltarAdjuntos extends State<ZonaSoltarAdjuntos> {
  bool _soltando = false;

  Future<void> _alSoltar(DropDoneDetails detalles) async {
    setState(() => _soltando = false);
    // Con un diálogo delante no se adjunta en lo que queda detrás.
    if (ModalRoute.of(context)?.isCurrent == false) return;
    // Las carpetas no se adjuntan: solo los archivos.
    final elementos = [
      for (final elemento in detalles.files)
        if (elemento is! DropItemDirectory) elemento,
    ];
    if (elementos.isEmpty) return;
    final marcadores = [
      for (final elemento in elementos)
        if (elemento.extraAppleBookmark case final marcador?
            when marcador.isNotEmpty)
          marcador,
    ];
    // En macOS, el acceso a lo soltado se abre y se cierra expresamente.
    for (final marcador in marcadores) {
      await DesktopDrop.instance.startAccessingSecurityScopedResource(
        bookmark: marcador,
      );
    }
    try {
      final archivos = <ArchivoEntrante>[];
      for (final elemento in elementos) {
        LoteAdjuntos.comprobarTamano(await elemento.length());
        final bytes = await elemento.readAsBytes();
        archivos.add((nombre: elemento.name, bytes: Uint8List.fromList(bytes)));
      }
      if (mounted) widget.alSoltar(archivos);
    } on FormatException catch (error) {
      if (mounted) widget.alFallar(error.message);
    } catch (_) {
      if (mounted) widget.alFallar(t('No se han podido añadir los archivos.'));
    } finally {
      for (final marcador in marcadores) {
        await DesktopDrop.instance.stopAccessingSecurityScopedResource(
          bookmark: marcador,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primario = theme.colorScheme.primary;
    return DropTarget(
      enable: widget.habilitada,
      onDragEntered: (_) => setState(() => _soltando = true),
      onDragExited: (_) => setState(() => _soltando = false),
      onDragDone: (detalles) => unawaited(_alSoltar(detalles)),
      child: Stack(
        children: [
          Positioned.fill(child: widget.child),
          if (_soltando && widget.habilitada)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  key: const Key('zona-soltar-adjuntos'),
                  margin: const EdgeInsets.all(8),
                  padding: const EdgeInsets.all(16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface.withValues(alpha: .92),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: primario, width: 2),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.attach_file, color: primario),
                      const SizedBox(height: 10),
                      Text(
                        t('Suelta los archivos para adjuntarlos a la nota'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Ctrl+V (o Cmd+V) en el editor: si el portapapeles no tiene texto pero sí
/// una imagen, [pegarImagen] la adjunta. Si no, se pega como siempre.
class AccionPegarConImagen extends Action<PasteTextIntent> {
  AccionPegarConImagen(this.pegarImagen);

  /// Devuelve si ha encontrado una imagen que pegar.
  final Future<bool> Function() pegarImagen;

  @override
  bool get isActionEnabled => callingAction?.isActionEnabled ?? true;

  @override
  bool consumesKey(PasteTextIntent intent) =>
      callingAction?.consumesKey(intent) ?? true;

  @override
  Object? invoke(PasteTextIntent intent) {
    // Solo durante la llamada se sabe cuál es el pegado de siempre.
    final deSiempre = callingAction;
    unawaited(() async {
      if (!await pegarImagen()) deSiempre?.invoke(intent);
    }());
    return null;
  }
}
