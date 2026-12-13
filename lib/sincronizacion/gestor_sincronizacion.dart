import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../aplicacion/controlador_boveda.dart';
import '../idiomas/gestor_idiomas.dart';
import 'ajustes_sincronizacion.dart';
import 'almacen_secreto.dart';
import 'cuenta_google.dart';
import 'servicio_sincronizacion.dart';
import 'transporte.dart';
import 'transporte_carpeta.dart';
import 'transporte_google_drive.dart';

enum EstadoSincronizacion {
  desactivada,
  sinConfigurar,
  sincronizando,
  error,
  reconectar,
  pendiente,
  alDia,
}

/// Estado único de la sincronización, compartido por la columna de notas y las
/// Opciones, y disparadores automáticos. Solo se sincroniza sin preguntar con
/// un destino que el usuario ya haya sincronizado a mano.
class GestorSincronizacion extends ChangeNotifier {
  GestorSincronizacion(
    this.controlador, {
    this._almacen = const AlmacenSecretoSistema(),
    CuentaGoogle? cuenta,
    this._crearTransporte,
    this.pausaReintento = const Duration(seconds: 2),
  }) : _cuenta = cuenta ?? cuentaGoogle;

  final ControladorBoveda controlador;
  late final ajustes = AjustesSincronizacion(controlador);
  final AlmacenSecreto _almacen;
  final CuentaGoogle _cuenta;
  final TransporteSincronizacion Function()? _crearTransporte;
  final Duration pausaReintento;

  /// Avisa de los conflictos encontrados sin que el usuario mire el panel.
  ValueChanged<String>? alAvisar;

  static const _claveContrasena = 'webdav_acceso';
  static const _limiteCierre = Duration(seconds: 10);

  Timer? _espera;
  Timer? _intervalo;
  Duration? _intervaloActivo;
  bool _iniciado = false;
  bool _primerPlano = true;
  bool _acceso = false;
  bool _suspendida = false;
  bool _necesitaPermiso = false;
  bool _eraHabilitada = false;
  bool _recordaba = true;
  DateTime? _comprobada;
  DateTime? _ultimoIntento;
  int? _marca;
  int? _marcaHuella;
  String _huella = '';
  Future<void>? _enCurso;
  final _servicio = ServicioSincronizacion();
  String _contrasena = '';
  bool _ocupado = false;
  bool _fallo = false;
  bool _cerrado = false;
  String? _mensaje;
  int _retenciones = 0;
  Completer<void>? _finRetencion;

  static bool get hayCarpetas =>
      !kIsWeb &&
      {
        TargetPlatform.linux,
        TargetPlatform.windows,
        TargetPlatform.macOS,
      }.contains(defaultTargetPlatform);

  bool get habilitada => controlador.sincronizacionHabilitada;
  bool get ocupado => _ocupado;
  String? get mensaje => _mensaje;
  String get contrasena => _contrasena;
  set contrasena(String valor) {
    _contrasena = valor;
    _reactivar();
    _notificar();
  }

  String _preferencia(String clave) =>
      (controlador.preferencias[clave] as String? ?? '').trim();
  String get direccion => _preferencia('webdav_url');
  String get usuario => _preferencia('webdav_usuario');
  String get carpeta => _preferencia('carpeta_sincronizacion');
  String? get correoGoogle =>
      controlador.preferencias['google_drive_correo'] as String?;

  String get tipo {
    final guardado = controlador.preferencias['tipo_sincronizacion'] as String?;
    if (guardado == 'carpeta' && !hayCarpetas) return 'webdav';
    return guardado ?? 'webdav';
  }

  String get nombreTipo => switch (tipo) {
    'google_drive' => 'Google Drive',
    'carpeta' => t('Carpeta / NAS'),
    _ => 'WebDAV',
  };

  void elegirTipo(String tipo) {
    _mensaje = null;
    _fallo = false;
    _reactivar();
    controlador.configurar('tipo_sincronizacion', tipo);
    _notificar();
  }

  void configurar(String clave, String? valor) {
    _mensaje = null;
    _fallo = false;
    _reactivar();
    controlador.configurar(clave, valor);
    _notificar();
  }

