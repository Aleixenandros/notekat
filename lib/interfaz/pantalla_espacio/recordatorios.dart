part of '../pantalla_espacio.dart';

/// Los recordatorios que se abren desde su aviso o desde el widget.
extension _RecordatoriosPantalla on _EstadoPantallaEspacio {
  void _abrirRecordatorioPulsado() {
    final pulsado = _avisos?.porAbrir.value;
    if (pulsado == null || !mounted || !c.cargada) return;
    _avisos!.porAbrir.value = null;
    unawaited(_abrirRecordatorio(pulsado.origen, pulsado.id));
  }

  /// Lleva a la tarea o al evento, aunque esté en otro espacio, y ofrece lo
  /// mismo que el aviso.
  Future<void> _abrirRecordatorio(OrigenAviso origen, String id) async {
    Tarea? tarea;
    EventoCalendario? evento;
    String? espacio;
    switch (origen) {
      case OrigenAviso.tarea:
        final nodo = Plan(c.todasLasTareas)[id];
        tarea = nodo?.tarea;
        espacio = nodo?.raiz.tarea.espacio;
      case OrigenAviso.evento when c.calendarioHabilitado:
        evento = c.todosLosEventos
            .where((evento) => evento.id == id && !evento.eliminado)
            .firstOrNull;
        espacio = evento?.espacio;
      case OrigenAviso.evento:
    }
    if (espacio == null || !c.espacioDisponible(espacio)) {
      _mensaje(t('Ese recordatorio ya no está en esta bóveda.'));
      return;
    }
    _cerrarRecordatorio();
    c.cambiarEspacio(espacio);
    _cambiarModulo(tarea != null ? 'tareas' : 'calendario');
    _actualizar(() => _diaCalendario = evento?.inicio.toLocal());
    final cuando = tarea?.recordatorio ?? evento?.avisoEl;
    final pospuesto = _avisos?.proximos
        .where((aviso) => aviso.id == id && aviso.cuando != aviso.base)
        .firstOrNull;
    final ruta = _rutaRecordatorio = DialogRoute<AccionRecordatorio>(
      context: context,
      builder: (_) => DialogoRecordatorio(
        tarea: tarea,
        evento: evento,
        pospuesto: pospuesto?.cuando,
        minutos: _avisos?.minutos ?? ServicioAvisos.minutosDeFabrica,
        sonado: cuando != null && !cuando.isAfter(DateTime.now()),
        conFicha: tarea != null && c.planificacionHabilitada,
      ),
    );
    final accion = await Navigator.of(context).push(ruta);
    if (!mounted) return;
    switch (accion) {
      case AccionRecordatorio.hecha:
        c.completarTarea(id, true);
      case AccionRecordatorio.posponer:
        _avisos?.posponer(
          RespuestaAviso(
            accion: AccionAviso.posponer,
            origen: origen,
            id: id,
            base: cuando!,
          ),
        );
      case AccionRecordatorio.ver:
        await showDialog<void>(
          context: context,
          builder: (_) => DialogoTarea(
            controlador: c,
            existente: tarea,
            alAbrirNota: (nota) {
              c.seleccionarNota(nota);
              _cambiarModulo('notas');
            },
          ),
        );
      case null:
    }
  }

  /// Al pulsar otra cosa en el widget o en los avisos, el que estuviera
  /// abierto no se queda delante.
  void _cerrarRecordatorio() {
    final ruta = _rutaRecordatorio;
    if (ruta != null && ruta.isActive) ruta.navigator?.removeRoute(ruta);
    _rutaRecordatorio = null;
  }

  /// Los recordatorios llegan también de otros dispositivos: aquí puede no
  /// haberse pedido nunca permiso para avisar. Se ofrece una sola vez.
  void _ofrecerAvisos() {
    final avisos = _avisos;
    if (avisos == null || !mounted || !avisos.convienePedirPermiso) return;
    avisos.permisoOfrecido();
    mostrarAviso(
      context,
      t('Tienes recordatorios, y este dispositivo aún no deja avisar.'),
      accion: SnackBarAction(
        label: t('Permitir'),
        onPressed: () => unawaited(comprobarAvisos(context)),
      ),
    );
  }
}
