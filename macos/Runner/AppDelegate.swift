import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private var canalEntrada: FlutterMethodChannel?
  private var pendientes: [[String: Any]] = []

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  /// Archivos abiertos con Notekat y enlaces `notekat://`. Esperan aquí hasta
  /// que Dart los pide.
  override func application(_ application: NSApplication, open urls: [URL]) {
    super.application(application, open: urls)
    for enlace in urls {
      if enlace.isFileURL {
        pendientes.append(["argumento": enlace.path])
      } else if enlace.scheme?.lowercased() == "notekat" {
        pendientes.append(["enlace": enlace.absoluteString])
      }
    }
    canalEntrada?.invokeMethod("llega", arguments: nil)
  }

  func conectarEntrada(_ mensajero: FlutterBinaryMessenger) {
    let canal = FlutterMethodChannel(name: "notekat/entrada", binaryMessenger: mensajero)
    canal.setMethodCallHandler { [weak self] llamada, responder in
      guard llamada.method == "pendientes" else {
        responder(FlutterMethodNotImplemented)
        return
      }
      responder(self?.pendientes ?? [])
      self?.pendientes = []
    }
    canalEntrada = canal
  }
}
