import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    // El HTML copiado en otra aplicación, para pegarlo con su formato.
    FlutterMethodChannel(
      name: "notekat/portapapeles",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    ).setMethodCallHandler { llamada, responder in
      guard llamada.method == "html" else {
        responder(FlutterMethodNotImplemented)
        return
      }
      responder(NSPasteboard.general.string(forType: .html))
    }

    (NSApp.delegate as? AppDelegate)?.conectarEntrada(flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}
