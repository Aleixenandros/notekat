import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../idiomas/gestor_idiomas.dart';
import 'aviso.dart';
import 'canal_avisos.dart';
import 'cola_respuestas.dart';

/// Lo que lleva dentro cada aviso, para saber de quién es al responderlo.
@visibleForTesting
abstract final class DatosAviso {
  static String escribir(Aviso aviso, {TextosAviso? textos, String? accion}) =>
      jsonEncode({
        'clave': aviso.clave,
        'base': aviso.base.toIso8601String(),
        'accion': ?accion,
        if (textos != null) ...{
          'titulo': aviso.titulo,
          'detalle': textos.detalle,
          'hecha': textos.hecha,
          'posponer': textos.posponer,
          'minutos': textos.minutos,
          'canal': textos.canal,
          'explicacion': textos.explicacionCanal,
        },
      });

  static Map<String, dynamic>? _datos(String? escrito) {
    try {
      return jsonDecode(escrito ?? '') as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// Nula si el aviso no es de Notekat o no se entiende.
  static RespuestaAviso? responder(String? escrito, String? accion) {
    final datos = _datos(escrito);
    if (datos == null) return null;
    final nombres = AccionAviso.values.asNameMap();
    final elegida =
        nombres[accion] ?? nombres[datos['accion']] ?? AccionAviso.abrir;
    return RespuestaAviso.leer(jsonEncode({...datos, 'accion': elegida.name}));
  }

  /// El aviso y sus textos, si se escribieron con ellos.
  static ({Aviso aviso, TextosAviso textos})? leer(String? escrito) {
    final respuesta = responder(escrito, null);
    final datos = _datos(escrito);
    if (respuesta == null || datos == null) return null;
    try {
      return (
        aviso: Aviso(
          origen: respuesta.origen,
          id: respuesta.id,
          titulo: datos['titulo'] as String,
          base: respuesta.base,
        ),
        textos: TextosAviso(
          detalle: datos['detalle'] as String,
          hecha: datos['hecha'] as String,
          posponer: datos['posponer'] as String,
          minutos: datos['minutos'] as int,
          canal: datos['canal'] as String,
          explicacionCanal: datos['explicacion'] as String,
        ),
      );
    } on TypeError {
      return null;
    }
  }
}

/// Android contesta aquí a los botones, con Notekat abierta o cerrada, y sin
/// abrirla. Es otro proceso de Dart, sin la bóveda: se apunta la respuesta y
/// Notekat la aplica cuando está.
@pragma('vm:entry-point')
Future<void> responderSinAbrir(NotificationResponse respuesta) async {
  final datos = respuesta.payload;
  final elegida = DatosAviso.responder(datos, respuesta.actionId);
  if (elegida == null) return;
  DateTime? hasta;
  final leido = DatosAviso.leer(datos);
  if (elegida.accion == AccionAviso.posponer && leido != null) {
    hasta = DateTime.now().add(Duration(minutes: leido.textos.minutos));
    await _Android.programar(
      FlutterLocalNotificationsPlugin(),
      leido.aviso.alas(hasta),
      leido.textos,
    );
  }
  await ColaRespuestas.anotar(
    RespuestaAviso(
      accion: elegida.accion,
      origen: elegida.origen,
      id: elegida.id,
      base: elegida.base,
      hasta: hasta,
    ).aTexto(),
  );
}

abstract final class _Android {
  static const icono = 'ic_aviso';

  static AndroidFlutterLocalNotificationsPlugin? de(
    FlutterLocalNotificationsPlugin sistema,
  ) => sistema
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  static AndroidNotificationDetails detalles(Aviso aviso, TextosAviso textos) =>
      AndroidNotificationDetails(
        'recordatorios',
        textos.canal,
        channelDescription: textos.explicacionCanal,
        icon: icono,
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        actions: [
          for (final (accion, texto) in _acciones(aviso, textos))
            AndroidNotificationAction(accion.name, texto),
        ],
      );

  static Future<void> programar(
    FlutterLocalNotificationsPlugin sistema,
    Aviso aviso,
    TextosAviso textos,
  ) async {
    final exacta = await de(sistema)?.canScheduleExactNotifications() ?? false;
    await sistema.zonedSchedule(
      id: aviso.numero,
      title: aviso.titulo,
      body: textos.detalle,
      scheduledDate: tz.TZDateTime.from(aviso.cuando, tz.UTC),
      notificationDetails: NotificationDetails(
        android: detalles(aviso, textos),
      ),
      androidScheduleMode: exacta
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      payload: DatosAviso.escribir(aviso, textos: textos),
    );
  }
}

/// Un evento no se marca como hecho.
List<(AccionAviso, String)> _acciones(Aviso aviso, TextosAviso textos) => [
  if (aviso.origen == OrigenAviso.tarea) (AccionAviso.hecha, textos.hecha),
  (AccionAviso.posponer, textos.posponer),
];

/// Los avisos de verdad, en cada sistema.
class CanalAvisosSistema implements CanalAvisos {
  CanalAvisosSistema([FlutterLocalNotificationsPlugin? sistema])
    : _sistema = sistema ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _sistema;
  void Function()? _dejarDeEscuchar;

  /// El aviso con el que se abrió Notekat solo cuenta una vez.
  static bool _arranqueLeido = false;

  static bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool get _ios =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  static bool get _macos =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
  static bool get _windows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  IOSFlutterLocalNotificationsPlugin? get _enIos => _sistema
      .resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin
      >();
  MacOSFlutterLocalNotificationsPlugin? get _enMacos => _sistema
      .resolvePlatformSpecificImplementation<
        MacOSFlutterLocalNotificationsPlugin
      >();
  WebFlutterLocalNotificationsPlugin? get _enWeb => _sistema
      .resolvePlatformSpecificImplementation<
        WebFlutterLocalNotificationsPlugin
      >();

  @override
  bool get programa => _android || _ios || _macos || _windows;

  @override
  Future<bool> iniciar(
    void Function(RespuestaAviso respuesta) alResponder,
  ) async {
    // iOS y macOS declaran los botones una vez, para todos los avisos.
    final apple = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
      notificationCategories: [
        for (final origen in OrigenAviso.values)
          DarwinNotificationCategory(
            origen.name,
            actions: [
              for (final (accion, texto) in [
                if (origen == OrigenAviso.tarea)
                  (AccionAviso.hecha, t('Hecha')),
                (AccionAviso.posponer, t('Posponer')),
              ])
                // La respuesta la aplica Notekat, que tiene que abrirse.
                DarwinNotificationAction.plain(
                  accion.name,
                  texto,
                  options: {DarwinNotificationActionOption.foreground},
                ),
            ],
          ),
      ],
    );
    final iniciado = await _sistema.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings(_Android.icono),
        iOS: apple,
        macOS: apple,
        linux: LinuxInitializationSettings(defaultActionName: t('Abrir')),
        windows: const WindowsInitializationSettings(
          appName: 'Notekat',
          appUserModelId: 'io.github.aleixenandros.notekat',
          guid: 'b3a0d1f4-5c0e-4a57-9a86-3f1f6c2b7e90',
          groupName: 'recordatorios',
        ),
      ),
      onDidReceiveNotificationResponse: (respuesta) {
        final leida = DatosAviso.responder(
          respuesta.payload,
          respuesta.actionId,
        );
        if (leida != null) alResponder(leida);
      },
      onDidReceiveBackgroundNotificationResponse: _android
          ? responderSinAbrir
          : null,
    );
    if (iniciado == false) return false;
    if (_android) {
      _dejarDeEscuchar = ColaRespuestas.escuchar(
        () async => (await _deLaCola()).forEach(alResponder),
      );
    }
    return true;
  }

  Future<List<RespuestaAviso>> _deLaCola() async => [
    for (final texto in await ColaRespuestas.recoger())
      ?RespuestaAviso.leer(texto),
  ];

  @override
  Future<List<RespuestaAviso>> respuestasPendientes() async {
    final respuestas = _android ? await _deLaCola() : <RespuestaAviso>[];
    // En Linux un aviso no abre Notekat: el complemento ni lo pregunta.
    if (_arranqueLeido || !(programa || kIsWeb)) return respuestas;
    _arranqueLeido = true;
    final arranque = await _sistema.getNotificationAppLaunchDetails();
    final respuesta = arranque?.notificationResponse;
    if (arranque == null ||
        !arranque.didNotificationLaunchApp ||
        respuesta == null) {
      return respuestas;
    }
    final leida = DatosAviso.responder(respuesta.payload, respuesta.actionId);
    return [...respuestas, ?leida];
  }

  @override
  Future<PermisoAvisos> permiso() async {
    PermisoAvisos segun(bool? concedido) =>
        concedido ?? false ? PermisoAvisos.concedido : PermisoAvisos.denegado;
    if (kIsWeb) {
      return segun(
        _enWeb?.permissionStatus == WebNotificationPermission.granted,
      );
    }
    if (_ios) return segun((await _enIos?.checkPermissions())?.isEnabled);
    if (_macos) return segun((await _enMacos?.checkPermissions())?.isEnabled);
    if (!_android) return PermisoAvisos.concedido;
    final android = _Android.de(_sistema);
    if (!(await android?.areNotificationsEnabled() ?? false)) {
      return PermisoAvisos.denegado;
    }
    return await android?.canScheduleExactNotifications() ?? false
        ? PermisoAvisos.concedido
        : PermisoAvisos.aproximado;
  }

  @override
  Future<PermisoAvisos> pedirPermiso() async {
    if (kIsWeb) {
      await _enWeb?.requestNotificationsPermission();
    } else if (_ios) {
      await _enIos?.requestPermissions(alert: true, badge: true, sound: true);
    } else if (_macos) {
      await _enMacos?.requestPermissions(alert: true, badge: true, sound: true);
    } else if (_android) {
      await _Android.de(_sistema)?.requestNotificationsPermission();
    }
    return permiso();
  }

  @override
  bool get abreAjustes => _android || _ios || _macos;

  @override
  Future<void> abrirAjustes() async {
    await _sistema.openAppNotificationSettings();
  }

  @override
  Future<PermisoAvisos> pedirHoraExacta() async {
    if (_android) await _Android.de(_sistema)?.requestExactAlarmsPermission();
    return permiso();
  }

  NotificationDetails _detalles(Aviso aviso, TextosAviso textos) {
    final apple = DarwinNotificationDetails(
      categoryIdentifier: aviso.origen.name,
    );
    final acciones = _acciones(aviso, textos);
    return NotificationDetails(
      iOS: apple,
      macOS: apple,
      linux: LinuxNotificationDetails(
        urgency: LinuxNotificationUrgency.normal,
        // Un recordatorio no se va solo a los cinco segundos.
        timeout: const LinuxNotificationTimeout.expiresNever(),
        actions: [
          for (final (accion, texto) in acciones)
            LinuxNotificationAction(key: accion.name, label: texto),
        ],
      ),
      windows: WindowsNotificationDetails(
        scenario: WindowsNotificationScenario.reminder,
        actions: [
          for (final (accion, texto) in acciones)
            WindowsAction(
              content: texto,
              arguments: DatosAviso.escribir(aviso, accion: accion.name),
            ),
        ],
      ),
      web: WebNotificationDetails(
        lang: GestorIdiomas.instancia.actual,
        requireInteraction: true,
        renotify: true,
        actions: [
          for (final (accion, texto) in acciones)
            WebNotificationAction(action: accion.name, title: texto),
        ],
      ),
    );
  }

  @override
  Future<void> programar(Aviso aviso, TextosAviso textos) async {
    if (!aviso.cuando.isAfter(DateTime.now())) return;
    if (_android) return _Android.programar(_sistema, aviso, textos);
    await _sistema.zonedSchedule(
      id: aviso.numero,
      title: aviso.titulo,
      body: textos.detalle,
      scheduledDate: tz.TZDateTime.from(aviso.cuando, tz.UTC),
      notificationDetails: _detalles(aviso, textos),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      // En la web y en el escritorio, sin títulos: no hacen falta.
      payload: DatosAviso.escribir(aviso),
    );
  }

  @override
  Future<void> mostrar(Aviso aviso, TextosAviso textos) => _sistema.show(
    id: aviso.numero,
    title: aviso.titulo,
    body: textos.detalle,
    notificationDetails: _detalles(aviso, textos),
    // En la web acaba en una dirección si la pestaña está cerrada.
    payload: DatosAviso.escribir(aviso),
  );

  @override
  Future<void> retirar(int numero) => _sistema.cancel(id: numero);

  @override
  Future<void> retirarProgramados() => _sistema.cancelAllPendingNotifications();

  @override
  void cerrar() => _dejarDeEscuchar?.call();
}
