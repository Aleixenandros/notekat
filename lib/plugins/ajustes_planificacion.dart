enum VistaPlan { resumen, lista, tablero, gantt, hojaRuta, hitos }

enum EscalaPlan {
  dia(34),
  semana(15),
  mes(5),
  trimestre(2);

  const EscalaPlan(this.pixelesDia);
  final double pixelesDia;
}

/// Preferencias locales del plugin de tareas avanzadas.
class AjustesPlanificacion {
  const AjustesPlanificacion({
    this.vista = VistaPlan.lista,
    this.escala = EscalaPlan.semana,
    this.arrastrarDependientes = true,
    this.rutaCritica = true,
    this.lineaBase = true,
    this.finesDeSemana = true,
  });

  /// Última vista y escala usadas.
  final VistaPlan vista;
  final EscalaPlan escala;
  final bool arrastrarDependientes;
  final bool rutaCritica;
  final bool lineaBase;
  final bool finesDeSemana;

  static const predeterminados = <String, Object>{
    'plan_arrastrar': true,
    'plan_critica': true,
    'plan_base': true,
    'plan_fines': true,
  };

  factory AjustesPlanificacion.desde(Map<String, dynamic> preferencias) {
    bool bandera(String clave) {
      final valor = preferencias[clave];
      return valor is bool ? valor : predeterminados[clave] as bool;
    }

    return AjustesPlanificacion(
      vista:
          VistaPlan.values
              .where((v) => v.name == preferencias['plan_vista'])
              .firstOrNull ??
          VistaPlan.lista,
      escala:
          EscalaPlan.values
              .where((e) => e.name == preferencias['plan_escala'])
              .firstOrNull ??
          EscalaPlan.semana,
      arrastrarDependientes: bandera('plan_arrastrar'),
      rutaCritica: bandera('plan_critica'),
      lineaBase: bandera('plan_base'),
      finesDeSemana: bandera('plan_fines'),
    );
  }
}
