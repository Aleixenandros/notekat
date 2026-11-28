/// Contenido que tuvo una nota antes de una modificación.
class VersionNota {
  const VersionNota({
    required this.fecha,
    required this.titulo,
    required this.contenido,
  });

  /// Versiones que se conservan de cada nota.
  static const maximo = 10;

  final DateTime fecha;
  final String titulo;
  final String contenido;

  Map<String, Object?> aJson() => {
    'date': fecha.toIso8601String(),
    'title': titulo,
    'content': contenido,
  };

  factory VersionNota.desdeJson(Map<String, dynamic> json) => VersionNota(
    fecha: DateTime.parse(json['date'] as String),
    titulo: json['title'] as String,
    contenido: json['content'] as String,
  );

  /// De la más reciente a la más antigua.
  static List<VersionNota> lista(List<dynamic> json) => [
    for (final dato in json.take(maximo))
      VersionNota.desdeJson(Map<String, dynamic>.from(dato as Map)),
  ];
}
