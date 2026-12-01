import 'almacen_secreto.dart';
import 'credenciales_google.dart';
import 'cuenta_google.dart';

CuentaGoogle crearCuentaEscritorio(
  String idCliente,
  String secreto,
  AlmacenSecreto almacen, {
  List<String> alcances = alcancesGoogleDrive,
  String claveAlmacen = 'google_drive_permiso',
  bool revocar = true,
}) => throw UnsupportedError('La autorización de escritorio no existe en web.');
