import 'package:notekat/avisos/aviso.dart';
import 'package:notekat/avisos/canal_avisos.dart';

/// Un sistema de mentira que recuerda lo que se le pide.
class CanalAvisosMemoria implements CanalAvisos {
  CanalAvisosMemoria({this.programa = true});

  @override
  final bool programa;
  PermisoAvisos actual = PermisoAvisos.denegado;
  int inicios = 0;
  int peticiones = 0;
  final programados = <int, Aviso>{};
  final textos = <int, TextosAviso>{};
  final mostrados = <Aviso>[];
  final retirados = <int>[];
  List<RespuestaAviso> pendientes = [];
  void Function(RespuestaAviso)? responder;

  @override
  Future<bool> iniciar(void Function(RespuestaAviso) alResponder) async {
    inicios++;
    responder = alResponder;
    return true;
  }

  @override
  Future<PermisoAvisos> permiso() async => actual;
  @override
  Future<PermisoAvisos> pedirPermiso() async {
    peticiones++;
    return actual = PermisoAvisos.concedido;
  }

  @override
  Future<PermisoAvisos> pedirHoraExacta() async =>
      actual = PermisoAvisos.concedido;
  @override
  bool get abreAjustes => true;
  @override
  Future<void> abrirAjustes() async {}
  @override
  Future<void> programar(Aviso aviso, TextosAviso textos) async {
    programados[aviso.numero] = aviso;
    this.textos[aviso.numero] = textos;
  }

  @override
  Future<void> mostrar(Aviso aviso, TextosAviso textos) async =>
      mostrados.add(aviso);
  @override
  Future<void> retirar(int numero) async {
    programados.remove(numero);
    retirados.add(numero);
  }

  @override
  Future<void> retirarProgramados() async => programados.clear();
  @override
  Future<List<RespuestaAviso>> respuestasPendientes() async {
    final respuestas = pendientes;
    pendientes = [];
    return respuestas;
  }

  @override
  void cerrar() {}
}
