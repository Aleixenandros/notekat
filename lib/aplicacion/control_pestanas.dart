import '../datos/control_escritura.dart';
import 'controlador_boveda.dart';

/// El permiso de escritura compartido entre pestañas, si el almacenamiento lo
/// tiene. En las plataformas nativas no hay.
ControlEscritura? controlEscrituraDe(ControladorBoveda controlador) {
  final repositorio = controlador.repositorio;
  return repositorio is ControlEscritura
      ? repositorio as ControlEscritura
      : null;
}

/// La pestaña en solo lectura pasa a ser la que escribe: lo que no pudo
/// guardar queda apartado como copia, lee la bóveda vigente, que ya incluye
/// esas copias, y la guarda. Las demás pestañas pierden el permiso.
Future<void> tomarControlPestana(ControladorBoveda controlador) async {
  final control = controlEscrituraDe(controlador);
  if (control == null) return;
  // Lo pendiente se intenta guardar; sin permiso, queda apartado.
  await controlador.guardarPendientes();
  await control.tomarControl(controlador.instantanea);
  await controlador.inicializar();
  final error = controlador.errorLectura;
  if (error != null) throw StateError(error);
  await controlador.guardarPendientes();
}
