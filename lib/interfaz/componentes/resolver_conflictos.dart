// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../aplicacion/conflictos_sincronizacion.dart';
import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/diferencias.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../../sincronizacion/gestor_sincronizacion.dart';
import '../tema_aplicacion.dart';
import 'elementos_comunes.dart';
import 'visor_diferencias.dart';

/// Por debajo de este ancho los diálogos ocupan toda la pantalla.
const _anchoEstrecho = 700.0;

/// Recorre las parejas pendientes: con una sola abre el comparador; con
/// varias, la lista para elegir. Cancelar deja las dos notas como estaban.
/// Con [externas] son las de los cambios hechos con otra aplicación.
Future<void> revisarConflictos(
  BuildContext context,
  ControladorBoveda controlador, {
  bool externas = false,
}) async {
  while (context.mounted) {
    final parejas = conflictosPendientes(controlador, externas: externas);
    if (parejas.isEmpty) return;
    final pareja = parejas.length == 1
        ? parejas.single
        : await showDialog<ParejaConflicto>(
            context: context,
            builder: (_) => ListaConflictos(parejas: parejas),
          );
    if (pareja == null || !context.mounted) return;
    final resolucion = await showDialog<ResolucionConflicto>(
      context: context,
      builder: (_) =>
          DialogoConflicto(controlador: controlador, pareja: pareja),
    );
    if (!context.mounted) return;
    if (resolucion == null) {
      // Con varias se vuelve a la lista; con una no queda nada que elegir.
      if (parejas.length == 1) return;
      continue;
    }
    mostrarAviso(
      context,
      resolucion == ResolucionConflicto.ambas
          ? t('Se conservan las dos notas.')
          : t(
              'Conflicto resuelto. La versión descartada está en el historial de la nota.',
            ),
    );
  }
}

/// Botón «Revisar» para un aviso de sincronización, si hay algo que revisar.
SnackBarAction? accionRevisarConflictos(
  BuildContext context,
  ControladorBoveda controlador,
) => conflictosPendientes(controlador).isEmpty
    ? null
    : SnackBarAction(
        label: t('Revisar'),
        onPressed: () => revisarConflictos(context, controlador),
      );

/// El resultado de una sincronización a mano, con acceso a los conflictos
/// pendientes cuando ha ido bien.
void avisarSincronizacion(BuildContext context, GestorSincronizacion gestor) {
  final mensaje = gestor.mensaje;
  if (mensaje == null || !context.mounted) return;
  mostrarAviso(
    context,
    mensaje,
    accion: gestor.estado == EstadoSincronizacion.error
        ? null
        : accionRevisarConflictos(context, gestor.controlador),
  );
}

/// Aviso del panel de sincronización: cuántas parejas esperan y un botón para
/// revisarlas. No ocupa nada si no hay ninguna.
class ResumenConflictos extends StatelessWidget {
  const ResumenConflictos({super.key, required this.controlador});
  final ControladorBoveda controlador;

  @override
  Widget build(BuildContext context) {
    final cantidad = conflictosPendientes(controlador).length;
    if (cantidad == 0) return const SizedBox.shrink();
    final color = Theme.of(context).colorScheme;
    return Container(
      key: const Key('resumen-conflictos'),
      margin: const EdgeInsets.only(top: 20),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(
        border: Border.all(color: color.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.call_split, size: 18, color: color.primary),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  t('Conflictos por revisar: {cantidad}', {
                    'cantidad': cantidad,
                  }),
                ),
              ),
            ],
          ),
          OutlinedButton(
            key: const Key('revisar-conflictos'),
            onPressed: () => revisarConflictos(context, controlador),
            child: Text(t('Revisar conflictos')),
          ),
        ],
      ),
    );
  }
}

/// Marco común: a pantalla completa en anchos estrechos y como diálogo en el
/// resto. [acciones] va abajo; en pantalla completa cerrar equivale a cancelar.
class _Marco extends StatelessWidget {
  const _Marco({
    required this.titulo,
    required this.cuerpo,
    required this.acciones,
    this.ancho = 900,
  });
  final String titulo;
  final Widget cuerpo;
  final List<Widget> acciones;
  final double ancho;

