import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../aplicacion/adjuntos_sin_uso.dart';
import '../aplicacion/controlador_boveda.dart';
import '../dominio/boveda.dart';
import '../dominio/destino_enlace.dart';
import '../dominio/espacio.dart';
import '../dominio/nota.dart';
import '../idiomas/gestor_idiomas.dart';
import 'copia_por_objetos.dart';
import 'plan_compartido.dart';
import 'transporte.dart';

// Las notas son inmutables: su huella se calcula una sola vez.
final _huellas = Expando<String>();

String huellaNota(Nota nota) => _huellas[nota] ??= sha256
    .convert(utf8.encode(jsonEncode(nota.aJson())))
    .toString();

/// Huella de lo que se comparte con otros dispositivos. No depende del orden.
String huellaCompartida(Boveda boveda, {PlanCompartido? plan}) {
  List<String> orden(Iterable<String> valores) =>
      valores.toSet().toList()..sort();
  final datos = jsonEncode([
    orden(boveda.notas.map((n) => '${n.id} ${huellaNota(n)}')),
    orden(boveda.carpetas),
    orden(
      boveda.espacios
          .where((e) => e.tieneFicha)
          .map(
            (e) => jsonEncode([
              e.id,
              e.nombre,
              e.id == Espacio.idPrincipal ? const [] : orden(e.carpetas),
              // Sin icono ni colores, la huella es la de siempre.
              if (e.icono.isNotEmpty || e.color.isNotEmpty) e.icono,
              if (e.color.isNotEmpty) e.color,
              if (e.coloresCarpetas.isNotEmpty)
                orden(
                  e.coloresCarpetas.entries.map((c) => '${c.key} ${c.value}'),
                ),
            ]),
          ),
    ),
    orden(
      boveda.purgadas.entries.map(
        (e) => '${e.key} ${e.value.toUtc().toIso8601String()}',
      ),
    ),
    orden(boveda.adjuntos.map((a) => a.id)),
    // Sin tareas, la huella es la de siempre.
    if ((plan ?? PlanCompartido.de(boveda)).huella case final huella
        when huella.isNotEmpty)
      huella,
  ]);
  return sha256.convert(utf8.encode(datos)).toString();
}

/// La copia con la que ya se había sincronizado ha desaparecido. Puede ser un
/// recurso de red sin montar: no se repone sin que lo pida el usuario.
class CopiaRemotaAusente implements Exception {
  const CopiaRemotaAusente();
}

class ResultadoMezcla {
  const ResultadoMezcla(this.notas, this.conflictos);
  final List<Nota> notas;

  /// Copias conservadas para revisar, más las notas con un enlace que no se
  /// ha podido reescribir.
  final int conflictos;
}

/// De qué lado es la versión de una nota que queda tras mezclar.
enum _Lado { local, remoto, ambos }

/// La nota, y la sección si la hay, a la que lleva un enlace.
typedef _Destino = ({String id, String? seccion});

/// Las notas como las ve un lado: por identificador y, las activas, por
/// título dentro de su espacio.
class _Vista {
  _Vista(Iterable<Nota> notas) {
    for (final nota in notas) {
      porId[nota.id] = nota;
      // Con títulos repetidos, la primera, como al abrir un enlace.
      if (!nota.eliminada) {
        porTitulo.putIfAbsent((
          nota.espacio,
          nota.titulo.toLowerCase(),
        ), () => nota.id);
      }
    }
  }

  final porId = <String, Nota>{};
  final porTitulo = <(String, String), String>{};

  bool mismosTitulos(_Vista otra) =>
      porTitulo.length == otra.porTitulo.length &&
      porTitulo.entries.every((e) => otra.porTitulo[e.key] == e.value);

  /// A dónde lleva [enlace], escrito en [origen], con los títulos de este
  /// lado.
  _Destino? destino(Nota origen, String enlace) {
    final resuelto = DestinoEnlace.resolver(
      enlace,
      (titulo) =>
          porId[porTitulo[(origen.espacio, titulo.trim().toLowerCase())]],
      origen: origen,
    );
    return resuelto == null
        ? null
        : (id: resuelto.nota.id, seccion: resuelto.seccion);
  }
}

