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

  Future<void> cargarCalendarios() => _ejecutar(() async {
    await _cuenta.recordar(ajustes.recordarAcceso);
    final transporte = _transporte();
    try {
      final lista = await transporte.listarCalendarios();
      _calendarios = lista;
      final elegido = lista.where((c) => c.id == ajustes.calendarioGoogleId);
      if (elegido.isNotEmpty) {
        controlador.configurar('cal_google_nombre', elegido.first.nombre);
      }
      return t('{cantidad} calendarios disponibles.', {
        'cantidad': lista.length,
      });
    } finally {
      transporte.cerrar();
    }
  });

  Future<void> sincronizar() => _ejecutar(() async {
    await _cuenta.recordar(ajustes.recordarAcceso);
    final resultado = await _servicio.sincronizar(
      controlador,
      _transporte(),
      ajustes.calendarioGoogleId,
    );
    return t(
      'Calendario sincronizado. Subidos: {subidos} · Descargados: {descargados} · Conflictos: {conflictos}',
      {
        'subidos': resultado.subidos,
        'descargados': resultado.descargados,
        'conflictos': resultado.conflictos,
      },
    );
  });

  Future<void> desconectar() => _ejecutar(() async {
    await _cuenta.desconectar();
    _calendarios = const [];
    controlador.configurar('cal_google_nombre', '');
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
