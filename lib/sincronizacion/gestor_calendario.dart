import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../aplicacion/controlador_boveda.dart';
import '../idiomas/gestor_idiomas.dart';
import '../plugins/ajustes_calendario.dart';
import 'cuenta_google.dart';
import 'servicio_calendario.dart';
import 'transporte_google_calendar.dart';

/// Estado compartido del plugin de Calendario y su conexión con Google Calendar.
class GestorCalendario extends ChangeNotifier {
  GestorCalendario(
    this.controlador, {
    CuentaGoogle? cuenta,
    this.crearTransporte,
  }) : _cuenta = cuenta ?? cuentaGoogleCalendar;

  final ControladorBoveda controlador;
  final CuentaGoogle _cuenta;
  final TransporteGoogleCalendar Function()? crearTransporte;
  final _servicio = ServicioSincronizacionCalendario();

  bool _ocupado = false;
  bool _fallo = false;
  bool _cerrado = false;
  String? _mensaje;
  List<CalendarioRemoto> _calendarios = const [];

  AjustesCalendario get ajustes =>
      AjustesCalendario.desde(controlador.preferencias);
  bool get disponible => crearTransporte != null || _cuenta.disponible;
  bool get ocupado => _ocupado;
  bool get fallo => _fallo;
  String? get mensaje => _mensaje;
  List<CalendarioRemoto> get calendarios => List.unmodifiable(_calendarios);

  DateTime? get ultima {
    final fecha = controlador.preferencias['ultima_sincronizacion_calendario'];
    return fecha is String ? DateTime.tryParse(fecha) : null;
  }

  void prepararCuenta() {
    final cuenta = _cuenta;
    if (kIsWeb &&
        controlador.calendarioHabilitado &&
        cuenta is CuentaGoogleSistema &&
        cuenta.disponible) {
      cuenta.preparar().ignore();
    }
  }

  TransporteGoogleCalendar _transporte() =>
      crearTransporte?.call() ??
      TransporteGoogleCalendarHttp(
        ({renovar = false}) =>
            _cuenta.token(renovar: renovar, interactivo: true),
      );

  /// Mientras se espera el permiso en el navegador, se puede cancelar.
  ValueListenable<bool> get esperandoPermiso => esperandoPermisoDe(_cuenta);

  void cancelarPermiso() => cancelarPermisoDe(_cuenta);

  /// Guarda el calendario elegido con su id real: `primary` es un alias y,
  /// mezclado con el id real, duplicaría los eventos.
  void _fijarCalendario(CalendarioRemoto calendario) {
    if (calendario.principal) {
      ServicioSincronizacionCalendario.unificarPrincipal(
        controlador,
        calendario.id,
      );
    }
    if (ajustes.calendarioGoogleId != calendario.id ||
        ajustes.calendarioGoogleNombre != calendario.nombre) {
      controlador.configurarVarias({
        'cal_google_id': calendario.id,
        'cal_google_nombre': calendario.nombre,
      });
    }
  }

  Future<void> cargarCalendarios() => _ejecutar(() async {
    await _cuenta.recordar(ajustes.recordarAcceso);
    final transporte = _transporte();
    try {
      final lista = await transporte.listarCalendarios();
      _calendarios = lista;
      final id = ajustes.calendarioGoogleId;
      final elegido = lista
          .where(
            (c) =>
                c.id == id || (id == aliasCalendarioPrincipal && c.principal),
          )
          .firstOrNull;
      if (elegido != null) _fijarCalendario(elegido);
      return t('{cantidad} calendarios disponibles.', {
        'cantidad': lista.length,
      });
    } finally {
      transporte.cerrar();
    }
  });

  Future<void> sincronizar() => _ejecutar(() async {
    await _cuenta.recordar(ajustes.recordarAcceso);
    final transporte = _transporte();
    final CalendarioRemoto? calendario;
    try {
      calendario = await transporte.calendario(ajustes.calendarioGoogleId);
    } catch (_) {
      transporte.cerrar();
      rethrow;
    }
    if (calendario != null) _fijarCalendario(calendario);
    final resultado = await _servicio.sincronizar(
      controlador,
      transporte,
      calendario?.id ?? ajustes.calendarioGoogleId,
      soloLectura: calendario?.soloLectura ?? false,
    );
    return [
      t(
        'Calendario sincronizado. Subidos: {subidos} · Descargados: {descargados} · Conflictos: {conflictos}',
        {
          'subidos': resultado.subidos,
          'descargados': resultado.descargados,
          'conflictos': resultado.conflictos,
        },
      ),
      if (resultado.soloLectura)
        t(
          'El calendario es de solo lectura: se reciben sus eventos, pero los cambios hechos en Notekat no se envían.',
        )
      else if (resultado.sinEnviar > 0)
        t(
          'Cambios no enviados en eventos periódicos, para no alterar toda la serie: {cantidad}',
          {'cantidad': resultado.sinEnviar},
        ),
      if (resultado.omitidos > 0)
        t(
          'Eventos omitidos porque Google los rechaza (sin permiso o ya no existen): {cantidad}',
          {'cantidad': resultado.omitidos},
        ),
    ].join('\n');
  });

  /// Olvida el acceso aunque no haya conexión: la interfaz deja de mostrarlo
  /// conectado antes de intentar nada en la red.
  Future<void> desconectar() => _ejecutar(() async {
    _calendarios = const [];
    controlador.configurar('cal_google_nombre', '');
    try {
      await _cuenta.desconectar();
    } on RevocacionGooglePendiente {
      return t(
        'Notekat ha olvidado el acceso, pero no ha podido retirar el permiso en Google. Puedes hacerlo en myaccount.google.com/permissions.',
      );
    }
    return t(
      'Notekat ha olvidado el acceso a Google Calendar. Puedes retirar el permiso en myaccount.google.com/permissions.',
    );
  });

  Future<void> cambiarRecordar(bool valor) async {
    controlador.configurar('cal_recordar', valor);
    await _cuenta.recordar(valor);
  }

  Future<void> _ejecutar(Future<String> Function() operacion) async {
    if (_ocupado || _cerrado) return;
    _ocupado = true;
    _fallo = false;
    _mensaje = null;
    _notificar();
    try {
      _mensaje = await operacion();
    } catch (error) {
      _fallo = true;
      _mensaje = _describir(error);
    } finally {
      _ocupado = false;
      _notificar();
    }
  }

  static String _describir(Object error) {
    if (error is PermisoGoogleNecesario) {
      return t('Vuelve a conectar con Google Calendar.');
    }
    if (error is PermisoGoogleCancelado) {
      return t('Se ha cancelado la conexión con Google.');
    }
    if (error is FormatException) return error.message;
    if (error is DioException) {
      final codigo = error.response?.statusCode;
      return t('No se pudo conectar con Google Calendar.') +
          (codigo == null ? '' : ' HTTP $codigo');
    }
    return error.toString();
  }

  void _notificar() {
    if (!_cerrado) notifyListeners();
  }

  @override
  void dispose() {
    _cerrado = true;
    super.dispose();
  }
}
