import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'almacen_secreto.dart';
import 'credenciales_google.dart';
import 'cuenta_google_escritorio.dart';

/// Hace falta que el usuario conceda el permiso y no se le puede preguntar ahora.
class PermisoGoogleNecesario implements Exception {
  const PermisoGoogleNecesario();
  @override
  String toString() => 'Vuelve a conectar con Google Drive.';
}

/// Notekat ha olvidado el acceso, pero no ha podido retirar el permiso en
/// Google, normalmente por falta de conexión.
class RevocacionGooglePendiente implements Exception {
  const RevocacionGooglePendiente();
  @override
  String toString() => 'No se ha podido retirar el permiso en Google.';
}

/// El usuario ha dejado de esperar a que Google conceda el permiso.
class PermisoGoogleCancelado implements Exception {
  const PermisoGoogleCancelado();
  @override
  String toString() => 'Se ha cancelado la conexión con Google.';
}

/// Cuenta que espera el permiso en el navegador del sistema y puede dejar de
/// esperar antes del límite.
abstract interface class CuentaGoogleCancelable {
  /// `true` mientras espera la respuesta del navegador.
  ValueListenable<bool> get esperandoPermiso;

  /// Deja de esperar: la petición en curso falla con [PermisoGoogleCancelado].
  void cancelarPermiso();
}

/// Si [cuenta] espera ahora el permiso en el navegador. Las cuentas que no lo
/// esperan así nunca lo están.
ValueListenable<bool> esperandoPermisoDe(CuentaGoogle cuenta) =>
    switch (cuenta) {
      final CuentaGoogleCancelable cancelable => cancelable.esperandoPermiso,
      _ => _sinEspera,
    };
final _sinEspera = ValueNotifier(false);

void cancelarPermisoDe(CuentaGoogle cuenta) {
  if (cuenta case final CuentaGoogleCancelable cancelable) {
    cancelable.cancelarPermiso();
  }
}

/// Proporciona tokens de acceso de Google con el alcance de Drive de Notekat.
abstract interface class CuentaGoogle {
  /// Si esta compilación incluye credenciales para la plataforma actual.
  bool get disponible;

  /// Devuelve un token válido, pidiendo permiso al usuario si hace falta y
  /// [interactivo]; si no, lanza [PermisoGoogleNecesario].
  /// [renovar] descarta el token en memoria tras una respuesta 401.
  Future<String> token({bool renovar = false, bool interactivo = true});

  /// Si el permiso debe conservarse al cerrar Notekat. Con `false` se borra lo
  /// guardado, sin cerrar la sesión actual.
  Future<void> recordar(bool valor);

  /// Olvida los tokens y, si hay conexión, revoca el permiso concedido. Lo
  /// local se borra siempre primero; un fallo de red no lo deshace.
  Future<void> desconectar();
}

/// Cuenta compartida durante la ejecución para Google Drive.
final CuentaGoogle cuentaGoogle = _crearCuenta();

/// Cuenta independiente para Google Calendar con sus propios alcances OAuth.
final CuentaGoogle cuentaGoogleCalendar = _crearCuenta(
  alcances: alcancesGoogleCalendar,
  claveAlmacen: 'google_calendar_permiso',
  revocar: false,
);

CuentaGoogle _crearCuenta({
  List<String> alcances = alcancesGoogleDrive,
  String claveAlmacen = 'google_drive_permiso',
  bool revocar = true,
}) {
  if (!kIsWeb &&
      {
        TargetPlatform.linux,
        TargetPlatform.windows,
        TargetPlatform.macOS,
      }.contains(defaultTargetPlatform)) {
    return crearCuentaEscritorio(
      idClienteGoogleEscritorio,
      secretoClienteGoogleEscritorio,
      const AlmacenSecretoSistema(),
      alcances: alcances,
      claveAlmacen: claveAlmacen,
      revocar: revocar,
    );
  }
  return CuentaGoogleSistema(alcances: alcances, revocar: revocar);
}

/// Android, iOS y web usan los servicios de identidad del sistema o del navegador.
class CuentaGoogleSistema implements CuentaGoogle {
  CuentaGoogleSistema({
    this.alcances = alcancesGoogleDrive,
    this.revocar = true,
  });

  final List<String> alcances;

  /// Google retira de una vez todos los permisos de la aplicación: con `false`
  /// se olvida este acceso sin afectar a los demás.
  final bool revocar;

  /// Solo se puede inicializar una vez, aunque haya varias cuentas.
  static Future<void>? _inicio;
  String? _token;

  @override
  bool get disponible =>
      _esIos ? idClienteGoogleIos.isNotEmpty : idClienteGoogleWeb.isNotEmpty;

  static bool get _esIos =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// En web, la ventana de permiso debe abrirse desde la pulsación del usuario:
  /// conviene inicializar antes para no consumir ese gesto esperando.
  Future<void> preparar() => _inicio ??= GoogleSignIn.instance.initialize(
    clientId: kIsWeb
        ? idClienteGoogleWeb
        : _esIos
        ? idClienteGoogleIos
        : null,
    serverClientId: kIsWeb || _esIos ? null : idClienteGoogleWeb,
  );

  /// El sistema operativo o el navegador ya gestionan el permiso.
  @override
  Future<void> recordar(bool valor) async {}

  @override
  Future<String> token({bool renovar = false, bool interactivo = true}) async {
    if (!disponible) {
      throw StateError('Esta compilación no incluye acceso a Google Drive.');
    }
    await preparar();
    final cliente = GoogleSignIn.instance.authorizationClient;
    if (renovar && _token != null) {
      await cliente.clearAuthorizationToken(accessToken: _token!);
      _token = null;
    }
    if (_token != null) return _token!;
    final autorizacion =
        await cliente.authorizationForScopes(alcances) ??
        (interactivo
            ? await cliente.authorizeScopes(alcances)
            : throw const PermisoGoogleNecesario());
    return _token = autorizacion.accessToken;
  }

  @override
  Future<void> desconectar() async {
    final token = _token;
    _token = null;
    if (_inicio == null) return;
    // Sin red, la revocación falla: el acceso local ya queda olvidado.
    try {
      await _inicio;
      if (token != null) {
        await GoogleSignIn.instance.authorizationClient.clearAuthorizationToken(
          accessToken: token,
        );
      }
      if (revocar) await GoogleSignIn.instance.disconnect();
    } catch (_) {
      throw const RevocacionGooglePendiente();
    }
  }
}