  /// Si basta con pulsar un botón. Con Drive, la cuenta se elige al conectar.
  bool get configurada => switch (tipo) {
    'google_drive' => _cuenta.disponible,
    'carpeta' => carpeta.isNotEmpty,
    _ => direccion.isNotEmpty,
  };
  bool get faltaContrasena =>
      tipo == 'webdav' && usuario.isNotEmpty && _contrasena.isEmpty;

  String get _destino => switch (tipo) {
    'google_drive' => 'google_drive:$correoGoogle',
    'carpeta' =>
      'carpeta:$carpeta:${controlador.preferencias['webdav_usuario'] ?? ''}',
    _ =>
      'webdav:$direccion:${controlador.preferencias['webdav_usuario'] ?? ''}',
  };

  /// Solo del destino elegido: cambiarlo no hereda la fecha de otro.
  DateTime? get ultima {
    final destino = controlador.preferencias['ultima_sincronizacion_destino'];
    if (destino != null && destino != _destino) return null;
    final fecha = controlador.preferencias['ultima_sincronizacion'];
    final guardada = fecha is String ? DateTime.tryParse(fecha) : null;
    final comprobada = _comprobada;
    return guardada != null &&
            comprobada != null &&
            comprobada.isAfter(guardada)
        ? comprobada
        : guardada;
  }

  /// Detecta cambios sin calcular huellas en cada pulsación.
  int get _marcaActual => Object.hash(
    Object.hashAll(controlador.todasLasNotas.map(identityHashCode)),
    Object.hashAll([
      for (final espacio in controlador.espacios) ...[
        espacio.id,
        espacio.nombre,
        espacio.icono,
        espacio.color,
        ...espacio.carpetas,
        for (final MapEntry(:key, :value) in espacio.coloresCarpetas.entries)
          '$key $value',
      ],
    ]),
    Object.hashAll(controlador.purgadas.keys),
    Object.hashAll(controlador.adjuntos.map((a) => a.id)),
    controlador.marcaPlan,
  );

  /// Si este dispositivo tiene algo que el destino aún no ha recibido.
  bool get hayCambios {
    final fecha = ultima;
    if (fecha == null) return true;
    final conocida = controlador
        .preferencias['huella_${ServicioSincronizacion.claveBase(_destino)}'];
    if (conocida == null) {
      return controlador.todasLasNotas.any(
        (n) => n.modificadaEl.isAfter(fecha),
      );
    }
    final marca = _marcaActual;
    if (marca != _marcaHuella) {
      _huella = huellaCompartida(controlador.instantanea);
      _marcaHuella = marca;
    }
    return _huella != conocida;
  }

  EstadoSincronizacion get estado {
    if (!habilitada) return EstadoSincronizacion.desactivada;
    if (_ocupado) return EstadoSincronizacion.sincronizando;
    if (_fallo) return EstadoSincronizacion.error;
    if (!configurada) return EstadoSincronizacion.sinConfigurar;
    if (ultima != null && (_necesitaPermiso || faltaContrasena)) {
      return EstadoSincronizacion.reconectar;
    }
    if (hayCambios) return EstadoSincronizacion.pendiente;
    return EstadoSincronizacion.alDia;
  }

  /// En web el permiso se abre en una ventana emergente que el navegador solo
  /// permite durante la pulsación: la librería se carga antes.
  void prepararCuenta() {
    final cuenta = _cuenta;
    if (kIsWeb &&
        habilitada &&
        cuenta is CuentaGoogleSistema &&
        cuenta.disponible) {
      cuenta.preparar().ignore();
    }
  }

  /// Olvida la cuenta aunque no haya conexión: la interfaz deja de mostrarla
  /// conectada antes de intentar nada en la red.
  Future<void> desconectarGoogle() => _ejecutar(() async {
    controlador.configurar('google_drive_correo', null);
    try {
      await _cuenta.desconectar();
    } on RevocacionGooglePendiente {
      return t(
        'Notekat ha olvidado el acceso, pero no ha podido retirar el permiso en Google. Puedes hacerlo en myaccount.google.com/permissions.',
      );
    }
    return t(
      'Notekat ha olvidado la cuenta. Puedes retirar el permiso en myaccount.google.com/permissions.',
    );
  });

