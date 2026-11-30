// ignore_for_file: deprecated_member_use
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../datos/ubicacion_boveda.dart';
import '../../dominio/espacio.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../../sincronizacion/gestor_sincronizacion.dart';
import '../componentes/icono_espacio.dart';
import '../componentes/selector_espacio.dart';
import '../tema_aplicacion.dart';

enum _Accion { trasladar, abrir, sustituir }

/// Cambia la carpeta de la bóveda en los equipos donde puede elegirse.
class PanelUbicacion extends StatefulWidget {
  const PanelUbicacion({
    super.key,
    required this.ubicacion,
    required this.controlador,
    required this.sincronizacion,
    this.alAbrirBoveda,
    this.elegirCarpeta,
  });
  final UbicacionBoveda ubicacion;
  final ControladorBoveda controlador;
  final GestorSincronizacion sincronizacion;
  final Future<void> Function(String ruta)? alAbrirBoveda;

  /// Sustituye al diálogo del sistema en las pruebas.
  final Future<String?> Function()? elegirCarpeta;

  @override
  State<PanelUbicacion> createState() => _EstadoPanelUbicacion();
}

class _EstadoPanelUbicacion extends State<PanelUbicacion> {
  bool _ocupado = false;
  bool _fallo = false;
  String? _mensaje;

  Future<void> _elegir([Espacio? espacio]) async {
    final String? carpeta;
    try {
      carpeta =
          await (widget.elegirCarpeta ?? () => FilePicker.getDirectoryPath())();
    } catch (error) {
      _informar('$error', fallo: true);
      return;
    }
    if (carpeta != null && mounted) await _cambiar(carpeta, espacio);
  }

  /// Cambia la carpeta de la bóveda, o solo la de [espacio].
  Future<void> _cambiar(String carpeta, [Espacio? espacio]) async {
    await _intentar(() async {
      final destino = await widget.ubicacion.examinar(carpeta);
      if (!mounted) return;
      final accion = await _preguntar(destino, espacio);
      if (accion == null || !mounted) return;
      _sinSincronizar();
      if (accion == _Accion.abrir) {
        await widget.alAbrirBoveda!(destino.ruta);
        return;
      }
      final anterior = widget.ubicacion.actual;
      final sustituir = accion == _Accion.sustituir;
      await _copiar(
        () => espacio == null
            ? widget.ubicacion.preparar(destino.ruta, sustituir: sustituir)
            : widget.ubicacion.prepararEspacio(
                espacio.id,
                destino.ruta,
                sustituir: sustituir,
              ),
      );
      _informar(
        espacio == null
            ? '${t('La bóveda se guarda ahora en la nueva carpeta. La copia anterior sigue en:')}\n$anterior'
            : t('«{espacio}» se guarda ahora en su propia carpeta.', {
                'espacio': nombreEspacio(espacio),
              }),
      );
    });
  }

