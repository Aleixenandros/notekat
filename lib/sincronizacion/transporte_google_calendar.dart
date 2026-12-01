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
}

class PaginaEventosGoogle {
  const PaginaEventosGoogle(this.eventos, this.syncToken);
  final List<EventoGoogle> eventos;
  final String? syncToken;
}

abstract interface class TransporteGoogleCalendar {
  Future<List<CalendarioRemoto>> listarCalendarios();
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
        final mapa = Map<String, dynamic>.from(item as Map);
        final rol = mapa['accessRole'] as String? ?? 'reader';
        resultado.add(
          CalendarioRemoto(
            id: mapa['id'] as String,
            nombre: (mapa['summary'] as String? ?? mapa['id'] as String).trim(),
            principal: mapa['primary'] as bool? ?? false,
            soloLectura: rol != 'owner' && rol != 'writer',
          ),
        );
      }
      pagina = datos['nextPageToken'] as String?;
    } while (pagina != null && pagina.isNotEmpty);
    return resultado;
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
      if (error.response?.statusCode == 412) {
        throw const ConflictoEventoGoogle();
      }
      rethrow;
    }
  }

  @override
  Future<void> eliminarEvento(String calendarioId, String googleId) async {
    final codificado = Uri.encodeComponent(calendarioId);
    final idRemoto = Uri.encodeComponent(googleId);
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
    );
  }

  @override
  void cerrar() => _cliente.close();
}
