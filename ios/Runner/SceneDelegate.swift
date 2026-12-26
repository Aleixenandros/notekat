import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    EntradaExterna.unica.recibir(connectionOptions.urlContexts.map { $0.url })
    if let acceso = connectionOptions.shortcutItem {
      EntradaExterna.unica.recibir(acceso)
    }
  }

  // El retorno de Google también llega por aquí: siempre sigue a los plugins.
  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    super.scene(scene, openURLContexts: URLContexts)
    EntradaExterna.unica.recibir(URLContexts.map { $0.url })
  }

  override func windowScene(
    _ windowScene: UIWindowScene,
    performActionFor shortcutItem: UIApplicationShortcutItem,
    completionHandler: @escaping (Bool) -> Void
  ) {
    EntradaExterna.unica.recibir(shortcutItem)
    completionHandler(true)
  }
}

/// Lo que llega de otras aplicaciones: archivos abiertos con Notekat, enlaces
/// `notekat://` y los accesos del icono. Espera aquí hasta que Dart lo pide.
final class EntradaExterna {
  static let unica = EntradaExterna()

  private var canal: FlutterMethodChannel?
  private var pendientes: [[String: Any]] = []

  func conectar(_ mensajero: FlutterBinaryMessenger) {
    let canal = FlutterMethodChannel(name: "notekat/entrada", binaryMessenger: mensajero)
    canal.setMethodCallHandler { [weak self] llamada, responder in
      guard llamada.method == "pendientes" else {
        responder(FlutterMethodNotImplemented)
        return
      }
      responder(self?.pendientes ?? [])
      self?.pendientes = []
    }
    self.canal = canal
  }

  func recibir(_ enlaces: [URL]) {
    for enlace in enlaces {
      if enlace.isFileURL {
        // El sistema deja una copia en la carpeta «Inbox» de la aplicación.
        entregar([
          "archivos": [["ruta": enlace.path, "nombre": enlace.lastPathComponent]]
        ])
      } else if enlace.scheme?.lowercased() == "notekat" {
        entregar(["enlace": enlace.absoluteString])
      }
    }
  }

  func recibir(_ acceso: UIApplicationShortcutItem) {
    entregar(["enlace": acceso.type])
  }

  private func entregar(_ dato: [String: Any]) {
    pendientes.append(dato)
    canal?.invokeMethod("llega", arguments: nil)
  }
}
