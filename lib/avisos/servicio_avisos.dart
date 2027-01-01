import 'dart:async';

import 'package:flutter/foundation.dart';

import '../aplicacion/controlador_boveda.dart';
import '../idiomas/gestor_idiomas.dart';
import 'aviso.dart';
import 'canal_avisos.dart';

/// Mantiene en el sistema los recordatorios de la bóveda abierta: los vuelve
/// a programar cuando cambian y aplica lo que se responde a cada uno.
class ServicioAvisos extends ChangeNotifier {
  ServicioAvisos(
    this.controlador,
    this.canal, {
    DateTime Function()? reloj,
    this.puedeAvisar,
    this.espera = const Duration(milliseconds: 800),
  }) : _reloj = reloj ?? DateTime.now;

  final ControladorBoveda controlador;
  final CanalAvisos canal;
  final DateTime Function() _reloj;

  /// Falso en una pestaña de solo lectura: avisa la que tiene el control.
  final bool Function()? puedeAvisar;

  /// Cuánto se espera tras un cambio, para no programar en cada tecla.
  final Duration espera;

  /// El de la bóveda abierta.
  static ServicioAvisos? actual;

  static const claveActivos = 'avisos_activos';
  static const clavePosponer = 'avisos_posponer';
  static const clavePospuestos = 'avisos_pospuestos';

  /// Alguna vez ha habido recordatorios: puede quedar algo por atender.
  static const claveUsados = 'avisos_usados';

  /// Hasta cuándo se ha avisado donde el sistema no programa.
  static const claveRevisado = 'avisos_revisado';
  static const claveExactaOfrecida = 'avisos_exacta_ofrecida';
  static const clavePermisoOfrecido = 'avisos_permiso_ofrecido';

  static const minutosPosponer = [5, 10, 15, 30, 60];
  static const minutosDeFabrica = 10;

  /// Los sistemas guardan un número limitado de avisos; iOS, 64. Los que no
  /// caben entran cuando pasan los primeros.
  static const maximo = 60;

  /// Lo que se ha pulsado y la pantalla aún no ha abierto.
  final porAbrir = ValueNotifier<RespuestaAviso?>(null);

  bool _iniciado = false;
  bool _disponible = false;
  bool _cerrado = false;
  PermisoAvisos _permiso = PermisoAvisos.denegado;

  /// Lo que tiene el sistema: lo que espera su hora y lo que ya ha sonado y
  /// puede seguir a la vista.
  final Map<int, Aviso> _programados = {};
  Timer? _pendiente;
  Timer? _siguiente;
  Future<void> _cola = Future.value();

  /// Si aquí se puede avisar; falso hasta que hace falta saberlo.
  bool get disponible => _disponible;
  PermisoAvisos get permiso => _permiso;
  bool get activos => controlador.preferencias[claveActivos] as bool? ?? true;

  int get minutos {
    final guardado = controlador.preferencias[clavePosponer];
    return guardado is int && minutosPosponer.contains(guardado)
        ? guardado
        : minutosDeFabrica;
  }

  /// Lo de la hora exacta se ofrece una vez; después está en Opciones.
  bool get exactaOfrecida =>
      controlador.preferencias[claveExactaOfrecida] == true;
  set exactaOfrecida(bool valor) =>
      controlador.configurar(claveExactaOfrecida, valor);

  /// Hay recordatorios, quizá de otro dispositivo, y aquí no se ha preguntado.
  bool get convienePedirPermiso =>
      _disponible &&
      activos &&
      _permiso == PermisoAvisos.denegado &&
      controlador.preferencias[clavePermisoOfrecido] != true &&
      (puedeAvisar?.call() ?? true) &&
      proximos.isNotEmpty;

  void permisoOfrecido() {
    if (controlador.preferencias[clavePermisoOfrecido] != true) {
      controlador.configurar(clavePermisoOfrecido, true);
    }
  }

  Map<String, ({DateTime base, DateTime hasta})> get _pospuestos {
    final guardados = controlador.preferencias[clavePospuestos];
    final resultado = <String, ({DateTime base, DateTime hasta})>{};
    if (guardados is! Map) return resultado;
    for (final MapEntry(:key, :value) in guardados.entries) {
      if (key is! String || value is! Map) continue;
      final base = DateTime.tryParse('${value['base']}');
      final hasta = DateTime.tryParse('${value['hasta']}');
      if (base != null && hasta != null) {
        resultado[key] = (base: base, hasta: hasta);
      }
    }
    return resultado;
  }

  /// Todos los de la bóveda, también los de los espacios que no se ven.
  List<Aviso> get todos => AgendaAvisos.todos(
    tareas: controlador.todasLasTareas,
    eventos: controlador.calendarioHabilitado
        ? controlador.todosLosEventos
        : const [],
    pospuestos: _pospuestos,
  );

