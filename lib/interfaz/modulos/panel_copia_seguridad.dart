// ignore_for_file: deprecated_member_use
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../aplicacion/copia_seguridad.dart';
import '../../dominio/boveda.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../../sincronizacion/gestor_sincronizacion.dart';
import '../componentes/pie_sincronizacion.dart' show fechaSincronizacion;
import '../tema_aplicacion.dart';

/// Crear una copia de seguridad completa en un ZIP y restaurarla después.
/// Va en Opciones → Almacenamiento.
class PanelCopiaSeguridad extends StatefulWidget {
  const PanelCopiaSeguridad({
    super.key,
    required this.controlador,
    this.sincronizacion,
  });
  final ControladorBoveda controlador;

  /// Para no restaurar mientras se sincroniza.
  final GestorSincronizacion? sincronizacion;

  @override
  State<PanelCopiaSeguridad> createState() => _EstadoPanelCopiaSeguridad();
}

// Empaquetar y comprobar adjuntos grandes no debe congelar la ventana.
Uint8List _crearEnSegundoPlano(Boveda boveda) => CopiaSeguridad.crear(boveda);

class _EstadoPanelCopiaSeguridad extends State<PanelCopiaSeguridad> {
  ControladorBoveda get c => widget.controlador;
  bool _ocupado = false;
  String? _mensaje;
  bool _fallo = false;

  void _avisar(String texto, {bool fallo = false}) {
    if (!mounted) return;
    setState(() {
      _mensaje = texto;
      _fallo = fallo;
    });
  }

  String _texto(Object error) => switch (error) {
    FalloCopiaSeguridad() => t(error.clave, error.valores),
    FormatException(:final message) => t(message),
    _ => '$error',
  };

  bool _disponible() {
    if (!c.hayEspaciosNoDisponibles) return true;
    _avisar(
      t(
        'Hay espacios cuya carpeta no está disponible. Conéctala antes de crear o restaurar una copia.',
      ),
      fallo: true,
    );
    return false;
  }

  Future<void> _crear() async {
    if (_ocupado || !_disponible()) return;
    setState(() {
      _ocupado = true;
      _mensaje = null;
    });
    try {
      await c.guardarPendientes();
      final ahora = DateTime.now();
      final bytes = await compute(_crearEnSegundoPlano, c.instantanea);
      final destino = await FilePicker.saveFile(
        fileName: CopiaSeguridad.nombreArchivo(ahora),
        bytes: bytes,
        mimeType: 'application/zip',
        dialogTitle: t('Crear copia de seguridad'),
      );
      if (destino != null) _avisar(t('Copia de seguridad guardada.'));
    } catch (error) {
      _avisar(
        '${t('No se ha podido crear la copia de seguridad.')} ${_texto(error)}',
        fallo: true,
      );
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _restaurar() async {
    if (_ocupado || !_disponible()) return;
    if (widget.sincronizacion?.ocupado ?? false) {
      _avisar(
        t('Espera a que termine la sincronización para restaurar una copia.'),
        fallo: true,
      );
      return;
    }
    setState(() {
      _ocupado = true;
      _mensaje = null;
    });
    try {
      final archivo = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['zip'],
        dialogTitle: t('Restaurar copia'),
      );
      if (archivo == null) return;
      final tamano = archivo.lengthSync() ?? await archivo.length();
      if ((tamano ?? 0) > CopiaSeguridad.maximoBytes) {
        throw const FalloCopiaSeguridad(
          'La copia ocupa más de lo que admite una bóveda.',
        );
      }
      final bytes = await archivo.readAsBytes();
      final (copia, fallo) = await compute(CopiaSeguridad.leerSinLanzar, bytes);
      if (fallo != null || copia == null) {
        await _mostrarDanada(fallo);
        return;
      }
      if (!mounted || await _confirmar(copia) != true) return;
      await restaurarCopia(c, copia);
      final recuentos = copia.recuentos;
      _avisar(
        t('Copia restaurada: {notas} notas y {adjuntos} adjuntos.', {
          'notas': recuentos['notas']! + recuentos['papelera']!,
          'adjuntos': recuentos['adjuntos']!,
        }),
      );
    } catch (error) {
      _avisar(
        '${t('No se ha podido restaurar la copia.')} ${_texto(error)}',
        fallo: true,
      );
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _mostrarDanada(FalloCopiaSeguridad? fallo) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (contexto) => AlertDialog(
        key: const Key('copia-no-valida'),
        title: Text(t('No se puede restaurar esta copia')),
        content: Text(
          '${fallo == null ? t('No se ha podido leer el archivo.') : _texto(fallo)}'
          '\n\n${t('La bóveda actual no se ha modificado.')}',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(contexto),
            child: Text(t('Entendido')),
          ),
        ],
      ),
    );
  }

  Future<bool?> _confirmar(CopiaSeguridad copia) {
    final r = copia.recuentos;
    final filas = [
      (t('Fecha de la copia'), fechaSincronizacion(context, copia.fecha)),
      if (copia.versionNotekat.isNotEmpty) (t('Versión'), copia.versionNotekat),
      (t('Notas'), '${r['notas']}'),
      (t('Papelera'), '${r['papelera']}'),
      (t('Espacios'), '${r['espacios']}'),
      (t('Tareas'), '${r['tareas']}'),
      (t('Proyectos'), '${r['proyectos']}'),
      (t('Adjuntos'), '${r['adjuntos']}'),
      (t('Versiones del historial'), '${r['versiones']}'),
    ];
    final tenue = TemaAplicacion.tenue(context);
    return showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        key: const Key('confirmar-restaurar-copia'),
        title: Text(t('¿Restaurar esta copia?')),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (etiqueta, valor) in filas)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(etiqueta, style: TextStyle(color: tenue)),
                        ),
                        Text(valor),
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
                Text(
                  t(
                    'Se añadirá a la bóveda actual sin borrar nada: lo que solo está aquí se conserva. Si una nota, tarea o adjunto está en las dos, se recupera la versión de la copia y el texto actual de la nota queda en su historial.',
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  t(
                    'Conviene crear antes una copia de seguridad de la bóveda actual.',
                  ),
                  style: TextStyle(color: tenue),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(contexto, false),
            child: Text(t('Cancelar')),
          ),
          FilledButton(
            key: const Key('confirmar-restaurar'),
            onPressed: () => Navigator.pop(contexto, true),
            child: Text(t('Restaurar')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t(
            'Guarda en un archivo ZIP todas las notas, incluida la papelera, los espacios, las tareas, el historial de versiones y los adjuntos. Las contraseñas y los accesos a cuentas no se incluyen.',
          ),
          style: TextStyle(
            fontSize: 13,
            height: 1.6,
            color: TemaAplicacion.tenue(context),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              key: const Key('crear-copia-seguridad'),
              icon: const Icon(Icons.archive_outlined, size: 18),
              label: Text(t('Crear copia de seguridad')),
              onPressed: _ocupado ? null : _crear,
            ),
            OutlinedButton.icon(
              key: const Key('restaurar-copia-seguridad'),
              icon: const Icon(Icons.settings_backup_restore_rounded, size: 18),
              label: Text(t('Restaurar copia')),
              onPressed: _ocupado ? null : _restaurar,
            ),
          ],
        ),
        if (_ocupado)
          const Padding(
            padding: EdgeInsets.only(top: 14),
            child: LinearProgressIndicator(),
          ),
        if (_mensaje case final mensaje?)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: SelectableText(
              mensaje,
              style: TextStyle(color: _fallo ? esquema.error : null),
            ),
          ),
      ],
    );
  }
}
