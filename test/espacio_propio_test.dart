import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/datos/ubicacion_boveda.dart';
import 'package:notekat/datos/ubicacion_boveda_nativa.dart';
import 'package:notekat/dominio/adjunto.dart';
import 'package:notekat/dominio/espacio.dart';
import 'package:notekat/sincronizacion/servicio_sincronizacion.dart';
import 'package:notekat/sincronizacion/transporte_carpeta_nativo.dart';
import 'package:notekat/ubicacion/archivo_nota.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory raiz;
  late UbicacionBovedaNativa ubicacion;
  late ControladorBoveda c;
  late String id, propia, comun, adjunto;
  String ruta(String nombre) => p.join(raiz.path, nombre);
  bool existe(String base, String nota) =>
      File(p.join(ruta(base), 'notes', '$nota.md')).existsSync();

  Future<ControladorBoveda> reabrir() async {
    ubicacion = UbicacionBovedaNativa(
      File(ruta('soporte/ubicacion.json')),
      ruta('soporte/vault'),
    );
    await ubicacion.cargar();
    final nuevo = ControladorBoveda(await ubicacion.repositorio());
    await nuevo.inicializar();
    return nuevo;
  }

  setUp(() async {
    raiz = Directory(
      await (await Directory.systemTemp.createTemp('notekat-espacio-'))
          .resolveSymbolicLinks(),
    );
    c = await reabrir();
    comun = c.crearNota(titulo: 'Común', contenido: 'a').id;
    c.crearEspacio('Trabajo');
    id = c.espacioActivo;
    final archivo = Adjunto.crear(
      'x.txt',
      Uint8List.fromList(utf8.encode('hola')),
    );
    adjunto = archivo.id;
    c.registrarAdjuntos([archivo]);
    propia = c.crearNota(titulo: 'Propia', contenido: archivo.markdown).id;
    c.actualizarContenido(propia, '${archivo.markdown} cambiado');
    await c.guardarPendientes();
    await c.trasladar(await ubicacion.prepararEspacio(id, ruta('trabajo')));
  });
  tearDown(() => raiz.delete(recursive: true));

  test('Sus notas, adjuntos e historial pasan a su carpeta', () async {
    expect(c.estadoGuardado, EstadoGuardado.guardado);
    expect(existe('trabajo', propia), isTrue);
    expect(existe('soporte/vault', propia), isFalse);
    expect(existe('soporte/vault', comun), isTrue);
    expect(existe('trabajo', comun), isFalse);
    File enAdjuntos(String base) =>
        File(p.join(ruta(base), 'attachments', adjunto));
    expect(enAdjuntos('trabajo').existsSync(), isTrue);
    expect(enAdjuntos('soporte/vault').existsSync(), isFalse);

    final otra = await reabrir();
    expect(
      otra.todasLasNotas.map((n) => n.id).toSet(),
      c.todasLasNotas.map((n) => n.id).toSet(),
    );
    expect(otra.adjuntoPorId(adjunto), isNotNull);
    expect(otra.versionesDe(propia).length, c.versionesDe(propia).length);
    expect(otra.versionesDe(propia), isNotEmpty);
    expect(ubicacion.carpetaEspacio(id), ruta('trabajo'));
  });

  test('Mover y eliminar notas cambia de carpeta sin duplicar', () async {
    c.moverNotasAEspacio([propia], Espacio.idPrincipal);
    c.moverNotasAEspacio([comun], id);
    await c.guardarPendientes();
    expect(existe('trabajo', propia), isFalse);
    expect(existe('soporte/vault', propia), isTrue);
    expect(existe('trabajo', comun), isTrue);
    expect(existe('soporte/vault', comun), isFalse);
    c.eliminarEspacio(id, conservar: true);
    await c.guardarPendientes();
    expect(existe('soporte/vault', comun), isTrue);
    expect(existe('trabajo', comun), isFalse);
    final otra = await reabrir();
    expect(otra.todasLasNotas.length, c.todasLasNotas.length);
    expect(otra.adjuntoPorId(adjunto), isNotNull);
  });

  test('La ruta del archivo de una nota sigue a su espacio', () async {
    for (final (nota, base) in [
      (propia, 'trabajo'),
      (comun, 'soporte/vault'),
    ]) {
      final archivo = rutaArchivoNota(c.repositorio, c.notaPorId(nota)!)!;
      expect(archivo, p.join(ruta(base), 'notes', '$nota.md'));
      expect(File(archivo).existsSync(), isTrue);
    }
  });

  test('Al eliminar el espacio, su carpeta queda libre', () async {
    c.eliminarEspacio(id, conservar: true);
    await c.guardarPendientes();
    expect(ubicacion.carpetaEspacio(id), isNull);
    expect(
      File(ruta('soporte/ubicacion.json')).existsSync(),
      isFalse,
      reason: 'no queda ninguna ruta que recordar',
    );
    // Ya no escribe en ella.
    final antes = File(ruta('trabajo/workspace.json')).lastModifiedSync();
    c.crearNota(titulo: 'Después', contenido: 'b');
    await c.guardarPendientes();
    expect(File(ruta('trabajo/workspace.json')).lastModifiedSync(), antes);
    // Y se puede elegir para otro espacio.
    final destino = await ubicacion.examinar(ruta('trabajo'));
    expect(destino.ruta, ruta('trabajo'));
    final otra = await reabrir();
    expect(otra.notaPorId(propia), isNotNull);
    expect(ubicacion.carpetaEspacio(id), isNull);
  });

  test('Vuelve con los demás y conserva la copia de la carpeta', () async {
    await c.trasladar(await ubicacion.prepararEspacio(id, null));
    expect(existe('soporte/vault', propia), isTrue);
    expect(existe('trabajo', propia), isTrue);
    expect(ubicacion.carpetaEspacio(id), isNull);
    final otra = await reabrir();
    expect(otra.notaPorId(propia), isNotNull);
    expect(otra.adjuntoPorId(adjunto), isNotNull);
    // Y se puede volver a usar, apartando la copia.
    final destino = await ubicacion.examinar(ruta('trabajo'));
    expect(destino.tieneBoveda, isTrue);
    await otra.trasladar(
      await ubicacion.prepararEspacio(id, destino.ruta, sustituir: true),
    );
    expect(existe('trabajo', propia), isTrue);
    expect(existe('soporte/vault', propia), isFalse);
  });

  test('Sin su carpeta se bloquea el espacio y la sincronización', () async {
    await Directory(ruta('trabajo')).rename(ruta('desmontado'));
    final otra = await reabrir();
    expect(otra.cargada, isTrue);
    expect(otra.espacioDisponible(id), isFalse);
    expect(otra.espacioActivo, Espacio.idPrincipal);
    expect(otra.notaPorId(propia), isNull);
    otra.cambiarEspacio(id);
    otra.eliminarEspacio(id, conservar: false);
    otra.moverNotasAEspacio([comun], id);
    expect(otra.espacioActivo, Espacio.idPrincipal);
    expect(otra.espacios.map((e) => e.id), contains(id));
    expect(otra.notaPorId(comun)!.espacio, Espacio.idPrincipal);
    otra.actualizarContenido(comun, 'sin el disco');
    await otra.guardarPendientes();
    expect(otra.estadoGuardado, EstadoGuardado.guardado);
    expect(Directory(ruta('trabajo')).existsSync(), isFalse);

    await Directory(ruta('remoto')).create();
    await expectLater(
      ServicioSincronizacion().sincronizar(
        otra,
        TransporteCarpeta(ruta('remoto')),
        'remoto',
      ),
      throwsFormatException,
    );
    expect(Directory(ruta('remoto')).listSync(), isEmpty);
    await expectLater(
      ubicacion.prepararEspacio(id, ruta('tercera')),
      throwsFormatException,
    );
    // Trasladar lo demás mientras tanto no toca el espacio ausente.
    await otra.trasladar(
      await ubicacion.preparar(ruta('mudanza'), sustituir: false),
    );
    await Directory(ruta('desmontado')).rename(ruta('trabajo'));
    otra.configurar('tema', 'ambar');
    await otra.guardarPendientes();
    await otra.recargar();
    expect(otra.espacioDisponible(id), isTrue);
    expect(otra.notaPorId(propia)!.contenido, endsWith('cambiado'));
    expect(otra.adjuntoPorId(adjunto), isNotNull);
    expect(otra.notaPorId(comun)!.contenido, 'sin el disco');
  });

  test('Si se desconecta en marcha, lo demás se sigue guardando', () async {
    await Directory(ruta('trabajo')).rename(ruta('desmontado'));
    c.actualizarContenido(comun, 'nuevo');
    c.actualizarContenido(propia, 'pendiente');
    await c.guardarPendientes();
    expect(c.estadoGuardado, EstadoGuardado.error);
    expect(Directory(ruta('trabajo')).existsSync(), isFalse);
    expect(
      File(p.join(ruta('soporte/vault'), 'notes', '$comun.md'))
          .readAsStringSync(),
      contains('nuevo'),
    );
    await Directory(ruta('desmontado')).rename(ruta('trabajo'));
    await c.guardarPendientes();
    expect(c.estadoGuardado, EstadoGuardado.guardado);
    expect((await reabrir()).notaPorId(propia)!.contenido, 'pendiente');
  });

  test('Una carpeta perdida se puede olvidar', () async {
    await Directory(ruta('trabajo')).delete(recursive: true);
    final otra = await reabrir();
    await otra.trasladar(await ubicacion.prepararEspacio(id, null));
    await otra.recargar();
    expect(otra.espacioDisponible(id), isTrue);
    expect(otra.hayEspaciosNoDisponibles, isFalse);
  });

  test('Dos espacios no comparten carpeta', () async {
    for (final mala in [ruta('trabajo'), ruta('trabajo/dentro')]) {
      await expectLater(ubicacion.examinar(mala), throwsFormatException);
    }
    expect(
      () => ubicacion.prepararEspacio(Espacio.idPrincipal, ruta('x')),
      throwsFormatException,
    );
    expect(const UbicacionNoDisponible('x').toString(), 'x');
  });

  test('El icono se guarda y se sincroniza', () async {
    c.cambiarIconoEspacio(id, 'trabajo');
    c.cambiarIconoEspacio(Espacio.idPrincipal, 'casa');
    await c.guardarPendientes();
    final otra = await reabrir();
    expect(otra.espacios.first.icono, 'casa');
    expect(otra.espacios.last.icono, 'trabajo');
    expect(Espacio.desdeJson({'id': 'x', 'name': 'X'}).icono, '');
    await Directory(ruta('remoto')).create();
    Future<void> sincronizar(ControladorBoveda cual) => ServicioSincronizacion()
        .sincronizar(cual, TransporteCarpeta(ruta('remoto')), 'remoto');
    await sincronizar(otra);
    // Un cliente anterior devuelve la copia sin iconos.
    final archivo = File(ruta('remoto/notekat-boveda.json'));
    final datos = jsonDecode(await archivo.readAsString()) as Map;
    expect((datos['spaces'] as List).map((e) => e['icon']), [
      'casa',
      'trabajo',
    ]);
    for (final espacio in datos['spaces'] as List) {
      (espacio as Map).remove('icon');
    }
    await archivo.writeAsString(jsonEncode(datos));
    await sincronizar(otra);
    expect(otra.espacios.map((e) => e.icono), ['casa', 'trabajo']);
    otra.cambiarIconoEspacio(id, 'codigo');
    await sincronizar(otra);
    expect(otra.espacios.last.icono, 'codigo');
  });
}
