import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Guarda el acceso a los destinos de sincronización fuera de la bóveda.
abstract interface class AlmacenSecreto {
  Future<String?> leer(String clave);

  /// Con `null` se borra la clave.
  Future<void> guardar(String clave, String? valor);
}

/// Llavero o almacén de credenciales del sistema. Si no está disponible, el
/// acceso se queda en memoria: nunca se recurre a un archivo sin cifrar.
class AlmacenSecretoSistema implements AlmacenSecreto {
  const AlmacenSecretoSistema();

  /// En web el navegador solo ofrece almacenamiento legible por la página.
  static bool get disponible => !kIsWeb;

  static const _espera = Duration(seconds: 20);
  static const _almacen = FlutterSecureStorage(
    // El llavero de protección de datos exige una firma de distribución.
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  @override
  Future<String?> leer(String clave) async {
    if (!disponible) return null;
    try {
      return await _almacen.read(key: clave).timeout(_espera);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> guardar(String clave, String? valor) async {
    if (!disponible) return;
    try {
      await (valor == null
              ? _almacen.delete(key: clave)
              : _almacen.write(key: clave, value: valor))
          .timeout(_espera);
    } catch (_) {
      // Sin almacén seguro se volverá a pedir al reiniciar.
    }
  }
}
