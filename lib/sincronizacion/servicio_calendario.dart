import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../aplicacion/controlador_boveda.dart';
import '../dominio/evento_calendario.dart';
import 'transporte_google_calendar.dart';

class ResultadoSincronizacionCalendario {
  const ResultadoSincronizacionCalendario({
    required this.subidos,
    required this.descargados,
    required this.eliminados,
    required this.conflictos,
  });

  final int subidos;
  final int descargados;
  final int eliminados;
  final int conflictos;
}

/// Huella estable del contenido de un evento, independiente de la zona horaria local.
String huellaEvento(EventoCalendario evento) {
  String dia(DateTime fecha) {
    final l = fecha.toLocal();
    return '${l.year.toString().padLeft(4, '0')}-'
        '${l.month.toString().padLeft(2, '0')}-'
        '${l.day.toString().padLeft(2, '0')}';
  }

  final datos = jsonEncode([
    evento.titulo.trim(),
    evento.descripcion.trim(),
    evento.todoElDia,
    evento.todoElDia
        ? dia(evento.inicio)
        : evento.inicio.toUtc().toIso8601String(),
    evento.todoElDia ? dia(evento.fin) : evento.fin.toUtc().toIso8601String(),
  ]);
  return sha256.convert(utf8.encode(datos)).toString();
}

/// Sincronización bidireccional de eventos con Google Calendar preservando conflictos.
class ServicioSincronizacionCalendario {
  bool _ocupado = false;

  static String claveBase(String calendarioId) =>
      'base_calendario_${sha256.convert(utf8.encode(calendarioId))}';

  static String claveSyncToken(String calendarioId) =>
      'sync_token_calendario_${sha256.convert(utf8.encode(calendarioId))}';

