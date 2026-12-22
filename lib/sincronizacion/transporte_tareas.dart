import 'dart:convert';

import 'package:dio/dio.dart';

import '../dominio/tablero_remoto.dart';
import '../dominio/tarea.dart';
import 'transporte.dart';

/// Por qué un origen rechaza la petición. El texto visible lo pone el gestor.
enum FalloTareas {
  /// HTTP sin cifrar: la contraseña viajaría a la vista.
  inseguro,
  direccion,

  /// 401: usuario o contraseña rechazados.
  acceso,

  /// 403: la cuenta vale, pero no para esto.
  permiso,

  /// 404 sobre una tarea: la han borrado.
  noExiste,

  /// 429: demasiados intentos.
  espera,

  /// 422: el origen no admite ese cambio de estado.
  rechazado,

  /// Contesta, pero no con el formato que se espera.
  noReconocido,
  conexion,
}

class ErrorTareas implements Exception {
  const ErrorTareas(this.fallo, [this.codigo, this.detalle]);
  final FalloTareas fallo;
  final int? codigo;

  /// Con [FalloTareas.noReconocido], el campo que falta o no vale; con
  /// [FalloTareas.rechazado], el motivo que da el origen.
  final String? detalle;

  /// Nunca incluye la dirección ni las credenciales.
  @override
  String toString() =>
      'ErrorTareas(${fallo.name}${codigo == null ? '' : ', HTTP $codigo'})';
}

/// Otra persona movió la tarea antes: [actual] es como está ahora.
class TareaMovidaPorOtro implements Exception {
  const TareaMovidaPorOtro(this.actual);
  final TareaRemota actual;
}

abstract interface class TransporteTareas {
  Future<TableroRemoto> leer();

  /// Lleva la tarea a [columna] solo si sigue en la que se veía. Devuelve cómo
  /// ha quedado; si ya no estaba allí, lanza [TareaMovidaPorOtro].
  Future<TareaRemota> mover(TareaRemota tarea, String columna);
  void cerrar();
}