  /// Mientras se espera el permiso en el navegador, se puede cancelar.
  ValueListenable<bool> get esperandoPermiso => esperandoPermisoDe(_cuenta);

  void cancelarPermiso() => cancelarPermisoDe(_cuenta);

  /// La dirección WebDAV es HTTP sin cifrar y se enviarían credenciales.
  bool get webDavInseguro => TransporteWebDav.exigeHttps(
    direccion,
    conCredenciales: usuario.isNotEmpty || _contrasena.isNotEmpty,
  );

  /// El usuario ha aceptado HTTP sin cifrar para esta dirección concreta: si
  /// cambia, hay que volver a aceptarlo.
  bool get httpPermitido =>
      direccion.isNotEmpty &&
      controlador.preferencias['webdav_http_permitido'] == direccion;

  void permitirHttp(bool valor) =>
      configurar('webdav_http_permitido', valor ? direccion : null);

  TransporteWebDav _webDav() => TransporteWebDav(
    direccion,
    usuario,
    _contrasena,
    permitirHttp: httpPermitido,
  );

  /// Comprueba la carpeta WebDAV sin escribir nada.
  Future<void> probarConexion() => _ejecutar(() async {
    if (direccion.isEmpty) {
      throw FormatException(t('Configura un destino de sincronización.'));
    }
    final transporte = _webDav();
    try {
      return switch (await transporte.probar()) {
        PruebaWebDav.conCopia => t(
          'Conexión correcta. La carpeta ya contiene una copia de Notekat.',
        ),
        PruebaWebDav.sinCopia => t(
          'Conexión correcta. La carpeta aún no contiene ninguna copia de Notekat.',
        ),
        PruebaWebDav.sinComprobarCopia => t(
          'Conexión correcta. El servidor no permite comprobar la copia sin descargarla.',
        ),
      };
    } finally {
      transporte.cerrar();
    }
  });

  /// Arranca los disparadores automáticos. Se llama con la bóveda ya abierta.
  Future<void> iniciar() async {
    if (_iniciado) return;
    _iniciado = true;
    _eraHabilitada = habilitada;
    _recordaba = ajustes.recordarAcceso;
    _marca = _marcaActual;
    controlador.addListener(_alCambiar);
    _programarIntervalo();
    if (!habilitada) return;
    await _prepararAcceso();
    if (ajustes.alAbrir) await _automatica();
  }

  /// Recupera el acceso guardado la primera vez que hace falta.
  Future<void> _prepararAcceso() async {
    if (_acceso) return;
    _acceso = true;
    if (!ajustes.recordarAcceso) return;
    await _cuenta.recordar(true);
    if (tipo != 'webdav' || _contrasena.isNotEmpty || usuario.isEmpty) return;
    final guardado = await _almacen.leer(_claveContrasena);
    if (guardado == null || _cerrado) return;
    try {
      final datos = jsonDecode(guardado) as Map;
      // Nunca se ofrece la contraseña a un servidor o usuario distintos.
      if (datos['destino'] == _destinoWebDav && _contrasena.isEmpty) {
        _contrasena = datos['contrasena'] as String;
        _notificar();
      }
    } catch (_) {
      await _almacen.guardar(_claveContrasena, null);
    }
  }

  String get _destinoWebDav => jsonEncode([direccion, usuario]);

  Future<void> _olvidarAcceso() async {
    await _cuenta.recordar(false);
    await _almacen.guardar(_claveContrasena, null);
  }

  /// Guarda o borra el acceso según el ajuste vigente.
  void cambiarRecordar(bool valor) =>
      controlador.configurar('sinc_recordar', valor);

  void restablecerAjustes() =>
      controlador.configurarVarias(AjustesSincronizacion.predeterminados);

  void _reactivar() {
    _suspendida = false;
    _necesitaPermiso = false;
  }

