// ignore_for_file: deprecated_member_use
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../aplicacion/copia_seguridad.dart';
import '../../dominio/boveda.dart';
import '../../dominio/diferencias.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../../sincronizacion/gestor_sincronizacion.dart';
import '../componentes/pie_sincronizacion.dart' show fechaSincronizacion;
import '../componentes/visor_diferencias.dart';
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

  /// Para que restaurar y sincronizar no se crucen.
  final GestorSincronizacion? sincronizacion;

  @override
  State<PanelCopiaSeguridad> createState() => _EstadoPanelCopiaSeguridad();
}

// Empaquetar y comprobar adjuntos grandes no debe congelar la ventana.
Uint8List _crearEnSegundoPlano(Boveda boveda) => CopiaSeguridad.crear(boveda);

String _textoFallo(Object error) => switch (error) {
  FalloCopiaSeguridad() => t(error.clave, error.valores),
  FormatException(:final message) => t(message),
  _ => '$error',
};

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
      if (await _guardarCopia()) _avisar(t('Copia de seguridad guardada.'));
    } catch (error) {
      _avisar(
        '${t('No se ha podido crear la copia de seguridad.')} ${_textoFallo(error)}',
        fallo: true,
      );
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  /// Guarda la bóveda como está ahora en un ZIP. `false` si se cancela.
  Future<bool> _guardarCopia() async {
    await c.guardarPendientes();
    final ahora = DateTime.now();
    final bytes = await compute(_crearEnSegundoPlano, c.instantanea);
    final destino = await FilePicker.saveFile(
      fileName: CopiaSeguridad.nombreArchivo(ahora),
      bytes: bytes,
      mimeType: 'application/zip',
      dialogTitle: t('Crear copia de seguridad'),
    );
    return destino != null;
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
      if (!mounted) return;
      final confirmada = await showDialog<bool>(
        context: context,
        builder: (_) => _DialogoRestaurar(
          controlador: c,
          copia: copia,
          sincronizacion: widget.sincronizacion,
          guardarCopiaPrevia: _guardarCopia,
        ),
      );
      if (confirmada != true) return;
      // Desde aquí hasta releer la bóveda no se cruza ninguna sincronización:
      // se espera a la que esté en curso y las demás esperan a esta.
      final gestor = widget.sincronizacion;
      final plan = gestor == null
          ? await restaurarCopia(c, copia)
          : await gestor.sinSincronizar(() => restaurarCopia(c, copia));
      final recuentos = copia.recuentos;
      final restaurada = t(
        'Copia restaurada: {notas} notas y {adjuntos} adjuntos.',
        {
          'notas': recuentos['notas']! + recuentos['papelera']!,
          'adjuntos': recuentos['adjuntos']!,
        },
      );
      // Lo que se ha aplicado: lo que enseñaba el resumen, salvo que la
      // bóveda cambiara en el último momento.
      final aplicado = t(
        'Nuevas: {nuevas}. Sustituidas: {sustituidas}. Renombradas: {renombradas}. Sin cambios: {iguales}.',
        {
          'nuevas': plan.nuevas.length,
          'sustituidas': plan.sustituidas.length,
          'renombradas': plan.renombradas.length,
          'iguales': plan.sinCambios.length,
        },
      );
      _avisar('$restaurada $aplicado');
    } catch (error) {
      _avisar(
        '${t('No se ha podido restaurar la copia.')} ${_textoFallo(error)}',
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
          '${fallo == null ? t('No se ha podido leer el archivo.') : _textoFallo(fallo)}'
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

/// Enseña lo que hará la restauración con cada nota de la copia y pide
/// confirmación. El resumen se rehace si la bóveda cambia mientras se mira.
class _DialogoRestaurar extends StatefulWidget {
  const _DialogoRestaurar({
    required this.controlador,
    required this.copia,
    required this.guardarCopiaPrevia,
    this.sincronizacion,
  });
  final ControladorBoveda controlador;
  final CopiaSeguridad copia;
  final GestorSincronizacion? sincronizacion;

  /// Guarda en un archivo la bóveda como está ahora; `false` si se cancela.
  final Future<bool> Function() guardarCopiaPrevia;

  @override
  State<_DialogoRestaurar> createState() => _EstadoDialogoRestaurar();
}

class _EstadoDialogoRestaurar extends State<_DialogoRestaurar> {
  PlanRestauracion? _plan;
  String? _fallo;
  bool _alDia = false;
  bool _guardando = false;
  String? _avisoPrevia;
  bool _falloPrevia = false;

  @override
  void initState() {
    super.initState();
    widget.controlador.addListener(_alCambiar);
    widget.sincronizacion?.addListener(_alCambiar);
  }

  @override
  void dispose() {
    widget.controlador.removeListener(_alCambiar);
    widget.sincronizacion?.removeListener(_alCambiar);
    super.dispose();
  }

  void _alCambiar() {
    if (mounted) setState(() => _alDia = false);
  }

  void _calcular() {
    _alDia = true;
    try {
      _plan = planearRestauracion(
        widget.controlador.instantanea,
        widget.copia.boveda,
        ahora: DateTime.now(),
      );
      _fallo = null;
    } catch (error) {
      _plan = null;
      _fallo = _textoFallo(error);
    }
  }

  Future<void> _guardarPrevia() async {
    setState(() {
      _guardando = true;
      _avisoPrevia = null;
    });
    String? aviso;
    var fallo = false;
    try {
      if (await widget.guardarCopiaPrevia()) {
        aviso = t('Copia previa guardada.');
      }
    } catch (error) {
      aviso =
          '${t('No se ha podido crear la copia de seguridad.')} '
          '${_textoFallo(error)}';
      fallo = true;
    }
    if (!mounted) return;
    setState(() {
      _guardando = false;
      _avisoPrevia = aviso;
      _falloPrevia = fallo;
    });
  }

  void _comparar(NotaRestaurada nota) {
    final tamano = MediaQuery.sizeOf(context);
    showDialog<void>(
      context: context,
      builder: (contexto) => AlertDialog(
        key: const Key('comparar-restauracion'),
        insetPadding: EdgeInsets.all(tamano.width < 700 ? 12 : 40),
        title: Text(
          t('Cambios en «{titulo}»', {'titulo': nota.despues.titulo}),
        ),
        content: SizedBox(
          width: 860,
          height: tamano.height * .65,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t(
                  'Del texto que hay ahora al de la copia: − quitado, + añadido.',
                ),
                style: TextStyle(
                  fontSize: 12,
                  color: TemaAplicacion.tenue(contexto),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: VisorDiferencias(
                  filas: resumirDiferencias(
                    compararLineas(
                      nota.antes!.contenido,
                      nota.despues.contenido,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(contexto),
            child: Text(t('Cerrar')),
          ),
        ],
      ),
    );
  }

  Widget _desplegable(
    String clave,
    String titulo,
    int cantidad,
    String? ayuda,
    Widget Function(BuildContext, int) fila,
  ) => ExpansionTile(
    key: Key('restaurar-$clave'),
    tilePadding: EdgeInsets.zero,
    shape: const Border(),
    title: Row(
      children: [
        Flexible(
          child: Text(
            titulo,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '$cantidad',
          key: Key('recuento-restaurar-$clave'),
          style: Theme.of(context).textTheme.labelMedium,
        ),
      ],
    ),
    children: [
      if (cantidad > 0) ...[
        if (ayuda != null)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                ayuda,
                style: TextStyle(
                  fontSize: 12.5,
                  color: TemaAplicacion.tenue(context),
                ),
              ),
            ),
          ),
        // Solo se construyen las filas que se ven: puede haber miles.
        SizedBox(
          height: (cantidad * 44.0).clamp(44, 200),
          child: Material(
            type: MaterialType.transparency,
            child: ListView.builder(
              itemExtent: 44,
              itemCount: cantidad,
              itemBuilder: fila,
            ),
          ),
        ),
      ],
    ],
  );

  /// [desde] es el título con el que se compara el que le queda a la nota.
  Widget _grupo(
    String clave,
    String titulo,
    List<NotaRestaurada> notas, {
    String? ayuda,
    String? Function(NotaRestaurada)? desde,
  }) => _desplegable(clave, titulo, notas.length, ayuda, (context, i) {
    final nota = notas[i];
    final anterior = desde?.call(nota) ?? nota.despues.titulo;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(
        anterior == nota.despues.titulo
            ? anterior
            : '$anterior → ${nota.despues.titulo}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      // En una pantalla estrecha el rótulo no dejaría sitio al título.
      trailing: nota.cambiaTexto
          ? MediaQuery.sizeOf(context).width < 700
                ? IconButton(
                    key: Key('comparar-${nota.despues.id}'),
                    icon: const Icon(Icons.difference_outlined, size: 20),
                    tooltip: t('Comparar con la copia'),
                    onPressed: () => _comparar(nota),
                  )
                : TextButton(
                    key: Key('comparar-${nota.despues.id}'),
                    onPressed: () => _comparar(nota),
                    child: Text(t('Comparar con la copia')),
                  )
          : nota.despues.eliminada
          ? Text(
              t('Papelera'),
              style: TextStyle(color: TemaAplicacion.tenue(context)),
            )
          : null,
    );
  });

  @override
  Widget build(BuildContext context) {
    if (!_alDia) _calcular();
    final plan = _plan;
    final copia = widget.copia;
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
    final esquema = Theme.of(context).colorScheme;
    final sincronizando = widget.sincronizacion?.ocupado ?? false;
    return AlertDialog(
      key: const Key('confirmar-restaurar-copia'),
      insetPadding: MediaQuery.sizeOf(context).width < 700
          ? const EdgeInsets.all(12)
          : null,
      title: Text(t('¿Restaurar esta copia?')),
      // Ancho fijo: el diálogo mide su contenido, y las listas de los grupos,
      // que solo construyen lo que se ve, no se dejan medir.
      content: SizedBox(
        width: 520,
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
              if (plan == null)
                Text(_fallo ?? '', style: TextStyle(color: esquema.error))
              else ...[
                Text(
                  t('Qué pasará con las notas de la copia'),
                  style: TextStyle(color: tenue),
                ),
                _grupo('nuevas', t('Nuevas'), plan.nuevas),
                _grupo(
                  'sustituidas',
                  t('Se sustituirán'),
                  plan.sustituidas,
                  ayuda: t(
                    'Quedarán como en la copia. El texto que tienen ahora pasa a su historial.',
                  ),
                  desde: (nota) => nota.antes?.titulo,
                ),
                _grupo(
                  'renombradas',
                  t('Se renombrarán'),
                  plan.renombradas,
                  ayuda: t(
                    'En su espacio ya hay otra nota con ese título. Se conservan las dos y los enlaces de la copia seguirán llegando a la suya.',
                  ),
                  desde: (nota) => nota.tituloEnCopia,
                ),
                _grupo('sin-cambios', t('Sin cambios'), plan.sinCambios),
                if (plan.enlacesPorRevisar.isNotEmpty)
                  _desplegable(
                    'enlaces',
                    t('Enlaces por revisar'),
                    plan.enlacesPorRevisar.length,
                    t(
                      'Dejarán de llegar a la nota a la que llegan ahora. Revísalos después de restaurar.',
                    ),
                    (context, i) {
                      final enlace = plan.enlacesPorRevisar[i];
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${enlace.nota.titulo}: [[${enlace.enlace}]]',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    },
                  ),
                if (plan.enlacesSeguidos.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      t(
                        'Además se actualizarán los enlaces de {cantidad} notas de aquí para que sigan llegando a la misma nota.',
                        {'cantidad': plan.enlacesSeguidos.length},
                      ),
                      key: const Key('restaurar-enlaces-seguidos'),
                    ),
                  ),
              ],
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
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('guardar-copia-previa'),
                icon: const Icon(Icons.archive_outlined, size: 18),
                label: Text(t('Guardar copia previa')),
                onPressed: _guardando ? null : _guardarPrevia,
              ),
              if (_avisoPrevia case final aviso?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    aviso,
                    style: TextStyle(
                      color: _falloPrevia ? esquema.error : null,
                    ),
                  ),
                ),
              if (sincronizando)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    t(
                      'Se está sincronizando. Podrás restaurar cuando termine.',
                    ),
                    key: const Key('restaurar-espera-sincronizacion'),
                    style: TextStyle(color: tenue),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(t('Cancelar')),
        ),
        FilledButton(
          key: const Key('confirmar-restaurar'),
          // Con una sincronización en curso el resumen aún puede cambiar.
          onPressed: plan == null || sincronizando || _guardando
              ? null
              : () => Navigator.pop(context, true),
          child: Text(t('Restaurar')),
        ),
      ],
    );
  }
}
