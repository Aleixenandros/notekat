import '../datos/repositorio_boveda.dart';
import '../dominio/nota.dart';
import 'archivo_nota_nativo.dart'
    if (dart.library.js_interop) 'archivo_nota_web.dart'
    as plataforma;

/// Solo en escritorio la nota es un archivo que se puede enseñar: en móvil
/// vive dentro de la aplicación y en la web, en el navegador.
bool get puedeMostrarArchivo => plataforma.puedeMostrarArchivo;

/// Ruta del archivo Markdown de [nota], o nula si no se guarda en uno.
String? rutaArchivoNota(RepositorioBoveda repositorio, Nota nota) =>
    plataforma.rutaArchivoNota(repositorio, nota);

/// Abre el gestor de archivos en la carpeta de [ruta], con el archivo elegido
/// donde el sistema lo permite. Devuelve falso si no se ha podido.
Future<bool> mostrarEnCarpeta(String ruta) => plataforma.mostrarEnCarpeta(ruta);