  /// Ejecuta [tarea] sin que una sincronización se cruce con ella: espera a
  /// la que esté en curso y no deja empezar otra hasta que [tarea] termine.
  /// Es para lo que sustituye la bóveda entera y la relee, como restaurar una
  /// copia: lo que una sincronización aplicara entre tanto se perdería al
  /// releer, o se guardaría encima de lo restaurado.
  Future<T> sinSincronizar<T>(Future<T> Function() tarea) async {
    _retenciones++;
    final fin = _finRetencion ??= Completer<void>();
    try {
      while (_enCurso != null) {
        await _enCurso;
      }
      return await tarea();
    } finally {
      if (--_retenciones == 0) {
        _finRetencion = null;
        fin.complete();
        _reanudar();
      }
    }
  }

  /// Lo que no se envió mientras estaba retenida vuelve a tener su espera.
  void _reanudar() {
    if (_cerrado || !_iniciado) return;
    _marca = _marcaActual;
    if (_puedeAutomatica && ajustes.trasCambios && hayCambios) {
      _espera?.cancel();
      _espera = Timer(ajustes.espera, () => unawaited(_automatica()));
    }
  }

  /// Si se puede sincronizar sin preguntar nada.
  bool get _puedeAutomatica =>
      !_cerrado &&
      _retenciones == 0 &&
      habilitada &&
      ajustes.automatica &&
      !_suspendida &&
      configurada &&
      !faltaContrasena &&
      ultima != null &&
      !controlador.hayEspaciosNoDisponibles &&
      controlador.preferencias['ultima_sincronizacion_destino'] == _destino;

  void _alCambiar() {
    if (_cerrado) return;
    if (habilitada != _eraHabilitada) {
      _eraHabilitada = habilitada;
      _acceso = false;
      if (habilitada) {
        unawaited(_prepararAcceso());
      } else {
        _contrasena = '';
        unawaited(_olvidarAcceso());
      }
    }
    if (ajustes.recordarAcceso != _recordaba) {
      _recordaba = ajustes.recordarAcceso;
      unawaited(_recordaba ? _guardarAcceso() : _olvidarAcceso());
    }
    _programarIntervalo();
    if (!_puedeAutomatica || !ajustes.trasCambios) {
      _espera?.cancel();
      return;
    }
    final marca = _marcaActual;
    if (marca == _marca) return;
    _marca = marca;
    if (!hayCambios) return;
    _espera?.cancel();
    _espera = Timer(ajustes.espera, () => unawaited(_automatica()));
  }

  void _programarIntervalo() {
    final cada = _primerPlano && habilitada && ajustes.automatica
        ? ajustes.intervalo
        : Duration.zero;
    if (cada == _intervaloActivo) return;
    _intervaloActivo = cada;
    _intervalo?.cancel();
    _intervalo = cada == Duration.zero
        ? null
        : Timer.periodic(cada, (_) => unawaited(_automatica()));
  }

  /// La aplicación vuelve a primer plano. El foco cambia a menudo en
  /// escritorio: no se repite si acaba de comprobarse.
  void alVolver() {
    _primerPlano = true;
    _programarIntervalo();
    final intento = _ultimoIntento;
    if (!_iniciado ||
        !ajustes.alAbrir ||
        (intento != null &&
            DateTime.now().difference(intento) < const Duration(minutes: 1))) {
      return;
    }
    unawaited(_automatica());
  }

  /// La aplicación deja de verse. En móvil el sistema puede cortar el envío.
  void alOcultar() {
    _primerPlano = false;
    _programarIntervalo();
    if (ajustes.alCerrar && _puedeAutomatica && hayCambios) {
      _espera?.cancel();
      unawaited(_automatica());
    }
  }

  /// Envía lo pendiente antes de cerrar, sin retener la ventana.
  Future<void> alCerrar() async {
    _espera?.cancel();
    _intervalo?.cancel();
    _intervaloActivo = null;
    if (!ajustes.alCerrar || !_puedeAutomatica) return;
    try {
      await (() async {
        await _enCurso;
        if (hayCambios) await _automatica();
      })().timeout(_limiteCierre);
    } on TimeoutException {
      // Se enviará en la próxima apertura.
    }
  }

