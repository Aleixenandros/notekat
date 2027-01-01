/// Aritmética de días naturales. Se trabaja con fechas locales a medianoche y
/// se cuentan en UTC para que el cambio de hora no añada ni quite un día.
abstract final class Dias {
  static DateTime solo(DateTime fecha) {
    final local = fecha.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  static DateTime sumar(DateTime dia, int cantidad) =>
      DateTime(dia.year, dia.month, dia.day + cantidad);

  /// Como [sumar], a la misma hora.
  static DateTime sumarConHora(DateTime momento, int cantidad) => DateTime(
    momento.year,
    momento.month,
    momento.day + cantidad,
    momento.hour,
    momento.minute,
  );

  /// Días que hay que avanzar desde [a] para llegar a [b].
  static int entre(DateTime a, DateTime b) => DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

  static DateTime menor(DateTime a, DateTime b) => a.isBefore(b) ? a : b;
  static DateTime mayor(DateTime a, DateTime b) => a.isAfter(b) ? a : b;

  static bool finDeSemana(DateTime dia) => dia.weekday >= DateTime.saturday;

  /// Mismo día [cantidad] meses después o el último si el mes es más corto.
  static DateTime sumarMeses(DateTime dia, int cantidad) {
    final ultimo = DateTime(dia.year, dia.month + cantidad + 1, 0).day;
    return DateTime(
      dia.year,
      dia.month + cantidad,
      dia.day > ultimo ? ultimo : dia.day,
    );
  }

  static String iso(DateTime dia) =>
      '${dia.year.toString().padLeft(4, '0')}-'
      '${dia.month.toString().padLeft(2, '0')}-'
      '${dia.day.toString().padLeft(2, '0')}';
}

/// Periodo con ambos extremos incluidos.
class Periodo {
  const Periodo(this.inicio, this.fin);
  final DateTime inicio;
  final DateTime fin;
  int get dias => Dias.entre(inicio, fin) + 1;

  Periodo unir(Periodo otro) =>
      Periodo(Dias.menor(inicio, otro.inicio), Dias.mayor(fin, otro.fin));

  @override
  bool operator ==(Object other) =>
      other is Periodo && other.inicio == inicio && other.fin == fin;
  @override
  int get hashCode => Object.hash(inicio, fin);
  @override
  String toString() => '${Dias.iso(inicio)}..${Dias.iso(fin)}';
}
