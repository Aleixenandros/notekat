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
    this.omitidos = 0,
    this.sinEnviar = 0,
    this.soloLectura = false,
  });

  final int subidos;
  final int descargados;
  final int eliminados;
  final int conflictos;

  /// Eventos que Google ha rechazado uno a uno (sin permiso o ya inexistentes).
  /// Se han saltado sin detener la sincronización y se reintentan la próxima vez.
  final int omitidos;

  /// Cambios locales que no se envían a propósito: el calendario es de solo
  /// lectura o el evento es una serie periódica.
  final int sinEnviar;

  /// El calendario no admite escrituras: solo se han recibido eventos.
  final bool soloLectura;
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

  /// Google admite `primary` como alias del calendario principal. Si se ha
  /// sincronizado con el alias y también con el id real, los eventos quedan
  /// atribuidos a dos calendarios distintos y se descargarían dos veces. Pasa
  /// lo del alias a [idReal]; sin nada del alias, no cambia nada.
  static void unificarPrincipal(ControladorBoveda controlador, String idReal) {
    const alias = aliasCalendarioPrincipal;
    if (idReal == alias) return;
    final preferencias = controlador.preferencias;
    final eventos = controlador.todosLosEventos;
    final conAlias = eventos.any((e) => e.googleCalendarioId == alias);
    if (!conAlias && preferencias[claveBase(alias)] == null) return;
    if (conAlias) {
      controlador.aplicarSincronizacionCalendario([
        for (final evento in eventos)
          evento.googleCalendarioId == alias
              ? evento.copiar(googleCalendarioId: idReal)
              : evento,
      ]);
    }
    // Sin syncToken se vuelve a leer todo una vez; la base ya unificada evita
    // descargar de nuevo lo que ya está aquí.
    controlador.configurarVarias({
      claveBase(idReal): {
        ...Map<String, String>.from(
          preferencias[claveBase(alias)] as Map? ?? {},
        ),
        ...Map<String, String>.from(
          preferencias[claveBase(idReal)] as Map? ?? {},
        ),
      },
      claveBase(alias): null,
      claveSyncToken(alias): null,
      claveSyncToken(idReal): null,
    });
  }

  /// Con [soloLectura] solo se reciben eventos: no se crea, modifica ni borra
  /// nada en Google. Las series periódicas tampoco se modifican ni se borran.
  Future<ResultadoSincronizacionCalendario> sincronizar(
    ControladorBoveda controlador,
    TransporteGoogleCalendar transporte,
    String calendarioId, {
    String? espacioPorDefecto,
    bool soloLectura = false,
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
      var omitidos = 0;
      var sinEnviar = 0;
      final procesadosRemotos = <String>{};

      // Ni en un calendario de solo lectura ni en una serie periódica se envía
      // nada: cambiar o borrar la serie afectaría a todas sus fechas.
      bool protegido(EventoCalendario evento, [EventoGoogle? remoto]) =>
          soloLectura || evento.recurrente || (remoto?.recurrente ?? false);

      // Un rechazo de Google sobre un evento concreto no detiene el resto.
      Future<bool> intentar(Future<void> Function() accion) async {
        try {
          await accion();
          return true;
        } on EventoInaccesible {
          omitidos++;
          return false;
        }
      }

      // El cambio local se queda aquí y no se reintenta: un cambio posterior
      // en Google lo sustituirá.
      void conservarSinEnviar(EventoCalendario evento) {
        base[evento.googleId!] = huellaEvento(evento);
        sinEnviar++;
      }

      // El borrado local se queda aquí y el evento sigue existiendo en Google.
      // Se conserva la marca de borrado para no volver a descargarlo; solo se
      // avisa la primera vez.
      void ocultarSinEnviar(EventoCalendario evento) {
        if (base.remove(evento.googleId) != null) sinEnviar++;
      }

      // Lo editado mientras se sincronizaba prevalece y se envía la próxima vez.
      void aplicar([Map<String, dynamic> preferencias = const {}]) {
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
        controlador.configurarVarias({claveB: base, ...preferencias});
      }

      // Si se corta, se conserva lo hecho para no repetirlo.
      guardarParcial = aplicar;

      EventoCalendario desdeRemoto(
        EventoGoogle remoto, {
        required String id,
        required String espacio,
        String? titulo,
        int? aviso,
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
        recurrente: remoto.recurrente,
        aviso: aviso,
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
          // El aviso es de Notekat: Google no lo conoce.
          aviso: local.aviso,
        );
        final huellaLocal = huellaEvento(local);
        final huellaRemota = huellaEvento(candidatoRemoto);
        final huellaBase = base[remoto.googleId];

        if (local.eliminado) {
          if (protegido(local, remoto)) {
            ocultarSinEnviar(local);
          } else if (huellaBase == null || huellaRemota == huellaBase) {
            // Si Google lo rechaza, la marca de borrado se queda para
            // reintentarlo.
            if (await intentar(
              () => transporte.eliminarEvento(calendarioId, remoto.googleId),
            )) {
              porIdLocal.remove(local.id);
              porGoogleId.remove(remoto.googleId);
              base.remove(remoto.googleId);
              eliminados++;
            }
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
            recurrente: remoto.recurrente,
          );
          porIdLocal[local.id] = actualizado;
          porGoogleId[remoto.googleId] = actualizado;
          base[remoto.googleId] = huellaLocal;
          continue;
        }

        if (huellaRemota == huellaBase) {
          // Solo cambió la copia local: se envía a Google Calendar.
          if (protegido(local, remoto)) {
            conservarSinEnviar(local);
            continue;
          }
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
          } on EventoInaccesible {
            // Se reintentará en la próxima sincronización.
            omitidos++;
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
          if (evento.googleId == null) {
            porIdLocal.remove(evento.id);
          } else if (procesadosRemotos.contains(evento.googleId)) {
            // Ya se ha tratado con la versión recibida.
          } else if (protegido(evento)) {
            ocultarSinEnviar(evento);
          } else if (await intentar(
            () => transporte.eliminarEvento(calendarioId, evento.googleId!),
          )) {
            base.remove(evento.googleId);
            porIdLocal.remove(evento.id);
            eliminados++;
          }
          continue;
        }
        if (evento.googleId == null) {
          // En un calendario de solo lectura, lo creado aquí se queda aquí.
          if (soloLectura) continue;
          EventoGoogle? creado;
          await intentar(() async {
            creado = await transporte.crearEvento(calendarioId, evento);
          });
          if (creado case final creado?) {
            final sincronizado = evento.copiar(
              googleId: creado.googleId,
              googleEtag: creado.etag,
              googleCalendarioId: calendarioId,
            );
            porIdLocal[evento.id] = sincronizado;
            base[creado.googleId] = huellaEvento(sincronizado);
            subidos++;
          }
          continue;
        }
        if (procesadosRemotos.contains(evento.googleId)) continue;
        final huellaLocal = huellaEvento(evento);
        if (huellaLocal != base[evento.googleId]) {
          if (protegido(evento)) {
            conservarSinEnviar(evento);
            continue;
          }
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
          } on EventoInaccesible {
            // Se reintentará en la próxima sincronización.
            omitidos++;
          }
        }
      }

      guardarParcial = null;
      aplicar({
        if (pagina.syncToken != null && pagina.syncToken!.isNotEmpty)
          claveT: pagina.syncToken,
        'ultima_sincronizacion_calendario': DateTime.now().toIso8601String(),
      });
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
        omitidos: omitidos,
        sinEnviar: sinEnviar,
        soloLectura: soloLectura,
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
