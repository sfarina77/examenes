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

    // ✨ INYECTADO (fix): el registro del canal del Watch se movió a
    // SceneDelegate.scene(_:willConnectTo:options:) — acá `window` todavía
    // es nil con el ciclo de vida por escenas (ver SceneDelegate.swift),
    // así que este bloque nunca llegaba a ejecutar `configure(with:)`.

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}