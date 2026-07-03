import Foundation
import WatchConnectivity
import Combine

/// ✨ INYECTADO: lado watchOS del puente con el iPhone. Ver
/// ios/Runner/WatchSessionManager.swift (lado iPhone) y
/// lib/watch_connectivity_service.dart (lado Flutter) para el resto del
/// contexto — el Watch NO llama al backend directo ni tiene login propio,
/// solo muestra lo que manda el teléfono y le pide que sume/reste/guarde
/// golpes (el teléfono ya tiene la sesión y la lógica de guardado).
final class WatchConnectivityManager: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = WatchConnectivityManager()

    @Published var hoyo: Int = 0
    @Published var par: Int = 4
    @Published var distancia: Int = 0
    @Published var total: Int = 0
    @Published var vsPar: Int = 0
    @Published var misGolpes: Int = 0
    @Published var rondaActiva: Bool = false

    private override init() {
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    private func aplicar(_ data: [String: Any]) {
        DispatchQueue.main.async {
            if let terminada = data["terminada"] as? Bool, terminada {
                self.rondaActiva = false
                return
            }
            if let v = data["hoyo"] as? Int { self.hoyo = v }
            if let v = data["par"] as? Int { self.par = v }
            if let v = data["distancia"] as? Int { self.distancia = v }
            if let v = data["total"] as? Int { self.total = v }
            if let v = data["vsPar"] as? Int { self.vsPar = v }
            if let v = data["misGolpes"] as? Int { self.misGolpes = v }
            self.rondaActiva = true
        }
    }

    // MARK: - Envío de acciones al iPhone ("sumar" | "restar" | "guardar")

    func enviarAccion(_ accion: String) {
        guard WCSession.default.activationState == .activated else { return }
        let payload = ["accion": accion]
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(payload, replyHandler: nil, errorHandler: nil)
        }
        // Sin fallback de cola propia acá (a diferencia de transferUserInfo):
        // para el MVP alcanza con que el reloj esté conectado al teléfono
        // durante la ronda, que es el caso normal de uso.
    }

    // MARK: - WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        aplicar(message)
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        aplicar(applicationContext)
    }
}
