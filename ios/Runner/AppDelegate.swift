import Flutter
import UIKit
#if canImport(GoogleMaps)
import GoogleMaps
#endif

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    #if canImport(GoogleMaps)
    if let key = Bundle.main.object(forInfoDictionaryKey: "FoodBridgeMapsKey") as? String,
       !key.isEmpty && !key.hasPrefix("$(") {
      GMSServices.provideAPIKey(key)
    }
    #endif
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
