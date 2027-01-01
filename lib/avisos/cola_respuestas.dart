/// Lo que se responde a un aviso con Notekat cerrada espera en un archivo:
/// allí no hay bóveda en la que apuntarlo.
library;

export 'cola_respuestas_web.dart'
    if (dart.library.io) 'cola_respuestas_nativa.dart';
