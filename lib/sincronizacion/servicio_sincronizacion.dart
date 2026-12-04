import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../aplicacion/adjuntos_sin_uso.dart';
import '../aplicacion/controlador_boveda.dart';
import '../dominio/boveda.dart';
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
  final int conflictos;
}

/// Mezcla de tres versiones. Conserva ambas notas si los dos dispositivos
/// cambiaron el mismo documento desde la última sincronización.
ResultadoMezcla mezclarNotas(
  List<Nota> locales,
  List<Nota> remotas,
  Map<String, String> base,
) {
  final resultado = {for (final nota in locales) nota.id: nota};
  var conflictos = 0;
  for (final remota in remotas) {
    final local = resultado[remota.id];
    if (local == null) {
      resultado[remota.id] = remota;
      continue;
    }
    final huellaLocal = huellaNota(local);
    final huellaRemota = huellaNota(remota);
    if (huellaLocal == huellaRemota || huellaRemota == base[local.id]) continue;
    if (huellaLocal == base[local.id]) {
      resultado[remota.id] = remota;
      continue;
    }
    // Los dos cambios dejan lo mismo, por ejemplo el mismo conflicto resuelto
    // en dos dispositivos: no hay ninguna versión que conservar aparte.
    if (_mismoContenido(local, remota)) {
      if (remota.modificadaEl.isAfter(local.modificadaEl)) {
        resultado[remota.id] = remota;
      }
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
      conflictos++;
    }
  }
  // Los títulos son únicos en cada espacio para resolver [[enlaces]] sin ambigüedad.
  final titulos = <(String, String)>{};
  final notas = resultado.values.map((nota) {
    if (nota.eliminada) return nota;
    var titulo = nota.titulo;
    var sufijo = 2;
    while (titulos.contains((nota.espacio, titulo.toLowerCase()))) {
      titulo = '${nota.titulo} (${sufijo++})';
    }
    titulos.add((nota.espacio, titulo.toLowerCase()));
    return titulo == nota.titulo ? nota : nota.copiar(titulo: titulo);
  }).toList();
  return ResultadoMezcla(notas, conflictos);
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

/// Paso de una sincronización en curso, para contarlo en la interfaz.
enum FaseSincronizacion {
  /// Se mira si este dispositivo o el destino han cambiado.
  comprobando,

  /// Se lee la copia compartida y las notas que han cambiado en ella.
  recibiendo,

  /// Se escriben en el destino las notas que han cambiado aquí.
  enviando,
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
    void Function(FaseSincronizacion fase)? alAvanzar,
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
      alAvanzar?.call(FaseSincronizacion.comprobando);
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
      alAvanzar?.call(FaseSincronizacion.recibiendo);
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
      final eliminadas = _unirPurgadas(controlador.purgadas, remoto.purgadas);
      final mezcla = mezclarNotas(
        _sinPurgadas(anteriores, eliminadas, base),
        _sinPurgadas(remoto.notas, eliminadas, base),
        base,
      );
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
      final igual =
          documento.contenido != null &&
          huella == huellaCompartida(remoto, plan: planRemoto) &&
          (objetos == null || (leida != null && !leida.escribir));
      if (!igual) alAvanzar?.call(FaseSincronizacion.enviando);
      final version = igual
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
