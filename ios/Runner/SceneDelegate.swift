import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  // ✨ INYECTADO (fix): con ciclo de vida por escenas, `window` todavía es
  // nil cuando corre AppDelegate.didFinishLaunchingWithOptions, así que el
  // `WatchSessionManager.shared.configure(...)` de ahí nunca se ejecutaba
  // (el `if let controller = window?.rootViewController as? FlutterViewController`
  // fallaba en silencio). Acá, después de que la escena conecta, `window`
  // ya tiene el FlutterViewController real.
  override func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    if let controller = window?.rootViewController as? FlutterViewController {
      WatchSessionManager.shared.configure(with: controller)
    }
  }
}
