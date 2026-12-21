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

    // Pigeon が生成した FolderAccessApi に、iOS の実装をつなぐ
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "FolderAccess") {
      let folderAccess = FolderAccess(viewController: { [weak registrar] in
        registrar?.viewController
      })
      FolderAccessApiSetup.setUp(binaryMessenger: registrar.messenger(), api: folderAccess)
    }
  }
}