/// La más antigua primero y, a igual fecha, por identificador: el mismo orden
/// en todos los dispositivos.
int _porAntiguedad(Nota una, Nota otra) {
  final orden = una.creadaEl.compareTo(otra.creadaEl);
  return orden != 0 ? orden : una.id.compareTo(otra.id);
}

/// [titulo], o el primero con sufijo que no esté en [ocupados]; lo ocupa.
String _tituloLibre(
  String titulo,
  String espacio,
  Set<(String, String)> ocupados,
) {
  var libre = titulo;
  var sufijo = 2;
  while (!ocupados.add((espacio, libre.toLowerCase()))) {
    libre = '$titulo (${sufijo++})';
  }
  return libre;
}

/// Los títulos son únicos en cada espacio para resolver [[enlaces]] sin
/// ambigüedad. De las notas que coinciden conserva el suyo la más antigua y
/// las demás reciben el primer sufijo que nadie usa: el resultado no depende
/// de qué dispositivo mezcle.
List<Nota> _conTitulosUnicos(Iterable<Nota> notas) {
  final activas = [
    for (final nota in notas)
      if (!nota.eliminada) nota,
  ];
  final ocupados = {
    for (final nota in activas) (nota.espacio, nota.titulo.toLowerCase()),
  };
  if (ocupados.length == activas.length) return notas.toList();
  final vistos = <(String, String)>{};
  final nuevos = <String, String>{};
  for (final nota in activas..sort(_porAntiguedad)) {
    if (vistos.add((nota.espacio, nota.titulo.toLowerCase()))) continue;
    nuevos[nota.id] = _tituloLibre(nota.titulo, nota.espacio, ocupados);
  }
  return [
    for (final nota in notas)
      if (nuevos[nota.id] case final titulo?)
        nota.copiar(titulo: titulo)
      else
        nota,
  ];
}

/// [nota] con cada enlace de [cambios] llevando a su destino, con su sección.
/// Nulo si al terminar alguno no llega a él: un título que no cabe en un
/// enlace.
Nota? _reescribir(Nota nota, Map<String, _Destino> cambios, _Vista alFinal) {
  if (cambios.isEmpty) return nota;
  final textos = {
    for (final MapEntry(:key, value: destino) in cambios.entries)
      key:
          alFinal.porId[destino.id]!.titulo +
          (destino.seccion == null ? '' : '#${destino.seccion}'),
  };
  // Un enlace que no cambia y empieza como uno que sí («Plan#Hoy» es una nota
  // y «Plan» cambia) se queda como está.
  for (final enlace in nota.enlaces) {
    if (!textos.containsKey(enlace.toLowerCase()) &&
        DestinoEnlace.lecturas(enlace)
            .skip(1)
            .any((lectura) => textos.containsKey(lectura.nota.toLowerCase()))) {
      textos[enlace.toLowerCase()] = enlace;
    }
  }
  final escrita = nota.copiar(
    contenido: SintaxisEnlaceInterno.renombrarDestinos(nota.contenido, textos),
  );
  for (final MapEntry(:key, value: destino) in cambios.entries) {
    final texto = textos[key]!;
    if (!escrita.enlaces.contains(texto) ||
        alFinal.destino(escrita, texto)?.id != destino.id) {
      return null;
    }
  }
  return escrita;
}