  @override
  Widget build(BuildContext context) {
    final tamano = MediaQuery.sizeOf(context);
    final botones = Wrap(
      alignment: WrapAlignment.end,
      spacing: 8,
      runSpacing: 8,
      children: acciones,
    );
    if (tamano.width < _anchoEstrecho) {
      return Dialog.fullscreen(
        key: const Key('conflicto-pantalla-completa'),
        child: Scaffold(
          appBar: AppBar(
            leading: IconButton(
              key: const Key('conflicto-cerrar'),
              tooltip: t('Cancelar'),
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(context),
            ),
            title: Text(titulo, style: const TextStyle(fontSize: 16)),
          ),
          body: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: cuerpo,
          ),
          bottomNavigationBar: acciones.isEmpty
              ? null
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: botones,
                  ),
                ),
        ),
      );
    }
    return Dialog(
      insetPadding: const EdgeInsets.all(40),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: ancho,
          maxHeight: tamano.height * .85,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(titulo, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              Flexible(child: cuerpo),
              const SizedBox(height: 16),
              botones,
            ],
          ),
        ),
      ),
    );
  }
}

/// Elige una de varias parejas pendientes. Devuelve la elegida.
class ListaConflictos extends StatelessWidget {
  const ListaConflictos({super.key, required this.parejas});
  final List<ParejaConflicto> parejas;

  @override
  Widget build(BuildContext context) {
    final estrecho = MediaQuery.sizeOf(context).width < _anchoEstrecho;
    // La lista es de un solo origen: sincronización u otra aplicación.
    final externas = parejas.isNotEmpty && parejas.first.externa;
    return _Marco(
      titulo: t(
        externas
            ? 'Cambios hechos con otra aplicación'
            : 'Conflictos de sincronización',
      ),
      ancho: 560,
      cuerpo: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t(
              externas
                  ? 'Cada nota tiene una copia con la versión que escribió otra aplicación. Elige una para compararlas.'
                  : 'Cada nota tiene una copia con la versión que llegó de otro dispositivo. Elige una para compararlas.',
            ),
            style: TextStyle(
              fontSize: 13,
              color: TemaAplicacion.tenue(context),
            ),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: Material(
              type: MaterialType.transparency,
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final pareja in parejas)
                    ListTile(
                      key: ValueKey('conflicto-${pareja.copia.id}'),
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.call_split),
                      title: Text(
                        pareja.original.titulo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        t(externas ? 'Externa · {fecha}' : 'Remota · {fecha}', {
                          'fecha': fechaVersion(
                            context,
                            pareja.copia.modificadaEl,
                          ),
                        }),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.pop(context, pareja),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      acciones: [
        if (!estrecho)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t('Cerrar')),
          ),
      ],
    );
  }
}

enum _Vista { cambios, local, remota, combinar }

/// Compara la nota original con su copia en conflicto y la resuelve. Devuelve
/// la resolución aplicada, o `null` si se cancela: entonces no cambia nada.
class DialogoConflicto extends StatefulWidget {
  const DialogoConflicto({
    super.key,
    required this.controlador,
    required this.pareja,
  });
  final ControladorBoveda controlador;
  final ParejaConflicto pareja;

  @override
  State<DialogoConflicto> createState() => _EstadoDialogoConflicto();
}

class _EstadoDialogoConflicto extends State<DialogoConflicto> {
  late final _local = widget.pareja.original.contenido;
  late final _remota = widget.pareja.copia.contenido;
  late final _diferencias = compararLineas(_local, _remota);

  /// La otra versión llegó de otra aplicación de este equipo, no de otro
  /// dispositivo: se nombra «externa».
  bool get _externa => widget.pareja.externa;
  String get _rotuloRemota => t(_externa ? 'Externa' : 'Remota');
  late final _combinacion = TextEditingController(text: _conMarcas());
  var _vista = _Vista.cambios;

  String _conMarcas() => mezclaConMarcas(
    _local,
    _remota,
    etiquetaLocal: t('Local'),
    etiquetaRemota: _rotuloRemota,
  );

  late bool _quedanMarcas = tieneMarcasDeConflicto(_combinacion.text);

  @override
  void initState() {
    super.initState();
    _combinacion.addListener(_alEditar);
  }

  void _alEditar() {
    final quedan = tieneMarcasDeConflicto(_combinacion.text);
    if (quedan != _quedanMarcas) setState(() => _quedanMarcas = quedan);
  }

  @override
  void dispose() {
    _combinacion.dispose();
    super.dispose();
  }

  void _resolver(ResolucionConflicto resolucion) {
    resolverConflicto(
      widget.controlador,
      widget.pareja,
      resolucion,
      contenido: resolucion == ResolucionConflicto.combinada
          ? _combinacion.text
          : null,
    );
    Navigator.pop(context, resolucion);
  }

