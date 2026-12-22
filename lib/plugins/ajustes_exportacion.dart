import 'dart:typed_data';

import 'imagen_marca.dart';

enum PapelExportacion { a4, a5, carta }

enum TipoMarca { texto, imagen }

/// Parte del ancho de la página que ocupa la imagen.
enum TamanoMarca {
  pequena(.3),
  media(.55),
  grande(.85);

  const TamanoMarca(this.proporcion);
  final double proporcion;
}

enum IntensidadMarca { suave, media, intensa }

/// Cómo salen los documentos exportados. Se guardan en las preferencias.
class AjustesExportacion {
  const AjustesExportacion({
    this.marcaAgua = false,
    this.textoMarca = '',
    this.tipoMarca = TipoMarca.texto,
    this.imagenMarca = '',
    this.tamanoMarca = TamanoMarca.media,
    this.girarMarca = false,
    this.intensidad = IntensidadMarca.suave,
    this.papel = PapelExportacion.a4,
    this.horizontal = false,
    this.titulo = true,
    this.datos = false,
    this.paginas = true,
  });

  final bool marcaAgua;
  final String textoMarca;
  final TipoMarca tipoMarca;

  /// PNG en base 64: la del espacio de las notas, si tiene una propia, o la
  /// general.
  final String imagenMarca;
  final TamanoMarca tamanoMarca;

  /// La imagen en diagonal, como el texto.
  final bool girarMarca;
  final IntensidadMarca intensidad;
  final PapelExportacion papel;
  final bool horizontal;

  /// Título de la nota al principio del documento.
  final bool titulo;

  /// Carpeta, etiquetas y fecha bajo el título.
  final bool datos;

  /// Pie con el número de página, en PDF y Word.
  final bool paginas;

  static const marcaPredeterminada = 'Notekat';
  static const predeterminados = <String, Object>{
    'exp_marca': false,
    'exp_marca_texto': '',
    'exp_marca_tipo': 'texto',
    'exp_marca_imagen': '',
    // La imagen propia de cada espacio (id → PNG en base 64), si la tiene.
    'exp_marca_imagenes': <String, String>{},
    'exp_marca_tamano': 'media',
    'exp_marca_girar': false,
    'exp_marca_intensidad': 'suave',
    'exp_papel': 'a4',
    'exp_horizontal': false,
    'exp_titulo': true,
    'exp_datos': false,
    'exp_paginas': true,
  };

  /// Texto que se imprime, o nulo si no lleva.
  String? get marca {
    if (!marcaAgua || tipoMarca != TipoMarca.texto) return null;
    final texto = textoMarca.trim();
    return texto.isEmpty ? marcaPredeterminada : texto;
  }

  /// Imagen que se imprime, o nula si no lleva o no se ha elegido.
  Uint8List? get imagen => marcaAgua && tipoMarca == TipoMarca.imagen
      ? ImagenMarca.leer(imagenMarca)
      : null;

  double get opacidad => switch (intensidad) {
    IntensidadMarca.suave => .08,
    IntensidadMarca.media => .16,
    IntensidadMarca.intensa => .28,
  };

  /// Las imágenes propias de los espacios que tienen una.
  static Map<String, String> imagenesEspacios(
    Map<String, dynamic> preferencias,
  ) => {
    if (preferencias['exp_marca_imagenes'] case final Map guardadas)
      for (final MapEntry(:key, :value) in guardadas.entries)
        if (key is String && value is String && value.isNotEmpty) key: value,
  };

  /// Con [espacio], la imagen de la marca es la suya si tiene una propia.
  factory AjustesExportacion.desde(
    Map<String, dynamic> preferencias, {
    String? espacio,
  }) {
    T valor<T>(String clave) {
      final guardado = preferencias[clave];
      return guardado is T ? guardado : predeterminados[clave] as T;
    }

    T uno<T extends Enum>(List<T> valores, String clave) =>
        valores.where((v) => v.name == preferencias[clave]).firstOrNull ??
        valores.first;
    return AjustesExportacion(
      marcaAgua: valor('exp_marca'),
      textoMarca: valor('exp_marca_texto'),
      tipoMarca: uno(TipoMarca.values, 'exp_marca_tipo'),
      imagenMarca:
          imagenesEspacios(preferencias)[espacio] ??
          valor<String>('exp_marca_imagen'),
      tamanoMarca:
          TamanoMarca.values
              .where((v) => v.name == preferencias['exp_marca_tamano'])
              .firstOrNull ??
          TamanoMarca.media,
      girarMarca: valor('exp_marca_girar'),
      intensidad: uno(IntensidadMarca.values, 'exp_marca_intensidad'),
      papel: uno(PapelExportacion.values, 'exp_papel'),
      horizontal: valor('exp_horizontal'),
      titulo: valor('exp_titulo'),
      datos: valor('exp_datos'),
      paginas: valor('exp_paginas'),
    );
  }
}
