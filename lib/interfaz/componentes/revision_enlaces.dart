// ignore_for_file: deprecated_member_use
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../aplicacion/controlador_boveda.dart';
import '../../dominio/mencion_enlace.dart';
import '../../dominio/nota.dart';
import '../../dominio/revision_enlaces.dart';
import '../../idiomas/gestor_idiomas.dart';
import '../tema_aplicacion.dart';
import 'elementos_comunes.dart';
import 'selector_espacio.dart';

/// Abre la revisión de los enlaces de [espacio]. [revision] recuerda lo leído
/// entre una apertura y otra; [alOrigen] abre una nota en la posición de uno
/// de sus enlaces.
Future<void> mostrarRevisionEnlaces(
  BuildContext context,
  ControladorBoveda controlador, {
  required String espacio,
  required RevisionEnlaces revision,
  void Function(String nota, int offset)? alOrigen,
}) => showDialog<void>(
  context: context,
  builder: (_) => DialogoRevisionEnlaces(
    controlador: controlador,
    espacio: espacio,
    revision: revision,
    alOrigen: alOrigen,
  ),
);

/// Los enlaces de un espacio que no llevan a donde parece, cada uno con la
/// frase en la que está y los destinos que se le proponen. Se actualiza sola:
/// lo reparado desaparece de la lista.
class DialogoRevisionEnlaces extends StatefulWidget {
  const DialogoRevisionEnlaces({
    super.key,
    required this.controlador,
    required this.espacio,
    required this.revision,
    this.alOrigen,
  });

  final ControladorBoveda controlador;
  final String espacio;
  final RevisionEnlaces revision;

  /// Abre la nota en el enlace. Sin él, se abre al principio.
  final void Function(String nota, int offset)? alOrigen;

  @override
  State<DialogoRevisionEnlaces> createState() => _EstadoRevisionEnlaces();
}

/// Lo que se decide ante un cambio propuesto; cancelar no es ninguna.
enum _Decision { reparar, origen }

/// Una fila de la lista: el rótulo de un grupo o un enlace.
typedef _Fila = ({String? grupo, int cantidad, int indice});

class _EstadoRevisionEnlaces extends State<DialogoRevisionEnlaces> {
  /// El foco de «Ir al origen» de cada enlace, por su sitio: cuando uno
  /// desaparece al repararlo, lo conserva el que ocupa su lugar.
  final _focos = <int, FocusNode>{};
  final _focoCerrar = FocusNode(debugLabel: 'cerrar');
  final _focoDeshacer = FocusNode(debugLabel: 'deshacer');

  /// El último cambio, mientras se pueda deshacer, y lo que se dice de él.
  ReparacionEnlace? _ultima;
  String? _aviso;

  var _total = 0;
  var _sigueLeyendo = false;

  ControladorBoveda get _c => widget.controlador;

  @override
  void dispose() {
    for (final foco in _focos.values) {
      foco.dispose();
    }
    _focoCerrar.dispose();
    _focoDeshacer.dispose();
    super.dispose();
  }

  FocusNode _foco(int indice) =>
      _focos[indice] ??= FocusNode(debugLabel: 'origen $indice');

