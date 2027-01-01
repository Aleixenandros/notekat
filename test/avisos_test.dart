import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/avisos/aviso.dart';
import 'package:notekat/avisos/canal_avisos.dart';
import 'package:notekat/avisos/canal_sistema.dart';
import 'package:notekat/avisos/servicio_avisos.dart';
import 'package:notekat/dominio/evento_calendario.dart';
import 'package:notekat/dominio/tarea.dart';
import 'package:notekat/idiomas/gestor_idiomas.dart';

import 'soporte/canal_avisos_memoria.dart';
import 'soporte/repositorio_memoria.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(GestorIdiomas.instancia.cargar);
  setUp(() => GestorIdiomas.instancia.actual = 'es');

  final base = DateTime(2027, 3, 10, 9);

  group('Agenda', () {
    test('reúne lo pendiente, también dentro de otras tareas, por su hora', () {
      final avisos = AgendaAvisos.todos(
        tareas: [
          Tarea(
            id: 'madre',
            titulo: 'Viaje',
            subtareas: [
              Tarea(id: 'hija', titulo: 'Billetes', recordatorio: base),
              Tarea(
                id: 'hecha',
                titulo: 'Hotel',
                completada: true,
                recordatorio: base,
              ),
            ],
          ),
          Tarea(
            id: 'antes',
            titulo: 'Llamar',
            recordatorio: base.subtract(const Duration(hours: 1)),
          ),
          const Tarea(id: 'sin', titulo: 'Sin recordatorio'),
        ],
      );
      expect(avisos.map((aviso) => aviso.id), ['antes', 'hija']);
    });

    test('un evento avisa antes de empezar; uno de todo el día, a las 9', () {
      EventoCalendario evento(String id, {int? aviso, bool dia = false}) =>
          EventoCalendario(
            id: id,
            titulo: id,
            inicio: dia ? DateTime(2027, 3, 11) : DateTime(2027, 3, 11, 18),
            fin: DateTime(2027, 3, 11, 19),
            todoElDia: dia,
            modificadoEl: base,
            aviso: aviso,
          );
      final avisos = AgendaAvisos.todos(
        tareas: const [],
        eventos: [
          evento('cuarto', aviso: 15),
          evento('mismo', aviso: EventoCalendario.avisoMismoDia, dia: true),
          evento('antes', aviso: EventoCalendario.avisoDiaAntes, dia: true),
          evento('callado'),
          evento('borrado', aviso: 0).copiar(eliminado: true),
        ],
      );
      expect(
        [for (final aviso in avisos) (aviso.id, aviso.cuando, aviso.empieza)],
        [
          ('antes', DateTime(2027, 3, 10, 9), null),
          ('mismo', DateTime(2027, 3, 11, 9), null),
          ('cuarto', DateTime(2027, 3, 11, 17, 45), DateTime(2027, 3, 11, 18)),
        ],
      );
    });

    test('lo pospuesto vale mientras no se cambie la hora', () {
      final pospuestos = {
        'tarea:a': (base: base, hasta: base.add(const Duration(minutes: 10))),
      };
      List<Aviso> con(DateTime recordatorio) => AgendaAvisos.todos(
        tareas: [Tarea(id: 'a', titulo: 'A', recordatorio: recordatorio)],
        pospuestos: pospuestos,
      );
      expect(con(base).single.cuando, base.add(const Duration(minutes: 10)));
      final otra = DateTime(2027, 3, 12, 8);
      expect(con(otra).single.cuando, otra);
    });
  });

  test('lo que lleva el aviso dice de quién es y qué se ha pulsado', () {
    final aviso = Aviso(
      origen: OrigenAviso.tarea,
      id: 'con:dos puntos',
      titulo: 'Llamar «al taller»',
      base: base,
    );
    const textos = TextosAviso(
      detalle: 'Tarea',
      hecha: 'Hecha',
      posponer: 'Posponer 10 min',
      minutos: 10,
      canal: 'Recordatorios',
      explicacionCanal: 'Avisos',
    );
    final sinTextos = DatosAviso.escribir(aviso);
    // En la web puede acabar en una dirección: sin lo que ha escrito nadie.
    expect(sinTextos, isNot(contains('taller')));
    expect(DatosAviso.responder(sinTextos, null)!.accion, AccionAviso.abrir);
    final hecha = DatosAviso.responder(sinTextos, 'hecha')!;
    expect(hecha.accion, AccionAviso.hecha);
    expect(hecha.id, 'con:dos puntos');
    expect(hecha.base, base);
    // Windows devuelve los datos del botón en vez de su nombre.
    final boton = DatosAviso.escribir(aviso, accion: 'posponer');
    expect(DatosAviso.responder(boton, boton)!.accion, AccionAviso.posponer);

    final leido = DatosAviso.leer(DatosAviso.escribir(aviso, textos: textos))!;
    expect(leido.aviso, aviso);
    expect(leido.textos.minutos, 10);
    for (final ajeno in [null, '', 'otra cosa', '{}', '{"clave":"x:1"}']) {
      expect(DatosAviso.responder(ajeno, null), isNull, reason: '$ajeno');
      expect(DatosAviso.leer(ajeno), isNull);
    }
    expect(DatosAviso.leer(sinTextos), isNull);
  });

  group('Servicio', () {
    late DateTime ahora;
    late ControladorBoveda c;
    late CanalAvisosMemoria canal;
    late ServicioAvisos servicio;

    Future<void> abrir({
      bool programa = true,
      Map<String, Object?> preferencias = const {},
    }) async {
      ahora = DateTime(2027, 3, 10, 8);
      c = ControladorBoveda(RepositorioMemoria(), reloj: () => ahora);
      await c.inicializar();
      preferencias.forEach(c.configurar);
      canal = CanalAvisosMemoria(programa: programa);
      servicio = ServicioAvisos(
        c,
        canal,
        reloj: () => ahora,
        espera: Duration.zero,
      );
      await servicio.iniciar();
      addTearDown(() {
        servicio.dispose();
        c.dispose();
      });
    }

    String tarea(String titulo, [DateTime? recordatorio]) {
      c.anadirTarea(titulo);
      final id = c.tareas.last.id;
      if (recordatorio != null) c.recordarTarea(id, recordatorio);
      return id;
    }

    test('sin recordatorios no toca el sistema', () async {
      await abrir();
      tarea('Comprar pan');
      await servicio.actualizar();
      expect(canal.inicios, 0);
    });

    test('programa, cambia y retira con cada cambio de la tarea', () async {
      await abrir();
      final id = tarea('Llamar', base);
      await servicio.pedirPermiso();
      expect(canal.peticiones, 1);
      expect(canal.programados.values.single.cuando, base);
      expect(canal.textos.values.single.posponer, 'Posponer 10 min');

      c.editarTarea(id, 'Llamar al taller');
      await servicio.actualizar();
      expect(canal.programados.values.single.titulo, 'Llamar al taller');

      c.completarTarea(id, true);
      await servicio.actualizar();
      expect(canal.programados, isEmpty);

      c.completarTarea(id, false);
      await servicio.actualizar();
      expect(canal.programados, hasLength(1));
      servicio.cambiarActivos(false);
      await servicio.actualizar();
      expect(canal.programados, isEmpty);
    });

    test('sin permiso no programa, y lo ofrece una sola vez', () async {
      await abrir();
      tarea('Sincronizada', base);
      await servicio.actualizar();
      expect(canal.programados, isEmpty);
      expect(servicio.convienePedirPermiso, isTrue);
      servicio.permisoOfrecido();
      expect(servicio.convienePedirPermiso, isFalse);
      // Si se concede en los ajustes del sistema, basta con volver.
      canal.actual = PermisoAvisos.concedido;
      await servicio.reanudar();
      expect(canal.programados, hasLength(1));
    });

    test('«Hecha» completa la tarea y «Posponer» la deja para luego', () async {
      await abrir();
      final id = tarea('Llamar', base);
      await servicio.pedirPermiso();
      ahora = base.add(const Duration(seconds: 20));
      RespuestaAviso respuesta(AccionAviso accion) => RespuestaAviso(
        accion: accion,
        origen: OrigenAviso.tarea,
        id: id,
        base: base,
      );
      canal.responder!(respuesta(AccionAviso.posponer));
      await servicio.actualizar();
      final diez = DateTime(2027, 3, 10, 9, 10);
      expect(canal.programados.values.single.cuando, diez);
      // La hora elegida en la tarea no cambia.
      expect(c.tareas.single.recordatorio, base);

      canal.responder!(respuesta(AccionAviso.hecha));
      await servicio.actualizar();
      expect(c.tareas.single.completada, isTrue);
      expect(canal.programados, isEmpty);

      canal.responder!(respuesta(AccionAviso.abrir));
      expect(servicio.porAbrir.value!.id, id);
    });

    test('lo respondido con Notekat cerrada se aplica al abrirla', () async {
      await abrir();
      final hecha = tarea('Hecha desde el aviso', base);
      final luego = tarea('Pospuesta desde el aviso', base);
      await servicio.pedirPermiso();
      servicio.dispose();

      ahora = DateTime(2027, 3, 10, 9, 5);
      final hasta = DateTime(2027, 3, 10, 9, 12);
      canal = CanalAvisosMemoria()
        ..actual = PermisoAvisos.concedido
        ..pendientes = [
          RespuestaAviso(
            accion: AccionAviso.hecha,
            origen: OrigenAviso.tarea,
            id: hecha,
            base: base,
          ),
          RespuestaAviso(
            accion: AccionAviso.posponer,
            origen: OrigenAviso.tarea,
            id: luego,
            base: base,
            hasta: hasta,
          ),
        ];
      servicio = ServicioAvisos(
        c,
        canal,
        reloj: () => ahora,
        espera: Duration.zero,
      );
      await servicio.iniciar();
      expect(
        c.tareas.firstWhere((tarea) => tarea.id == hecha).completada,
        isTrue,
      );
      expect(canal.programados.values.single.id, luego);
      expect(canal.programados.values.single.cuando, hasta);
    });

    test('un aviso ya enseñado se queda hasta que su tarea se hace', () async {
      await abrir();
      final id = tarea('Llamar', base);
      await servicio.pedirPermiso();
      ahora = base.add(const Duration(minutes: 5));
      tarea('Otra cosa');
      await servicio.actualizar();
      expect(canal.retirados, isEmpty);
      c.completarTarea(id, true);
      await servicio.actualizar();
      expect(canal.retirados, hasLength(1));
    });

    test('no pasa del número de avisos que guarda el sistema', () async {
      await abrir();
      for (var i = 0; i < ServicioAvisos.maximo + 5; i++) {
        tarea('Tarea $i', base.add(Duration(minutes: i)));
      }
      await servicio.pedirPermiso();
      expect(canal.programados, hasLength(ServicioAvisos.maximo));
      // Entran los primeros; cuando pasan, los siguientes.
      ahora = base.add(const Duration(minutes: 10));
      await servicio.actualizar();
      expect(
        canal.programados.values.where((a) => a.cuando.isAfter(ahora)),
        hasLength(ServicioAvisos.maximo + 5 - 11),
      );
    });

    test('los eventos cuentan solo con el calendario encendido', () async {
      await abrir(preferencias: {'plugin_calendario': true});
      c.crearEvento(
        titulo: 'Reunión',
        inicio: DateTime(2027, 3, 10, 18),
        fin: DateTime(2027, 3, 10, 19),
        aviso: 15,
      );
      expect(c.calendarioHabilitado, isTrue);
      expect(servicio.proximos.single.cuando, DateTime(2027, 3, 10, 17, 45));
      await servicio.pedirPermiso();
      expect(canal.textos.values.single.detalle, 'Evento a las 18:00');
      c.configurar('plugin_calendario', false);
      expect(servicio.proximos, isEmpty);
    });

    test('donde el sistema no programa, avisa Notekat y no repite', () async {
      await abrir(programa: false);
      tarea('Antigua', DateTime(2027, 3, 10, 7));
      final id = tarea('Llamar', base);
      await servicio.pedirPermiso();
      // Lo anterior a empezar a usarlos no se enseña.
      expect(canal.mostrados, isEmpty);
      ahora = base.add(const Duration(minutes: 1));
      await servicio.actualizar();
      await servicio.actualizar();
      expect(canal.mostrados.single.id, id);

      // Cerrada a la hora del aviso: se enseña al abrirla.
      tarea('Más tarde', DateTime(2027, 3, 10, 12));
      servicio.dispose();
      ahora = DateTime(2027, 3, 10, 13);
      canal = CanalAvisosMemoria(programa: false)
        ..actual = PermisoAvisos.concedido;
      servicio = ServicioAvisos(
        c,
        canal,
        reloj: () => ahora,
        espera: Duration.zero,
      );
      await servicio.iniciar();
      expect(canal.mostrados.single.titulo, 'Más tarde');
    });

    test('una pestaña de solo lectura no avisa ni cambia nada', () async {
      await abrir();
      final id = tarea('Llamar', base);
      servicio.dispose();
      canal = CanalAvisosMemoria()..actual = PermisoAvisos.concedido;
      servicio = ServicioAvisos(
        c,
        canal,
        reloj: () => ahora,
        espera: Duration.zero,
        puedeAvisar: () => false,
      );
      await servicio.iniciar();
      expect(canal.programados, isEmpty);
      canal.responder!(
        RespuestaAviso(
          accion: AccionAviso.hecha,
          origen: OrigenAviso.tarea,
          id: id,
          base: base,
        ),
      );
      expect(c.tareas.single.completada, isFalse);
    });
  });
}
