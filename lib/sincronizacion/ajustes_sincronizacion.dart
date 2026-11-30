import '../aplicacion/controlador_boveda.dart';

/// Parámetros de la sincronización con sus valores de fábrica. Se guardan en
/// las preferencias locales y no se comparten entre dispositivos.
class AjustesSincronizacion {
  const AjustesSincronizacion(this._controlador);
  final ControladorBoveda _controlador;

  static const predeterminados = <String, Object>{
    'sinc_automatica': true,
    'sinc_al_abrir': true,
    'sinc_tras_cambios': true,
    'sinc_espera': 30,
    'sinc_intervalo': 5,
    'sinc_al_cerrar': true,
    'sinc_recordar': true,
  };

  /// Segundos sin cambios antes de sincronizar.
  static const esperas = [10, 30, 60, 300];

  /// Minutos entre comprobaciones; cero no comprueba.
  static const intervalos = [0, 1, 5, 15, 30, 60];

  bool _si(String clave) =>
      (_controlador.preferencias[clave] as bool?) ??
      predeterminados[clave]! as bool;
  int _numero(String clave, List<int> admitidos) {
    final valor = _controlador.preferencias[clave];
    return admitidos.contains(valor)
        ? valor as int
        : predeterminados[clave]! as int;
  }

  bool get automatica => _si('sinc_automatica');
  bool get alAbrir => _si('sinc_al_abrir');
  bool get trasCambios => _si('sinc_tras_cambios');
  bool get alCerrar => _si('sinc_al_cerrar');
  bool get recordarAcceso => _si('sinc_recordar');
  Duration get espera => Duration(seconds: _numero('sinc_espera', esperas));
  Duration get intervalo =>
      Duration(minutes: _numero('sinc_intervalo', intervalos));

  bool get sonPredeterminados => predeterminados.entries.every(
    (e) => (_controlador.preferencias[e.key] ?? e.value) == e.value,
  );
}
