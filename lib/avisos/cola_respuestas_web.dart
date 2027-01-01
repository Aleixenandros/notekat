/// En la web no hay respuestas sin la página abierta.
abstract final class ColaRespuestas {
  static Future<void> anotar(String respuesta) async {}
  static Future<List<String>> recoger() async => const [];
  static void Function() escuchar(void Function() alLlegar) => () {};
}
