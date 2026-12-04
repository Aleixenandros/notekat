// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';
import 'package:notekat/interfaz/componentes/pie_sincronizacion.dart';
import 'package:notekat/sincronizacion/almacen_secreto.dart';
import 'package:notekat/sincronizacion/cuenta_google.dart';
import 'package:notekat/sincronizacion/gestor_sincronizacion.dart';
import 'package:notekat/sincronizacion/servicio_sincronizacion.dart';
import 'package:notekat/sincronizacion/transporte.dart';

import 'soporte/repositorio_memoria.dart';

class Nube implements TransporteSincronizacion {
  String? contenido;
  var numero = 0;
  var lecturas = 0;
  var escrituras = 0;
  var consultas = 0;
  Object? error;
  void Function()? antesDeEscribir;

  @override
  Future<DocumentoRemoto> leer() async {
    lecturas++;
    if (error != null) throw error!;
    return DocumentoRemoto(contenido, contenido == null ? null : '$numero');
  }

  @override
  Future<String?> version() async {
    consultas++;
    if (error != null) throw error!;
    return contenido == null ? null : '$numero';
  }

  @override
  Future<String?> escribir(String nuevo, String? versionAnterior) async {
    final antes = antesDeEscribir;
    antesDeEscribir = null;
    antes?.call();
    if (versionAnterior != (contenido == null ? null : '$numero')) {
      throw CambioRemoto();
    }
    contenido = nuevo;
    escrituras++;
    return '${++numero}';
  }

  @override
  void cerrar() {}
}

class Llavero implements AlmacenSecreto {
  final datos = <String, String>{};
  @override
  Future<String?> leer(String clave) async => datos[clave];
  @override
  Future<void> guardar(String clave, String? valor) async {
    valor == null ? datos.remove(clave) : datos[clave] = valor;
  }
}

class Cuenta implements CuentaGoogle {
  bool? recuerda;
  @override
  bool get disponible => true;
  @override
  Future<void> desconectar() async {}
  @override
  Future<void> recordar(bool valor) async => recuerda = valor;
  @override
  Future<String> token({bool renovar = false, bool interactivo = true}) =>
      throw const PermisoGoogleNecesario();
}

DioException respuesta(int? codigo) {
  final peticion = RequestOptions();
  return DioException(
    requestOptions: peticion,
    type: codigo == null
        ? DioExceptionType.connectionError
        : DioExceptionType.badResponse,
    response: codigo == null
        ? null
        : Response(requestOptions: peticion, statusCode: codigo),
  );
}

