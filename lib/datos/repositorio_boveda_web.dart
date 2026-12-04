import 'package:idb_shim/idb_browser.dart';

import 'canal_pestanas_web.dart';
import 'repositorio_boveda.dart';
import 'repositorio_boveda_indexeddb.dart';
import 'ubicacion_boveda.dart';

export 'repositorio_boveda_indexeddb.dart' show RepositorioBovedaWeb;

Future<RepositorioBoveda> crearAlmacenamiento(
  void Function(UbicacionBoveda?) alConocerUbicacion,
) async {
  alConocerUbicacion(null);
  // Nunca sustituir silenciosamente el almacenamiento persistente por memoria.
  final baseDatos = await abrirBaseDatosBoveda(idbFactoryWeb);
  // Las demás pestañas se enteran al momento de que ya no pueden escribir.
  return RepositorioBovedaWeb(
    baseDatos,
    canal: CanalPestanasWeb.abrir('notekat-boveda'),
  );
}
