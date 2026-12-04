import 'importacion.dart';
import 'carpeta_importacion_nativa.dart'
    if (dart.library.js_interop) 'carpeta_importacion_web.dart'
    as plataforma;

/// En la web no hay selector de carpetas: allí se importa un ZIP.
bool get puedeImportarCarpeta => plataforma.puedeImportarCarpeta;

/// Los archivos de la carpeta [ruta] y de sus subcarpetas, salvo los ocultos,
/// con rutas que empiezan por el nombre de la carpeta. No lee ninguno: solo
/// los enumera. Lanza [CarpetaDemasiadoGrande] si hay demasiados.
Future<List<ArchivoOrigen>> archivosDeCarpeta(String ruta) =>
    plataforma.archivosDeCarpeta(ruta);
