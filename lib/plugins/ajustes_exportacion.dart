enum PapelExportacion { a4, a5, carta }

enum IntensidadMarca { suave, media, intensa }

/// Cómo salen los documentos exportados. Se guardan en las preferencias.
class AjustesExportacion {
  const AjustesExportacion({
    this.marcaAgua = false,
    this.textoMarca = '',
    this.intensidad = IntensidadMarca.suave,
    this.papel = PapelExportacion.a4,
    this.horizontal = false,
    this.titulo = true,
    this.datos = false,
    this.paginas = true,
  });

  final bool marcaAgua;
  final String textoMarca;
  final IntensidadMarca intensidad;
  final PapelExportacion papel;
  final bool horizontal;

  /// Título de la nota al principio del documento.
  final bool titulo;

  /// Carpeta, etiquetas y fecha bajo el título.
  final bool datos;

  /// Pie con el número de página, en PDF.
  final bool paginas;

  static const marcaPredeterminada = 'Notekat';
  static const predeterminados = <String, Object>{
    'exp_marca': false,
    'exp_marca_texto': '',
    'exp_marca_intensidad': 'suave',
    'exp_papel': 'a4',
    'exp_horizontal': false,
    'exp_titulo': true,
    'exp_datos': false,
    'exp_paginas': true,
  };

  /// Texto que se imprime, o nulo si no lleva marca.
  String? get marca {
    if (!marcaAgua) return null;
    final texto = textoMarca.trim();
    return texto.isEmpty ? marcaPredeterminada : texto;
  }

  double get opacidad => switch (intensidad) {
    IntensidadMarca.suave => .08,
    IntensidadMarca.media => .16,
    IntensidadMarca.intensa => .28,
  };

  factory AjustesExportacion.desde(Map<String, dynamic> preferencias) {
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
      intensidad: uno(IntensidadMarca.values, 'exp_marca_intensidad'),
      papel: uno(PapelExportacion.values, 'exp_papel'),
      horizontal: valor('exp_horizontal'),
      titulo: valor('exp_titulo'),
      datos: valor('exp_datos'),
      paginas: valor('exp_paginas'),
    );
  }
}