  Future<void> _reunir(Espacio espacio) async {
    await _intentar(() async {
      final disponible = widget.controlador.espacioDisponible(espacio.id);
      final aceptar = await showDialog<bool>(
        context: context,
        builder: (contexto) => AlertDialog(
          scrollable: true,
          title: Text(t('Guardar con los demás')),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Text(
              t(
                disponible
                    ? 'Las notas de «{espacio}» volverán a la carpeta de la bóveda. La copia de su carpeta se conserva.'
                    : 'La carpeta de «{espacio}» no está disponible. Si continúas, Notekat dejará de usarla y el espacio aparecerá vacío, salvo lo que se recupere al sincronizar. No se borra ningún archivo.',
                {'espacio': nombreEspacio(espacio)},
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(contexto, false),
              child: Text(t('Cancelar')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(contexto, true),
              child: Text(
                t(disponible ? 'Guardar con los demás' : 'Continuar'),
              ),
            ),
          ],
        ),
      );
      if (aceptar != true || !mounted) return;
      _sinSincronizar();
      await _copiar(() => widget.ubicacion.prepararEspacio(espacio.id, null));
      if (!disponible) await widget.controlador.recargar();
      _informar(
        t('«{espacio}» se guarda ahora con los demás.', {
          'espacio': nombreEspacio(espacio),
        }),
      );
    });
  }

  // Una sincronización a medias escribiría en la carpeta que se deja.
  void _sinSincronizar() {
    if (widget.sincronizacion.ocupado) {
      throw const FormatException(
        'Espera a que termine la sincronización y vuelve a intentarlo.',
      );
    }
  }

  Future<void> _intentar(Future<void> Function() operacion) async {
    setState(() {
      _ocupado = true;
      _mensaje = null;
    });
    try {
      await operacion();
    } on FormatException catch (error) {
      _informar(t(error.message), fallo: true);
    } catch (error) {
      _informar(
        '${t('No se ha podido cambiar la ubicación. Se sigue usando la anterior.')}\n$error',
        fallo: true,
      );
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _copiar(Future<TrasladoBoveda> Function() preparar) async {
    final navegador = Navigator.of(context, rootNavigator: true);
    // No se puede escribir en las notas mientras se copian.
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
              const SizedBox(width: 18),
              Flexible(child: Text(t('Copiando la bóveda…'))),
            ],
          ),
        ),
      ),
    );
    try {
      await widget.controlador.trasladar(await preparar());
    } finally {
      navegador.pop();
    }
  }

  void _informar(String mensaje, {bool fallo = false}) {
    if (!mounted) return;
    setState(() {
      _mensaje = mensaje;
      _fallo = fallo;
    });
  }

  Future<_Accion?> _preguntar(
    DestinoBoveda destino,
    Espacio? espacio,
  ) => showDialog<_Accion>(
    context: context,
    builder: (contexto) => AlertDialog(
      scrollable: true,
      title: Text(
        t(
          destino.tieneBoveda
              ? 'La carpeta ya contiene una bóveda'
              : espacio == null
              ? 'Cambiar la ubicación de la bóveda'
              : 'Carpeta del espacio',
        ),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(destino.ruta, style: _ruta),
            const SizedBox(height: 14),
            Text(
              t(
                switch ((espacio != null, destino.tieneBoveda)) {
                  (false, false) => 'La bóveda se copiará a esta carpeta y Notekat la usará desde ahora. La copia actual no se borra.',
                  (false, true) => 'Puedes abrir esa bóveda, y la actual se conserva donde está, o sustituirla por la actual. Al sustituirla, sus archivos se apartan en una subcarpeta.',
                  (true, false) => 'Las notas, los adjuntos y el historial de «{espacio}» se moverán a esta carpeta.',
                  (true, true) => 'Si continúas, sus archivos se apartarán en una subcarpeta y «{espacio}» ocupará su lugar.',
                },
                {if (espacio != null) 'espacio': nombreEspacio(espacio)},
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(contexto),
          child: Text(t('Cancelar')),
        ),
        if (destino.tieneBoveda) ...[
          TextButton(
            onPressed: () => Navigator.pop(contexto, _Accion.sustituir),
            child: Text(
              t(espacio == null ? 'Sustituir por la actual' : 'Apartar y usar'),
            ),
          ),
          if (espacio == null && widget.alAbrirBoveda != null)
            FilledButton(
              onPressed: () => Navigator.pop(contexto, _Accion.abrir),
              child: Text(t('Abrir esa bóveda')),
            ),
        ] else
          FilledButton(
            onPressed: () => Navigator.pop(contexto, _Accion.trasladar),
            child: Text(t('Cambiar ubicación')),
          ),
      ],
    ),
  );

  static const _ruta = TextStyle(
    fontFamily: 'JetBrainsMono',
    fontSize: 12.5,
    height: 1.6,
    letterSpacing: 0,
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 16),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          OutlinedButton.icon(
            key: const Key('cambiar-ubicacion'),
            onPressed: _ocupado ? null : () => _elegir(),
            icon: const Icon(Icons.drive_file_move_outline, size: 18),
            label: Text(t('Cambiar ubicación')),
          ),
          if (widget.ubicacion.personalizada)
            TextButton(
              key: const Key('ubicacion-predeterminada'),
              onPressed: _ocupado
                  ? null
                  : () => _cambiar(widget.ubicacion.predeterminada),
              child: Text(t('Usar la ubicación predeterminada')),
            ),
        ],
      ),
      const SizedBox(height: 12),
      Text(
        t(
          'No abras la misma carpeta desde dos dispositivos a la vez: para compartir notas, usa la sincronización.',
        ),
        style: TextStyle(
          fontSize: 13,
          height: 1.6,
          color: TemaAplicacion.tenue(context),
        ),
      ),
      const SizedBox(height: 28),
      const Divider(),
      const SizedBox(height: 28),
      Text(
        t('Carpeta de cada espacio'),
        style: TemaAplicacion.tituloApartado.copyWith(
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
      const SizedBox(height: 10),
      Text(
        t(
          'Cada espacio puede guardar sus notas en su propia carpeta; si no, están con los demás en la bóveda. Las tareas y las preferencias siempre están en la bóveda.',
        ),
        style: TextStyle(
          fontSize: 13,
          height: 1.6,
          color: TemaAplicacion.tenue(context),
        ),
      ),
      for (final espacio in widget.controlador.espacios)
        if (espacio.id != Espacio.idPrincipal) _filaEspacio(espacio),
      if (widget.controlador.espacios.length == 1)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            t('Crea otro espacio para elegir su carpeta.'),
            style: const TextStyle(fontSize: 13),
          ),
        ),
      if (_mensaje != null)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Semantics(
            liveRegion: true,
            child: SelectableText(
              _mensaje!,
              style: TextStyle(
                fontSize: 13,
                height: 1.6,
                color: _fallo ? Theme.of(context).colorScheme.error : null,
              ),
            ),
          ),
        ),
    ],
  );

  Widget _filaEspacio(Espacio espacio) {
    final carpeta = widget.ubicacion.carpetaEspacio(espacio.id);
    final disponible = widget.controlador.espacioDisponible(espacio.id);
    return Padding(
      key: ValueKey('carpeta-espacio-${espacio.id}'),
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                disponible ? iconoEspacio(espacio) : Icons.folder_off_outlined,
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  nombreEspacio(espacio),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (carpeta == null)
            Text(t('Con los demás'), style: const TextStyle(fontSize: 13))
          else
            SelectableText(carpeta, style: _ruta),
          if (!disponible)
            Text(
              t('La carpeta del espacio no está disponible.'),
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (disponible)
                OutlinedButton(
                  onPressed: _ocupado ? null : () => _elegir(espacio),
                  child: Text(t('Elegir carpeta')),
                ),
              if (carpeta != null)
                TextButton(
                  onPressed: _ocupado ? null : () => _reunir(espacio),
                  child: Text(t('Guardar con los demás')),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