/// Cada [[enlace]] sigue llevando a la nota a la que llevaba en su
/// dispositivo. Van por título: se mira a qué nota lleva cada uno con los
/// títulos del lado del que viene su nota y se reescribe el que, con los de
/// la mezcla, ya no llegue a ella. Alias, secciones y código no cambian.
///
/// Una nota igual en los dos lados puede llevar a una distinta en cada uno:
/// los dos han creado «Plan» sin sincronizar. Si solo un lado trae novedades,
/// vale su lectura. Si las traen los dos no se sabe cuál se quería: el enlace
/// queda en la más antigua y la otra lectura, en una copia en conflicto para
/// revisarla. Devuelve también cuántos quedan por revisar.
({List<Nota> notas, int conflictos}) _conservarDestinos(
  List<Nota> notas,
  Map<String, _Lado> lados,
  List<Nota> locales,
  List<Nota> remotas,
  Map<String, String> base,
) {
  final aqui = _Vista(locales);
  final alli = _Vista(remotas);
  final alFinal = _Vista(notas);
  // Con los mismos títulos en todas partes, ningún enlace ha cambiado.
  if (aqui.mismosTitulos(alFinal) && alli.mismosTitulos(alFinal)) {
    return (notas: notas, conflictos: 0);
  }
  bool cambiada(Nota? nota) =>
      nota != null && huellaNota(nota) != base[nota.id];
  final ocupados = {...alFinal.porTitulo.keys};
  final resultado = <Nota>[];
  final copias = <Nota>[];
  var conflictos = 0;
  for (final nota in notas) {
    final lado = lados[nota.id];
    // Solo cuenta un destino que siga activo en el espacio de la nota: como
    // en un solo dispositivo, el enlace a una nota eliminada sigue al título.
    _Destino? vigente(_Destino? destino) {
      final hallada = alFinal.porId[destino?.id];
      return hallada != null &&
              !hallada.eliminada &&
              hallada.espacio == nota.espacio
          ? destino
          : null;
    }

    final cambios = <String, _Destino>{};
    final otraLectura = <String, _Destino>{};
    var dudosa = false;
    for (final enlace in nota.enlaces) {
      final local = lado == _Lado.remoto
          ? null
          : vigente(aqui.destino(nota, enlace));
      final remoto = lado == _Lado.local
          ? null
          : vigente(alli.destino(nota, enlace));
      var destino = local ?? remoto;
      var otro = destino;
      if (lado == _Lado.ambos && local?.id != remoto?.id) {
        // Sin cambios desde la última sincronización, un lado no dice nada
        // que el otro no supiera ya: vale la lectura del que trae novedades.
        bool novedades(_Vista vista) =>
            cambiada(vista.porId[nota.id]) ||
            cambiada(vista.porId[local?.id]) ||
            cambiada(vista.porId[remoto?.id]);
        final deAqui = novedades(aqui);
        if (deAqui != novedades(alli)) {
          destino = otro = deAqui ? local : remoto;
        } else if (local != null && remoto != null) {
          final antes =
              _porAntiguedad(
                alFinal.porId[local.id]!,
                alFinal.porId[remoto.id]!,
              ) <
              0;
          destino = antes ? local : remoto;
          otro = antes ? remoto : local;
          dudosa = true;
        }
      }
      if (destino == null || otro == null) continue;
      final ahora = alFinal.destino(nota, enlace)?.id;
      final clave = enlace.toLowerCase();
      if (destino.id != ahora) cambios[clave] ??= destino;
      if (otro.id != ahora) otraLectura[clave] ??= otro;
    }
    final escrita = _reescribir(nota, cambios, alFinal);
    // Sin forma de escribir el enlace, el texto se queda como estaba.
    if (escrita == null) conflictos++;
    resultado.add(escrita ?? nota);
    if (!dudosa || nota.eliminada) continue;
    final otra = _reescribir(nota, otraLectura, alFinal);
    if (otra == null || otra.contenido == resultado.last.contenido) continue;
    // Como las demás copias en conflicto: por la huella de la otra versión.
    final huella = huellaNota(otra);
    final id = '${nota.id}-${huella.substring(0, 12)}';
    if (alFinal.porId.containsKey(id)) continue;
    copias.add(
      Nota.desdeJson({
        ...otra.aJson(),
        'id': id,
        'title': _tituloLibre(
          '${nota.titulo} (conflicto ${huella.substring(0, 6)})',
          nota.espacio,
          ocupados,
        ),
      }),
    );
    conflictos++;
  }
  return (notas: [...resultado, ...copias], conflictos: conflictos);
}