void main() {
  late Llavero llavero;
  late Cuenta cuenta;
  late ControladorBoveda c;
  late GestorSincronizacion g;
  late Nube destino;

  Future<void> preparar({
    Map<String, dynamic> preferencias = const {},
    String usuario = '',
  }) async {
    destino = Nube();
    llavero = Llavero();
    cuenta = Cuenta();
    c = ControladorBoveda(
      RepositorioMemoria()
        ..guardada = Boveda(
          notas: [
            Nota(
              id: 'una',
              titulo: 'Una',
              contenido: 'Texto',
              creadaEl: DateTime(2026),
              modificadaEl: DateTime(2026),
            ),
          ],
          preferencias: {
            'plugin_sincronizacion': true,
            'tipo_sincronizacion': 'webdav',
            'webdav_url': 'https://nas.example/notas',
            'webdav_usuario': usuario,
            ...preferencias,
          },
        ),
    );
    await c.inicializar();
    g = GestorSincronizacion(
      c,
      almacen: llavero,
      cuenta: cuenta,
      crearTransporte: () => destino,
      pausaReintento: Duration.zero,
    );
    await g.iniciar();
  }

  Future<void> cerrar() async {
    g.dispose();
    await c.guardarPendientes();
    c.dispose();
  }

  testWidgets('No envía nada hasta la primera sincronización manual', (
    p,
  ) async {
    await preparar();
    c.crearNota(titulo: 'Nueva');
    await p.pump(const Duration(minutes: 20));
    expect(destino.lecturas + destino.consultas, 0);
    await g.sincronizar();
    expect(destino.escrituras, 1);
    expect(g.estado, EstadoSincronizacion.alDia);
    await cerrar();
  });

  testWidgets('Envía notas, carpetas y espacios tras la espera', (p) async {
    await preparar();
    await g.sincronizar();
    c.actualizarContenido('una', 'Primero');
    expect(g.estado, EstadoSincronizacion.pendiente);
    await p.pump(const Duration(seconds: 20));
    c.actualizarContenido('una', 'Segundo');
    await p.pump(const Duration(seconds: 20));
    expect(destino.escrituras, 1, reason: 'la espera vuelve a empezar');
    await p.pump(const Duration(seconds: 11));
    expect(destino.escrituras, 2);
    expect(destino.contenido, contains('Segundo'));
    c.anadirCarpeta('Viajes');
    expect(g.estado, EstadoSincronizacion.pendiente);
    await p.pump(const Duration(seconds: 31));
    expect(destino.contenido, contains('Viajes'));
    c.crearEspacio('Trabajo');
    await p.pump(const Duration(seconds: 31));
    expect(destino.contenido, contains('Trabajo'));
    expect(g.estado, EstadoSincronizacion.alDia);
    // Cambiar solo el icono también cuenta.
    c.cambiarIconoEspacio(c.espacios.last.id, 'trabajo');
    expect(g.estado, EstadoSincronizacion.pendiente);
    await p.pump(const Duration(seconds: 31));
    expect(destino.contenido, contains('"trabajo"'));
    expect(g.estado, EstadoSincronizacion.alDia);
    await cerrar();
  });

  testWidgets('Las preferencias no disparan envíos y las tareas sí', (p) async {
    await preparar(preferencias: {'sinc_intervalo': 0});
    await g.sincronizar();
    final lecturas = destino.lecturas;
    c.configurar('tema', 'esmeralda');
    await p.pump(const Duration(minutes: 5));
    expect(destino.lecturas + destino.consultas, lecturas);
    expect(g.estado, EstadoSincronizacion.alDia);
    c.anadirTarea('Compartida');
    expect(g.estado, EstadoSincronizacion.pendiente);
    await p.pump(const Duration(seconds: 31));
    await p.pump(const Duration(seconds: 1));
    expect(destino.contenido, contains('Compartida'));
    expect(g.estado, EstadoSincronizacion.alDia);
    await cerrar();
  });

  testWidgets('El intervalo solo descarga si hay una versión nueva', (p) async {
    await preparar();
    await g.sincronizar();
    final lecturas = destino.lecturas;
    await p.pump(const Duration(minutes: 5, seconds: 1));
    expect(destino.consultas, 1);
    expect(destino.lecturas, lecturas);
    expect(destino.escrituras, 1);
    final datos = jsonDecode(destino.contenido!) as Map<String, dynamic>;
    ((datos['notes'] as List).first as Map)['content'] = 'Desde otro equipo';
    destino.contenido = jsonEncode(datos);
    destino.numero++;
    await p.pump(const Duration(minutes: 5));
    expect(c.notaPorId('una')!.contenido, 'Desde otro equipo');
    expect(destino.escrituras, 1, reason: 'recibir no reenvía lo mismo');
    expect(g.estado, EstadoSincronizacion.alDia);
    await cerrar();
  });

  testWidgets('Reintenta si otro dispositivo se adelanta', (p) async {
    await preparar();
    await g.sincronizar();
    c.actualizarContenido('una', 'Mío');
    destino.antesDeEscribir = () => destino.numero++;
    await p.pump(const Duration(seconds: 31));
    await p.pump(const Duration(seconds: 1));
    expect(destino.contenido, contains('Mío'));
    expect(g.estado, EstadoSincronizacion.alDia);
    await cerrar();
  });

  testWidgets('Sin conexión no muestra un error y reintenta después', (
    p,
  ) async {
    await preparar();
    await g.sincronizar();
    c.actualizarContenido('una', 'Sin red');
    destino.error = respuesta(null);
    await p.pump(const Duration(seconds: 31));
    // Estado neutro y propio: ni error ni «pendiente» a secas.
    expect(g.estado, EstadoSincronizacion.sinConexion);
    expect(g.reintentara, isTrue);
    expect(g.mensaje, isNotNull);
    destino.error = null;
    await p.pump(const Duration(minutes: 5));
    expect(destino.contenido, contains('Sin red'));
    expect(g.estado, EstadoSincronizacion.alDia);
    await cerrar();
  });

  testWidgets('Sin intervalo no promete reintentar', (p) async {
    await preparar(preferencias: {'sinc_intervalo': 0});
    await g.sincronizar();
    c.actualizarContenido('una', 'Sin red');
    destino.error = respuesta(null);
    await p.pump(const Duration(seconds: 31));
    expect(g.estado, EstadoSincronizacion.sinConexion);
    expect(g.reintentara, isFalse);
    await cerrar();
  });

  testWidgets('El pie cuenta que no hay conexión sin pintarlo de error', (
    p,
  ) async {
    await preparar();
    await g.sincronizar();
    c.actualizarContenido('una', 'Sin red');
    destino.error = respuesta(null);
    await p.pump(const Duration(seconds: 31));
    await p.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PieSincronizacion(
            gestor: g,
            alAbrir: (_) {},
            alImportar: () {},
          ),
        ),
      ),
    );
    await p.pump(const Duration(milliseconds: 300));
    expect(find.text('Sin conexión · se reintentará'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
    expect(find.text('Error al sincronizar'), findsNothing);
    // El botón sigue disponible para probar ya.
    final boton = p.widget<IconButton>(
      find.byKey(const Key('sincronizar-ahora')),
    );
    expect(boton.onPressed, isNotNull);
    await p.pumpWidget(const SizedBox());
    await cerrar();
  });

  testWidgets('Sin red al pulsar «Sincronizar ahora» sí es un error', (
    p,
  ) async {
    await preparar();
    destino.error = respuesta(null);
    await g.sincronizar();
    expect(g.estado, EstadoSincronizacion.error);
    await cerrar();
  });

  testWidgets('Cuenta en qué paso va la sincronización', (p) async {
    await preparar();
    final fases = <FaseSincronizacion?>[];
    g.addListener(() {
      if (fases.isEmpty || fases.last != g.fase) fases.add(g.fase);
    });
    c.actualizarContenido('una', 'Cambio');
    await g.sincronizar();
    expect(fases, [
      null,
      FaseSincronizacion.comprobando,
      FaseSincronizacion.recibiendo,
      FaseSincronizacion.enviando,
      null,
    ]);
    expect(g.fase, isNull);
    // Sin cambios en ningún lado no se envía nada.
    fases.clear();
    await g.sincronizar();
    expect(fases, isNot(contains(FaseSincronizacion.enviando)));
    await cerrar();
  });

  testWidgets('Deja de insistir si el servidor rechaza el acceso', (p) async {
    await preparar();
    await g.sincronizar();
    destino.error = respuesta(401);
    await p.pump(const Duration(minutes: 5, seconds: 1));
    final consultas = destino.consultas;
    expect(g.estado, EstadoSincronizacion.error);
    await p.pump(const Duration(minutes: 30));
    expect(destino.consultas, consultas);
    destino.error = null;
    await g.sincronizar();
    expect(g.estado, EstadoSincronizacion.alDia);
    await cerrar();
  });

  testWidgets('No repone sola una copia remota desaparecida', (p) async {
    await preparar();
    await g.sincronizar();
    destino.contenido = null;
    await p.pump(const Duration(minutes: 5, seconds: 1));
    expect(destino.contenido, isNull);
    expect(g.estado, EstadoSincronizacion.error);
    await g.sincronizar();
    expect(destino.contenido, isNotNull);
    await cerrar();
  });

  testWidgets('Al cerrar envía lo pendiente, salvo que se desactive', (
    p,
  ) async {
    await preparar();
    await g.sincronizar();
    c.actualizarContenido('una', 'Antes de salir');
    await g.alCerrar();
    expect(destino.contenido, contains('Antes de salir'));
    c.configurar('sinc_al_cerrar', false);
    c.actualizarContenido('una', 'No enviado');
    await g.alCerrar();
    expect(destino.contenido, isNot(contains('No enviado')));
    await cerrar();
  });

  testWidgets('Cada ajuste se respeta y se puede restablecer', (p) async {
    await preparar();
    await g.sincronizar();
    expect(g.ajustes.sonPredeterminados, isTrue);
    c.configurar('sinc_automatica', false);
    c.actualizarContenido('una', 'Local');
    await p.pump(const Duration(minutes: 30));
    expect(destino.escrituras, 1);
    g.restablecerAjustes();
    expect(g.ajustes.sonPredeterminados, isTrue);
    await p.pump(const Duration(minutes: 5, seconds: 1));
    expect(destino.contenido, contains('Local'));
    await cerrar();
  });

  testWidgets('La contraseña se recuerda solo para su servidor y usuario', (
    p,
  ) async {
    await preparar(usuario: 'ana');
    g.contrasena = 'clave-de-prueba';
    await g.sincronizar();
    expect(llavero.datos, hasLength(1));
    expect(
      jsonEncode(c.instantanea.aJson()),
      isNot(contains('clave-de-prueba')),
    );
    expect(cuenta.recuerda, isTrue);
    Future<String> reabrir() async {
      final otro = GestorSincronizacion(
        c,
        almacen: llavero,
        cuenta: cuenta,
        crearTransporte: () => destino,
      );
      await otro.iniciar();
      final clave = otro.contrasena;
      otro.dispose();
      return clave;
    }

    expect(await reabrir(), 'clave-de-prueba');
    c.configurar('webdav_url', 'https://otro.example/notas');
    expect(await reabrir(), isEmpty);
    c.configurar('sinc_recordar', false);
    await p.pump();
    expect(llavero.datos, isEmpty);
    expect(cuenta.recuerda, isFalse);
    await cerrar();
  });

  testWidgets('Drive sin permiso pide reconectar y no insiste', (p) async {
    await preparar(
      preferencias: {
        'tipo_sincronizacion': 'google_drive',
        'google_drive_correo': 'ana@example.com',
        'ultima_sincronizacion': '2026-01-01T00:00:00.000',
        'ultima_sincronizacion_destino': 'google_drive:ana@example.com',
      },
    );
    g.dispose();
    g = GestorSincronizacion(c, almacen: llavero, cuenta: cuenta);
    await g.iniciar();
    expect(g.estado, EstadoSincronizacion.reconectar);
    await cerrar();
  });
}