  Future<void> _automatica() async {
    if (!_puedeAutomatica) return;
    if (_ocupado) return _enCurso;
    final antes = _comprobada;
    _ultimoIntento = DateTime.now();
    await _sincronizar(interactiva: false);
    // Lo escrito durante el envío no vuelve a disparar la espera por sí solo.
    if (_puedeAutomatica &&
        ajustes.trasCambios &&
        antes != _comprobada &&
        hayCambios) {
      _espera?.cancel();
      _espera = Timer(ajustes.espera, () => unawaited(_automatica()));
    }
  }

  /// A mano. Si algo está sustituyendo la bóveda (ver [sinSincronizar]),
  /// empieza cuando termine.
  Future<void> sincronizar() {
    final retencion = _finRetencion;
    return retencion == null
        ? _sincronizar(interactiva: true)
        : retencion.future.then((_) => sincronizar());
  }

  Future<void> _sincronizar({required bool interactiva}) =>
      _ejecutar(interactiva: interactiva, () async {
        if (!configurada) {
          throw FormatException(t('Configura un destino de sincronización.'));
        }
        await _prepararAcceso();
        final conflictos = await _conReintentos(
          () => _intentar(interactiva: interactiva),
        );
        _reactivar();
        _comprobada = DateTime.now();
        if (interactiva) await _guardarAcceso();
        final mensaje = t(
          'Sincronización completada. Conflictos conservados: {cantidad}',
          {'cantidad': conflictos},
        );
        if (!interactiva && conflictos > 0) alAvisar?.call(mensaje);
        return mensaje;
      });

  Future<int> _intentar({required bool interactiva}) async {
    final TransporteSincronizacion transporte;
    if (_crearTransporte != null) {
      transporte = _crearTransporte();
    } else if (tipo == 'google_drive') {
      final drive = TransporteGoogleDrive(
        ({renovar = false}) =>
            _cuenta.token(renovar: renovar, interactivo: interactiva),
      );
      try {
        final correo = await drive.correo();
        if (!interactiva && correo != correoGoogle) {
          throw const PermisoGoogleNecesario();
        }
        if (correo != correoGoogle) {
          controlador.configurar('google_drive_correo', correo);
        }
      } catch (_) {
        drive.cerrar();
        rethrow;
      }
      transporte = drive;
    } else {
      transporte = tipo == 'webdav'
          ? _webDav()
          : crearTransporteCarpeta(carpeta);
    }
    // El destino se fija aquí: la configuración puede cambiar durante el envío.
    final destino = _destino;
    final conflictos = await _servicio.sincronizar(
      controlador,
      transporte,
      destino,
      automatica: !interactiva,
    );
    if (controlador.preferencias['ultima_sincronizacion_destino'] != destino) {
      controlador.configurar('ultima_sincronizacion_destino', destino);
    }
    return conflictos;
  }

  /// Si otro dispositivo se adelanta, se vuelve a leer y mezclar.
  Future<int> _conReintentos(Future<int> Function() operacion) async {
    for (var intento = 1; ; intento++) {
      try {
        return await operacion();
      } catch (error) {
        if (intento == 3 || !_seAdelantoOtro(error)) rethrow;
        await Future<void>.delayed(
          pausaReintento * (intento + Random().nextDouble()),
        );
      }
    }
  }

  static bool _seAdelantoOtro(Object error) =>
      error is CambioRemotoGoogleDrive ||
      error is CambioRemoto ||
      (error is DioException && error.response?.statusCode == 412);

  Future<void> _guardarAcceso() async {
    if (!ajustes.recordarAcceso || !habilitada) return;
    await _cuenta.recordar(true);
    if (tipo == 'webdav' && _contrasena.isNotEmpty) {
      await _almacen.guardar(
        _claveContrasena,
        jsonEncode({'destino': _destinoWebDav, 'contrasena': _contrasena}),
      );
    }
  }