/// Mezcla de tres versiones. Conserva ambas notas si los dos dispositivos
/// cambiaron el mismo documento desde la última sincronización. Deja títulos
/// únicos en cada espacio y cada enlace llevando a la nota a la que llevaba.
ResultadoMezcla mezclarNotas(
  List<Nota> locales,
  List<Nota> remotas,
  Map<String, String> base,
) {
  final resultado = {for (final nota in locales) nota.id: nota};
  // Los enlaces de cada nota se leen con los títulos del lado del que viene.
  final lados = {for (final nota in locales) nota.id: _Lado.local};
  var conflictos = 0;
  for (final remota in remotas) {
    final local = resultado[remota.id];
    if (local == null) {
      resultado[remota.id] = remota;
      lados[remota.id] = _Lado.remoto;
      continue;
    }
    final huellaLocal = huellaNota(local);
    final huellaRemota = huellaNota(remota);
    if (huellaLocal == huellaRemota) {
      if (lados[remota.id] == _Lado.local) lados[remota.id] = _Lado.ambos;
      continue;
    }
    if (huellaRemota == base[local.id]) continue;
    if (huellaLocal == base[local.id]) {
      resultado[remota.id] = remota;
      lados[remota.id] = _Lado.remoto;
      continue;
    }
    // Los dos cambios dejan lo mismo, por ejemplo el mismo conflicto resuelto
    // en dos dispositivos: no hay ninguna versión que conservar aparte.
    if (_mismoContenido(local, remota)) {
      if (remota.modificadaEl.isAfter(local.modificadaEl)) {
        resultado[remota.id] = remota;
      }
      if (lados[remota.id] == _Lado.local) lados[remota.id] = _Lado.ambos;
      continue;
    }
    final idConflicto = '${remota.id}-${huellaRemota.substring(0, 12)}';
    if (!resultado.containsKey(idConflicto)) {
      resultado[idConflicto] = Nota.desdeJson({
        ...remota.aJson(),
        'id': idConflicto,
        'title': '${remota.titulo} (conflicto ${huellaRemota.substring(0, 6)})',
        'isDeleted': false,
      });
      lados[idConflicto] = _Lado.remoto;
      conflictos++;
    }
  }
  final enlazadas = _conservarDestinos(
    _conTitulosUnicos(resultado.values),
    lados,
    locales,
    remotas,
    base,
  );
  return ResultadoMezcla(enlazadas.notas, conflictos + enlazadas.conflictos);
}

/// Lo que se sabe de una nota de la copia que no se ha descargado porque
/// allí no ha cambiado desde la última sincronización: su huella y, si estaba
/// activa, el [titulo] y el espacio que tenía entonces. Ocupa su lugar en la
/// mezcla, que se queda con la de aquí, para que los enlaces escritos en
/// otros dispositivos se lean con el título de la copia y no con el de aquí.
Nota _testigo(Nota propia, String huella, Object? titulo) {
  final testigo = switch (titulo) {
    [final String suyo, final String espacio] => propia.copiar(
      titulo: suyo,
      espacio: espacio,
      eliminada: false,
    ),
    // Sin título conocido no es el destino de ningún enlace.
    _ => propia.copiar(eliminada: true),
  };
  _huellas[testigo] = huella;
  return testigo;
}

/// Iguales salvo por la fecha de modificación.
bool _mismoContenido(Nota una, Nota otra) {
  String sinFecha(Nota nota) => jsonEncode(nota.aJson()..remove('updatedAt'));
  return sinFecha(una) == sinFecha(otra);
}

/// Descarta las notas eliminadas definitivamente en algún dispositivo. Se
/// conserva la que se haya modificado sin sincronizar: nadie la ha descartado.
List<Nota> _sinPurgadas(
  List<Nota> notas,
  Map<String, DateTime> purgadas,
  Map<String, String> base,
) => [
  for (final nota in notas)
    if (!purgadas.containsKey(nota.id) ||
        (base.containsKey(nota.id)
            ? huellaNota(nota) != base[nota.id]
            : nota.modificadaEl.isAfter(purgadas[nota.id]!)))
      nota,
];

