import 'dart:convert';

import 'package:dio/dio.dart';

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

class TransporteWebDav implements TransporteSincronizacion {
  TransporteWebDav(
    String direccion,
    String usuario,
    String contrasena, {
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
    final uri = Uri.parse(direccion.trim());
    if (!{'https', 'http'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const FormatException(
        'Introduce la URL de una carpeta WebDAV existente.',
      );
    }
    _direccion =
        '${direccion.trim().replaceFirst(RegExp(r'/+$'), '')}/notekat-boveda.json';
    if (usuario.isNotEmpty || contrasena.isNotEmpty) {
      _cabeceras['Authorization'] =
          'Basic ${base64Encode(utf8.encode('$usuario:$contrasena'))}';
    }
  }
  final Dio _cliente;
  late final String _direccion;
  final Map<String, dynamic> _cabeceras = {};

  @override
  Future<DocumentoRemoto> leer() async {
    final respuesta = await _cliente.get<String>(
      _direccion,
      options: Options(
        headers: _cabeceras,
        responseType: ResponseType.plain,
        followRedirects: false,
        validateStatus: (estado) => estado == 200 || estado == 404,
      ),
    );
    if (respuesta.statusCode == 404) return const DocumentoRemoto(null, null);
    final etiqueta = _fuerte(respuesta);
    if (etiqueta == null) {
      throw StateError(
        'El servidor debe ofrecer ETag fuerte para evitar sobrescribir cambios de otro dispositivo.',
      );
    }
    return DocumentoRemoto(respuesta.data!, etiqueta);
  }

  static String? _fuerte(Response<dynamic> respuesta) {
    final etiqueta = respuesta.headers.value('etag');
    return etiqueta == null || etiqueta.startsWith('W/') ? null : etiqueta;
  }

  @override
  Future<String?> version() async {
    final respuesta = await _cliente.head<void>(
      _direccion,
      options: Options(
        headers: _cabeceras,
        followRedirects: false,
        // Algún servidor no admite HEAD: se leerá el documento completo.
        validateStatus: (estado) => const {200, 404, 405, 501}.contains(estado),
      ),
    );
    return respuesta.statusCode == 200 ? _fuerte(respuesta) : null;
  }

  @override
  Future<String?> escribir(String contenido, String? versionAnterior) async {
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
  }

  @override
  void cerrar() => _cliente.close();
}
