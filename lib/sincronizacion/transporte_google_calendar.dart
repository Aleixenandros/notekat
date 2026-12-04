import 'package:dio/dio.dart';

import '../dominio/evento_calendario.dart';

/// El `syncToken` incremental ha caducado (HTTP 410): hace falta una lectura completa.
class SyncTokenCaducado implements Exception {
  const SyncTokenCaducado();
}

/// Otro cliente modificó el evento remoto antes del envío (HTTP 412).
class ConflictoEventoGoogle implements Exception {
  const ConflictoEventoGoogle();
}

/// Google rechaza la operación sobre un evento concreto (403 sin permiso,
/// 404 o 410 si ya no existe). Se salta ese evento y se sigue con los demás.
class EventoInaccesible implements Exception {
  const EventoInaccesible(this.codigo);
  final int codigo;
  @override
  String toString() => 'EventoInaccesible(HTTP $codigo)';
}

/// Alias que Google Calendar admite para el calendario principal.
const aliasCalendarioPrincipal = 'primary';

class CalendarioRemoto {
  const CalendarioRemoto({
    required this.id,
    required this.nombre,
    this.principal = false,
    this.soloLectura = false,
  });

  final String id;
  final String nombre;
  final bool principal;
  final bool soloLectura;
}

class EventoGoogle {
  const EventoGoogle({
    required this.googleId,
    required this.etag,
    required this.titulo,
    required this.descripcion,
    required this.inicio,
    required this.fin,
    required this.todoElDia,
    required this.modificadoEl,
    this.cancelado = false,
    this.recurrente = false,
  });

  final String googleId;
  final String etag;
  final String titulo;
  final String descripcion;
  final DateTime inicio;
  final DateTime fin;
  final bool todoElDia;
  final DateTime modificadoEl;
  final bool cancelado;

  /// Evento maestro de una serie (`recurrence`). Con `singleEvents=false`
  /// Google lo devuelve una vez; las instancias modificadas llegan aparte, con
  /// su propio id y `recurringEventId`, y se tratan como eventos sueltos.
  final bool recurrente;
}

class PaginaEventosGoogle {
  const PaginaEventosGoogle(this.eventos, this.syncToken);
  final List<EventoGoogle> eventos;
  final String? syncToken;
}

abstract interface class TransporteGoogleCalendar {
  Future<List<CalendarioRemoto>> listarCalendarios();

  /// Datos de un calendario de la lista del usuario, con su id real aunque se
  /// pida por [aliasCalendarioPrincipal], o `null` si no está en la lista.
  Future<CalendarioRemoto?> calendario(String calendarioId);
  Future<PaginaEventosGoogle> listarEventos(
    String calendarioId, {
    String? syncToken,
  });
  Future<EventoGoogle> crearEvento(
    String calendarioId,
    EventoCalendario evento,
  );
  Future<EventoGoogle> actualizarEvento(
    String calendarioId,
    EventoCalendario evento,
  );
  Future<void> eliminarEvento(String calendarioId, String googleId);
  void cerrar();
}