/// Un tablero servido con el formato de `documentacion/origen_de_tareas.md`:
/// GET en su dirección para leerlo y PATCH en la de cada tarea para moverla, con
/// el usuario y la contraseña en cada petición. Los estados los decide el origen.
class TransporteApiTareas implements TransporteTareas {
  TransporteApiTareas(
    String direccion,
    String usuario,
    String contrasena, {
    Dio? cliente,
  }) : _cliente =
           cliente ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(seconds: 45),
             ),
           ) {
    final uri = Uri.tryParse(direccion);
    final FalloTareas? fallo;
    if (uri == null ||
        !{'https', 'http'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      fallo = FalloTareas.direccion;
    } else if (TransporteWebDav.exigeHttps(direccion, conCredenciales: true)) {
      fallo = FalloTareas.inseguro;
    } else {
      fallo = null;
    }
    if (fallo != null) {
      _cliente.close();
      throw ErrorTareas(fallo);
    }
    _raiz = direccion;
    _acceso = 'Basic ${base64Encode(utf8.encode('$usuario:$contrasena'))}';
  }

  final Dio _cliente;
  late final String _raiz;
  late final String _acceso;

  static const _tipos = {
    'inicial': EstadoTarea.pendiente,
    'en_curso': EstadoTarea.enCurso,
    'en_revision': EstadoTarea.enRevision,
    'bloqueado': EstadoTarea.bloqueada,
    'completado': EstadoTarea.completada,
  };
  static const _prioridades = {
    'urgente': PrioridadTarea.urgente,
    'alta': PrioridadTarea.alta,
    'media': PrioridadTarea.media,
    'baja': PrioridadTarea.baja,
  };

  Future<(int, Map<String, dynamic>)> _pedir(
    String metodo,
    String direccion, {
    Map<String, dynamic>? datos,
  }) async {
    final Response<String> respuesta;
    try {
      respuesta = await _cliente.request<String>(
        direccion,
        data: datos == null ? null : jsonEncode(datos),
        options: Options(
          method: metodo,
          headers: {'Authorization': _acceso, 'Accept': 'application/json'},
          contentType: datos == null ? null : 'application/json',
          responseType: ResponseType.plain,
          // Una redirección se llevaría la contraseña a otro sitio.
          followRedirects: false,
          validateStatus: (_) => true,
        ),
      );
    } on DioException {
      throw const ErrorTareas(FalloTareas.conexion);
    }
    final codigo = respuesta.statusCode ?? 0;
    final fallo = switch (codigo) {
      200 || 409 => null,
      422 when metodo == 'PATCH' => FalloTareas.rechazado,
      401 => FalloTareas.acceso,
      403 => FalloTareas.permiso,
      404 when metodo == 'PATCH' => FalloTareas.noExiste,
      429 => FalloTareas.espera,
      >= 500 => FalloTareas.conexion,
      _ => FalloTareas.noReconocido,
    };
    Object? cuerpo;
    try {
      cuerpo = jsonDecode(respuesta.data ?? '');
    } catch (_) {
      // Sin JSON no hay tablero ni motivo que leer.
    }
    if (fallo != null) {
      final motivo = fallo == FalloTareas.rechazado && cuerpo is Map
          ? cuerpo['message']
          : null;
      throw ErrorTareas(
        fallo,
        codigo,
        motivo is String && motivo.trim().isNotEmpty ? motivo.trim() : null,
      );
    }
    if (cuerpo is Map<String, dynamic>) return (codigo, cuerpo);
    throw ErrorTareas(FalloTareas.noReconocido, codigo);
  }

  @override
  Future<TableroRemoto> leer() async =>
      tableroDesde((await _pedir('GET', _raiz)).$2);

  @override
  Future<TareaRemota> mover(TareaRemota tarea, String columna) async {
    final (codigo, datos) = await _pedir(
      'PATCH',
      '${_raiz.replaceFirst(RegExp(r'/+$'), '')}/${Uri.encodeComponent(tarea.id)}',
      datos: {'columna': columna, 'desde': tarea.columna},
    );
    final actual = _tarea(datos['tarea'], 'tarea');
    if (codigo == 409) throw TareaMovidaPorOtro(actual);
    return actual;
  }

  /// El tablero tal como lo describe el origen. Si algo no cuadra, el error
  /// dice qué campo es.
  static TableroRemoto tableroDesde(Map<String, dynamic> datos) {
    final tablero = _objeto(datos['tablero'], 'tablero');
    final lista = _lista(datos['columnas'], 'columnas');
    if (lista.isEmpty) _malFormado('columnas');
    final columnas = [
      for (final (i, dato) in lista.indexed)
        _columna(dato, 'columnas[$i]', switch (i) {
          0 => EstadoTarea.pendiente,
          _ when i == lista.length - 1 => EstadoTarea.completada,
          _ => EstadoTarea.enCurso,
        }),
    ];
    final tareas = <TareaRemota>[];
    for (final (i, dato) in _lista(datos['tareas'], 'tareas').indexed) {
      final tarea = _tarea(dato, 'tareas[$i]');
      // En una columna que no existe, la tarea no se vería en ningún sitio.
      if (!columnas.any((c) => c.id == tarea.columna)) {
        _malFormado('tareas[$i].columna');
      }
      tareas.add(tarea);
    }
    return TableroRemoto(
      nombre: _texto(tablero, 'nombre', 'tablero'),
      editable: datos['puede_modificar'] == true,
      columnas: columnas,
      tareas: tareas,
    );
  }

  static Never _malFormado(String campo) =>
      throw ErrorTareas(FalloTareas.noReconocido, null, campo);

  static Map<dynamic, dynamic> _objeto(Object? dato, String campo) =>
      dato is Map ? dato : _malFormado(campo);

  static List<dynamic> _lista(Object? dato, String campo) =>
      dato is List ? dato : _malFormado(campo);

  /// Un texto obligatorio. Los identificadores pueden venir como número.
  static String _texto(Map<dynamic, dynamic> dato, String clave, String en) {
    final valor = dato[clave];
    final texto = valor is String || valor is int ? '$valor'.trim() : '';
    return texto.isEmpty ? _malFormado('$en.$clave') : texto;
  }

  static ColumnaRemota _columna(
    Object? valor,
    String campo,
    EstadoTarea porSuSitio,
  ) {
    final dato = _objeto(valor, campo);
    return ColumnaRemota(
      id: _texto(dato, 'id', campo),
      nombre: _texto(dato, 'nombre', campo),
      estado: _tipos[dato['tipo']] ?? porSuSitio,
    );
  }

  static TareaRemota _tarea(Object? valor, String campo) {
    final dato = _objeto(valor, campo);
    String opcional(Object? valor) => valor is String ? valor : '';
    List<dynamic> lista(String clave) =>
        dato[clave] == null ? const [] : _lista(dato[clave], '$campo.$clave');
    return TareaRemota(
      id: _texto(dato, 'id', campo),
      titulo: _texto(dato, 'titulo', campo),
      columna: _texto(dato, 'columna', campo),
      descripcion: opcional(dato['descripcion']),
      prioridad: _prioridades[dato['prioridad']] ?? PrioridadTarea.ninguna,
      vencimiento: DateTime.tryParse(opcional(dato['fecha_limite'])),
      responsable: opcional(dato['responsable']),
      grupo: opcional(dato['grupo']),
      etiquetas: [for (final e in lista('etiquetas')) '$e'],
      subtareas: [
        for (final s in lista('subtareas'))
          if (s is Map) (titulo: '${s['titulo']}', hecha: s['hecha'] == true),
      ],
    );
  }

  @override
  void cerrar() => _cliente.close(force: true);
}
