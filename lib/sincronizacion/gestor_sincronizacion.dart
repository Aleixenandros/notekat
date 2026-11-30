import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../aplicacion/controlador_boveda.dart';
import '../idiomas/gestor_idiomas.dart';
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
  pendiente,
  alDia,
}

/// Estado único de la sincronización, compartido por la columna de notas y las
/// Opciones. La contraseña solo vive en memoria.
class GestorSincronizacion extends ChangeNotifier {
  GestorSincronizacion(this.controlador);

  final ControladorBoveda controlador;
  final _servicio = ServicioSincronizacion();
  String _contrasena = '';
  bool _ocupado = false;
  bool _fallo = false;
  bool _cerrado = false;
  String? _mensaje;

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
    controlador.configurar('tipo_sincronizacion', tipo);
    _notificar();
  }

  void configurar(String clave, String valor) {
    _mensaje = null;
    _fallo = false;
    controlador.configurar(clave, valor);
    _notificar();
  }

  /// Si basta con pulsar un botón. Con Drive, la cuenta se elige al conectar.
  bool get configurada => switch (tipo) {
    'google_drive' => cuentaGoogle.disponible,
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
    return fecha is String ? DateTime.tryParse(fecha) : null;
  }

  EstadoSincronizacion get estado {
    if (!habilitada) return EstadoSincronizacion.desactivada;
    if (_ocupado) return EstadoSincronizacion.sincronizando;
    if (_fallo) return EstadoSincronizacion.error;
    if (!configurada) return EstadoSincronizacion.sinConfigurar;
    final fecha = ultima;
    if (fecha == null ||
        controlador.todasLasNotas.any((n) => n.modificadaEl.isAfter(fecha))) {
      return EstadoSincronizacion.pendiente;
    }
    return EstadoSincronizacion.alDia;
  }

  /// En web el permiso se abre en una ventana emergente que el navegador solo
  /// permite durante la pulsación: la librería se carga antes.
  void prepararCuenta() {
    final cuenta = cuentaGoogle;
    if (kIsWeb &&
        habilitada &&
        cuenta is CuentaGoogleSistema &&
        cuenta.disponible) {
      cuenta.preparar().ignore();
    }
  }

  Future<void> desconectarGoogle() => _ejecutar(() async {
    await cuentaGoogle.desconectar();
    controlador.configurar('google_drive_correo', null);
    return t(
      'Notekat ha olvidado la cuenta. Puedes retirar el permiso en myaccount.google.com/permissions.',
    );
  });

  Future<void> sincronizar() => _ejecutar(() async {
    if (!configurada) {
      throw FormatException(t('Configura un destino de sincronización.'));
    }
    final TransporteSincronizacion transporte;
    if (tipo == 'google_drive') {
      final drive = TransporteGoogleDrive(cuentaGoogle.token);
      try {
        controlador.configurar('google_drive_correo', await drive.correo());
      } catch (_) {
        drive.cerrar();
        rethrow;
      }
      transporte = drive;
    } else {
      transporte = tipo == 'webdav'
          ? TransporteWebDav(direccion, usuario, _contrasena)
          : crearTransporteCarpeta(carpeta);
    }
    // El destino se fija aquí: la configuración puede cambiar durante el envío.
    final destino = _destino;
    final conflictos = await _servicio.sincronizar(
      controlador,
      transporte,
      destino,
    );
    controlador.configurar('ultima_sincronizacion_destino', destino);
    return t('Sincronización completada. Conflictos conservados: {cantidad}', {
      'cantidad': conflictos,
    });
  });

  Future<void> _ejecutar(Future<String> Function() operacion) async {
    if (_ocupado) return;
    final enDrive = tipo == 'google_drive';
    _ocupado = true;
    _fallo = false;
    _mensaje = null;
    _notificar();
    try {
      _mensaje = await operacion();
    } catch (error) {
      _fallo = true;
      _mensaje = _describir(error, enDrive);
    } finally {
      _ocupado = false;
      _notificar();
    }
  }

  static String _describir(Object error, bool enDrive) {
    if (error is CambioRemotoGoogleDrive) {
      return t('La copia de Google Drive ha cambiado. Vuelve a sincronizar.');
    }
    if (error is FormatException) return error.message;
    if (error is! DioException) return error.toString();
    final codigo = error.response?.statusCode;
    if (codigo == 412) {
      return t('El servidor ha cambiado. Vuelve a sincronizar.');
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
    super.dispose();
  }
}