  List<Aviso> get proximos {
    final ahora = _reloj();
    return todos.where((aviso) => aviso.cuando.isAfter(ahora)).toList();
  }

  /// Quien nunca pone un recordatorio no llega a tocar el sistema: ni
  /// permisos, ni canales, ni nada registrado.
  Future<void> iniciar() async {
    controlador.addListener(_alCambiar);
    await actualizar();
  }

  bool get _hacenFalta =>
      proximos.isNotEmpty || controlador.preferencias[claveUsados] == true;

  Future<void> _preparar() async {
    if (_iniciado || _cerrado) return;
    _iniciado = true;
    try {
      _disponible = await canal.iniciar(responder);
      if (!_disponible || _cerrado) return;
      for (final respuesta in await canal.respuestasPendientes()) {
        responder(respuesta);
      }
      _permiso = await canal.permiso();
      // Lo que quedara programado de otra bóveda o de antes de un cambio.
      if (canal.programa) await canal.retirarProgramados();
      final ahora = _reloj();
      for (final aviso in todos) {
        if (!aviso.cuando.isAfter(ahora)) _programados[aviso.numero] = aviso;
      }
    } catch (error) {
      _disponible = false;
      debugPrint('Avisos no disponibles: $error');
    }
    if (controlador.preferencias[claveUsados] != true) {
      controlador.configurar(claveUsados, true);
    }
    _avisar();
  }

  /// Los cambios del sistema, uno detrás de otro.
  Future<void> _enOrden(Future<void> Function() tarea) =>
      _cola = _cola.then((_) => tarea()).catchError((Object error) {
        debugPrint('No se han podido actualizar los avisos: $error');
      });

  void _alCambiar() {
    _pendiente?.cancel();
    _pendiente = Timer(espera, () => unawaited(actualizar()));
  }

  /// Deja el sistema con los recordatorios que hay ahora.
  Future<void> actualizar() => _enOrden(() async {
    if (_cerrado || !_hacenFalta) return;
    await _preparar();
    await _actualizar();
    if (convienePedirPermiso) _avisar();
  });

  /// Al volver a la aplicación: puede haber respuestas o permisos nuevos.
  Future<void> reanudar() => _enOrden(() async {
    if (!_iniciado || !_disponible || _cerrado) return;
    for (final respuesta in await canal.respuestasPendientes()) {
      responder(respuesta);
    }
    final permiso = await canal.permiso();
    if (permiso != _permiso) {
      _permiso = permiso;
      _olvidarProgramados();
      _avisar();
    }
    await _actualizar();
  });

  /// Con otro permiso se programan de otra manera: hay que repetirlos.
  void _olvidarProgramados() {
    final ahora = _reloj();
    _programados.removeWhere((_, aviso) => aviso.cuando.isAfter(ahora));
  }

  void cambiarActivos(bool valor) => controlador.configurarVarias({
    claveActivos: valor,
    // Lo que pasó mientras estaban apagados no se enseña al encenderlos.
    if (valor && !canal.programa) claveRevisado: _reloj().toIso8601String(),
  });

  Future<void> _actualizar() async {
    if (_cerrado || !_disponible) return;
    final avisa =
        activos &&
        _permiso != PermisoAvisos.denegado &&
        (puedeAvisar?.call() ?? true);
    final ahora = _reloj();
    final vigentes = {for (final aviso in todos) aviso.numero: aviso};
    final nuevos = {
      if (avisa && canal.programa)
        for (final aviso
            in vigentes.values
                .where((aviso) => aviso.cuando.isAfter(ahora))
                .take(maximo))
          aviso.numero: aviso,
    };
    for (final MapEntry(key: numero, value: previo)
        in _programados.entries.toList()) {
      if (_cerrado) return;
      if (nuevos.containsKey(numero)) continue;
      // El que ya ha sonado sigue a la vista hasta que se atienda, salvo que
      // su tarea esté hecha, no exista o tenga otra hora.
      final sonado = !previo.cuando.isAfter(ahora);
      if (sonado && vigentes[numero]?.base == previo.base) continue;
      await canal.retirar(numero);
      _programados.remove(numero);
    }
    for (final MapEntry(key: numero, value: aviso) in nuevos.entries) {
      if (_cerrado) return;
      if (_programados[numero] == aviso) continue;
      await canal.programar(aviso, _textos(aviso));
      _programados[numero] = aviso;
    }
    if (canal.programa) return;
    _siguiente?.cancel();
    if (avisa) await _llevarLaCuenta();
  }