  @override
  Widget build(BuildContext context) {
    final estrecho = MediaQuery.sizeOf(context).width < _anchoEstrecho;
    final combinar = _vista == _Vista.combinar;
    return _Marco(
      titulo: t('Resolver conflicto'),
      cuerpo: _cuerpo(context),
      acciones: [
        if (!estrecho)
          TextButton(
            key: const Key('conflicto-cancelar'),
            onPressed: () => Navigator.pop(context),
            child: Text(t('Cancelar')),
          ),
        if (combinar)
          FilledButton(
            key: const Key('conflicto-guardar'),
            onPressed: () => _resolver(ResolucionConflicto.combinada),
            child: Text(t('Guardar combinación')),
          )
        else ...[
          OutlinedButton(
            key: const Key('conflicto-ambas'),
            onPressed: () => _resolver(ResolucionConflicto.ambas),
            child: Text(t('Conservar ambas')),
          ),
          OutlinedButton(
            key: const Key('conflicto-remota'),
            onPressed: () => _resolver(ResolucionConflicto.remota),
            child: Text(
              t(_externa ? 'Conservar la externa' : 'Conservar la remota'),
            ),
          ),
          FilledButton(
            key: const Key('conflicto-local'),
            onPressed: () => _resolver(ResolucionConflicto.local),
            child: Text(t('Conservar la local')),
          ),
        ],
      ],
    );
  }

  Widget _cuerpo(BuildContext context) {
    final tenue = TextStyle(fontSize: 12, color: TemaAplicacion.tenue(context));
    final pareja = widget.pareja;
    final explicacion = switch (_vista) {
      _Vista.cambios when _local == _remota => t(
        'Las dos versiones tienen el mismo texto.',
      ),
      _Vista.cambios => t(
        _externa
            ? 'De la local a la externa: − solo en la local, + solo en la externa.'
            : 'De la local a la remota: − solo en la local, + solo en la remota.',
      ),
      _Vista.local => t(
        _externa
            ? 'La versión que tenías en Notekat.'
            : 'La versión que había en este dispositivo.',
      ),
      _Vista.remota => t(
        _externa
            ? 'La versión que escribió otra aplicación.'
            : 'La versión que llegó del otro dispositivo.',
      ),
      _Vista.combinar => t(
        'Edita el texto final. Las dos versiones anteriores pasarán al historial de la nota.',
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          pareja.original.titulo,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(
          '${t('Local · {fecha}', {'fecha': fechaVersion(context, pareja.original.modificadaEl)})}'
          '   ${t(_externa ? 'Externa · {fecha}' : 'Remota · {fecha}', {'fecha': fechaVersion(context, pareja.copia.modificadaEl)})}',
          style: tenue,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final (vista, nombre) in [
              (_Vista.cambios, t('Cambios')),
              (_Vista.local, t('Local')),
              (_Vista.remota, _rotuloRemota),
              (_Vista.combinar, t('Combinar')),
            ])
              ChoiceChip(
                key: ValueKey('vista-conflicto-${vista.name}'),
                label: Text(nombre),
                selected: _vista == vista,
                onSelected: (_) => setState(() => _vista = vista),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(explicacion, style: tenue),
        const SizedBox(height: 8),
        Expanded(
          child: switch (_vista) {
            _Vista.cambios => VisorDiferencias(
              key: const ValueKey('cambios'),
              filas: resumirDiferencias(_diferencias),
            ),
            _Vista.local => VisorDiferencias.texto(
              _local,
              key: const ValueKey('local'),
            ),
            _Vista.remota => VisorDiferencias.texto(
              _remota,
              key: const ValueKey('remota'),
            ),
            _Vista.combinar => _editor(context, tenue),
          },
        ),
      ],
    );
  }

  Widget _editor(BuildContext context, TextStyle tenue) {
    void partirDe(String texto) => _combinacion.value = TextEditingValue(
      text: texto,
      selection: const TextSelection.collapsed(offset: 0),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(t('Partir de:'), style: tenue),
            TextButton(
              key: const Key('partir-mezcla'),
              onPressed: () => partirDe(_conMarcas()),
              child: Text(t('Mezcla con marcas')),
            ),
            TextButton(
              key: const Key('partir-local'),
              onPressed: () => partirDe(_local),
              child: Text(t('Local')),
            ),
            TextButton(
              key: const Key('partir-remota'),
              onPressed: () => partirDe(_remota),
              child: Text(_rotuloRemota),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Expanded(
          child: TextField(
            key: const Key('conflicto-editor'),
            controller: _combinacion,
            expands: true,
            maxLines: null,
            minLines: null,
            keyboardType: TextInputType.multiline,
            textAlignVertical: TextAlignVertical.top,
            style: const TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 12,
              height: 1.5,
            ),
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.all(10),
            ),
          ),
        ),
        if (_quedanMarcas) ...[
          const SizedBox(height: 6),
          Text(
            t(
              'Aún quedan marcas de conflicto (<<<<<<<, =======, >>>>>>>). Si guardas, se quedarán en la nota.',
            ),
            style: tenue.copyWith(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ],
    );
  }
}
