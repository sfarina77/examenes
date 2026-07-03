import UIKit
import Flutter
import GoogleMaps // ✨ 1. AGREGAR ESTA LÍNEA

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    
    // ✨ 2. AGREGAR TU LLAVE DE GOOGLE MAPS AQUÍ
    GMSServices.provideAPIKey("AIzaSyAW_RMu5JN-kUIjW6pMGKmoGrLjaLdak9c")

    GeneratedPluginRegistrant.register(with: self)

    // ✨ INYECTADO: puente con el Apple Watch (WatchSessionManager.swift) —
    // necesita el FlutterViewController ya creado para registrar el canal.
    if let controller = window?.rootViewController as? FlutterViewController {
      WatchSessionManager.shared.configure(with: controller)
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}