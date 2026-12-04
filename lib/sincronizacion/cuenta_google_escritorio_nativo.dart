import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import 'almacen_secreto.dart';
import 'credenciales_google.dart';
import 'cuenta_google.dart';

CuentaGoogle crearCuentaEscritorio(
  String idCliente,
  String secreto,
  AlmacenSecreto almacen, {
  List<String> alcances = alcancesGoogleDrive,
  String claveAlmacen = 'google_drive_permiso',
  bool revocar = true,
}) => CuentaGoogleEscritorio(
  idCliente: idCliente,
  secreto: secreto,
  almacen: almacen,
  alcances: alcances,
  claveAlmacen: claveAlmacen,
  revocar: revocar,
);

/// OAuth para aplicaciones instaladas: el navegador del sistema devuelve el
/// código a un servidor efímero en 127.0.0.1, protegido con PKCE y `state`.
/// El permiso se conserva, si se pide, en el almacén seguro del sistema; el token
/// de acceso solo vive en memoria.
class CuentaGoogleEscritorio implements CuentaGoogle, CuentaGoogleCancelable {
  CuentaGoogleEscritorio({
    required this.idCliente,
    this.secreto = '',
    this.almacen,
    this.alcances = alcancesGoogleDrive,
    this.claveAlmacen = 'google_drive_permiso',
    this.revocar = true,
    Dio? cliente,
    Future<bool> Function(Uri)? abrirNavegador,
    this.espera = const Duration(minutes: 5),
    this.autorizacion = 'https://accounts.google.com/o/oauth2/v2/auth',
    this.tokens = 'https://oauth2.googleapis.com/token',
    this.revocacion = 'https://oauth2.googleapis.com/revoke',
  }) : _cliente =
           cliente ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(seconds: 30),
               sendTimeout: const Duration(seconds: 30),
             ),
           ),
       _abrir =
           abrirNavegador ??
           ((uri) => launchUrl(uri, mode: LaunchMode.externalApplication));

  final String idCliente;
  final String secreto;
  final AlmacenSecreto? almacen;
  final List<String> alcances;
  final String claveAlmacen;

  /// Google retira de una vez todos los permisos de la aplicación.
  final bool revocar;
  bool _recordar = false;
  final Duration espera;
  final String autorizacion;
  final String tokens;
  final String revocacion;
  final Dio _cliente;
  final Future<bool> Function(Uri) _abrir;
  final _azar = Random.secure();
  final _esperando = ValueNotifier(false);
  void Function()? _cancelar;

  /// Tiempo máximo para retirar el permiso al desconectar; lo local ya se ha
  /// olvidado antes.
  static const limiteRevocacion = Duration(seconds: 10);

  @override
  ValueListenable<bool> get esperandoPermiso => _esperando;

  @override
  void cancelarPermiso() => _cancelar?.call();
  String? _acceso;
  String? _renovacion;
  DateTime _caducidad = DateTime.fromMillisecondsSinceEpoch(0);
  Future<String>? _enCurso;

  @override
  bool get disponible => idCliente.isNotEmpty;

  @override
  Future<String> token({bool renovar = false, bool interactivo = true}) {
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
    return _enCurso ??= _obtener(interactivo)
        .whenComplete(() => _enCurso = null);
  }

  @override
  Future<void> recordar(bool valor) async {
    if (valor == _recordar) return;
    _recordar = valor;
    if (!valor) {
      await almacen?.guardar(claveAlmacen, null);
    } else if (_renovacion != null) {
      await almacen?.guardar(claveAlmacen, _renovacion);
    }
  }

  Future<String> _obtener(bool interactivo) async {
    if (_recordar) _renovacion ??= await almacen?.leer(claveAlmacen);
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
        await almacen?.guardar(claveAlmacen, null);
      }
    }
    if (!interactivo) throw const PermisoGoogleNecesario();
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
          'scope': alcances.join(' '),
          'code_challenge': base64Url
              .encode(sha256.convert(ascii.encode(verificador)).bytes)
              .replaceAll('=', ''),
          'code_challenge_method': 'S256',
          'state': estado,
          'access_type': 'offline',
        },
      );
      _cancelar = () {
        if (!respuesta.isCompleted) {
          respuesta.completeError(const PermisoGoogleCancelado());
        }
      };
      _esperando.value = true;
      if (!await _abrir(direccion)) {
        throw StateError('No se pudo abrir el navegador para conectar Google.');
      }
      final Map<String, String> parametros;
      try {
        parametros = await respuesta.future.timeout(espera);
      } on TimeoutException {
        throw StateError('No se ha completado el permiso de Google a tiempo.');
      }
      _cancelar = null;
      _esperando.value = false;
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
      _cancelar = null;
      _esperando.value = false;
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
    final nueva = cuerpo['refresh_token'] as String?;
    if (nueva != null) {
      _renovacion = nueva;
      if (_recordar) await almacen?.guardar(claveAlmacen, nueva);
    }
    return acceso;
  }

  @override
  Future<void> desconectar() async {
    cancelarPermiso();
    String? guardado;
    try {
      guardado = await almacen?.leer(claveAlmacen);
    } catch (_) {
      // Lo guardado se borra igualmente a continuación.
    }
    final token = _renovacion ?? guardado ?? _acceso;
    _acceso = null;
    _renovacion = null;
    await almacen?.guardar(claveAlmacen, null);
    if (token == null || !revocar) return;
    // El acceso local ya está retirado; sin red solo queda pendiente la
    // revocación en Google, que el usuario puede hacer desde su cuenta.
    final int? estado;
    try {
      final respuesta = await _cliente
          .post<void>(
            revocacion,
            data: {'token': token},
            options: Options(
              contentType: Headers.formUrlEncodedContentType,
              validateStatus: (_) => true,
            ),
          )
          .timeout(limiteRevocacion);
      estado = respuesta.statusCode;
    } catch (_) {
      throw const RevocacionGooglePendiente();
    }
    // 400: el token ya no era válido, así que no queda nada que retirar.
    if (estado != 200 && estado != 400) {
      throw const RevocacionGooglePendiente();
    }
  }
}
