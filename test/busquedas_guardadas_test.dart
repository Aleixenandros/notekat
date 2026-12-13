// Búsquedas guardadas por espacio (EVO-05): se guardan los criterios, no las
// notas; cada espacio tiene las suyas y sobreviven al reinicio.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:notekat/aplicacion/controlador_boveda.dart';
import 'package:notekat/aplicacion/copia_seguridad.dart';
import 'package:notekat/dominio/boveda.dart';
import 'package:notekat/dominio/nota.dart';

import 'soporte/repositorio_memoria.dart';

Nota _nota(
  String id,
  String titulo,
  String contenido, {
  String carpeta = '',
  int dia = 1,
  bool favorita = false,
}) => Nota(
  id: id,
  titulo: titulo,
  contenido: contenido,
  carpeta: carpeta,
  favorita: favorita,
  creadaEl: DateTime(2026, 4, dia),
  modificadaEl: DateTime(2026, 5, dia),
);

/// Seis notas: de las que hablan de reuniones, dos de «Trabajo» siguen
/// pendientes.
Boveda _boveda() => Boveda(
  carpetas: const ['Trabajo', 'Trabajo/Clientes', 'Casa'],
  notas: [
    _nota(
      'equipo',
      'Reunión de equipo',
      'Acta de la reunión.\n\n#pendiente',
      carpeta: 'Trabajo/Clientes',
      dia: 6,
    ),
    _nota(
      'ana',
      'Reunión con Ana',
      '#pendiente Preparar el orden del día.',
      carpeta: 'Trabajo',
      dia: 2,
    ),
    _nota(
      'cerrada',
      'Reunión cerrada',
      'Ya se celebró. #hecha',
      carpeta: 'Trabajo',
      dia: 5,
    ),
    _nota(
      'vecinos',
      'Reunión de vecinos',
      '#pendiente La del portal.',
      carpeta: 'Casa',
      dia: 4,
    ),
    _nota(
      'compra',
      'Compra de material',
      '#pendiente Folios y tinta.',
      carpeta: 'Trabajo',
      dia: 3,
    ),
    _nota('borrador', 'Borrador', 'Sin nada todavía.', carpeta: 'Trabajo'),
  ],
  idSeleccionada: 'borrador',
);

Future<ControladorBoveda> _abrir(RepositorioMemoria repositorio) async {
  final c = ControladorBoveda(
    repositorio,
    reloj: () => DateTime(2026, 6, 1, 9),
  );
  await c.inicializar();
  addTearDown(c.dispose);
  return c;
}

/// Pone en la columna consulta, carpeta, etiqueta y orden, y los guarda.
BusquedaGuardada _guardarReuniones(ControladorBoveda c) {
  c.cambiarFiltro(
    FiltroNotas.todas,
    enCarpeta: 'Trabajo',
    conEtiqueta: 'pendiente',
  );
  c.cambiarBusqueda('reunión');
  c.cambiarOrdenNotas(OrdenNotas.tituloAscendente);
  expect(c.guardarBusqueda('Reuniones pendientes'), isNull);
  // Se guarda con el orden que había; el general vuelve al de fábrica para
  // que se distinga del de la búsqueda.
  final guardada = c.busquedaAbierta!;
  c.cambiarFiltro(FiltroNotas.todas);
  c.cambiarBusqueda('');
  c.cambiarOrdenNotas(OrdenNotas.modificadas);
  return guardada;
}

List<String> _titulos(ControladorBoveda c) =>
    c.notasVisibles.map((nota) => nota.titulo).toList();

String _fotografia(Iterable<Nota> notas) =>
    jsonEncode([for (final nota in notas) nota.aJson()]);