/// Una nota conservada o recuperada deja de estar eliminada.
Map<String, DateTime> _unirPurgadas(
  Map<String, DateTime> unas,
  Map<String, DateTime> otras,
) {
  final resultado = {...unas};
  for (final entrada in otras.entries) {
    final actual = resultado[entrada.key];
    if (actual == null || entrada.value.isAfter(actual)) {
      resultado[entrada.key] = entrada.value;
    }
  }
  return resultado;
}

class ServicioSincronizacion {
  bool _ocupado = false;

  static String claveBase(String destino) =>
      'base_sincronizacion_${sha256.convert(utf8.encode(destino))}';

  /// Una carpeta previamente compartida desaparece si se elimina en un lado.
  /// Las notas conservadas o en conflicto vuelven a aportar su carpeta.
  List<String> _mezclarCarpetas(
    List<String> locales,
    List<String> remotas,
    List<String> base,
    Iterable<Nota> notas,
  ) => {
    for (final carpeta in {...locales, ...remotas})
      if (!base.contains(carpeta) ||
          (locales.contains(carpeta) && remotas.contains(carpeta)))
        carpeta,
    ...notas.map((nota) => nota.carpeta).where((carpeta) => carpeta.isNotEmpty),
  }.toList()..sort();

  /// Igual que las carpetas: un espacio compartido desaparece si se elimina en
  /// un lado, salvo que todavía contenga notas. El nombre local manda solo si
  /// ha cambiado desde la última sincronización.
  List<Espacio> _mezclarEspacios(
    List<Espacio> locales,
    List<Espacio> remotos,
    List<Espacio> base,
    List<Nota> notas,
  ) {
    final local = {for (final espacio in locales) espacio.id: espacio};
    final remoto = {for (final espacio in remotos) espacio.id: espacio};
    final anterior = {for (final espacio in base) espacio.id: espacio};
    final usados = notas.map((nota) => nota.espacio).toSet();
    return [
      for (final id in {...local.keys, ...remoto.keys})
        if (id == Espacio.idPrincipal ||
            usados.contains(id) ||
            !anterior.containsKey(id) ||
            (local.containsKey(id) && remoto.containsKey(id)))
          Espacio(
            id: id,
            nombre: switch ((local[id]?.nombre, remoto[id]?.nombre)) {
              (final l?, final r?) when l != r =>
                l.isEmpty || (r.isNotEmpty && l == anterior[id]?.nombre)
                    ? r
                    : l,
              (final l, final r) => l ?? r ?? id,
            },
            // Una versión anterior lo omite: un icono ausente nunca manda.
            icono: switch ((local[id]?.icono ?? '', remoto[id]?.icono ?? '')) {
              ('', final r) => r,
              (final l, '') => l,
              (final l, final r) => l == anterior[id]?.icono ? r : l,
            },
            color: _mezclarValor(
              local[id]?.color ?? '',
              remoto[id]?.color ?? '',
              anterior[id]?.color ?? '',
            ),
            coloresCarpetas: _mezclarColores(
              local[id]?.coloresCarpetas ?? const {},
              remoto[id]?.coloresCarpetas ?? const {},
              anterior[id]?.coloresCarpetas ?? const {},
            ),
            carpetas: _mezclarCarpetas(
              local[id]?.carpetas ?? const [],
              remoto[id]?.carpetas ?? const [],
              anterior[id]?.carpetas ?? const [],
              notas.where((nota) => nota.espacio == id),
            ),
          ),
    ];
  }

  /// Manda el lado que ha cambiado desde la última sincronización; si han
  /// cambiado los dos, este dispositivo. Como con el icono, un valor ausente
  /// nunca manda: quitar un color se guarda como [Espacio.sinColor].
  String _mezclarValor(String local, String remoto, String base) =>
      switch ((local, remoto)) {
        ('', final r) => r,
        (final l, '') => l,
        (final l, final r) => l == base ? r : l,
      };

