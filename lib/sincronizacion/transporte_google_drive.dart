import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'transporte.dart';

/// Se lanza cuando otro dispositivo ha cambiado la copia de Drive entre la
/// lectura y la escritura; no se ha modificado nada.
class CambioRemotoGoogleDrive implements Exception {
  const CambioRemotoGoogleDrive();
  @override
  String toString() =>
      'La copia de Google Drive ha cambiado. Vuelve a sincronizar.';
}

/// Guarda la bóveda en la carpeta privada de la aplicación en Google Drive
/// (`appDataFolder`): no aparece entre los archivos del usuario y Notekat no
/// necesita acceso al resto de su Drive.
///
/// Drive v3 no admite escrituras condicionales, así que cada sincronización crea
/// un archivo nuevo en lugar de sobrescribir. Cada versión anuncia, en
/// `appProperties`, el identificador reservado para la siguiente: si dos
/// dispositivos parten de la misma, Drive solo admite uno con ese identificador
/// y responde 409 al otro, que vuelve a leer y mezclar.
class TransporteGoogleDrive
    implements TransporteSincronizacion, ObjetosSincronizacion {
  TransporteGoogleDrive(
    this._token, {
    Dio? cliente,
    this.servidor = 'https://www.googleapis.com',
  }) : _cliente =
           cliente ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(minutes: 3),
               sendTimeout: const Duration(minutes: 3),
             ),
           );

  static const nombreArchivo = 'notekat-boveda.json';

  final Future<String> Function({bool renovar}) _token;
  final Dio _cliente;
  final String servidor;

  /// Repite una vez con un token nuevo si Google responde 401.
  Future<Response<T>> _peticion<T>(
    Future<Response<T>> Function(Map<String, String> cabeceras) enviar,
  ) async {
    Map<String, String> cabeceras(String token) => {
      'Authorization': 'Bearer $token',
    };
    try {
      return await enviar(cabeceras(await _token()));
    } on DioException catch (error) {
      if (error.response?.statusCode != 401) rethrow;
      return enviar(cabeceras(await _token(renovar: true)));
    }
  }

  /// Dirección de la cuenta conectada, para distinguir bóvedas de cuentas distintas.
  Future<String> correo() async {
    final respuesta = await _peticion<Map<String, dynamic>>(
      (cabeceras) => _cliente.get(
        '$servidor/drive/v3/about',
        queryParameters: {'fields': 'user(emailAddress)'},
        options: Options(headers: cabeceras),
      ),
    );
    return (respuesta.data!['user'] as Map)['emailAddress'] as String;
  }

  /// Todas las versiones, página a página. Un archivo sin `appProperties` (o
  /// sin `siguiente`) no rompe el listado: se trata como versión sin sucesora
  /// reservada.
  Future<List<_VersionDrive>> _versiones() async {
    final versiones = <_VersionDrive>[];
    String? pagina;
    do {
      final respuesta = await _peticion<Map<String, dynamic>>(
        (cabeceras) => _cliente.get(
          '$servidor/drive/v3/files',
          queryParameters: {
            'spaces': 'appDataFolder',
            'q': "name = '$nombreArchivo' and trashed = false",
            'fields': 'nextPageToken,files(id,createdTime,appProperties)',
            'pageSize': 100,
            'pageToken': ?pagina,
          },
          options: Options(headers: cabeceras),
        ),
      );
      final datos = respuesta.data ?? const <String, dynamic>{};
      for (final dato in datos['files'] as List? ?? const []) {
        if (dato is! Map || dato['id'] is! String) continue;
        final propiedades = dato['appProperties'];
        final siguiente = propiedades is Map ? propiedades['siguiente'] : null;
        final creada = dato['createdTime'];
        versiones.add(
          _VersionDrive(
            dato['id'] as String,
            (creada is String ? DateTime.tryParse(creada) : null) ??
                DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
            siguiente is String && siguiente.isNotEmpty ? siguiente : null,
          ),
        );
      }
      pagina = datos['nextPageToken'] as String?;
    } while (pagina != null && pagina.isNotEmpty);
    return versiones;
  }

  /// La versión vigente es la que todavía no tiene sucesora. Solo puede haber
  /// varias si dos dispositivos estrenan la copia a la vez: gana la primera.
  /// Una versión sin sucesora reservada solo gana si no hay otra.
  static _VersionDrive? _vigente(List<_VersionDrive> versiones) {
    final ids = {for (final version in versiones) version.id};
    final finales = versiones.where((v) => !ids.contains(v.siguiente)).toList()
      ..sort((a, b) {
        if ((a.siguiente == null) != (b.siguiente == null)) {
          return a.siguiente == null ? 1 : -1;
        }
        final orden = a.creada.compareTo(b.creada);
        return orden != 0 ? orden : a.id.compareTo(b.id);
      });
    return finales.firstOrNull;
  }

  Future<List<String>> _reservarIds(int cantidad) async {
    final respuesta = await _peticion<Map<String, dynamic>>(
      (cabeceras) => _cliente.get(
        '$servidor/drive/v3/files/generateIds',
        queryParameters: {'count': cantidad, 'space': 'appDataFolder'},
        options: Options(headers: cabeceras),
      ),
    );
    return (respuesta.data!['ids'] as List).cast<String>();
  }

  Future<void> _borrar(String id) => _peticion<void>(
    (cabeceras) => _cliente.delete(
      '$servidor/drive/v3/files/$id',
      options: Options(
        headers: cabeceras,
        validateStatus: (estado) => estado == 204 || estado == 404,
      ),
    ),
  );

  @override
  Future<DocumentoRemoto> leer() async {
    for (var intento = 0; intento < 3; intento++) {
      final vigente = _vigente(await _versiones());
      if (vigente == null) return const DocumentoRemoto(null, null);
      final respuesta = await _peticion<String>(
        (cabeceras) => _cliente.get(
          '$servidor/drive/v3/files/${vigente.id}',
          queryParameters: {'alt': 'media'},
          options: Options(
            headers: cabeceras,
            responseType: ResponseType.plain,
            validateStatus: (estado) => estado == 200 || estado == 404,
          ),
        ),
      );
      // Otro dispositivo puede haberla retirado después de listarla.
      if (respuesta.statusCode == 200) {
        return DocumentoRemoto(respuesta.data!, vigente.id);
      }
    }
    throw const CambioRemotoGoogleDrive();
  }

  @override
  Future<String?> version() async => _vigente(await _versiones())?.id;

  @override
  Future<String?> escribir(String contenido, String? versionAnterior) async {
    final versiones = await _versiones();
    final actual = _vigente(versiones);
    if (actual?.id != versionAnterior) throw const CambioRemotoGoogleDrive();
    // Sin identificador reservado por la versión anterior, se reservan dos: el
    // de esta y el de la siguiente.
    final sinReserva = actual?.siguiente == null;
    final reservados = await _reservarIds(sinReserva ? 2 : 1);
    final id = actual?.siguiente ?? reservados.last;
    try {
      // Subida reanudable: admite bóvedas con adjuntos por encima de 5 MB y
      // solo crea el archivo cuando ha llegado completo.
      final inicio = await _peticion<void>(
        (cabeceras) => _cliente.post(
          '$servidor/upload/drive/v3/files',
          queryParameters: {'uploadType': 'resumable'},
          data: jsonEncode({
            'id': id,
            'name': nombreArchivo,
            'parents': ['appDataFolder'],
            'mimeType': 'application/json',
            'appProperties': {'siguiente': reservados.first},
          }),
          options: _opcionesSesion(cabeceras),
        ),
      );
      final sesion = inicio.headers.value('location');
      if (sesion == null) {
        throw StateError('Google Drive no ha iniciado la subida.');
      }
      await _cliente.put<void>(
        sesion,
        data: contenido,
        options: Options(contentType: 'application/json; charset=utf-8'),
      );
    } on DioException catch (error) {
      if (error.response?.statusCode == 409) {
        throw const CambioRemotoGoogleDrive();
      }
      rethrow;
    }
    if (sinReserva && _vigente(await _versiones())?.id != id) {
      await _borrar(id);
      throw const CambioRemotoGoogleDrive();
    }
    // Se conserva la versión inmediatamente anterior. La copia ya está a salvo:
    // un fallo al limpiar no invalida la sincronización.
    for (final version in versiones) {
      if (version.id == actual?.id) continue;
      try {
        await _borrar(version.id);
      } on DioException {
        break;
      }
    }
    return id;
  }

  Options _opcionesSesion(Map<String, String> cabeceras) => Options(
    headers: {
      ...cabeceras,
      'X-Upload-Content-Type': 'application/json; charset=utf-8',
    },
    contentType: 'application/json; charset=utf-8',
  );

  static const _prefijoObjeto = 'notekat-objeto-';

  /// Nombre → identificador de los objetos en Drive. Se lee una vez por
  /// sincronización (cada una crea su transporte).
  Map<String, String>? _objetos;

  Future<Map<String, String>> _indiceObjetos() async {
    if (_objetos case final objetos?) return objetos;
    final objetos = <String, String>{};
    String? pagina;
    do {
      final respuesta = await _peticion<Map<String, dynamic>>(
        (cabeceras) => _cliente.get(
          '$servidor/drive/v3/files',
          queryParameters: {
            'spaces': 'appDataFolder',
            // «contains» busca por palabras: se filtra aquí por el prefijo. La
            // carpeta privada solo tiene archivos de Notekat.
            'q': 'trashed = false',
            'fields': 'nextPageToken,files(id,name)',
            'pageSize': 1000,
            'pageToken': ?pagina,
          },
          options: Options(headers: cabeceras),
        ),
      );
      final datos = respuesta.data ?? const <String, dynamic>{};
      for (final dato in datos['files'] as List? ?? const []) {
        if (dato is! Map) continue;
        final (id, nombre) = (dato['id'], dato['name']);
        if (id is String &&
            nombre is String &&
            nombre.startsWith(_prefijoObjeto)) {
          objetos[nombre.substring(_prefijoObjeto.length)] = id;
        }
      }
      pagina = datos['nextPageToken'] as String?;
    } while (pagina != null && pagina.isNotEmpty);
    return _objetos = objetos;
  }

  static void _validar(String nombre) {
    if (!nombreObjetoValido(nombre)) {
      throw ArgumentError.value(nombre, 'nombre', 'Objeto no válido');
    }
  }

  @override
  Future<Uint8List?> leerObjeto(String nombre) async {
    _validar(nombre);
    final id = (await _indiceObjetos())[nombre];
    if (id == null) return null;
    final respuesta = await _peticion<List<int>>(
      (cabeceras) => _cliente.get(
        '$servidor/drive/v3/files/$id',
        queryParameters: {'alt': 'media'},
        options: Options(
          headers: cabeceras,
          responseType: ResponseType.bytes,
          validateStatus: (estado) => estado == 200 || estado == 404,
        ),
      ),
    );
    if (respuesta.statusCode == 404) return null;
    return Uint8List.fromList(respuesta.data!);
  }

  /// Una sola petición con los metadatos y los datos (multipart/related).
  @override
  Future<void> escribirObjeto(String nombre, Uint8List datos) async {
    _validar(nombre);
    final indice = await _indiceObjetos();
    if (indice.containsKey(nombre)) return;
    const limite = 'notekat-objeto-limite';
    final cuerpo = BytesBuilder(copy: false)
      ..add(
        utf8.encode(
          '--$limite\r\n'
          'Content-Type: application/json; charset=UTF-8\r\n\r\n'
          '${jsonEncode({
            'name': '$_prefijoObjeto$nombre',
            'parents': ['appDataFolder'],
            'mimeType': 'application/octet-stream',
          })}\r\n'
          '--$limite\r\n'
          'Content-Type: application/octet-stream\r\n\r\n',
        ),
      )
      ..add(datos)
      ..add(utf8.encode('\r\n--$limite--'));
    final bytes = cuerpo.takeBytes();
    final respuesta = await _peticion<Map<String, dynamic>>(
      (cabeceras) => _cliente.post(
        '$servidor/upload/drive/v3/files',
        queryParameters: {'uploadType': 'multipart', 'fields': 'id'},
        data: Stream.value(bytes),
        options: Options(
          headers: {...cabeceras, Headers.contentLengthHeader: bytes.length},
          contentType: 'multipart/related; boundary=$limite',
        ),
      ),
    );
    final id = respuesta.data?['id'];
    if (id is String) indice[nombre] = id;
  }

  @override
  Future<void> borrarObjeto(String nombre) async {
    _validar(nombre);
    final indice = await _indiceObjetos();
    final id = indice.remove(nombre);
    if (id != null) await _borrar(id);
  }

  /// Siempre del servidor: el índice guardado puede ser de antes.
  @override
  Future<Set<String>?> listarObjetos() async {
    _objetos = null;
    return (await _indiceObjetos()).keys.toSet();
  }

  @override
  void cerrar() => _cliente.close();
}

class _VersionDrive {
  const _VersionDrive(this.id, this.creada, this.siguiente);
  final String id;
  final DateTime creada;

  /// Identificador reservado para la versión siguiente; `null` si el archivo
  /// no lo anuncia.
  final String? siguiente;
}