  Future<ResultadoSincronizacionCalendario> sincronizar(
    ControladorBoveda controlador,
    TransporteGoogleCalendar transporte,
    String calendarioId, {
    String? espacioPorDefecto,
  }) async {
    if (_ocupado) {
      throw StateError('Ya hay una sincronización de calendario en curso.');
    }
    _ocupado = true;
    void Function()? guardarParcial;
    try {
      final claveB = claveBase(calendarioId);
      final claveT = claveSyncToken(calendarioId);
      final base = Map<String, String>.from(
        controlador.preferencias[claveB] as Map? ?? {},
      );
      var token = controlador.preferencias[claveT] as String?;
      PaginaEventosGoogle pagina;
      try {
        pagina = await transporte.listarEventos(calendarioId, syncToken: token);
      } on SyncTokenCaducado {
        token = null;
        pagina = await transporte.listarEventos(calendarioId);
      }

      final espacioDestino = espacioPorDefecto ?? controlador.espacioActivo;
      final iniciales = {for (final e in controlador.todosLosEventos) e.id: e};
      final localesOtros = <EventoCalendario>[];
      final porIdLocal = <String, EventoCalendario>{};
      final porGoogleId = <String, EventoCalendario>{};

      for (final evento in controlador.todosLosEventos) {
        if (evento.googleCalendarioId != null &&
            evento.googleCalendarioId != calendarioId) {
          localesOtros.add(evento);
        } else {
          porIdLocal[evento.id] = evento;
          if (evento.googleId != null) {
            porGoogleId[evento.googleId!] = evento;
          }
        }
      }

      var subidos = 0;
      var descargados = 0;
      var eliminados = 0;
      var conflictos = 0;
      final procesadosRemotos = <String>{};

      // Lo editado mientras se sincronizaba prevalece y se envía la próxima vez.
      void aplicar() {
        final resultado = {
          for (final e in [...localesOtros, ...porIdLocal.values]) e.id: e,
        };
        final actuales = {for (final e in controlador.todosLosEventos) e.id: e};
        for (final actual in actuales.values) {
          if (identical(actual, iniciales[actual.id])) continue;
          final enlazado = resultado[actual.id];
          resultado[actual.id] = actual.copiar(
            googleId: enlazado?.googleId,
            googleEtag: enlazado?.googleEtag,
            googleCalendarioId: enlazado?.googleCalendarioId,
          );
        }
        for (final id in iniciales.keys) {
          if (actuales.containsKey(id)) continue;
          final enlazado = resultado.remove(id);
          if (enlazado?.googleId != null) {
            resultado[id] = enlazado!.copiar(eliminado: true);
          }
        }
        controlador.aplicarSincronizacionCalendario(resultado.values.toList());
        controlador.configurar(claveB, base);
      }

      // Si se corta, se conserva lo hecho para no repetirlo.
      guardarParcial = aplicar;

      EventoCalendario desdeRemoto(
        EventoGoogle remoto, {
        required String id,
        required String espacio,
        String? titulo,
      }) => EventoCalendario(
        id: id,
        titulo: titulo ?? remoto.titulo,
        descripcion: remoto.descripcion,
        inicio: remoto.inicio,
        fin: remoto.fin,
        todoElDia: remoto.todoElDia,
        espacio: espacio,
        modificadoEl: remoto.modificadoEl,
        googleId: remoto.googleId,
        googleEtag: remoto.etag,
        googleCalendarioId: calendarioId,
      );

      for (final remoto in pagina.eventos) {
        procesadosRemotos.add(remoto.googleId);
        final local = porGoogleId[remoto.googleId];
        if (remoto.cancelado) {
          if (local == null) continue;
          final huellaAnterior = base[remoto.googleId];
          if (local.eliminado ||
              huellaAnterior == null ||
              huellaEvento(local) == huellaAnterior) {
            porIdLocal.remove(local.id);
            porGoogleId.remove(remoto.googleId);
            base.remove(remoto.googleId);
            eliminados++;
          } else {
            // Había cambios locales sin sincronizar: se conservan como nuevo evento.
            porIdLocal[local.id] = local.copiar(limpiarGoogle: true);
            porGoogleId.remove(remoto.googleId);
            base.remove(remoto.googleId);
            conflictos++;
          }
          continue;
        }

        if (local == null) {
          final nuevo = desdeRemoto(
            remoto,
            id: const Uuid().v4(),
            espacio: espacioDestino,
          );
          porIdLocal[nuevo.id] = nuevo;
          porGoogleId[remoto.googleId] = nuevo;
          base[remoto.googleId] = huellaEvento(nuevo);
          descargados++;
          continue;
        }

        final candidatoRemoto = desdeRemoto(
          remoto,
          id: local.id,
          espacio: local.espacio,
        );
        final huellaLocal = huellaEvento(local);
        final huellaRemota = huellaEvento(candidatoRemoto);
        final huellaBase = base[remoto.googleId];

        if (local.eliminado) {
          if (huellaBase == null || huellaRemota == huellaBase) {
            await transporte.eliminarEvento(calendarioId, remoto.googleId);
            porIdLocal.remove(local.id);
            porGoogleId.remove(remoto.googleId);
            base.remove(remoto.googleId);
            eliminados++;
          } else {
            // Modificado en Google tras borrarse en local: prevalece la versión remota.
            porIdLocal[local.id] = candidatoRemoto;
            porGoogleId[remoto.googleId] = candidatoRemoto;
            base[remoto.googleId] = huellaRemota;
            conflictos++;
          }
          continue;
        }

        if (huellaLocal == huellaRemota) {
          final actualizado = local.copiar(
            googleEtag: remoto.etag,
            googleCalendarioId: calendarioId,
          );
          porIdLocal[local.id] = actualizado;
          porGoogleId[remoto.googleId] = actualizado;
          base[remoto.googleId] = huellaLocal;
          continue;
        }

        if (huellaRemota == huellaBase) {
          // Solo cambió la copia local: se envía a Google Calendar.
          try {
            final enviado = await transporte.actualizarEvento(
              calendarioId,
              local.copiar(googleEtag: remoto.etag),
            );
            final sincronizado = local.copiar(
              googleEtag: enviado.etag,
              googleCalendarioId: calendarioId,
            );
            porIdLocal[local.id] = sincronizado;
            porGoogleId[remoto.googleId] = sincronizado;
            base[remoto.googleId] = huellaLocal;
            subidos++;
          } on ConflictoEventoGoogle {
            final copiaLocal = EventoCalendario(
              id: const Uuid().v4(),
              titulo: '${local.titulo} (conflicto)',
              descripcion: local.descripcion,
              inicio: local.inicio,
              fin: local.fin,
              todoElDia: local.todoElDia,
              espacio: local.espacio,
              modificadoEl: local.modificadoEl,
            );
            porIdLocal[local.id] = candidatoRemoto;
            porIdLocal[copiaLocal.id] = copiaLocal;
            porGoogleId[remoto.googleId] = candidatoRemoto;
            base[remoto.googleId] = huellaRemota;
            conflictos++;
          }
          continue;
        }

        if (huellaLocal == huellaBase) {
          // Solo cambió la copia remota.
          porIdLocal[local.id] = candidatoRemoto;
          porGoogleId[remoto.googleId] = candidatoRemoto;
          base[remoto.googleId] = huellaRemota;
          descargados++;
          continue;
        }

        // Cambiaron ambos lados: conservar las dos versiones sin sobrescribir.
        final copiaLocal = EventoCalendario(
          id: const Uuid().v4(),
          titulo: '${local.titulo} (conflicto)',
          descripcion: local.descripcion,
          inicio: local.inicio,
          fin: local.fin,
          todoElDia: local.todoElDia,
          espacio: local.espacio,
          modificadoEl: local.modificadoEl,
        );
        porIdLocal[local.id] = candidatoRemoto;
        porIdLocal[copiaLocal.id] = copiaLocal;
        porGoogleId[remoto.googleId] = candidatoRemoto;
        base[remoto.googleId] = huellaRemota;
        conflictos++;
      }

      // Enviar altas, ediciones y borrados locales que no venían en la respuesta.
      for (final evento in porIdLocal.values.toList()) {
        if (evento.eliminado) {
          if (evento.googleId != null) {
            await transporte.eliminarEvento(calendarioId, evento.googleId!);
            base.remove(evento.googleId);
            eliminados++;
          }
          porIdLocal.remove(evento.id);
          continue;
        }
        if (evento.googleId == null) {
          final creado = await transporte.crearEvento(calendarioId, evento);
          final sincronizado = evento.copiar(
            googleId: creado.googleId,
            googleEtag: creado.etag,
            googleCalendarioId: calendarioId,
          );
          porIdLocal[evento.id] = sincronizado;
          base[creado.googleId] = huellaEvento(sincronizado);
          subidos++;
          continue;
        }
        if (procesadosRemotos.contains(evento.googleId)) continue;
        final huellaLocal = huellaEvento(evento);
        if (huellaLocal != base[evento.googleId]) {
          try {
            final actualizado = await transporte.actualizarEvento(
              calendarioId,
              evento,
            );
            porIdLocal[evento.id] = evento.copiar(
              googleEtag: actualizado.etag,
              googleCalendarioId: calendarioId,
            );
            base[evento.googleId!] = huellaLocal;
            subidos++;
          } on ConflictoEventoGoogle {
            conflictos++;
          }
        }
      }

      guardarParcial = null;
      aplicar();
      if (pagina.syncToken != null && pagina.syncToken!.isNotEmpty) {
        controlador.configurar(claveT, pagina.syncToken);
      }
      controlador.configurar(
        'ultima_sincronizacion_calendario',
        DateTime.now().toIso8601String(),
      );
      await controlador.guardarPendientes();
      if (controlador.estadoGuardado == EstadoGuardado.error) {
        throw StateError(
          'Los cambios de Google Calendar se han procesado, pero ha fallado el almacenamiento local.',
        );
      }
      return ResultadoSincronizacionCalendario(
        subidos: subidos,
        descargados: descargados,
        eliminados: eliminados,
        conflictos: conflictos,
      );
    } catch (_) {
      guardarParcial?.call();
      rethrow;
    } finally {
      _ocupado = false;
      transporte.cerrar();
    }
  }
}