void main() {
  test('Una búsqueda guardada «Reuniones pendientes» lista lo que cumple '
      'consulta, carpeta, etiqueta y orden', () async {
    final c = await _abrir(RepositorioMemoria()..guardada = _boveda());
    expect(c.busquedasGuardadas, isEmpty);
    expect(c.busquedaGuardable, isFalse);

    final guardada = _guardarReuniones(c);
    expect(guardada.nombre, 'Reuniones pendientes');
    expect(guardada.consulta, 'reunión');
    expect(guardada.carpeta, 'Trabajo');
    expect(guardada.etiqueta, 'pendiente');
    expect(guardada.favoritas, isFalse);
    expect(guardada.orden, OrdenNotas.tituloAscendente);
    expect(c.busquedasGuardadas.map((g) => g.nombre), ['Reuniones pendientes']);

    // Fuera de ella, la columna está como siempre.
    expect(c.busquedaAbierta, isNull);
    expect(c.ordenNotas, OrdenNotas.modificadas);
    expect(_titulos(c).first, 'Reunión de equipo');
    expect(_titulos(c), hasLength(6));

    // Al abrirla: solo las reuniones pendientes de Trabajo y de sus
    // subcarpetas, por título.
    expect(c.abrirBusquedaGuardada(guardada.id), isTrue);
    expect(c.busquedaAbierta!.id, guardada.id);
    expect(c.busqueda, 'reunión');
    expect(c.carpeta, 'Trabajo');
    expect(c.tag, 'pendiente');
    expect(c.filtro, FiltroNotas.todas);
    expect(c.ordenNotas, OrdenNotas.tituloAscendente);
    expect(_titulos(c), ['Reunión con Ana', 'Reunión de equipo']);
    // Ya está guardada: no se ofrece guardarla otra vez.
    expect(c.busquedaGuardable, isFalse);

    // Al salir vuelve el orden general: el de la búsqueda no se queda puesto.
    c.cambiarFiltro(FiltroNotas.todas);
    c.cambiarBusqueda('');
    expect(c.busquedaAbierta, isNull);
    expect(c.ordenNotas, OrdenNotas.modificadas);
    expect(c.preferencias['orden_notas'], OrdenNotas.modificadas.name);
  });

  test('Al editar una nota para que cumpla los criterios aparece sola, y la '
      'que deja de cumplirlos se va', () async {
    final c = await _abrir(RepositorioMemoria()..guardada = _boveda());
    final guardada = _guardarReuniones(c);
    c.abrirBusquedaGuardada(guardada.id);
    expect(_titulos(c), ['Reunión con Ana', 'Reunión de equipo']);

    // Basta escribir en la nota: no hay que volver a abrir la búsqueda.
    c.actualizarContenido('borrador', 'Queda una reunión. #pendiente');
    expect(_titulos(c), ['Borrador', 'Reunión con Ana', 'Reunión de equipo']);

    // La que pierde la etiqueta sale; la que llega a la carpeta, entra.
    c.actualizarContenido('ana', 'Hecho.');
    c.moverNota('vecinos', 'Trabajo/Clientes');
    expect(_titulos(c), [
      'Borrador',
      'Reunión de equipo',
      'Reunión de vecinos',
    ]);

    // También la que se crea ya cumpliéndolos. Crear una nota deja la columna
    // en todas las notas, como siempre; al volver a la búsqueda, ahí está.
    c.crearNota(
      titulo: 'Agenda',
      contenido: 'Para la REUNION de mayo. #pendiente',
      enCarpeta: 'Trabajo',
    );
    expect(c.busquedaAbierta, isNull);
    c.abrirBusquedaGuardada(guardada.id);
    expect(_titulos(c), [
      'Agenda',
      'Borrador',
      'Reunión de equipo',
      'Reunión de vecinos',
    ]);
  });

  test('Sobrevive a cerrar y volver a abrir la bóveda', () async {
    final repositorio = RepositorioMemoria()..guardada = _boveda();
    final c = await _abrir(repositorio);
    final guardada = _guardarReuniones(c);
    await c.guardarPendientes();

    final otra = await _abrir(repositorio);
    expect(otra.busquedasGuardadas, hasLength(1));
    final leida = otra.busquedasGuardadas.single;
    expect(leida.id, guardada.id);
    expect(leida.nombre, 'Reuniones pendientes');
    expect(leida.consulta, 'reunión');
    expect(leida.carpeta, 'Trabajo');
    expect(leida.etiqueta, 'pendiente');
    expect(leida.orden, OrdenNotas.tituloAscendente);
    // Al arrancar no hay ninguna abierta: la columna enseña todas las notas.
    expect(otra.busquedaAbierta, isNull);
    expect(_titulos(otra), hasLength(6));

    expect(otra.abrirBusquedaGuardada(leida.id), isTrue);
    expect(_titulos(otra), ['Reunión con Ana', 'Reunión de equipo']);
    // Y sigue viva: lo que se edita en esta sesión también entra.
    otra.actualizarContenido('borrador', 'Otra reunión. #pendiente');
    expect(_titulos(otra), [
      'Borrador',
      'Reunión con Ana',
      'Reunión de equipo',
    ]);
  });

  test('Eliminarla deja las notas idénticas y, si se estaba viendo, la '
      'columna vuelve a todas las notas', () async {
    final repositorio = RepositorioMemoria()..guardada = _boveda();
    final c = await _abrir(repositorio);
    final guardada = _guardarReuniones(c);
    await c.guardarPendientes();
    final antes = _fotografia(c.todasLasNotas);
    final enDisco = _fotografia(repositorio.guardada!.notas);
    expect(antes, enDisco);

    // Con otra cosa a la vista, eliminarla no mueve la columna.
    c.cambiarFiltro(FiltroNotas.todas, conEtiqueta: 'hecha');
    c.eliminarBusquedaGuardada('no-existe');
    expect(c.busquedasGuardadas, hasLength(1));
    c.cambiarFiltro(FiltroNotas.favoritas);
    c.cambiarBusqueda('acta');
    c.eliminarBusquedaGuardada(guardada.id);
    expect(c.busquedasGuardadas, isEmpty);
    expect(c.filtro, FiltroNotas.favoritas);
    expect(c.busqueda, 'acta');
    expect(_fotografia(c.todasLasNotas), antes);

    // Abierta: tras eliminarla no queda ni filtro ni texto ni su orden.
    c.cambiarFiltro(FiltroNotas.todas);
    c.cambiarBusqueda('');
    final otra = _guardarReuniones(c);
    c.abrirBusquedaGuardada(otra.id);
    c.marcarNota('ana');
    expect(c.notasMarcadas, hasLength(1));
    c.eliminarBusquedaGuardada(otra.id);
    expect(c.busquedasGuardadas, isEmpty);
    expect(c.busquedaAbierta, isNull);
    expect(c.busqueda, isEmpty);
    expect(c.carpeta, isNull);
    expect(c.tag, isNull);
    expect(c.filtro, FiltroNotas.todas);
    expect(c.ordenNotas, OrdenNotas.modificadas);
    expect(c.notasMarcadas, isEmpty);
    expect(_titulos(c), hasLength(6));
    expect(c.preferencias.containsKey('busquedas_guardadas'), isFalse);

    // Mismo contenido, fechas, carpeta e identificadores, aquí y en el disco.
    await c.guardarPendientes();
    expect(_fotografia(c.todasLasNotas), antes);
    expect(_fotografia(repositorio.guardada!.notas), enDisco);
    expect(c.notaSeleccionada!.id, 'borrador');
  });

  test('Las de un espacio no se ven ni se aplican en otro', () async {
    final repositorio = RepositorioMemoria()..guardada = _boveda();
    final c = await _abrir(repositorio);
    final guardada = _guardarReuniones(c);
    c.abrirBusquedaGuardada(guardada.id);
    expect(c.busquedaAbierta, isNotNull);

    // Al cambiar de espacio no queda ni la lista ni el filtro ni el orden.
    expect(c.crearEspacio('Personal'), isNull);
    final personal = c.espacioActivo;
    expect(c.busquedasGuardadas, isEmpty);
    expect(c.busquedaAbierta, isNull);
    expect(c.busqueda, isEmpty);
    expect(c.carpeta, isNull);
    expect(c.tag, isNull);
    expect(c.ordenNotas, OrdenNotas.modificadas);
    // La del otro espacio no se puede abrir desde aquí.
    expect(c.abrirBusquedaGuardada(guardada.id), isFalse);
    expect(c.busqueda, isEmpty);
    expect(c.tag, isNull);

    // Los mismos criterios, puestos a mano aquí, no son aquella búsqueda.
    c.crearNota(titulo: 'Reunión del club', contenido: '#pendiente');
    c.cambiarFiltro(FiltroNotas.todas, conEtiqueta: 'pendiente');
    c.cambiarBusqueda('reunión');
    expect(c.busquedaAbierta, isNull);
    expect(c.ordenNotas, OrdenNotas.modificadas);
    expect(_titulos(c), ['Reunión del club']);
    // Cada espacio guarda las suyas, también con el mismo nombre.
    expect(c.guardarBusqueda('Reuniones pendientes'), isNull);
    final dePersonal = c.busquedaAbierta!;
    expect(dePersonal.id, isNot(guardada.id));
    expect(dePersonal.carpeta, isEmpty);
    expect(c.preferencias['busquedas_guardadas_$personal'], hasLength(1));
    expect(c.preferencias['busquedas_guardadas'], hasLength(1));

    // De vuelta en el principal solo está la suya, y sin abrir.
    c.cambiarEspacio('');
    expect(c.busquedasGuardadas.map((g) => g.id), [guardada.id]);
    expect(c.busquedaAbierta, isNull);
    expect(c.busqueda, isEmpty);
    expect(c.abrirBusquedaGuardada(dePersonal.id), isFalse);
    expect(_titulos(c), hasLength(6));

    // Tras reiniciar, cada una sigue en su espacio.
    await c.guardarPendientes();
    final otra = await _abrir(repositorio);
    expect(otra.espacioActivo, '');
    expect(otra.busquedasGuardadas.map((g) => g.id), [guardada.id]);
    otra.cambiarEspacio(personal);
    expect(otra.busquedasGuardadas.map((g) => g.id), [dePersonal.id]);

    // Con el espacio se van las suyas; las del principal se quedan.
    otra.eliminarEspacio(personal, conservar: true);
    expect(
      otra.preferencias.containsKey('busquedas_guardadas_$personal'),
      isFalse,
    );
    expect(otra.busquedasGuardadas.map((g) => g.id), [guardada.id]);
  });

  test('Se renombra sin cambiar lo que busca, y el nombre no puede estar '
      'vacío, repetirse ni ser larguísimo', () async {
    final c = await _abrir(RepositorioMemoria()..guardada = _boveda());
    final guardada = _guardarReuniones(c);
    c.cambiarFiltro(FiltroNotas.todas, conEtiqueta: 'hecha');

    // Vacío o solo espacios.
    expect(c.guardarBusqueda(''), 'Escribe un nombre para la búsqueda.');
    expect(c.guardarBusqueda('  \n '), 'Escribe un nombre para la búsqueda.');
    // Repetido, aunque cambien las mayúsculas o los espacios de alrededor.
    expect(
      c.guardarBusqueda('  reuniones PENDIENTES '),
      'Ya hay una búsqueda guardada con ese nombre.',
    );
    // Demasiado largo.
    const maximo = BusquedaGuardada.maximoNombre;
    expect(
      c.guardarBusqueda('ñ' * (maximo + 1)),
      'Ese nombre es demasiado largo.',
    );
    expect(c.busquedasGuardadas, hasLength(1));
    // Un emoticono compuesto cuenta como una letra, igual que en el campo.
    const familia = '\u{1F468}\u200D\u{1F469}\u200D\u{1F467}';
    expect(c.guardarBusqueda(familia * (maximo + 1)), isNotNull);
    expect(c.guardarBusqueda(familia * maximo), isNull);
    expect(c.busquedaAbierta!.nombre, familia * maximo);
    c.eliminarBusquedaGuardada(c.busquedaAbierta!.id);
    c.cambiarFiltro(FiltroNotas.todas, conEtiqueta: 'hecha');
    // Los saltos de línea y los espacios de más no llegan al nombre.
    expect(c.guardarBusqueda('  Hechas \n este   mes '), isNull);
    final hechas = c.busquedaAbierta!;
    expect(hechas.nombre, 'Hechas este mes');
    expect(c.busquedasGuardadas.map((g) => g.nombre), [
      'Hechas este mes',
      'Reuniones pendientes',
    ]);

    // Renombrar: mismas reglas, y a sí misma se le puede cambiar las
    // mayúsculas.
    expect(
      c.renombrarBusquedaGuardada('no-existe', 'Otra'),
      'No se ha encontrado la búsqueda guardada.',
    );
    expect(
      c.renombrarBusquedaGuardada(guardada.id, ' '),
      'Escribe un nombre para la búsqueda.',
    );
    expect(
      c.renombrarBusquedaGuardada(guardada.id, 'hechas ESTE mes'),
      'Ya hay una búsqueda guardada con ese nombre.',
    );
    expect(
      c.renombrarBusquedaGuardada(guardada.id, 'x' * (maximo + 1)),
      'Ese nombre es demasiado largo.',
    );
    expect(
      c.renombrarBusquedaGuardada(guardada.id, 'REUNIONES pendientes'),
      isNull,
    );
    expect(
      c.renombrarBusquedaGuardada(guardada.id, 'Árbol de reuniones'),
      isNull,
    );
    // Por nombre, sin que la tilde la mande al final.
    expect(c.busquedasGuardadas.map((g) => g.nombre), [
      'Árbol de reuniones',
      'Hechas este mes',
    ]);
    final renombrada = c.busquedasGuardadas.first;
    expect(renombrada.id, guardada.id);
    expect(renombrada.consulta, 'reunión');
    expect(renombrada.carpeta, 'Trabajo');
    expect(renombrada.etiqueta, 'pendiente');
    expect(renombrada.orden, OrdenNotas.tituloAscendente);
    // La que se estaba viendo sigue siendo la otra.
    expect(c.busquedaAbierta!.id, hechas.id);
  });

  test('Lo que ya está guardado no se guarda dos veces, y sin búsqueda ni '
      'filtro, o en la papelera, no hay nada que guardar', () async {
    final c = await _abrir(RepositorioMemoria()..guardada = _boveda());
    expect(c.guardarBusqueda('Todo'), 'No hay ninguna búsqueda que guardar.');
    // Las favoritas solas ya tienen su botón.
    c.cambiarFiltro(FiltroNotas.favoritas);
    expect(c.busquedaGuardable, isFalse);
    expect(
      c.guardarBusqueda('Favoritas'),
      'No hay ninguna búsqueda que guardar.',
    );
    c.cambiarFiltro(FiltroNotas.papelera);
    c.cambiarBusqueda('reunión');
    expect(c.busquedaGuardable, isFalse);
    expect(
      c.guardarBusqueda('Borradas'),
      'No hay ninguna búsqueda que guardar.',
    );
    expect(c.busquedasGuardadas, isEmpty);

    // Basta una de las tres cosas: texto, carpeta o etiqueta.
    c.cambiarFiltro(FiltroNotas.favoritas);
    expect(c.busquedaGuardable, isTrue);
    expect(c.guardarBusqueda('Reuniones favoritas'), isNull);
    expect(c.busquedaAbierta!.favoritas, isTrue);
    expect(c.busquedaGuardable, isFalse);
    expect(c.guardarBusqueda('Otra vez'), 'Esta búsqueda ya está guardada.');
    // Con otras mayúsculas, sin tilde o con espacios de más es la misma.
    c.cambiarBusqueda('  REUNION ');
    expect(c.busquedaAbierta!.nombre, 'Reuniones favoritas');
    expect(c.guardarBusqueda('Otra vez'), 'Esta búsqueda ya está guardada.');
    // Sin el filtro de favoritas ya es otra.
    c.cambiarFiltro(FiltroNotas.todas);
    expect(c.busquedaAbierta, isNull);
    expect(c.busquedaGuardable, isTrue);
    c.cambiarFiltro(FiltroNotas.todas, enCarpeta: 'Casa');
    c.cambiarBusqueda('');
    expect(c.busquedaGuardable, isTrue);
    expect(c.guardarBusqueda('Casa'), isNull);
    expect(c.busquedasGuardadas, hasLength(2));
  });

  test('El orden que se elige mientras se ve una búsqueda guardada es el '
      'suyo y no cambia el de las demás listas', () async {
    final repositorio = RepositorioMemoria()..guardada = _boveda();
    final c = await _abrir(repositorio);
    final guardada = _guardarReuniones(c);
    c.abrirBusquedaGuardada(guardada.id);
    c.cambiarOrdenNotas(OrdenNotas.tituloDescendente);
    expect(c.busquedaAbierta!.orden, OrdenNotas.tituloDescendente);
    expect(_titulos(c), ['Reunión de equipo', 'Reunión con Ana']);
    expect(c.preferencias['orden_notas'], OrdenNotas.modificadas.name);

    c.cambiarFiltro(FiltroNotas.todas);
    c.cambiarBusqueda('');
    expect(c.ordenNotas, OrdenNotas.modificadas);
    // Y al revés: el orden general no cambia el de la búsqueda.
    c.cambiarOrdenNotas(OrdenNotas.creadas);
    expect(c.busquedasGuardadas.single.orden, OrdenNotas.tituloDescendente);

    await c.guardarPendientes();
    final otra = await _abrir(repositorio);
    expect(otra.ordenNotas, OrdenNotas.creadas);
    otra.abrirBusquedaGuardada(guardada.id);
    expect(otra.ordenNotas, OrdenNotas.tituloDescendente);
    expect(_titulos(otra), ['Reunión de equipo', 'Reunión con Ana']);
  });

  test(
    'Al renombrar o mover su carpeta, la búsqueda guardada la sigue',
    () async {
      final c = await _abrir(RepositorioMemoria()..guardada = _boveda());
      final guardada = _guardarReuniones(c);
      c.cambiarFiltro(FiltroNotas.todas, enCarpeta: 'Trabajo/Clientes');
      expect(c.guardarBusqueda('Clientes'), isNull);
      final clientes = c.busquedaAbierta!.id;
      BusquedaGuardada vista(String id) =>
          c.busquedasGuardadas.singleWhere((g) => g.id == id);

      expect(c.renombrarCarpeta('Trabajo', 'Oficina'), isNull);
      expect(vista(guardada.id).carpeta, 'Oficina');
      expect(vista(clientes).carpeta, 'Oficina/Clientes');
      expect(c.sinCarpeta(vista(guardada.id)), isFalse);
      // La que se estaba viendo sigue abierta, con la carpeta renombrada.
      expect(c.busquedaAbierta!.id, clientes);
      c.abrirBusquedaGuardada(guardada.id);
      expect(_titulos(c), ['Reunión con Ana', 'Reunión de equipo']);

      expect(c.moverCarpeta('Oficina/Clientes', 'Casa'), isNull);
      expect(vista(clientes).carpeta, 'Casa/Clientes');
      expect(vista(guardada.id).carpeta, 'Oficina');
      expect(_titulos(c), ['Reunión con Ana']);
      c.abrirBusquedaGuardada(clientes);
      expect(_titulos(c), ['Reunión de equipo']);
    },
  );

  test('Si su carpeta se elimina o se va a otro espacio, la búsqueda avisa '
      'y queda vacía sin fallar', () async {
    final c = await _abrir(RepositorioMemoria()..guardada = _boveda());
    final guardada = _guardarReuniones(c);
    c.cambiarFiltro(FiltroNotas.todas, enCarpeta: 'Trabajo/Clientes');
    expect(c.guardarBusqueda('Clientes'), isNull);
    final clientes = c.busquedaAbierta!.id;
    BusquedaGuardada vista(String id) =>
        c.busquedasGuardadas.singleWhere((g) => g.id == id);

    // Eliminada «Trabajo», sus notas pasan a la raíz y su subcarpeta sube.
    // La búsqueda de la subcarpeta la sigue; la de «Trabajo» no pasa a
    // buscar en toda la bóveda.
    c.abrirBusquedaGuardada(guardada.id);
    c.eliminarCarpeta('Trabajo');
    expect(vista(clientes).carpeta, 'Clientes');
    expect(c.sinCarpeta(vista(clientes)), isFalse);
    expect(vista(guardada.id).carpeta, 'Trabajo');
    expect(c.sinCarpeta(vista(guardada.id)), isTrue);
    // Se estaba viendo: la columna se queda sin el filtro de la carpeta, como
    // siempre que se elimina la que filtra, y ya no es esa búsqueda.
    expect(c.carpeta, isNull);
    expect(c.busquedaAbierta, isNull);

    expect(c.abrirBusquedaGuardada(guardada.id), isTrue);
    expect(c.busquedaAbierta!.id, guardada.id);
    expect(c.notasVisibles, isEmpty);
    expect(c.notasListadas, isEmpty);
    expect(c.arbolVisible, isFalse);

    // Si vuelve a haber una carpeta con esa ruta, vuelve a servir.
    c.moverNota('ana', 'Trabajo');
    expect(c.sinCarpeta(vista(guardada.id)), isFalse);
    expect(_titulos(c), ['Reunión con Ana']);

    // Llevada a otro espacio, aquí deja de existir.
    expect(c.crearEspacio('Archivo'), isNull);
    final archivo = c.espacioActivo;
    c.cambiarEspacio('');
    expect(c.moverCarpetaAEspacio('Clientes', archivo), isNull);
    expect(c.sinCarpeta(vista(clientes)), isTrue);
    c.abrirBusquedaGuardada(clientes);
    expect(c.notasVisibles, isEmpty);
    // Y allí no aparece.
    c.cambiarEspacio(archivo);
    expect(c.busquedasGuardadas, isEmpty);
  });

  test('Si ninguna nota lleva ya la etiqueta, la búsqueda queda vacía sin '
      'fallar y revive al volver la etiqueta', () async {
    final c = await _abrir(RepositorioMemoria()..guardada = _boveda());
    final guardada = _guardarReuniones(c);
    for (final id in ['equipo', 'ana', 'vecinos', 'compra']) {
      c.actualizarContenido(id, 'Reunión sin etiqueta.');
    }
    expect(c.etiquetas, ['hecha']);
    expect(c.abrirBusquedaGuardada(guardada.id), isTrue);
    expect(c.notasVisibles, isEmpty);
    expect(c.sinCarpeta(guardada), isFalse);
    c.actualizarContenido('ana', 'Reunión, otra vez #pendiente');
    expect(_titulos(c), ['Reunión con Ana']);
  });

  test('Lo guardado que no se entiende se ignora, sin fallar', () async {
    final repositorio = RepositorioMemoria()
      ..guardada = Boveda(
        notas: _boveda().notas,
        carpetas: _boveda().carpetas,
        preferencias: {
          'busquedas_guardadas': [
            'texto suelto',
            42,
            {'nombre': 'Sin identificador', 'consulta': 'x'},
            {'id': 'a', 'nombre': '   ', 'consulta': 'x'},
            // Sin nada que buscar sería el listado entero con otro orden.
            {'id': 'b', 'nombre': 'Sin criterios', 'orden': 'creadas'},
            {
              'id': 'c',
              'nombre': ' Con  orden\nraro ',
              'etiqueta': 'pendiente',
              'orden': 'al-azar',
              'favoritas': 'sí',
            },
            {'id': 'c', 'nombre': 'Repetida', 'consulta': 'x'},
            {'id': 'd', 'nombre': 'Buena', 'consulta': 3, 'carpeta': 'Casa'},
          ],
          'busquedas_guardadas_otro': 'no es una lista',
        },
      );
    final c = await _abrir(repositorio);
    expect(c.busquedasGuardadas.map((g) => g.id), ['d', 'c']);
    final rara = c.busquedasGuardadas.last;
    expect(rara.nombre, 'Con orden raro');
    expect(rara.orden, OrdenNotas.modificadas);
    expect(rara.favoritas, isFalse);
    // El listado completo no se confunde con ninguna.
    expect(c.busquedaAbierta, isNull);
    expect(c.ordenNotas, OrdenNotas.modificadas);
    expect(c.abrirBusquedaGuardada('b'), isFalse);
    expect(c.abrirBusquedaGuardada('c'), isTrue);
    expect(_titulos(c), hasLength(4));
    // Al guardar otra solo se escriben las válidas.
    c.cambiarBusqueda('acta');
    expect(c.guardarBusqueda('Actas'), isNull);
    expect(c.preferencias['busquedas_guardadas'], hasLength(3));
  });

  test('Una búsqueda guardada se escribe y se lee igual', () {
    final guardada = BusquedaGuardada(
      id: 'id-1',
      nombre: 'Reuniones pendientes',
      consulta: 'reunión',
      carpeta: 'Trabajo/Clientes',
      etiqueta: 'pendiente',
      favoritas: true,
      orden: OrdenNotas.creadas,
    );
    final json = jsonDecode(jsonEncode(guardada.aJson()));
    expect(json, {
      'id': 'id-1',
      'nombre': 'Reuniones pendientes',
      'consulta': 'reunión',
      'carpeta': 'Trabajo/Clientes',
      'etiqueta': 'pendiente',
      'favoritas': true,
      'orden': 'creadas',
    });
    final leida = BusquedaGuardada.desdeJson(json)!;
    expect(leida.aJson(), guardada.aJson());
    // Lo que no filtra no se escribe.
    expect(
      BusquedaGuardada(id: 'id-2', nombre: 'Casa', carpeta: 'Casa').aJson(),
      {
        'id': 'id-2',
        'nombre': 'Casa',
        'carpeta': 'Casa',
        'orden': 'modificadas',
      },
    );
    expect(
      BusquedaGuardada.claveDe('  Reunión   de\tEQUIPO '),
      'reunion de equipo',
    );
  });

  test('La copia de seguridad las lleva, como las demás preferencias de '
      'cada espacio, y al restaurar mandan las de este dispositivo', () async {
    final c = await _abrir(RepositorioMemoria()..guardada = _boveda());
    final guardada = _guardarReuniones(c);
    expect(c.crearEspacio('Personal'), isNull);
    final personal = c.espacioActivo;
    c.crearNota(titulo: 'Reunión del club', contenido: '#pendiente');
    c.cambiarBusqueda('club');
    expect(c.guardarBusqueda('Club'), isNull);
    c.cambiarEspacio('');

    final copia = CopiaSeguridad.leer(CopiaSeguridad.crear(c.instantanea));
    expect(copia.boveda.preferencias['busquedas_guardadas'], hasLength(1));
    expect(
      copia.boveda.preferencias['busquedas_guardadas_$personal'],
      hasLength(1),
    );

    // En un dispositivo sin búsquedas guardadas, llegan con la copia.
    final nuevo = await _abrir(RepositorioMemoria());
    await restaurarCopia(nuevo, copia);
    expect(nuevo.busquedasGuardadas.map((g) => g.id), [guardada.id]);
    expect(nuevo.abrirBusquedaGuardada(guardada.id), isTrue);
    expect(_titulos(nuevo), ['Reunión con Ana', 'Reunión de equipo']);
    nuevo.cambiarEspacio(personal);
    expect(nuevo.busquedasGuardadas.map((g) => g.nombre), ['Club']);

    // Donde ya las hay, se conservan las de aquí: la copia no las pisa.
    c.renombrarBusquedaGuardada(guardada.id, 'Pendientes de reunión');
    await restaurarCopia(c, copia);
    expect(c.busquedasGuardadas.map((g) => g.nombre), [
      'Pendientes de reunión',
    ]);
  });
}