  Future<void> _ejecutar(
    Future<String> Function() operacion, {
    bool interactiva = true,
  }) async {
    if (_ocupado) return;
    final fin = Completer<void>();
    _enCurso = fin.future;
    final enDrive = tipo == 'google_drive';
    _ocupado = true;
    _fallo = false;
    _mensaje = null;
    _notificar();
    try {
      _mensaje = await operacion();
    } catch (error) {
      if (error is PermisoGoogleNecesario) {
        _necesitaPermiso = true;
        _suspendida = true;
      }
      // Sin conexión no hay nada que corregir: se reintentará más tarde.
      _fallo = interactiva || !_esPasajero(error);
      _mensaje = _describir(error, enDrive: enDrive);
      if (!interactiva) _suspendida = _suspendida || _exigeAtencion(error);
    } finally {
      _ocupado = false;
      _enCurso = null;
      fin.complete();
      _notificar();
    }
  }

  static bool _esPasajero(Object error) =>
      error is PermisoGoogleNecesario ||
      _seAdelantoOtro(error) ||
      (error is DioException && error.response == null);

  /// Insistir con credenciales rechazadas puede bloquear la cuenta.
  bool _exigeAtencion(Object error) =>
      error is CopiaRemotaAusente ||
      (error is ErrorWebDav &&
          error.fallo != FalloWebDav.ruta &&
          error.fallo != FalloWebDav.noEsWebDav) ||
      (error is DioException &&
          (error.response?.statusCode == 401 ||
              (tipo == 'webdav' && error.response?.statusCode == 403)));

  /// Los mensajes nunca incluyen la dirección, el usuario ni la contraseña:
  /// se pueden copiar para pedir ayuda.
  static String _describir(Object error, {required bool enDrive}) {
    if (error is CambioRemotoGoogleDrive) {
      return t('La copia de Google Drive ha cambiado. Vuelve a sincronizar.');
    }
    if (error is PermisoGoogleNecesario) {
      return t('Vuelve a conectar con Google Drive.');
    }
    if (error is PermisoGoogleCancelado) {
      return t('Se ha cancelado la conexión con Google.');
    }
    if (error is ErrorWebDav) {
      final texto = switch (error.fallo) {
        FalloWebDav.inseguro => t(
          'La dirección usa HTTP sin cifrar y la contraseña viajaría en claro. Usa HTTPS o permite HTTP para este servidor.',
        ),
        FalloWebDav.autenticacion => t(
          'El servidor rechaza el usuario o la contraseña. Revisa las credenciales; en Nextcloud, usa una contraseña de aplicación.',
        ),
        FalloWebDav.permisos => t(
          'El usuario no tiene permiso para usar esta carpeta del servidor.',
        ),
        FalloWebDav.ruta => t(
          'La carpeta no existe en el servidor. Revisa la URL y crea antes la carpeta.',
        ),
        FalloWebDav.noEsWebDav => t(
          'La dirección no responde como una carpeta WebDAV. Revisa la URL.',
        ),
        FalloWebDav.sinEtag => t(
          'El servidor no ofrece ETag fuerte, necesario para no sobrescribir los cambios de otro dispositivo.',
        ),
      };
      return error.codigo == null ? texto : '$texto HTTP ${error.codigo}';
    }
    if (error is CopiaRemotaAusente) {
      return t(
        'No se encuentra la copia remota. Comprueba el destino y sincroniza a mano para crearla de nuevo.',
      );
    }
    if (error is FormatException) return error.message;
    if (error is! DioException) return error.toString();
    final codigo = error.response?.statusCode;
    if (codigo == 412) {
      return t('El servidor ha cambiado. Vuelve a sincronizar.');
    }
    // En web, el navegador oculta la respuesta si el servidor no permite
    // CORS: el error no se distingue de una caída de red.
    if (kIsWeb && !enDrive && error.response == null) {
      return t(
        'No se pudo conectar. Comprueba la red y la URL; en web, la causa puede ser que el servidor no permita CORS desde esta dirección.',
      );
    }
    return t(
          enDrive ? 'No se pudo conectar con Google Drive.' : 'No se pudo conectar. Revisa la URL, las credenciales y los permisos del servidor.',
        ) +
        (codigo == null ? '' : ' HTTP $codigo');
  }

  void _notificar() {
    if (!_cerrado) notifyListeners();
  }

  @override
  void dispose() {
    _cerrado = true;
    _espera?.cancel();
    _intervalo?.cancel();
    if (_iniciado) controlador.removeListener(_alCambiar);
    super.dispose();
  }
}
