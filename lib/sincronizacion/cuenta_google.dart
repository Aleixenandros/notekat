import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'credenciales_google.dart';
import 'cuenta_google_escritorio.dart';

/// Proporciona tokens de acceso de Google con el alcance de Drive de Notekat.
abstract interface class CuentaGoogle {
  /// Si esta compilación incluye credenciales para la plataforma actual.
  bool get disponible;

  /// Devuelve un token válido, pidiendo permiso al usuario si hace falta.
  /// [renovar] descarta el token en memoria tras una respuesta 401.
  Future<String> token({bool renovar = false});

  /// Revoca el permiso concedido y olvida los tokens.
  Future<void> desconectar();
}

/// Cuenta compartida durante la ejecución: los tokens solo viven en memoria.
final CuentaGoogle cuentaGoogle = _crearCuenta();

CuentaGoogle _crearCuenta() {
  if (!kIsWeb &&
      {
        TargetPlatform.linux,
        TargetPlatform.windows,
        TargetPlatform.macOS,
      }.contains(defaultTargetPlatform)) {
    return crearCuentaEscritorio(
      idClienteGoogleEscritorio,
      secretoClienteGoogleEscritorio,
    );
  }
  return CuentaGoogleSistema();
}

/// Android, iOS y web usan los servicios de identidad del sistema o del navegador.
class CuentaGoogleSistema implements CuentaGoogle {
  Future<void>? _inicio;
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

  @override
  Future<String> token({bool renovar = false}) async {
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
        await cliente.authorizationForScopes(alcancesGoogleDrive) ??
        await cliente.authorizeScopes(alcancesGoogleDrive);
    return _token = autorizacion.accessToken;
  }

  @override
  Future<void> desconectar() async {
    if (_inicio == null) return;
    await _inicio;
    final token = _token;
    _token = null;
    if (token != null) {
      await GoogleSignIn.instance.authorizationClient.clearAuthorizationToken(
        accessToken: token,
      );
    }
    await GoogleSignIn.instance.disconnect();
  }
}