  Map<String, String> _mezclarColores(
    Map<String, String> locales,
    Map<String, String> remotos,
    Map<String, String> base,
  ) => {
    for (final ruta in {...locales.keys, ...remotos.keys})
      if (_mezclarValor(
            locales[ruta] ?? '',
            remotos[ruta] ?? '',
            base[ruta] ?? '',
          )
          case final color)
        ruta: color,
  };

  Espacio? _principal(List<Espacio> espacios) =>
      espacios.where((e) => e.id == Espacio.idPrincipal).firstOrNull;

  List<Espacio> _conPrincipal(List<String> carpetas, List<Espacio> espacios) =>
      [
        Espacio(
          id: Espacio.idPrincipal,
          nombre: _principal(espacios)?.nombre ?? '',
          icono: _principal(espacios)?.icono ?? '',
          color: _principal(espacios)?.color ?? '',
          coloresCarpetas: _principal(espacios)?.coloresCarpetas ?? const {},
          carpetas: carpetas,
        ),
        ...espacios.where((e) => e.id != Espacio.idPrincipal),
      ];

  List<String> _principales(List<Espacio> espacios) =>
      espacios.firstWhere((e) => e.id == Espacio.idPrincipal).carpetas;

  List<Espacio> _compartibles(List<Espacio> espacios) => [
    for (final espacio in espacios)
      if (espacio.tieneFicha) espacio,
  ];

