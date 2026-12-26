import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    EntradaExterna.unica.conectar(engineBridge.applicationRegistrar.messenger())

    // El HTML copiado en otra aplicación, para pegarlo con su formato.
    FlutterMethodChannel(
      name: "notekat/portapapeles",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    ).setMethodCallHandler { llamada, responder in
      guard llamada.method == "html" else {
        responder(FlutterMethodNotImplemented)
        return
      }
      let datos = UIPasteboard.general.data(forPasteboardType: "public.html")
      responder(datos.map { FlutterStandardTypedData(bytes: $0) })
    }
  }
}
