import Flutter
import UIKit
import GoogleMaps

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let keys = ["GoogleMapsAPIKey", "YoujuMapsAPIKey"].compactMap {
      (Bundle.main.object(forInfoDictionaryKey: $0) as? String)?
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }
    if let key = keys.first(where: { !$0.isEmpty && !$0.contains("$(") && !$0.contains("${") }) {
      GMSServices.provideAPIKey(key)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
