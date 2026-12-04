import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

class DocumentoRemoto {
  const DocumentoRemoto(this.contenido, this.version);
  final String? contenido;
  final String? version;
}

/// Otro dispositivo ha escrito entre la lectura y la escritura.
class CambioRemoto extends StateError {
  CambioRemoto()
    : super('Otra instancia ha modificado la bóveda. Vuelve a sincronizar.');
}

abstract interface class TransporteSincronizacion {
  Future<DocumentoRemoto> leer();

  /// Versión vigente sin descargar el contenido, o `null` si no hay copia o no
  /// puede averiguarse.
  Future<String?> version();

  /// Devuelve la versión escrita, o `null` si el destino no la comunica.
  Future<String?> escribir(String contenido, String? versionAnterior);
  void cerrar();
}

/// Un destino que, además de la copia, guarda objetos inmutables por nombre:
/// cada nota y cada adjunto van aparte y solo viaja lo que cambia. Los nombres
/// son `n-<huella>` y `a-<id>`, siempre 64 cifras hexadecimales.
abstract interface class ObjetosSincronizacion {
  /// `null` si no existe.
  Future<Uint8List?> leerObjeto(String nombre);

  /// Un objeto con ese nombre ya escrito tiene el mismo contenido: no hace
  /// falta volver a subirlo.
  Future<void> escribirObjeto(String nombre, Uint8List datos);

  /// No falla si ya no está.
  Future<void> borrarObjeto(String nombre);

  /// Nombres de los objetos guardados, o `null` si el destino no sabe
  /// listarlos. Sirve para reparar una copia a la que le falta alguno.
  Future<Set<String>?> listarObjetos();
}

/// Nombres de objeto que aparecen en un texto, como la respuesta de un
/// PROPFIND o un listado de archivos.
Set<String> objetosEn(String texto) => {
  for (final m in RegExp(
    r'notekat-objeto-([na]-[a-f0-9]{64})(?![a-f0-9.])',
  ).allMatches(texto))
    m[1]!,
};

/// Nombre de objeto admitido: nunca forma una ruta ni una consulta.
bool nombreObjetoValido(String nombre) =>
    RegExp(r'^[na]-[a-f0-9]{64}$').hasMatch(nombre);

/// Por qué un servidor WebDAV rechaza la conexión. Los mensajes visibles se
/// traducen en quien muestra el error.
enum FalloWebDav {
  /// HTTP sin cifrar con credenciales, sin permiso expreso del usuario.
  inseguro,

  /// 401: usuario o contraseña rechazados.
  autenticacion,

  /// 403: las credenciales valen, pero no hay permiso sobre la carpeta.
  permisos,

  /// 404, o 409 al escribir: la carpeta no existe.
  ruta,

  /// La dirección responde, pero no como una carpeta WebDAV.
  noEsWebDav,

  /// Sin ETag fuerte no se pueden detectar los cambios de otro dispositivo.
  sinEtag,
}

class ErrorWebDav implements Exception {
  const ErrorWebDav(this.fallo, [this.codigo]);
  final FalloWebDav fallo;
  final int? codigo;

  /// Nunca incluye la dirección ni las credenciales.
  @override
  String toString() =>
      'ErrorWebDav(${fallo.name}${codigo == null ? '' : ', HTTP $codigo'})';
}

/// Resultado de [TransporteWebDav.probar].
enum PruebaWebDav {
  /// La carpeta responde y ya contiene una copia con ETag.
  conCopia,

  /// La carpeta responde, pero aún no hay copia de Notekat.
  sinCopia,

  /// La carpeta responde; el servidor no deja consultar la copia sin
  /// descargarla.
  sinComprobarCopia,
}