  /// Devuelve los conflictos conservados. Con [automatica] no descarga nada si
  /// ni este dispositivo ni el destino han cambiado, y no estrena el destino.
  Future<int> sincronizar(
    ControladorBoveda controlador,
    TransporteSincronizacion transporte,
    String destino, {
    bool automatica = false,
  }) async {
    if (_ocupado) throw StateError('Ya hay una sincronización en curso.');
    // Sus notas parecerían no existir, y las recibidas no se podrían guardar.
    if (controlador.hayEspaciosNoDisponibles) {
      transporte.cerrar();
      throw FormatException(
        t(
          'La carpeta de un espacio no está disponible. Conéctala para sincronizar.',
        ),
      );
    }
    _ocupado = true;
    try {
      final clave = claveBase(destino);
      final claveHuella = 'huella_$clave';
      final claveVersion = 'version_$clave';
      final versionConocida = controlador.preferencias[claveVersion];
      if (automatica &&
          versionConocida != null &&
          controlador.preferencias[claveHuella] ==
              huellaCompartida(controlador.instantanea) &&
          await transporte.version() == versionConocida) {
        return 0;
      }
      final documento = await transporte.leer();
      if (automatica && documento.contenido == null) {
        throw const CopiaRemotaAusente();
      }
      final recibido = documento.contenido == null
          ? null
          : Map<String, dynamic>.from(jsonDecode(documento.contenido!) as Map);
      // Con un destino que guarda objetos, cada nota y cada adjunto van
      // aparte y solo viaja lo que cambia (AUD-20).
      final objetos = transporte is ObjetosSincronizacion
          ? transporte as ObjetosSincronizacion
          : null;
      final base = Map<String, String>.from(
        controlador.preferencias[clave] as Map? ?? {},
      );
      final CopiaLeida? leida;
      if (recibido != null && CopiaPorObjetos.es(recibido)) {
        if (objetos == null) throw const CopiaRemotaDanada();
        leida = await CopiaPorObjetos.leer(
          recibido,
          objetos,
          notasLocales: controlador.todasLasNotas,
          adjuntosLocales: controlador.adjuntos,
          omitir: controlador.adjuntosLiberados,
          base: base,
        );
      } else {
        leida = null;
      }
      final remoto = recibido == null
          ? const Boveda(notas: [])
          : leida?.boveda ??
                // Las tareas se comparten aparte, en «plan».
                Boveda.desdeJson(recibido..['tareas'] = const []);
      final planRemoto = PlanCompartido.desdeJson(recibido?['plan']);
      final planAnterior = PlanCompartido.de(controlador.instantanea);
      final clavePlan = 'plan_$clave';
      final inicio = DateTime.now();
      final anteriores = controlador.todasLasNotas;
      final espaciosAnteriores = controlador.espacios;
      final claveCarpetas = 'carpetas_$clave';
      final claveEspacios = 'espacios_$clave';
      final claveTitulos = 'titulos_$clave';
      final eliminadas = _unirPurgadas(controlador.purgadas, remoto.purgadas);
      final locales = _sinPurgadas(anteriores, eliminadas, base);
      final propias = {for (final nota in locales) nota.id};
      final sinLeer = leida?.sinLeer ?? const <String>{};
      final titulos = controlador.preferencias[claveTitulos] as Map?;
      final mezcla = mezclarNotas(locales, [
        for (final nota in _sinPurgadas(remoto.notas, eliminadas, base))
          if (sinLeer.contains(nota.id) && propias.contains(nota.id))
            _testigo(nota, base[nota.id]!, titulos?[nota.id])
          else
            nota,
      ], base);
      final conservadas = mezcla.notas.map((nota) => nota.id).toSet();
      eliminadas.removeWhere((id, _) => conservadas.contains(id));
      // La base conserva las carpetas del principal en su clave de siempre.
      final espacios = _mezclarEspacios(
        espaciosAnteriores,
        _conPrincipal(remoto.carpetas, remoto.espacios),
        _conPrincipal(
          List<String>.from(
            controlador.preferencias[claveCarpetas] as List? ?? [],
          ),
          [
            for (final dato
                in controlador.preferencias[claveEspacios] as List? ?? [])
              Espacio.desdeJson(Map<String, dynamic>.from(dato as Map)),
          ],
        ),
        mezcla.notas,
      );
      final plan = mezclarPlanes(
        planAnterior,
        planRemoto,
        PlanCompartido.desdeJson(controlador.preferencias[clavePlan]),
        espacios: {for (final espacio in espacios) espacio.id},
      );
      // La copia compartida conserva todos los adjuntos: otro dispositivo
      // puede seguir usándolos. Los liberados aquí no vuelven a este salvo que
      // una nota los mencione de nuevo.
      final adjuntos = {
        for (final adjunto in [...controlador.adjuntos, ...remoto.adjuntos])
          adjunto.id: adjunto,
      }.values.toList();
      ControladorBoveda.validarTamanoAdjuntos(adjuntos);
      final compartida = Boveda(
        notas: mezcla.notas,
        carpetas: _principales(espacios),
        espacios: _compartibles(espacios),
        purgadas: eliminadas,
        adjuntos: adjuntos,
      );
      // Lo que queda aquí si nada cambia durante el envío.
      final aqui = Boveda(
        notas: compartida.notas,
        carpetas: compartida.carpetas,
        espacios: compartida.espacios,
        purgadas: compartida.purgadas,
        adjuntos: adjuntosRecibidos(
          locales: controlador.adjuntos,
          remotos: remoto.adjuntos,
          liberados: controlador.adjuntosLiberados,
          notas: mezcla.notas,
        ),
      );
      // Escribir remotamente antes de aplicar; un 412 no modifica la bóveda local.
      // Si el destino ya contiene lo mismo no se vuelve a subir.
      // Una copia en el formato anterior se convierte aunque no cambie nada.
      final huella = huellaCompartida(compartida, plan: plan.plan);
      final version =
          documento.contenido != null &&
              huella == huellaCompartida(remoto, plan: planRemoto) &&
              (objetos == null || (leida != null && !leida.escribir))
          ? documento.version
          : objetos != null
          ? await CopiaPorObjetos.escribir(
              transporte,
              objetos,
              compartida: compartida,
              plan: plan.plan,
              versionAnterior: documento.version,
              anterior: leida,
            )
          : await transporte.escribir(
              jsonEncode({
                ...compartida.aJson(),
                if (!plan.plan.vacio) 'plan': plan.plan.aJson(),
              }),
              documento.version,
            );
      // A mano se comprueba también que no falte ningún objeto en la copia.
      // Es una red de seguridad: si falla, la sincronización ya está hecha.
      if (!automatica && objetos != null) {
        try {
          await repararObjetos(objetos, compartida);
        } catch (_) {
          // Se volverá a intentar en la próxima sincronización manual.
        }
      }
      // Conservar también las ediciones realizadas mientras se enviaban los datos.
      final huellasAnteriores = {
        for (final nota in anteriores) nota.id: huellaNota(nota),
      };
      // Incluye lo eliminado mientras se enviaban los datos.
      final eliminadasDespues = {
        ...eliminadas,
        for (final entrada in controlador.purgadas.entries)
          if (controlador.notaPorId(entrada.key) == null &&
              (anteriores.any((nota) => nota.id == entrada.key) ||
                  !conservadas.contains(entrada.key)))
            entrada.key: entrada.value,
      };
      final posteriores = mezclarNotas(
        _sinPurgadas(
          controlador.todasLasNotas,
          eliminadasDespues,
          huellasAnteriores,
        ),
        _sinPurgadas(mezcla.notas, eliminadasDespues, huellasAnteriores),
        huellasAnteriores,
      );
      eliminadasDespues.removeWhere(
        (id, _) => posteriores.notas.any((nota) => nota.id == id),
      );
      final espaciosPosteriores = _mezclarEspacios(
        controlador.espacios,
        espacios,
        espaciosAnteriores,
        posteriores.notas,
      );
      final planPosterior = mezclarPlanes(
        PlanCompartido.de(controlador.instantanea),
        plan.plan,
        planAnterior,
        espacios: {for (final espacio in espaciosPosteriores) espacio.id},
      );
      final recibidos = adjuntosRecibidos(
        locales: controlador.adjuntos,
        remotos: adjuntos,
        liberados: controlador.adjuntosLiberados,
        notas: posteriores.notas,
      );
      final resultado = Boveda(
        notas: posteriores.notas,
        carpetas: _principales(espaciosPosteriores),
        espacios: _compartibles(espaciosPosteriores),
        purgadas: eliminadasDespues,
        adjuntos: recibidos,
      );
      if (huellaCompartida(resultado, plan: planPosterior.plan) !=
          huellaCompartida(controlador.instantanea)) {
        controlador.aplicarSincronizacion(
          posteriores.notas,
          _principales(espaciosPosteriores),
          adjuntos: recibidos,
          espacios: espaciosPosteriores,
          purgadas: eliminadasDespues,
          plan: planPosterior.plan,
        );
      }
      // Todo de una vez: un solo aviso a la interfaz y un solo guardado.
      controlador.configurarVarias({
        claveCarpetas: _principales(espacios),
        claveEspacios: _compartibles(espacios)
            .map((espacio) => espacio.aJson())
            .toList(),
        clave: {for (final nota in mezcla.notas) nota.id: huellaNota(nota)},
        // El título con el que queda cada nota en la copia: la próxima vez no
        // se descargan las que allí no hayan cambiado.
        claveTitulos: {
          for (final nota in mezcla.notas)
            if (!nota.eliminada) nota.id: [nota.titulo, nota.espacio],
        },
        clavePlan: plan.plan.aJson(),
        // Se compara con este dispositivo, que puede no tener los liberados.
        claveHuella: huellaCompartida(aqui, plan: plan.plan),
        claveVersion: version,
        // La hora de inicio: lo escrito durante el envío sigue pendiente.
        'ultima_sincronizacion': inicio.toIso8601String(),
      });
      await controlador.guardarPendientes();
      if (controlador.estadoGuardado == EstadoGuardado.error) {
        throw StateError(
          'La copia remota está guardada, pero ha fallado el almacenamiento local.',
        );
      }
      return mezcla.conflictos +
          posteriores.conflictos +
          plan.conflictos +
          planPosterior.conflictos;
    } finally {
      _ocupado = false;
      transporte.cerrar();
    }
  }
}