/// Cliente HTTP de la API Google Calendar v3.
class TransporteGoogleCalendarHttp implements TransporteGoogleCalendar {
  TransporteGoogleCalendarHttp(
    this._token, {
    Dio? cliente,
    this.servidor = 'https://www.googleapis.com',
  }) : _cliente =
           cliente ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(seconds: 60),
               sendTimeout: const Duration(seconds: 60),
             ),
           );

  final Future<String> Function({bool renovar}) _token;
  final Dio _cliente;
  final String servidor;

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

  @override
  Future<List<CalendarioRemoto>> listarCalendarios() async {
    final resultado = <CalendarioRemoto>[];
    String? pagina;
    do {
      final respuesta = await _peticion<Map<String, dynamic>>(
        (cabeceras) => _cliente.get(
          '$servidor/calendar/v3/users/me/calendarList',
          queryParameters: {'maxResults': 100, 'pageToken': ?pagina},
          options: Options(headers: cabeceras),
        ),
      );
      final datos = respuesta.data ?? const <String, dynamic>{};
      for (final item in datos['items'] as List? ?? const []) {
        resultado.add(_calendarioDesdeGoogle(Map.from(item as Map)));
      }
      pagina = datos['nextPageToken'] as String?;
    } while (pagina != null && pagina.isNotEmpty);
    return resultado;
  }

  /// Solo `owner` y `writer` pueden crear o modificar eventos; `reader` y
  /// `freeBusyReader` son de solo lectura.
  static CalendarioRemoto _calendarioDesdeGoogle(Map<String, dynamic> mapa) {
    final rol = mapa['accessRole'] as String? ?? 'reader';
    return CalendarioRemoto(
      id: mapa['id'] as String,
      nombre: (mapa['summary'] as String? ?? mapa['id'] as String).trim(),
      principal: mapa['primary'] as bool? ?? false,
      soloLectura: rol != 'owner' && rol != 'writer',
    );
  }

  @override
  Future<CalendarioRemoto?> calendario(String calendarioId) async {
    final codificado = Uri.encodeComponent(calendarioId);
    // Con 403 (un permiso antiguo sin acceso a la lista) o 404 no se sabe más
    // del calendario: se sincroniza como hasta ahora con el id guardado.
    final respuesta = await _peticion<dynamic>(
      (cabeceras) => _cliente.get(
        '$servidor/calendar/v3/users/me/calendarList/$codificado',
        options: Options(
          headers: cabeceras,
          validateStatus: (estado) => const {200, 403, 404}.contains(estado),
        ),
      ),
    );
    final datos = respuesta.data;
    if (respuesta.statusCode != 200 ||
        datos is! Map ||
        datos['id'] is! String) {
      return null;
    }
    return _calendarioDesdeGoogle(Map.from(datos));
  }

  /// Los límites de uso también llegan como 403, pero afectan a todo: no
  /// basta con saltarse el evento.
  static bool _limiteDeUso(DioException error) {
    final datos = error.response?.data;
    if (datos is! Map) return false;
    final detalle = datos['error'];
    if (detalle is! Map) return false;
    final errores = detalle['errors'];
    final motivo = errores is List && errores.isNotEmpty && errores.first is Map
        ? (errores.first as Map)['reason']
        : null;
    return const {
      'rateLimitExceeded',
      'userRateLimitExceeded',
      'quotaExceeded',
      'dailyLimitExceeded',
    }.contains(motivo);
  }

  /// Convierte los rechazos de un evento concreto en [EventoInaccesible].
  static Object _deEvento(DioException error) {
    final codigo = error.response?.statusCode;
    if (codigo == 412) return const ConflictoEventoGoogle();
    if ((codigo == 403 && !_limiteDeUso(error)) ||
        codigo == 404 ||
        codigo == 410) {
      return EventoInaccesible(codigo!);
    }
    return error;
  }

  @override
  Future<PaginaEventosGoogle> listarEventos(
    String calendarioId, {
    String? syncToken,
  }) async {
    final codificado = Uri.encodeComponent(calendarioId);
    final eventos = <EventoGoogle>[];
    String? pagina;
    String? siguienteSync;
    do {
      final Response<Map<String, dynamic>> respuesta;
      try {
        respuesta = await _peticion<Map<String, dynamic>>(
          (cabeceras) => _cliente.get(
            '$servidor/calendar/v3/calendars/$codificado/events',
            queryParameters: {
              'maxResults': 250,
              // Las series llegan una vez, sin expandir: con instancias, una
              // serie sin fin no acabaría nunca y cada cambio en Notekat
              // afectaría a una sola fecha con otro id.
              'singleEvents': false,
              'showDeleted': true,
              'syncToken': ?syncToken,
              'pageToken': ?pagina,
            },
            options: Options(headers: cabeceras),
          ),
        );
      } on DioException catch (error) {
        if (error.response?.statusCode == 410) {
          throw const SyncTokenCaducado();
        }
        rethrow;
      }
      final datos = respuesta.data ?? const <String, dynamic>{};
      for (final item in datos['items'] as List? ?? const []) {
        final mapa = Map<String, dynamic>.from(item as Map);
        final parseado = _desdeGoogle(mapa);
        if (parseado != null) eventos.add(parseado);
      }
      pagina = datos['nextPageToken'] as String?;
      siguienteSync = datos['nextSyncToken'] as String? ?? siguienteSync;
    } while (pagina != null && pagina.isNotEmpty);
    return PaginaEventosGoogle(eventos, siguienteSync);
  }

  @override
  Future<EventoGoogle> crearEvento(
    String calendarioId,
    EventoCalendario evento,
  ) async {
    final codificado = Uri.encodeComponent(calendarioId);
    try {
      final respuesta = await _peticion<Map<String, dynamic>>(
        (cabeceras) => _cliente.post(
          '$servidor/calendar/v3/calendars/$codificado/events',
          data: _aGoogle(evento),
          options: Options(
            headers: cabeceras,
            contentType: 'application/json; charset=utf-8',
          ),
        ),
      );
      return _desdeGoogle(respuesta.data!)!;
    } on DioException catch (error) {
      throw _deEvento(error);
    }
  }

  @override
  Future<EventoGoogle> actualizarEvento(
    String calendarioId,
    EventoCalendario evento,
  ) async {
    final codificado = Uri.encodeComponent(calendarioId);
    final idRemoto = Uri.encodeComponent(evento.googleId!);
    try {
      final respuesta = await _peticion<Map<String, dynamic>>(
        (cabeceras) => _cliente.patch(
          '$servidor/calendar/v3/calendars/$codificado/events/$idRemoto',
          data: _aGoogle(evento),
          options: Options(
            headers: {
              ...cabeceras,
              if (evento.googleEtag != null && evento.googleEtag!.isNotEmpty)
                'If-Match': evento.googleEtag!,
            },
            contentType: 'application/json; charset=utf-8',
          ),
        ),
      );
      return _desdeGoogle(respuesta.data!)!;
    } on DioException catch (error) {
      throw _deEvento(error);
    }
  }

  @override
  Future<void> eliminarEvento(String calendarioId, String googleId) async {
    final codificado = Uri.encodeComponent(calendarioId);
    final idRemoto = Uri.encodeComponent(googleId);
    try {
      await _peticion<void>(
        (cabeceras) => _cliente.delete(
          '$servidor/calendar/v3/calendars/$codificado/events/$idRemoto',
          options: Options(
            headers: cabeceras,
            validateStatus: (estado) =>
                estado == 204 || estado == 404 || estado == 410,
          ),
        ),
      );
    } on DioException catch (error) {
      throw _deEvento(error);
    }
  }

  static Map<String, Object?> _aGoogle(EventoCalendario evento) {
    String fechaIso(DateTime fecha) {
      final l = fecha.toLocal();
      return '${l.year.toString().padLeft(4, '0')}-'
          '${l.month.toString().padLeft(2, '0')}-'
          '${l.day.toString().padLeft(2, '0')}';
    }

    if (evento.todoElDia) {
      final inicio = evento.inicio.toLocal();
      final fin = evento.fin.toLocal();
      final finBase = fin.isBefore(inicio) ? inicio : fin;
      final finExclusivo = DateTime(
        finBase.year,
        finBase.month,
        finBase.day + 1,
      );
      return {
        'summary': evento.titulo,
        'description': evento.descripcion,
        'start': {'date': fechaIso(inicio), 'dateTime': null},
        'end': {'date': fechaIso(finExclusivo), 'dateTime': null},
      };
    }
    final fin = evento.fin.isAfter(evento.inicio)
        ? evento.fin
        : evento.inicio.add(const Duration(hours: 1));
    return {
      'summary': evento.titulo,
      'description': evento.descripcion,
      'start': {
        'dateTime': evento.inicio.toUtc().toIso8601String(),
        'date': null,
      },
      'end': {'dateTime': fin.toUtc().toIso8601String(), 'date': null},
    };
  }

  static EventoGoogle? _desdeGoogle(Map<String, dynamic> datos) {
    final id = datos['id'] as String?;
    if (id == null || id.isEmpty) return null;
    final etag = datos['etag'] as String? ?? '';
    final cancelado = datos['status'] == 'cancelled';
    final modificado = datos['updated'] is String
        ? DateTime.tryParse(datos['updated'] as String) ?? DateTime.now()
        : DateTime.now();
    if (cancelado) {
      return EventoGoogle(
        googleId: id,
        etag: etag,
        titulo: '',
        descripcion: '',
        inicio: modificado,
        fin: modificado,
        todoElDia: false,
        modificadoEl: modificado,
        cancelado: true,
      );
    }
    final start = datos['start'] as Map?;
    final end = datos['end'] as Map?;
    if (start == null) return null;
    final bool todoElDia;
    final DateTime inicio;
    final DateTime fin;
    if (start['date'] is String) {
      todoElDia = true;
      inicio = DateTime.parse(start['date'] as String);
      final crudoFin = end?['date'] is String
          ? DateTime.parse(end!['date'] as String)
          : inicio.add(const Duration(days: 1));
      // Google usa fecha final exclusiva para eventos de todo el día.
      final inclusivo = DateTime(
        crudoFin.year,
        crudoFin.month,
        crudoFin.day - 1,
      );
      fin = inclusivo.isBefore(inicio) ? inicio : inclusivo;
    } else if (start['dateTime'] is String) {
      todoElDia = false;
      inicio = DateTime.parse(start['dateTime'] as String);
      final crudoFin = end?['dateTime'] is String
          ? DateTime.parse(end!['dateTime'] as String)
          : inicio.add(const Duration(hours: 1));
      fin = crudoFin.isBefore(inicio) ? inicio : crudoFin;
    } else {
      return null;
    }
    return EventoGoogle(
      googleId: id,
      etag: etag,
      titulo: (datos['summary'] as String? ?? '').trim(),
      descripcion: datos['description'] as String? ?? '',
      inicio: inicio,
      fin: fin,
      todoElDia: todoElDia,
      modificadoEl: modificado,
      recurrente:
          datos['recurrence'] is List &&
          (datos['recurrence'] as List).isNotEmpty,
    );
  }

  @override
  void cerrar() => _cliente.close();
}
