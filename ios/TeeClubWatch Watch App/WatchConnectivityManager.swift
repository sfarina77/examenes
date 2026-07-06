import Foundation
import WatchConnectivity
import Combine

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

    func enviarAccion(_ accion: String) {
        guard WCSession.default.activationState == .activated else { return }
        let payload = ["accion": accion]
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(payload, replyHandler: nil, errorHandler: nil)
        }
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        aplicar(message)
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        aplicar(applicationContext)
    }
    func sessionReachabilityDidChange(_ session: WCSession) {}

    // sessionDidBecomeInactive y sessionDidDeactivate solo existen en iOS —
    // en watchOS no son parte del protocolo WCSessionDelegate.
    #if os(iOS)
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }
    #endif
}
