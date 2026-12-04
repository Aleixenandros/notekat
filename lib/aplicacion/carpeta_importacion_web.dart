import 'importacion.dart';

bool get puedeImportarCarpeta => false;

Future<List<ArchivoOrigen>> archivosDeCarpeta(String ruta) =>
    throw UnsupportedError('La web no permite leer carpetas.');