class TransporteWebDav
    implements TransporteSincronizacion, ObjetosSincronizacion {
  /// Con usuario o contraseña exige HTTPS, salvo en este mismo equipo o si el
  /// usuario lo permite expresamente con [permitirHttp]: Basic viaja en claro.
  /// Se comprueba aquí, antes de enviar ninguna petición.
  TransporteWebDav(
    String direccion,
    String usuario,
    String contrasena, {
    bool permitirHttp = false,
    Dio? cliente,
  }) : _cliente =
           cliente ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(minutes: 3),
               sendTimeout: const Duration(minutes: 3),
             ),
           ) {
    final uri = Uri.tryParse(direccion.trim());
    if (uri == null ||
        !{'https', 'http'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      _cliente.close();
      throw const FormatException(
        'Introduce la URL de una carpeta WebDAV existente.',
      );
    }
    final conCredenciales = usuario.isNotEmpty || contrasena.isNotEmpty;
    if (!permitirHttp &&
        exigeHttps(direccion, conCredenciales: conCredenciales)) {
      _cliente.close();
      throw const ErrorWebDav(FalloWebDav.inseguro);
    }
    _carpeta = '${direccion.trim().replaceFirst(RegExp(r'/+$'), '')}/';
    _direccion = '${_carpeta}notekat-boveda.json';
    if (conCredenciales) {
      _cabeceras['Authorization'] =
          'Basic ${base64Encode(utf8.encode('$usuario:$contrasena'))}';
    }
  }
  final Dio _cliente;
  late final String _carpeta;
  late final String _direccion;
  final Map<String, dynamic> _cabeceras = {};

  /// Si enviar credenciales a [direccion] las expondría sin cifrar. El propio
  /// equipo no cuenta: el tráfico no sale de él.
  static bool exigeHttps(String direccion, {required bool conCredenciales}) {
    if (!conCredenciales) return false;
    final uri = Uri.tryParse(direccion.trim());
    if (uri == null || uri.scheme != 'http') return false;
    final host = uri.host.toLowerCase();
    return !(host == 'localhost' ||
        host == '::1' ||
        RegExp(r'^127(\.\d{1,3}){3}$').hasMatch(host));
  }

  /// Convierte las respuestas que el usuario puede corregir en [ErrorWebDav].
  /// El 412 se conserva: indica que otro dispositivo se ha adelantado.
  static Object _traducir(DioException error, {bool escritura = false}) {
    final codigo = error.response?.statusCode;
    return switch (codigo) {
      401 => ErrorWebDav(FalloWebDav.autenticacion, codigo),
      403 => ErrorWebDav(FalloWebDav.permisos, codigo),
      404 => ErrorWebDav(FalloWebDav.ruta, codigo),
      // Al escribir, 409 significa que falta la carpeta que la contiene.
      409 when escritura => ErrorWebDav(FalloWebDav.ruta, codigo),
      405 || 501 => ErrorWebDav(FalloWebDav.noEsWebDav, codigo),
      _ => error,
    };
  }

  @override
  Future<DocumentoRemoto> leer() async {
    final Response<String> respuesta;
    try {
      respuesta = await _cliente.get<String>(
        _direccion,
        options: Options(
          headers: _cabeceras,
          responseType: ResponseType.plain,
          followRedirects: false,
          validateStatus: (estado) => estado == 200 || estado == 404,
        ),
      );
    } on DioException catch (error) {
      throw _traducir(error);
    }
    if (respuesta.statusCode == 404) return const DocumentoRemoto(null, null);
    final etiqueta = _fuerte(respuesta);
    if (etiqueta == null) throw const ErrorWebDav(FalloWebDav.sinEtag);
    return DocumentoRemoto(respuesta.data!, etiqueta);
  }

  static String? _fuerte(Response<dynamic> respuesta) {
    final etiqueta = respuesta.headers.value('etag');
    return etiqueta == null || etiqueta.startsWith('W/') ? null : etiqueta;
  }

  /// Algún servidor no admite HEAD: entonces se lee el documento completo.
  Future<Response<void>> _cabecera() => _cliente.head<void>(
    _direccion,
    options: Options(
      headers: _cabeceras,
      followRedirects: false,
      validateStatus: (estado) => const {200, 404, 405, 501}.contains(estado),
    ),
  );

  @override
  Future<String?> version() async {
    try {
      final respuesta = await _cabecera();
      return respuesta.statusCode == 200 ? _fuerte(respuesta) : null;
    } on DioException catch (error) {
      throw _traducir(error);
    }
  }

  static const _consultaCarpeta =
      '<?xml version="1.0" encoding="utf-8"?>'
      '<d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/></d:prop>'
      '</d:propfind>';

  /// Comprueba la conexión sin escribir nada: PROPFIND de la carpeta y HEAD de
  /// la copia. En web se omite PROPFIND por defecto, porque exigiría al
  /// servidor más permisos CORS que la propia sincronización.
  Future<PruebaWebDav> probar({bool consultarCarpeta = !kIsWeb}) async {
    try {
      if (consultarCarpeta) {
        await _cliente.request<String>(
          _carpeta,
          data: _consultaCarpeta,
          options: Options(
            method: 'PROPFIND',
            headers: {..._cabeceras, 'Depth': '0'},
            contentType: 'application/xml; charset=utf-8',
            responseType: ResponseType.plain,
            followRedirects: false,
            validateStatus: (estado) => estado == 207 || estado == 200,
          ),
        );
      }
      final copia = await _cabecera();
      return switch (copia.statusCode) {
        404 => PruebaWebDav.sinCopia,
        200 when _fuerte(copia) == null => throw const ErrorWebDav(
          FalloWebDav.sinEtag,
        ),
        200 => PruebaWebDav.conCopia,
        _ => PruebaWebDav.sinComprobarCopia,
      };
    } on DioException catch (error) {
      throw _traducir(error);
    }
  }

  @override
  Future<String?> escribir(String contenido, String? versionAnterior) async {
    try {
      final respuesta = await _cliente.put<void>(
        _direccion,
        data: contenido,
        options: Options(
          contentType: 'application/json; charset=utf-8',
          followRedirects: false,
          headers: {
            ..._cabeceras,
            if (versionAnterior == null)
              'If-None-Match': '*'
            else
              'If-Match': versionAnterior,
          },
          validateStatus: (estado) =>
              estado == 200 || estado == 201 || estado == 204,
        ),
      );
      return _fuerte(respuesta);
    } on DioException catch (error) {
      throw _traducir(error, escritura: true);
    }
  }

  /// En la misma carpeta que la copia: no hace falta crear otra (MKCOL) ni
  /// más permisos CORS en la web.
  String _objeto(String nombre) {
    if (!nombreObjetoValido(nombre)) {
      throw ArgumentError.value(nombre, 'nombre', 'Objeto no válido');
    }
    return '${_carpeta}notekat-objeto-$nombre';
  }

  @override
  Future<Uint8List?> leerObjeto(String nombre) async {
    try {
      final respuesta = await _cliente.get<List<int>>(
        _objeto(nombre),
        options: Options(
          headers: _cabeceras,
          responseType: ResponseType.bytes,
          followRedirects: false,
          validateStatus: (estado) => estado == 200 || estado == 404,
        ),
      );
      if (respuesta.statusCode == 404) return null;
      return Uint8List.fromList(respuesta.data!);
    } on DioException catch (error) {
      throw _traducir(error);
    }
  }

  @override
  Future<void> escribirObjeto(String nombre, Uint8List datos) async {
    try {
      await _cliente.put<void>(
        _objeto(nombre),
        data: Stream.value(datos),
        options: Options(
          contentType: 'application/octet-stream',
          followRedirects: false,
          // Si ya existe, es el mismo: su nombre es la huella del contenido.
          headers: {
            ..._cabeceras,
            'If-None-Match': '*',
            Headers.contentLengthHeader: datos.length,
          },
          validateStatus: (estado) =>
              const {200, 201, 204, 412}.contains(estado),
        ),
      );
    } on DioException catch (error) {
      throw _traducir(error, escritura: true);
    }
  }

  @override
  Future<void> borrarObjeto(String nombre) async {
    try {
      await _cliente.delete<void>(
        _objeto(nombre),
        options: Options(
          headers: _cabeceras,
          followRedirects: false,
          validateStatus: (estado) => const {200, 204, 404}.contains(estado),
        ),
      );
    } on DioException catch (error) {
      throw _traducir(error);
    }
  }

  /// PROPFIND de la carpeta. En la web no se intenta: pediría al servidor
  /// más permisos CORS que la sincronización.
  @override
  Future<Set<String>?> listarObjetos() async {
    if (kIsWeb) return null;
    try {
      final respuesta = await _cliente.request<String>(
        _carpeta,
        data: _consultaCarpeta,
        options: Options(
          method: 'PROPFIND',
          headers: {..._cabeceras, 'Depth': '1'},
          contentType: 'application/xml; charset=utf-8',
          responseType: ResponseType.plain,
          followRedirects: false,
          validateStatus: (estado) => estado == 207,
        ),
      );
      return objetosEn(respuesta.data ?? '');
    } on DioException catch (error) {
      throw _traducir(error);
    }
  }

  @override
  void cerrar() => _cliente.close();
}
