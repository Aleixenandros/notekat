/// Preferencias locales del plugin de índice de casillas Markdown.
class AjustesCasillas {
  const AjustesCasillas({
    this.mostrarCompletadas = false,
    this.agruparPorNota = true,
  });

  /// Si la vista se abre mostrando también las casillas ya marcadas.
  final bool mostrarCompletadas;

  /// Si las casillas se agrupan bajo el título de su nota.
  final bool agruparPorNota;

  static const predeterminados = <String, Object>{
    'cas_completadas': false,
    'cas_agrupar': true,
  };

  factory AjustesCasillas.desde(Map<String, dynamic> preferencias) {
    bool bandera(String clave) {
      final valor = preferencias[clave];
      return valor is bool ? valor : predeterminados[clave] as bool;
    }

    return AjustesCasillas(
      mostrarCompletadas: bandera('cas_completadas'),
      agruparPorNota: bandera('cas_agrupar'),
    );
  }
}
