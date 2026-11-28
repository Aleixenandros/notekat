import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:url_launcher/url_launcher.dart';

import 'credenciales_google.dart';
import 'cuenta_google.dart';

CuentaGoogle crearCuentaEscritorio(String idCliente, String secreto) =>
    CuentaGoogleEscritorio(idCliente: idCliente, secreto: secreto);

/// OAuth para aplicaciones instaladas: el navegador del sistema devuelve el
/// código a un servidor efímero en 127.0.0.1, protegido con PKCE y `state`.
/// Los tokens no se guardan en disco; al reiniciar Notekat se vuelve a pedir.
class CuentaGoogleEscritorio implements CuentaGoogle {
  CuentaGoogleEscritorio({
    required this.idCliente,
    this.secreto = '',
    Dio? cliente,
    Future<bool> Function(Uri)? abrirNavegador,
    this.espera = const Duration(minutes: 5),
    this.autorizacion = 'https://accounts.google.com/o/oauth2/v2/auth',
    this.tokens = 'https://oauth2.googleapis.com/token',
    this.revocacion = 'https://oauth2.googleapis.com/revoke',
  }) : _cliente = cliente ?? Dio(),
       _abrir =
           abrirNavegador ??
           ((uri) => launchUrl(uri, mode: LaunchMode.externalApplication));

  final String idCliente;
  final String secreto;
  final Duration espera;
  final String autorizacion;
  final String tokens;
  final String revocacion;
  final Dio _cliente;
  final Future<bool> Function(Uri) _abrir;
  final _azar = Random.secure();
  String? _acceso;
  String? _renovacion;
  DateTime _caducidad = DateTime.fromMillisecondsSinceEpoch(0);
  Future<String>? _enCurso;

  @override
  bool get disponible => idCliente.isNotEmpty;

  @override
  Future<String> token({bool renovar = false}) {
    if (!disponible) {
      throw StateError('Esta compilación no incluye acceso a Google Drive.');
    }
    if (renovar) _acceso = null;
    final vigente = _acceso;
    if (vigente != null &&
        DateTime.now().isBefore(
          _caducidad.subtract(const Duration(minutes: 1)),
        )) {
      return Future.value(vigente);
    }
    // Dos peticiones simultáneas comparten la misma ventana de permiso.
    return _enCurso ??= _obtener().whenComplete(() => _enCurso = null);
  }

  Future<String> _obtener() async {
    final renovacion = _renovacion;
    if (renovacion != null) {
      try {
        return await _pedirToken({
          'grant_type': 'refresh_token',
          'refresh_token': renovacion,
        });
      } on DioException catch (error) {
        // 400 invalid_grant: el permiso se ha revocado o ha caducado.
        if (error.response?.statusCode != 400) rethrow;
        _renovacion = null;
      }
    }
    return _autorizar();
  }

  String _aleatorio(int bytes) => base64Url
      .encode(List.generate(bytes, (_) => _azar.nextInt(256)))
      .replaceAll('=', '');

  Future<String> _autorizar() async {
    final servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    try {
      final verificador = _aleatorio(48);
      final estado = _aleatorio(24);
      final retorno = 'http://127.0.0.1:${servidor.port}';
      final respuesta = Completer<Map<String, String>>();
      servidor.listen((peticion) async {
        final parametros = peticion.uri.queryParameters;
        final esRetorno =
            peticion.uri.path == '/' &&
            (parametros.containsKey('code') || parametros.containsKey('error'));
        peticion.response
          ..statusCode = esRetorno ? 200 : 404
          ..headers.contentType = ContentType.html;
        if (esRetorno) {
          peticion.response.write(
            '<!doctype html><meta charset="utf-8"><title>Notekat</title>'
            '<body style="font-family:sans-serif;padding:48px">'
            '<h1>Notekat</h1><p>Ya puedes cerrar esta pestaña y volver a Notekat.</p>',
          );
        }
        await peticion.response.close();
        if (esRetorno && !respuesta.isCompleted) respuesta.complete(parametros);
      });
      final direccion = Uri.parse(autorizacion).replace(
        queryParameters: {
          'client_id': idCliente,
          'redirect_uri': retorno,
          'response_type': 'code',
          'scope': alcancesGoogleDrive.join(' '),
          'code_challenge': base64Url
              .encode(sha256.convert(ascii.encode(verificador)).bytes)
              .replaceAll('=', ''),
          'code_challenge_method': 'S256',
          'state': estado,
          'access_type': 'offline',
        },
      );
      if (!await _abrir(direccion)) {
        throw StateError('No se pudo abrir el navegador para conectar Google.');
      }
      final Map<String, String> parametros;
      try {
        parametros = await respuesta.future.timeout(espera);
      } on TimeoutException {
        throw StateError('No se ha completado el permiso de Google a tiempo.');
      }
      if (parametros['state'] != estado) {
        throw StateError('Respuesta de Google no válida. Vuelve a intentarlo.');
      }
      final codigo = parametros['code'];
      if (codigo == null) {
        throw StateError(
          parametros['error'] == 'access_denied'
              ? 'Has cancelado el acceso a Google Drive.'
              : 'Google ha rechazado el acceso: ${parametros['error']}',
        );
      }
      return await _pedirToken({
        'grant_type': 'authorization_code',
        'code': codigo,
        'code_verifier': verificador,
        'redirect_uri': retorno,
      });
    } finally {
      await servidor.close(force: true);
    }
  }

  Future<String> _pedirToken(Map<String, String> datos) async {
    final respuesta = await _cliente.post<Map<String, dynamic>>(
      tokens,
      data: {
        ...datos,
        'client_id': idCliente,
        if (secreto.isNotEmpty) 'client_secret': secreto,
      },
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    final cuerpo = respuesta.data!;
    final acceso = cuerpo['access_token'] as String;
    _acceso = acceso;
    _caducidad = DateTime.now().add(
      Duration(seconds: (cuerpo['expires_in'] as num?)?.toInt() ?? 3600),
    );
    _renovacion = cuerpo['refresh_token'] as String? ?? _renovacion;
    return acceso;
  }

  @override
  Future<void> desconectar() async {
    final token = _renovacion ?? _acceso;
    _acceso = null;
    _renovacion = null;
    if (token == null) return;
    await _cliente.post<void>(
      revocacion,
      data: {'token': token},
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        validateStatus: (_) => true,
      ),
    );
  }
}