  /// Los enlaces por revisar. Los textos se leen por tandas: si quedan, se
  /// sigue en el fotograma siguiente.
  ResultadoRevision _revisar() {
    final revisado = _c.revisarEnlaces(
      widget.revision,
      espacio: widget.espacio,
    );
    if (!revisado.completo && !_sigueLeyendo) {
      _sigueLeyendo = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _sigueLeyendo = false;
        if (mounted) setState(() {});
      });
    }
    return revisado;
  }

  void _irA(String nota, int offset) {
    Navigator.pop(context);
    final alOrigen = widget.alOrigen;
    alOrigen == null ? _c.seleccionarNota(nota) : alOrigen(nota, offset);
  }

  /// Enseña el cambio antes de hacerlo: se puede ir a la nota o dejarlo.
  Future<void> _proponer(
    IncidenciaEnlace incidencia,
    int indice,
    SugerenciaEnlace sugerencia, {
    required bool conFoco,
  }) async {
    final decision = await showDialog<_Decision>(
      context: context,
      builder: (_) =>
          _ConfirmarReparacion(incidencia: incidencia, sugerencia: sugerencia),
    );
    if (!mounted || decision == null) return;
    final origen = incidencia.origen;
    if (decision == _Decision.origen) {
      _irA(origen.id, incidencia.enlace.inicio);
      return;
    }
    final reparacion = _c.repararEnlace(
      origen.id,
      incidencia.enlace,
      sugerencia.destino,
    );
    setState(() {
      _ultima = reparacion;
      _aviso = reparacion == null
          ? t('Ese enlace ya no está ahí: «{titulo}» ha cambiado.', {
              'titulo': origen.titulo,
            })
          : t('Enlace reparado en «{titulo}».', {'titulo': origen.titulo});
    });
    // Quien usa el teclado sigue en el enlace que ocupa su sitio; si era el
    // último, en el anterior.
    if (conFoco) {
      _enfocar(() => _total == 0 ? null : _foco(math.min(indice, _total - 1)));
    }
  }

  void _deshacer() {
    final ultima = _ultima;
    if (ultima == null) return;
    final titulo = _c.notaPorId(ultima.nota)?.titulo ?? '';
    final hecho = _c.deshacerReparacion(ultima);
    // El botón desaparece: si tenía el foco, no se queda en el aire.
    final enBoton = _focoDeshacer.hasFocus;
    setState(() {
      _ultima = null;
      _aviso = hecho
          ? t('Cambio deshecho en «{titulo}».', {'titulo': titulo})
          : t(
              'No se ha podido deshacer: «{titulo}» ha cambiado después. Puedes recuperar una versión anterior en su historial.',
              {'titulo': titulo},
            );
    });
    if (enBoton) _enfocar(() => null);
  }

  /// Lleva el foco, ya reconstruida la lista, a lo que diga [destino]; si no
  /// hay tal, al botón de cerrar.
  void _enfocar(FocusNode? Function() destino) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pedido = destino();
      final foco = pedido?.context == null ? _focoCerrar : pedido!;
      foco.requestFocus();
      final contexto = foco.context;
      if (contexto != null) {
        Scrollable.ensureVisible(
          contexto,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      }
    });
  }

  String get _nombreEspacio {
    final suyo = _c.espacios
        .where((espacio) => espacio.id == widget.espacio)
        .firstOrNull;
    return suyo == null ? t('Principal') : nombreEspacio(suyo);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _c,
    builder: (context, _) {
      final revisado = _revisar();
      final incidencias = revisado.incidencias;
      _total = incidencias.length;
      final filas = _filas(incidencias);
      final titulo = t('Revisar enlaces de «{espacio}»', {
        'espacio': _nombreEspacio,
      });
      return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
              _deshacer,
          const SingleActivator(LogicalKeyboardKey.keyZ, meta: true): _deshacer,
        },
        child: Dialog(
          key: const Key('dialogo-revision-enlaces'),
          insetPadding: const EdgeInsets.all(16),
          child: Semantics(
            scopesRoute: true,
            namesRoute: true,
            explicitChildNodes: true,
            label: titulo,
            child: SizedBox(
              width: 640,
              height: MediaQuery.sizeOf(context).height * .8,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              titulo,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          focusNode: _focoCerrar,
                          autofocus: true,
                          tooltip: t('Cerrar'),
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  if (!revisado.completo) const LinearProgressIndicator(),
                  Expanded(
                    child: incidencias.isEmpty
                        ? EstadoVacio(
                            icono: revisado.completo
                                ? Icons.task_alt
                                : Icons.manage_search,
                            mensaje: revisado.completo
                                ? t(
                                    'Todos los enlaces de este espacio llevan a notas y secciones que existen.',
                                  )
                                : t('Buscando en el resto de las notas…'),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                            itemCount:
                                filas.length + (revisado.completo ? 0 : 1),
                            itemBuilder: (context, i) {
                              if (i == filas.length) {
                                return Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Text(
                                    t('Buscando en el resto de las notas…'),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: TemaAplicacion.tenue(context),
                                    ),
                                  ),
                                );
                              }
                              final fila = filas[i];
                              if (fila.grupo case final grupo?) {
                                return _Grupo(grupo, fila.cantidad);
                              }
                              final incidencia = incidencias[fila.indice];
                              return _TarjetaEnlace(
                                incidencia: incidencia,
                                sugerencias: widget.revision.sugerencias(
                                  incidencia,
                                ),
                                focoOrigen: _foco(fila.indice),
                                alOrigen: () => _irA(
                                  incidencia.origen.id,
                                  incidencia.enlace.inicio,
                                ),
                                alAbrir: (nota) => _irA(nota.id, 0),
                                alElegir: (sugerencia, conFoco) => _proponer(
                                  incidencia,
                                  fila.indice,
                                  sugerencia,
                                  conFoco: conFoco,
                                ),
                              );
                            },
                          ),
                  ),
                  if (_aviso case final aviso?) ...[
                    const Divider(height: 1),
                    Semantics(
                      container: true,
                      liveRegion: true,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 6, 12, 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                aviso,
                                key: const Key('revision-aviso'),
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                            if (_ultima != null)
                              Tooltip(
                                message: t('Deshacer (Ctrl/Cmd+Z)'),
                                excludeFromSemantics: true,
                                child: TextButton(
                                  key: const Key('revision-deshacer'),
                                  focusNode: _focoDeshacer,
                                  onPressed: _deshacer,
                                  child: Text(t('Deshacer')),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  /// Las filas de la lista: cada grupo con su rótulo delante. Las incidencias
  /// ya vienen ordenadas por grupo.
  List<_Fila> _filas(List<IncidenciaEnlace> incidencias) {
    String grupo(MotivoRevision motivo) => switch (motivo) {
      MotivoRevision.notaInexistente => 'Notas que no existen',
      MotivoRevision.seccionAusente => 'Secciones que no existen',
      _ => 'Destinos ambiguos',
    };
    final cantidades = <String, int>{};
    for (final incidencia in incidencias) {
      cantidades.update(
        grupo(incidencia.motivo),
        (cantidad) => cantidad + 1,
        ifAbsent: () => 1,
      );
    }
    final filas = <_Fila>[];
    String? anterior;
    for (var i = 0; i < incidencias.length; i++) {
      final suyo = grupo(incidencias[i].motivo);
      if (suyo != anterior) {
        filas.add((grupo: suyo, cantidad: cantidades[suyo]!, indice: -1));
        anterior = suyo;
      }
      filas.add((grupo: null, cantidad: 0, indice: i));
    }
    return filas;
  }
}

/// Rótulo de un grupo de enlaces, con cuántos tiene.
class _Grupo extends StatelessWidget {
  const _Grupo(this.titulo, this.cantidad);
  final String titulo;
  final int cantidad;

  @override
  Widget build(BuildContext context) {
    final tenue = TemaAplicacion.tenue(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
      child: Semantics(
        header: true,
        label: '${t(titulo)}: $cantidad',
        excludeSemantics: true,
        child: Row(
          children: [
            Expanded(
              child: Text(
                t(titulo),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: tenue,
                ),
              ),
            ),
            Text(
              '$cantidad',
              style: TextStyle(
                fontSize: 11,
                fontFeatures: TemaAplicacion.cifrasTabulares,
                color: tenue,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// La frase de [origen] en la que está [enlace], con el enlace resaltado.
Widget _frase(BuildContext context, Nota origen, EnlaceEscrito enlace) {
  final mencion = MencionEnlace.extraer(origen.contenido, enlace.inicio);
  return Text.rich(
    TextSpan(
      style: TextStyle(
        fontSize: 12,
        height: 1.5,
        color: TemaAplicacion.tenue(context),
      ),
      children: [
        TextSpan(text: mencion.texto.substring(0, mencion.inicio)),
        TextSpan(
          text: mencion.texto.substring(mencion.inicio, mencion.fin),
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        TextSpan(text: mencion.texto.substring(mencion.fin)),
      ],
    ),
    maxLines: 3,
    overflow: TextOverflow.ellipsis,
  );
}

/// Un enlace por revisar: dónde está, qué le pasa y a dónde podría llevar.
class _TarjetaEnlace extends StatelessWidget {
  const _TarjetaEnlace({
    required this.incidencia,
    required this.sugerencias,
    required this.focoOrigen,
    required this.alOrigen,
    required this.alAbrir,
    required this.alElegir,
  });

  final IncidenciaEnlace incidencia;
  final List<SugerenciaEnlace> sugerencias;
  final FocusNode focoOrigen;
  final VoidCallback alOrigen;
  final ValueChanged<Nota> alAbrir;
  final void Function(SugerenciaEnlace sugerencia, bool conFoco) alElegir;

  String get _problema => switch (incidencia.motivo) {
    MotivoRevision.notaInexistente => t(
      'No hay ninguna nota llamada «{titulo}» en este espacio.',
      {'titulo': incidencia.titulo},
    ),
    MotivoRevision.seccionAusente =>
      incidencia.propia
          ? t('Esta nota no tiene ninguna sección llamada «{seccion}».', {
              'seccion': incidencia.seccion!,
            })
          : t('«{titulo}» no tiene ninguna sección llamada «{seccion}».', {
              'titulo': incidencia.titulo,
              'seccion': incidencia.seccion!,
            }),
    MotivoRevision.lecturaAmbigua => t(
      'Se puede leer de más de una forma. Ahora abre la nota «{titulo}».',
      {'titulo': incidencia.titulo},
    ),
    MotivoRevision.tituloRepetido => t(
      'Hay {cantidad} notas llamadas «{titulo}» en este espacio y el enlace abre la primera. Cambia el título de las demás para distinguirlas.',
      {'cantidad': incidencia.homonimas.length, 'titulo': incidencia.titulo},
    ),
  };

  /// Lo que se lee en el botón de una sugerencia.
  String _rotulo(SugerenciaEnlace sugerencia) => switch (incidencia.motivo) {
    MotivoRevision.seccionAusente =>
      sugerencia.seccion == null ? t('Sin sección') : '#${sugerencia.seccion}',
    MotivoRevision.lecturaAmbigua => t('La sección «{seccion}» de «{titulo}»', {
      'seccion': sugerencia.seccion ?? '',
      'titulo': sugerencia.nota.titulo,
    }),
    _ => sugerencia.destino,
  };

  String get _sinSugerencias => switch (incidencia.motivo) {
    MotivoRevision.notaInexistente => t(
      'Ninguna nota de este espacio tiene un título parecido.',
    ),
    _ => t('No hay otro destino que proponer.'),
  };

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    final tenue = TextStyle(fontSize: 12, color: TemaAplicacion.tenue(context));
    final origen = incidencia.origen;
    final repetido = incidencia.motivo == MotivoRevision.tituloRepetido;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 6),
      decoration: BoxDecoration(
        border: Border.all(color: color.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.description_outlined, size: 13, color: color.primary),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  origen.titulo,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color.primary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                  ),
                ),
              ),
              if (incidencia.enlace.incrustada) ...[
                const SizedBox(width: 8),
                Text(t('Nota incrustada'), style: tenue),
              ],
            ],
          ),
          const SizedBox(height: 4),
          _frase(context, origen, incidencia.enlace),
          const SizedBox(height: 8),
          Text(_problema, style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 8),
          if (repetido) ...[
            Text(t('Notas con ese título'), style: tenue),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final nota in incidencia.homonimas)
                  OutlinedButton(
                    onPressed: () => alAbrir(nota),
                    child: _Rotulo(
                      '${nota.titulo} · ${_carpeta(nota)}',
                      leido: t('Abrir «{titulo}», de {carpeta}', {
                        'titulo': nota.titulo,
                        'carpeta': _carpeta(nota),
                      }),
                    ),
                  ),
              ],
            ),
          ] else if (sugerencias.isEmpty)
            Text(_sinSugerencias, style: tenue)
          else ...[
            Text(t('Destinos sugeridos'), style: tenue),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final sugerencia in sugerencias)
                  _BotonSugerencia(
                    rotulo: _rotulo(sugerencia),
                    leido: t('Cambiar el destino por {destino}', {
                      'destino': sugerencia.destino,
                    }),
                    alPulsar: (conFoco) => alElegir(sugerencia, conFoco),
                  ),
              ],
            ),
          ],
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              focusNode: focoOrigen,
              onPressed: alOrigen,
              child: Text(
                t('Ir al origen'),
                semanticsLabel: t('Ir al enlace en «{titulo}»', {
                  'titulo': origen.titulo,
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _carpeta(Nota nota) =>
      nota.carpeta.isEmpty ? t('Sin carpeta') : nota.carpeta;
}

/// El texto de un botón, que no se alarga más de la cuenta.
class _Rotulo extends StatelessWidget {
  const _Rotulo(this.texto, {required this.leido});
  final String texto;
  final String leido;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 260),
    child: Text(
      texto,
      semanticsLabel: leido,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
  );
}

/// Un destino propuesto. Al pulsarlo dice si tenía el foco, para devolverlo
/// después a un sitio que siga existiendo.
class _BotonSugerencia extends StatefulWidget {
  const _BotonSugerencia({
    required this.rotulo,
    required this.leido,
    required this.alPulsar,
  });

  final String rotulo;
  final String leido;
  final ValueChanged<bool> alPulsar;

  @override
  State<_BotonSugerencia> createState() => _EstadoBotonSugerencia();
}

class _EstadoBotonSugerencia extends State<_BotonSugerencia> {
  final _foco = FocusNode(debugLabel: 'sugerencia');

  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => OutlinedButton(
    focusNode: _foco,
    onPressed: () => widget.alPulsar(_foco.hasFocus),
    child: _Rotulo(widget.rotulo, leido: widget.leido),
  );
}

/// El cambio que se propone, antes de hacerlo: el enlace como está y como
/// quedará. Devuelve qué se decide; cerrarlo es cancelar.
class _ConfirmarReparacion extends StatelessWidget {
  const _ConfirmarReparacion({
    required this.incidencia,
    required this.sugerencia,
  });

  final IncidenciaEnlace incidencia;
  final SugerenciaEnlace sugerencia;

  @override
  Widget build(BuildContext context) {
    final enlace = incidencia.enlace;
    final marca = enlace.incrustada ? '!' : '';
    final tenue = TextStyle(fontSize: 12, color: TemaAplicacion.tenue(context));
    Widget escrito(String rotulo, String texto) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(rotulo, style: tenue),
          const SizedBox(height: 2),
          Text(
            '$marca$texto',
            style: const TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
    return AlertDialog(
      key: const Key('confirmar-reparacion'),
      scrollable: true,
      title: Text(t('Reparar enlace')),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t('En «{titulo}»', {'titulo': incidencia.origen.titulo}),
              style: tenue,
            ),
            const SizedBox(height: 2),
            _frase(context, incidencia.origen, enlace),
            escrito(t('Ahora'), enlace.texto),
            escrito(t('Quedará así'), enlace.hacia(sugerencia.destino)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, _Decision.origen),
          child: Text(t('Ir al origen')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('Cancelar')),
        ),
        FilledButton(
          autofocus: true,
          onPressed: () => Navigator.pop(context, _Decision.reparar),
          child: Text(t('Reparar')),
        ),
      ],
    );
  }
}