  /// Donde el sistema no programa, se avisa desde aquí. Al abrir, también lo
  /// que pasó mientras Notekat estaba cerrada.
  Future<void> _llevarLaCuenta() async {
    final ahora = _reloj();
    final guardado = controlador.preferencias[claveRevisado];
    final revisado =
        (guardado is String ? DateTime.tryParse(guardado) : null) ?? ahora;
    final lista = todos;
    final vencidos = [
      for (final aviso in lista)
        if (aviso.cuando.isAfter(revisado) && !aviso.cuando.isAfter(ahora))
          aviso,
    ];
    if (guardado == null || vencidos.isNotEmpty) {
      controlador.configurar(claveRevisado, ahora.toIso8601String());
    }
    // Tras unas vacaciones no hacen falta todos.
    for (final aviso in vencidos.reversed.take(5)) {
      await canal.mostrar(aviso, _textos(aviso));
      _programados[aviso.numero] = aviso;
    }
    final proximo = lista
        .where((aviso) => aviso.cuando.isAfter(ahora))
        .firstOrNull;
    if (proximo == null || _cerrado) return;
    final falta = proximo.cuando.difference(ahora);
    // Se mira cada minuto: con el equipo suspendido, el temporizador se para.
    _siguiente = Timer(
      falta < const Duration(minutes: 1) ? falta : const Duration(minutes: 1),
      () => unawaited(actualizar()),
    );
  }

  TextosAviso _textos(Aviso aviso) {
    String dos(int numero) => numero.toString().padLeft(2, '0');
    String hora(DateTime fecha) => '${dos(fecha.hour)}:${dos(fecha.minute)}';
    final empieza = aviso.empieza;
    return TextosAviso(
      detalle: switch (aviso.origen) {
        OrigenAviso.tarea => t('Tarea'),
        OrigenAviso.evento when empieza != null => t('Evento a las {hora}', {
          'hora': hora(empieza),
        }),
        OrigenAviso.evento => t('Evento de todo el día'),
      },
      hecha: t('Hecha'),
      posponer: t('Posponer {minutos} min', {'minutos': minutos}),
      minutos: minutos,
      canal: t('Recordatorios'),
      explicacionCanal: t('Avisos de tus tareas y eventos a la hora elegida.'),
    );
  }

  void responder(RespuestaAviso respuesta) {
    if (_cerrado) return;
    final accion = respuesta.accion;
    if (accion != AccionAviso.abrir && !(puedeAvisar?.call() ?? true)) return;
    switch (accion) {
      case AccionAviso.abrir:
        porAbrir.value = respuesta;
      case AccionAviso.hecha:
        controlador.completarTarea(respuesta.id, true);
      case AccionAviso.posponer:
        posponer(respuesta);
    }
  }

  void posponer(RespuestaAviso respuesta) {
    final ahora = _reloj();
    final hasta =
        respuesta.hasta ??
        DateTime(
          ahora.year,
          ahora.month,
          ahora.day,
          ahora.hour,
          ahora.minute + minutos,
        );
    if (!todos.any(
      (aviso) => aviso.clave == respuesta.clave && aviso.base == respuesta.base,
    )) {
      return;
    }
    controlador.configurar(clavePospuestos, {
      // Los que ya han sonado no hacen falta.
      for (final MapEntry(:key, :value) in _pospuestos.entries)
        if (value.hasta.isAfter(ahora))
          key: {
            'base': value.base.toIso8601String(),
            'hasta': value.hasta.toIso8601String(),
          },
      respuesta.clave: {
        'base': respuesta.base.toIso8601String(),
        'hasta': hasta.toIso8601String(),
      },
    });
  }

  /// Se llama al poner un recordatorio: es cuando se entiende la pregunta.
  Future<PermisoAvisos> pedirPermiso() async {
    permisoOfrecido();
    await _enOrden(_preparar);
    if (!_disponible || _cerrado) return PermisoAvisos.denegado;
    return _conPermiso(canal.pedirPermiso);
  }

  Future<PermisoAvisos> pedirHoraExacta() => _conPermiso(canal.pedirHoraExacta);

  Future<PermisoAvisos> _conPermiso(
    Future<PermisoAvisos> Function() pedir,
  ) async {
    final previo = _permiso;
    _permiso = await pedir();
    if (_permiso != previo) _olvidarProgramados();
    _avisar();
    await actualizar();
    return _permiso;
  }

  void _avisar() {
    if (!_cerrado) notifyListeners();
  }

  @override
  void dispose() {
    _cerrado = true;
    controlador.removeListener(_alCambiar);
    _pendiente?.cancel();
    _siguiente?.cancel();
    canal.cerrar();
    porAbrir.dispose();
    if (identical(actual, this)) actual = null;
    super.dispose();
  }
}
